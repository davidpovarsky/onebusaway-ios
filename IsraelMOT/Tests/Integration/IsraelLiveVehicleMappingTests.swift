//
//  IsraelLiveVehicleMappingTests.swift
//  IsraelMOTTests
//

import Foundation
import Testing
import CoreLocation
import SwiftUI
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct IsraelLiveVehicleMappingTests {

    private func makeArrival(location: CLLocationCoordinate2D?, isRealTime: Bool) -> TransitArrival {
        return TransitArrival(
            routeID: MOTRouteID(31),
            lineName: "31",
            destination: "רמות",
            scheduledTime: Date().addingTimeInterval(300),
            estimatedTime: isRealTime ? Date().addingTimeInterval(300) : nil,
            minutesToArrival: 5,
            isRealTime: isRealTime,
            vehicleLocation: location,
            staticTripId: "86_01",
            tripIdToDate: nil,
            routeDesc: MOTRouteDesc("10031-1-0"),
            stopSequence: 1,
            agencyID: MOTAgencyID(16),
            agencyName: "סופרבוס"
        )
    }

    @Test
    func testValidRealTimeLocationBuildsTripStatus() {
        let validCoord = CLLocationCoordinate2D(latitude: 31.789, longitude: 35.204)
        let arrival = makeArrival(location: validCoord, isRealTime: true)
        let status = OBACompatibilityBridge.serializeTripStatus(
            arrival: arrival,
            tripId: "mot:trip:86_01",
            stopId: "mot:stop:5130",
            serviceDateMs: 1774051200000
        )

        #expect(status != nil)
        guard let s = status else { return }

        #expect(s["activeTripId"] as? String == "mot:trip:86_01")
        #expect(s["predicted"] as? Bool == true)

        guard let pos = s["position"] as? [String: Any] else {
            Issue.record("Missing position in tripStatus")
            return
        }
        #expect(pos["lat"] as? Double == 31.789)
        #expect(pos["lon"] as? Double == 35.204)

        guard let lastKnown = s["lastKnownLocation"] as? [String: Any] else {
            Issue.record("Missing lastKnownLocation in tripStatus")
            return
        }
        #expect(lastKnown["lat"] as? Double == 31.789)
        #expect(lastKnown["lon"] as? Double == 35.204)
    }

    @Test
    func testNullIslandLocationIsRejected() {
        let nullIsland = CLLocationCoordinate2D(latitude: 0.0, longitude: 0.0)
        let arrival = makeArrival(location: nullIsland, isRealTime: true)
        let status = OBACompatibilityBridge.serializeTripStatus(
            arrival: arrival,
            tripId: "mot:trip:86_01",
            stopId: "mot:stop:5130",
            serviceDateMs: 1774051200000
        )

        #expect(status == nil, "Null Island (0,0) must not build a live vehicle status")
    }

    @Test
    func testLocationOutsideIsraelIsRejected() {
        // New York coordinates
        let newYork = CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)
        let arrival = makeArrival(location: newYork, isRealTime: true)
        let status = OBACompatibilityBridge.serializeTripStatus(
            arrival: arrival,
            tripId: "mot:trip:86_01",
            stopId: "mot:stop:5130",
            serviceDateMs: 1774051200000
        )

        #expect(status == nil, "Coordinates outside Israel bounds must not build live vehicle status")
    }

    @Test
    func testNonRealTimeProducesNoLiveVehicleStatus() {
        let validCoord = CLLocationCoordinate2D(latitude: 31.789, longitude: 35.204)
        let arrival = makeArrival(location: validCoord, isRealTime: false) // Not real time!
        let status = OBACompatibilityBridge.serializeTripStatus(
            arrival: arrival,
            tripId: "mot:trip:86_01",
            stopId: "mot:stop:5130",
            serviceDateMs: 1774051200000
        )

        #expect(status == nil, "Non-real-time arrival must not produce live vehicle status")
    }

    @Test
    func testRouteStopTimelineGeneration() throws {
        let stopsForRoute = try Fixtures.loadRESTAPIPayload(type: StopsForRoute.self, fileName: "stops_for_route_1_44.json")
        let items = IsraelRouteStopTimelineFactory.makeTimeline(from: stopsForRoute)

        #expect(!items.isEmpty)
        #expect(items.count == (stopsForRoute.stops ?? []).count)

        let first = try #require(items.first)
        #expect(first.isFirstStop == true)
        #expect(first.isLastStop == false)
        #expect(first.sequence == 1)

        let last = try #require(items.last)
        #expect(last.isFirstStop == false)
        #expect(last.isLastStop == true)
        #expect(last.sequence == items.count)
    }

    @Test
    @MainActor
    func testSelectedFeedUsesExactRouteAndStableTripIdentity() throws {
        let now = Date()
        let stop = TransitStop(
            code: MOTStopCode(5997), internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "תחנה", en: "Stop", ar: nil),
            cityName: "ירושלים", location: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21)
        )
        func arrival(route: Int, trip: String, realTime: Bool, coordinate: CLLocationCoordinate2D?) -> TransitArrival {
            TransitArrival(
                routeID: MOTRouteID(route), lineName: "71", destination: "יעד",
                scheduledTime: now.addingTimeInterval(300),
                estimatedTime: realTime ? now.addingTimeInterval(300) : nil,
                isRealTime: realTime, vehicleLocation: coordinate, staticTripId: trip
            )
        }
        let coordinate = CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21)
        let payload = OBACompatibilityBridge.stopArrivalsResponse(stop: stop, arrivals: [
            arrival(route: 101, trip: "a", realTime: true, coordinate: coordinate),
            arrival(route: 102, trip: "b", realTime: true, coordinate: coordinate),
            arrival(route: 101, trip: "scheduled", realTime: false, coordinate: nil),
            arrival(route: 101, trip: "c", realTime: true, coordinate: coordinate)
        ])
        let data = try JSONSerialization.data(withJSONObject: payload)
        let response = try JSONDecoder.RESTDecoder(regionIdentifier: 972).decode(RESTAPIResponse<StopArrivals>.self, from: data)
        let arrivals = response.entry.arrivalsAndDepartures
        let selected = IsraelRouteVehicleFeed.selectVehicles(
            arrivals: arrivals + arrivals, routeID: "mot:route:101", routeShortName: "71", now: now
        )
        #expect(selected.count == 2)
        #expect(selected.allSatisfy { $0.routeID == "mot:route:101" })
        #expect(Set(selected.map(\.tripID)).count == 2)
        #expect(selected.allSatisfy { $0.nextStopName == nil && $0.etaDate == nil })
        let reverse = IsraelRouteVehicleFeed.selectVehicles(
            arrivals: Array(arrivals.reversed()), routeID: "mot:route:101", routeShortName: "71", now: now
        )
        #expect(selected.map(\.id) == reverse.map(\.id))
        let expired = IsraelRouteVehicleFeed.selectVehicles(
            arrivals: arrivals, routeID: "mot:route:101", routeShortName: "71", now: now.addingTimeInterval(301)
        )
        #expect(expired.isEmpty)
        let other = IsraelRouteVehicleFeed.selectVehicles(
            arrivals: arrivals, routeID: "mot:route:102", routeShortName: "71", now: now
        )
        #expect(other.count == 1)
        #expect(Set(other.map(\.id)).isDisjoint(with: Set(selected.map(\.id))))
    }


    @Test
    @MainActor
    func testAmbientVehicleIdentitySurvivesUnknownVisitRefreshes() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try makeAmbientArrivalsData(now: now)
        let first = try decodeAmbientArrivals(data)
        let refreshed = try decodeAmbientArrivals(data)
        #expect(first.count == 2 && refreshed.count == 2)
        #expect((first + refreshed).allSatisfy { $0.stopSequence == nil })
        #expect(Set((first + refreshed).map(\.id)).count == 4,
                "Unknown stop visits remain separate observations")

        let vehicles = IsraelViewportRouteRepository.selectVehicles(
            arrivals: first + refreshed, now: now
        )
        let firstVehicles = IsraelViewportRouteRepository.selectVehicles(arrivals: first, now: now)
        let refreshedVehicles = IsraelViewportRouteRepository.selectVehicles(arrivals: refreshed, now: now)
        #expect(vehicles.count == 2, "One active trip must not become two map vehicles")
        #expect(Set(firstVehicles.map(\.id)) == Set(refreshedVehicles.map(\.id)))
        #expect(vehicles.allSatisfy { $0.lastUpdateTime == now })
    }

    @Test(arguments: [
        "missing-update", "foreign-trip", "foreign-service-day", "expired-update", "future-update"
    ])
    @MainActor
    func testAmbientVehiclesRequireMatchingTripAndAuthenticFreshness(caseName: String) throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try makeAmbientArrivalsData(now: now) { rows in
            let tripIDs = try rows.map { try #require($0["tripId"] as? String) }
            for index in rows.indices {
                var status = try #require(rows[index]["tripStatus"] as? [String: Any])
                switch caseName {
                case "missing-update":
                    // Zero is the existing OBA sentinel for an unknown update time.
                    status["lastUpdateTime"] = 0.0
                case "foreign-trip":
                    // Both trip references exist: this tests identity, not a broken fixture.
                    status["activeTripId"] = tripIDs[(index + 1) % tripIDs.count]
                case "foreign-service-day":
                    let serviceDay = try #require(status["serviceDate"] as? NSNumber).doubleValue
                    status["serviceDate"] = serviceDay + 86_400_000
                case "expired-update":
                    status["lastUpdateTime"] = now.addingTimeInterval(-301).timeIntervalSince1970 * 1_000
                case "future-update":
                    status["lastUpdateTime"] = now.addingTimeInterval(301).timeIntervalSince1970 * 1_000
                default:
                    Issue.record("Unexpected fixture case")
                }
                rows[index]["tripStatus"] = status
            }
        }
        let arrivals = try decodeAmbientArrivals(data)
        #expect(arrivals.count == 2)
        #expect(arrivals.allSatisfy { $0.tripStatus != nil })
        if caseName == "missing-update" {
            #expect(arrivals.allSatisfy { $0.tripStatus?.lastUpdate == nil })
        }
        let vehicles = IsraelViewportRouteRepository.selectVehicles(arrivals: arrivals, now: now)
        #expect(vehicles.isEmpty, "Invalid trip identity or freshness must not enter the viewport cache")
    }

    @Test
    @MainActor
    func testAmbientVehiclesPreserveDistinctTripsAndServiceDays() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try makeAmbientArrivalsData(now: now) { rows in
            var nextDay = try #require(rows.first)
            let serviceDay = try #require(nextDay["serviceDate"] as? NSNumber).doubleValue + 86_400_000
            nextDay["serviceDate"] = serviceDay
            var status = try #require(nextDay["tripStatus"] as? [String: Any])
            status["serviceDate"] = serviceDay
            nextDay["tripStatus"] = status
            rows.append(nextDay)
            for index in rows.indices {
                var tripStatus = try #require(rows[index]["tripStatus"] as? [String: Any])
                tripStatus["vehicleId"] = "shared-physical-vehicle"
                rows[index]["tripStatus"] = tripStatus
            }
        }
        let arrivals = try decodeAmbientArrivals(data)
        let vehicles = IsraelViewportRouteRepository.selectVehicles(arrivals: arrivals, now: now)
        #expect(vehicles.count == 3)
        #expect(Set(vehicles.map(\.id)).count == 3)
        #expect(Set(vehicles.map(\.tripID)).count == 2)
        #expect(Set(vehicles.map(\.serviceDate)).count == 2)
        #expect(Set(vehicles.map(\.vehicleID)) == ["shared-physical-vehicle"])
    }

    private func makeAmbientArrivalsData(
        now: Date,
        mutate: (inout [[String: Any]]) throws -> Void = { _ in }
    ) throws -> Data {
        let coordinate = CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21)
        let stop = TransitStop(
            code: MOTStopCode(5997), internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "תחנה", en: "Stop", ar: nil),
            cityName: "ירושלים", location: coordinate
        )
        let arrivals = ["a", "b"].map { trip in
            TransitArrival(
                routeID: MOTRouteID(101), lineName: "71", destination: "יעד",
                scheduledTime: now.addingTimeInterval(300), estimatedTime: now.addingTimeInterval(300),
                isRealTime: true, vehicleLocation: coordinate, staticTripId: trip
            )
        }
        var payload = OBACompatibilityBridge.stopArrivalsResponse(
            stop: stop, arrivals: arrivals, currentTime: now
        )
        var data = try #require(payload["data"] as? [String: Any])
        var entry = try #require(data["entry"] as? [String: Any])
        var rows = try #require(entry["arrivalsAndDepartures"] as? [[String: Any]])
        try mutate(&rows)
        entry["arrivalsAndDepartures"] = rows
        data["entry"] = entry
        payload["data"] = data
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func decodeAmbientArrivals(_ data: Data) throws -> [ArrivalDeparture] {
        try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: data).entry.arrivalsAndDepartures
    }


    @Test
    @MainActor
    func testSelectedSessionAwaitsRefreshAndRetainsFreshDataOnError() async throws {
        let stops = try Fixtures.loadRESTAPIPayload(type: StopsForRoute.self, fileName: "stops_for_route_1_44.json")
        let route = try #require(stops.route)
        let vehicle = AmbientLiveVehicle(
            id: "vehicle", coordinate: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21),
            routeColor: .green, orientation: nil, routeType: .bus,
            lastUpdateTime: Date(), routeID: route.id
        )
        var calls = 0
        let session = IsraelSelectedRouteSession(route: route, stopsForRoute: stops, loadVehicles: {
            calls += 1
            if calls > 1 { throw URLError(.timedOut) }
            return [vehicle]
        })
        await session.refreshVehicles()
        #expect(session.vehicles.map(\.id) == ["vehicle"])
        #expect(!session.isLoading)
        let updated = try #require(session.lastUpdated)
        await session.refreshVehicles()
        #expect(session.lastError != nil)
        #expect(session.lastUpdated == updated)
        #expect(session.vehicles.map(\.id) == ["vehicle"])
        #expect(!session.isLoading)
    }

    @Test
    @MainActor
    func testStoppedSessionRejectsLateRefreshCompletion() async throws {
        let stops = try Fixtures.loadRESTAPIPayload(type: StopsForRoute.self, fileName: "stops_for_route_1_44.json")
        let route = try #require(stops.route)
        let vehicle = AmbientLiveVehicle(
            id: "late", coordinate: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21),
            routeColor: .green, orientation: nil, routeType: .bus, lastUpdateTime: Date()
        )
        // A controlled loader deliberately ignores cancellation, reproducing a late result.
        let gate = SelectedRouteTestGate()
        let session = IsraelSelectedRouteSession(route: route, loadVehicles: {
            await gate.wait()
            return [vehicle]
        })
        let request = Task { await session.refreshVehicles() }
        for _ in 0..<1000 {
            if gate.isWaiting { break }
            await Task.yield()
        }
        guard gate.isWaiting else {
            request.cancel()
            gate.release()
            Issue.record("Controlled refresh did not start")
            return
        }
        #expect(session.isLoading)
        session.stopPeriodicRefresh()
        gate.release()
        await request.value
        #expect(session.vehicles.isEmpty)
        #expect(session.lastUpdated == nil)
        #expect(!session.isLoading)
    }


