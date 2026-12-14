//
//  IsraelRouteVehicleFeed.swift
//  IsraelMOT
//
//  Authoritative live vehicle feed for a specific Israeli transit route.
//

import Foundation
import CoreLocation
import SwiftUI
import OBAKitCore

public final class IsraelRouteVehicleFeed: Sendable {
    public static let shared = IsraelRouteVehicleFeed()

    public init() {}

    /// Fetches live real-time vehicles currently operating on the selected route.
    /// Gathers arrivals concurrently across key representative stops along the route's path.
    public func fetchVehicles(
        routeID: RouteID,
        routeShortName: String,
        stops: [Stop],
        apiService: RESTAPIService
    ) async throws -> [AmbientLiveVehicle] {
        guard !stops.isEmpty else { return [] }

        // Select up to 5 strategic stops distributed across the route (origin, quarter, midpoint, three-quarters, destination)
        let sampleStops: [Stop]
        if stops.count <= 5 {
            sampleStops = stops
        } else {
            let step = Double(stops.count - 1) / 4.0
            let indices = [0, Int(round(step)), Int(round(step * 2)), Int(round(step * 3)), stops.count - 1]
            let uniqueIndices = Array(Set(indices)).sorted()
            sampleStops = uniqueIndices.compactMap { $0 < stops.count ? stops[$0] : nil }
        }

        var arrivals: [ArrivalDeparture] = []
        var successfulStops = 0
        await withTaskGroup(of: [ArrivalDeparture]?.self) { group in
            for stop in sampleStops {
                group.addTask {
                    do {
                        try Task.checkCancellation()
                        return try await apiService.getArrivalsAndDeparturesForStop(
                            id: stop.id, minutesBefore: 0, minutesAfter: 60
                        ).entry.arrivalsAndDepartures
                    } catch {
                        return nil
                    }
                }
            }
            for await result in group {
                if let result {
                    successfulStops += 1
                    arrivals.append(contentsOf: result)
                }
            }
        }
        try Task.checkCancellation()
        guard successfulStops > 0 else {
            throw MOTHTTPError.networkFailure(message: "לא ניתן לקבל נתוני רכבים לקו")
        }
        return Self.selectVehicles(arrivals: arrivals, routeID: routeID, routeShortName: routeShortName)
    }

    /// A line number is a display label, not a route identity. A vehicle must
    /// belong to this exact route and active trip, not another direction or city.
    static func selectVehicles(
        arrivals: [ArrivalDeparture], routeID: RouteID, routeShortName: String,
        now: Date = Date(), staleThreshold: TimeInterval = 300
    ) -> [AmbientLiveVehicle] {
        var byTrip: [String: AmbientLiveVehicle] = [:]
        for dep in arrivals {
            guard dep.routeID == routeID,
                  !dep.tripID.isEmpty,
                  let status = dep.tripStatus, status.isRealTime,
                  status.id == dep.tripID, status.serviceDate == dep.serviceDate,
                  let loc = (status.lastKnownLocation?.coordinate ?? status.position?.coordinate),
                  loc.latitude >= 29.0 && loc.latitude <= 33.5,
                  loc.longitude >= 34.0 && loc.longitude <= 36.0,
                  let lastUpdate = status.lastUpdate,
                  abs(now.timeIntervalSince(lastUpdate)) <= staleThreshold
            else { continue }

            // Stable across stop samples and refreshes; do not collapse distinct
            // trips simply because a physical vehicle identifier is reused.
            let id = "selected:\(routeID):\(dep.tripID):\(dep.serviceDate.timeIntervalSince1970)"
            // Equal timestamps from concurrent stop samples use a stable tie-break.
            if let old = byTrip[id], let oldDate = old.lastUpdateTime {
                if oldDate > lastUpdate { continue }
                if oldDate == lastUpdate,
                   let oldArrival = old.arrivalDeparture,
                   oldArrival.id <= dep.id { continue }
            }

            let routeColor = dep.route?.color.map { Color(uiColor: $0) } ?? Color.green
            let routeType = dep.route?.routeType ?? .bus
            // The stop sampled for an arrival is not necessarily the next stop.
            // Do not infer a next-stop ETA or location on the stop timeline.
            let nextStop = status.nextStop
            let eta = nextStop?.id == dep.stopID ? dep.arrivalDepartureDate : nil
            byTrip[id] = AmbientLiveVehicle(
                id: id, coordinate: loc, routeColor: routeColor, orientation: status.orientation,
                routeType: routeType, routeShortName: routeShortName,
                headsign: dep.trip == nil ? "" : (dep.tripHeadsign ?? ""),
                agencyName: dep.route?.agency?.name ?? "",
                nextStopName: nextStop?.name, etaDate: eta, lastUpdateTime: lastUpdate,
                tripID: dep.tripID, routeID: routeID, serviceDate: dep.serviceDate,
                vehicleID: status.vehicleID,
                tripConvertible: dep.trip == nil ? nil : TripConvertible(arrivalDeparture: dep),
                arrivalDeparture: dep
            )
        }
        return byTrip.values.sorted { $0.id < $1.id }
    }

}
