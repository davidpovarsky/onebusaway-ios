#if DEBUG && targetEnvironment(simulator)
import Foundation
import CoreLocation
import OBAKitCore

/// Local-only, explicitly opted-in acceptance data. It passes through the real
/// bridge, REST decoder, search router, route session, map and trip UI. Unknown
/// requests fail closed instead of contacting the live Ministry endpoints.
nonisolated final class IsraelRouteAcceptanceFixtureLoader: NSObject, URLDataLoader, @unchecked Sendable {
    private let routeID = MOTRouteID(99007101)
    private let otherRouteID = MOTRouteID(99007102)
    private let agencyID = MOTAgencyID(99007)
    private let lineName = "71"
    private let tripSuffix = "qa-trip"

    private var summary: TransitRouteSummary {
        TransitRouteSummary(routeID: routeID, lineName: lineName,
                            destinationName: "יעד בדיקה", agencyID: agencyID, agencyName: "מפעיל בדיקה")
    }

    private var stops: [TransitStop] {
        [
            TransitStop(code: MOTStopCode(99171), name: TransitMultiLanguageName(he: "מוצא בדיקה", en: "QA origin", ar: nil),
                        cityName: "ירושלים", location: CLLocationCoordinate2D(latitude: 31.786, longitude: 35.207),
                        routes: [summary]),
            TransitStop(code: MOTStopCode(99172), name: TransitMultiLanguageName(he: "תחנת בדיקה", en: "QA middle", ar: nil),
                        cityName: "ירושלים", location: CLLocationCoordinate2D(latitude: 31.791, longitude: 35.211),
                        routes: [summary]),
            TransitStop(code: MOTStopCode(99173), name: TransitMultiLanguageName(he: "יעד בדיקה", en: "QA destination", ar: nil),
                        cityName: "ירושלים", location: CLLocationCoordinate2D(latitude: 31.795, longitude: 35.214),
                        routes: [summary])
        ]
    }

    /// The options fixture reuses the same stop data as route/stop acceptance.
    /// An absent origin leaves the test entry closed instead of inventing a place.
    static var plannerOriginStop: TransitStop? {
        IsraelRouteAcceptanceFixtureLoader().stops.first { $0.code.rawValue == 99171 }
    }

    private var vehicleLocation: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 31.793, longitude: 35.213)
    }

    private func route() throws -> TransitRoute {
        let stops = self.stops
        let geometry = try MOTRouteGeometryPipeline.googleE5(from: stops.map(\.location))
        return TransitRoute(routeID: routeID, lineName: lineName, longName: "מוצא בדיקה ↔ יעד בדיקה",
                            agencyID: agencyID, agencyName: "מפעיל בדיקה", cityName: "ירושלים",
                            polyline: geometry, stops: stops)
    }

    private func arrival(for route: MOTRouteID, now: Date, suffix: String) -> TransitArrival {
        TransitArrival(routeID: route, lineName: lineName, destination: "יעד בדיקה",
                       scheduledTime: now.addingTimeInterval(300), estimatedTime: now.addingTimeInterval(300),
                       minutesToArrival: 5, isRealTime: true,
                       vehicleLocation: vehicleLocation, staticTripId: suffix,
                       agencyID: agencyID, agencyName: "מפעיל בדיקה")
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try Task.checkCancellation()
        guard let url = request.url else { throw URLError(.badURL) }
        let path = (url.path.removingPercentEncoding ?? url.path).lowercased()
        let entityID = (url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent)
            .replacingOccurrences(of: ".json", with: "")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first { $0.name.lowercased() == "query" }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        let route = try route()
        let selectedID = MOTIdentityFormatter.scopedRouteID(id: routeID)
        let tripID = MOTIdentityFormatter.scopedTripID(routeID: routeID, suffix: tripSuffix)
        let fixtureStop = stops.first { stop in
            MOTIdentityFormatter.scopedStopID(code: stop.code, internalID: stop.internalID) == entityID
        }
        let envelope: [String: Any]
        if path.contains("routes-for-location") {
            envelope = OBACompatibilityBridge.routesForLocationResponse(
                routes: query == nil || query == lineName ? [summary] : [], currentTime: now
            )
        } else if path.contains("stops-for-location") {
            let matches = query.flatMap(Int.init).map { number in stops.filter { $0.code.rawValue == number } }
            envelope = OBACompatibilityBridge.stopsForLocationResponse(
                stops: query == nil ? stops : (matches ?? []), currentTime: now
            )
        } else if path.contains("stops-for-route"), entityID == selectedID {
            envelope = OBACompatibilityBridge.stopsForRouteResponse(route: route, currentTime: now)
        } else if path.contains("/where/route/"), entityID == selectedID {
            envelope = OBACompatibilityBridge.routeDetailResponse(route: route, currentTime: now)
        } else if path.contains("/where/shape/"),
                  entityID == MOTIdentityFormatter.scopedShapeID(routeID: routeID),
                  let shape = OBACompatibilityBridge.shapeResponse(routeID: routeID, polyline: route.polyline, currentTime: now) {
            envelope = shape
        } else if path.contains("arrivals-and-departures-for-stop"), let stop = fixtureStop {
            // Deliberately include a same-number route with a different ID. The
            // selected route must show exactly one vehicle, never this second route.
            envelope = OBACompatibilityBridge.stopArrivalsResponse(
                stop: stop, arrivals: [arrival(for: routeID, now: now, suffix: tripSuffix),
                                      arrival(for: otherRouteID, now: now, suffix: "other-trip")],
                nearbyStops: stops, currentTime: now
            )
        } else if path.contains("arrival-and-departure-for-stop"), let stop = fixtureStop {
            envelope = OBACompatibilityBridge.arrivalAndDepartureForStopResponse(
                stop: stop, arrival: arrival(for: routeID, now: now, suffix: tripSuffix), currentTime: now
            )
        } else if path.contains("/where/stop/"), let stop = fixtureStop {
            envelope = OBACompatibilityBridge.stopDetailResponse(stop: stop, currentTime: now)
        } else if path.contains("/where/trip-details/"), entityID == tripID {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem") ?? .current
            envelope = OBACompatibilityBridge.tripDetailsResponse(
                tripID: tripID, route: route,
                stopTimes: stops.map { (stop: $0, arrivalSec: nil, departureSec: nil) },
                vehicleLocation: vehicleLocation, vehicleID: tripSuffix,
                lastUpdateTime: now, serviceDate: calendar.startOfDay(for: now), currentTime: now
            )
        } else if path.contains("agencies-with-coverage") {
            envelope = OBACompatibilityBridge.stopsForLocationResponse(stops: [], currentTime: now)
        } else {
            throw MOTCompatibilityError.unsupportedOneBusAwayEndpoint(url.path)
        }
        let data = try JSONSerialization.data(withJSONObject: envelope)
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            throw URLError(.badServerResponse)
        }
        return (data, response)
    }
}
#endif