#if DEBUG && targetEnvironment(simulator)
    @Test
    @MainActor
    func testRouteAcceptanceFixtureDecodesThroughRealBridgeAndFiltersForeignRoute() async throws {
        let loader = IsraelRouteAcceptanceFixtureLoader()
        let base = "https://fixture.invalid/prod/api/where/"
        let routeURL = try #require(URL(string: base + "stops-for-route/mot:route:99007101.json"))
        let (routeData, _) = try await loader.data(for: URLRequest(url: routeURL))
        let stops = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopsForRoute>.self, from: routeData).entry
        #expect(stops.route.id == "mot:route:99007101")
        #expect(stops.stops.map(\.code) == ["99171", "99172", "99173"])
        #expect(!stops.polylines.isEmpty)

        let arrivalsURL = try #require(URL(string: base + "arrivals-and-departures-for-stop/mot:stop:99172.json"))
        let (arrivalData, _) = try await loader.data(for: URLRequest(url: arrivalsURL))
        let arrivals = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: arrivalData).entry.arrivalsAndDepartures
        #expect(arrivals.count == 2)
        let vehicles = IsraelRouteVehicleFeed.selectVehicles(
            arrivals: arrivals + arrivals, routeID: stops.route.id, routeShortName: stops.route.shortName
        )
        #expect(vehicles.count == 1)
        #expect(vehicles.first?.routeID == stops.route.id)
        #expect(vehicles.first?.tripConvertible != nil)

        let tripID = try #require(vehicles.first?.tripID)
        let tripURL = try #require(URL(string: base + "trip-details/" + tripID + ".json"))
        let (tripData, _) = try await loader.data(for: URLRequest(url: tripURL))
        let details = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<TripDetails>.self, from: tripData).entry
        #expect(details.tripID == tripID)
        let unknownURL = try #require(URL(string: base + "unsupported-fixture-endpoint.json"))
        do {
            _ = try await loader.data(for: URLRequest(url: unknownURL))
            Issue.record("Fixture must never fall back to a public endpoint")
        } catch is MOTCompatibilityError {
            // Expected fail-closed behavior.
        }
    }
#endif

}


@MainActor
private final class SelectedRouteTestGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    var isWaiting: Bool { continuation != nil }

    func wait() async {
        if released { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}
