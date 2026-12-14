//
//  IsraelViewportRouteRepository.swift
//  IsraelMOT
//
//  Authoritative spatial repository managing route retention, viewport diffing,
//  and vehicle caching during pan and zoom operations.
//

import Foundation
import CoreLocation
import MapKit
import Combine
import SwiftUI
import OBAKitCore

@MainActor
public final class IsraelViewportRouteRepository: ObservableObject {
    public static let shared = IsraelViewportRouteRepository()

    // MARK: - Published State
    @Published public private(set) var currentSnapshot: IsraelViewportSnapshot?
    @Published public private(set) var activeVehicles: [AmbientLiveVehicle] = []
    @Published public private(set) var activePolylines: [RouteID: [CLLocationCoordinate2D]] = [:]
    @Published public private(set) var isLoading: Bool = false

    // MARK: - Configuration & Thresholds
    public let envelopePaddingRatio: Double = 0.25 // 25% geographical margin
    public let cacheTTL: TimeInterval = 60.0 // 60s freshness
    public let vehicleStaleThreshold: TimeInterval = 300.0 // 5m prune threshold
    public let maxCachedRoutes: Int = 24
    public let maxCachedVehicles: Int = 32

    // MARK: - Internal State
    private var currentEnvelope: MKMapRect?
    private var pendingEnvelope: MKMapRect?
    private var lastFetchTime: Date?
    private var generation: Int = 0
    private var fetchTask: Task<Void, Never>?

    private var routeCache: [RouteID: Route] = [:]
    private var polylineCache: [RouteID: [CLLocationCoordinate2D]] = [:]
    private var vehicleCache: [String: AmbientLiveVehicle] = [:]

    public init() {}

    deinit {
        fetchTask?.cancel()
    }

    /// Evaluates viewport changes and triggers background updates only when moving outside the buffered envelope.
    func updateViewport(
        visibleRect: MKMapRect,
        stops: [Stop],
        apiService: RESTAPIService?,
        shapeCache: ShapeCache?
    ) {
        guard let apiService = apiService, !stops.isEmpty else { return }

        // An in-flight envelope is not a completed cache entry.
        if let pendingEnvelope, isLoading, pendingEnvelope.contains(visibleRect) {
            return
        }
        if let currentEnv = currentEnvelope,
           let lastFetch = lastFetchTime,
           Date().timeIntervalSince(lastFetch) < cacheTTL,
           currentEnv.contains(visibleRect) {
            // Returning to the accepted viewport cancels a fetch for another area.
            if isLoading {
                fetchTask?.cancel()
                fetchTask = nil
                pendingEnvelope = nil
                generation += 1
                activeVehicles = currentSnapshot?.vehicles ?? []
                isLoading = false
            }
            return
        }

        let paddedEnvelope = expand(rect: visibleRect, ratio: envelopePaddingRatio)
        self.pendingEnvelope = paddedEnvelope

        // Launch cancellable fetch generation
        fetchTask?.cancel()
        generation += 1
        let currentGen = generation
        isLoading = true

        fetchTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            await self.executeFetch(
                envelope: paddedEnvelope,
                visibleRect: visibleRect,
                stops: stops,
                apiService: apiService,
                shapeCache: shapeCache,
                generation: currentGen
            )
        }
    }

    private func executeFetch(
        envelope: MKMapRect,
        visibleRect: MKMapRect,
        stops: [Stop],
        apiService: RESTAPIService,
        shapeCache: ShapeCache?,
        generation targetGen: Int
    ) async {
        let centerPoint = MKMapPoint(x: envelope.midX, y: envelope.midY)
        let centerLoc = CLLocation(latitude: centerPoint.coordinate.latitude, longitude: centerPoint.coordinate.longitude)

        // Select candidate stops within or nearest to the padded envelope
        let stopsInOrNearEnvelope = stops
            .filter { stop in
                let pt = MKMapPoint(stop.coordinate)
                return envelope.contains(pt)
            }
            .sorted { $0.location.distance(from: centerLoc) < $1.location.distance(from: centerLoc) }

        let targetStops = Array(stopsInOrNearEnvelope.prefix(6))
        guard !targetStops.isEmpty else {
            if targetGen == generation {
                pendingEnvelope = nil
                activeVehicles = currentSnapshot?.vehicles ?? []
                isLoading = false
            }
            return
        }

        // Collect routes serving these stops
        var candidateRoutes: [Route] = []
        var seenRouteIDs = Set<RouteID>()
        var freshRoutes: [RouteID: Route] = [:]

        for stop in targetStops {
            for route in (stop.routes ?? []) {
                if seenRouteIDs.insert(route.id).inserted {
                    candidateRoutes.append(route)
                    freshRoutes[route.id] = route
                }
            }
        }

        let nearbyRouteCount = candidateRoutes.count
        // Fetch arrivals concurrently across target stops
        var freshVehicles: [AmbientLiveVehicle] = []
        await withTaskGroup(of: [ArrivalDeparture]?.self) { group in
            for stop in targetStops {
                group.addTask {
                    do {
                        let resp = try await apiService.getArrivalsAndDeparturesForStop(
                            id: stop.id,
                            minutesBefore: 0,
                            minutesAfter: 60
                        ).entry
                        return resp.arrivalsAndDepartures
                    } catch {
                        return nil
                    }
                }
            }

            for await result in group {
                guard let arrivals = result else { continue }
                for dep in arrivals {
                    if let route = dep.route, seenRouteIDs.insert(route.id).inserted {
                        candidateRoutes.append(route)
                        freshRoutes[route.id] = route
                    }

                }
                freshVehicles.append(contentsOf: Self.selectVehicles(
                    arrivals: arrivals, staleThreshold: vehicleStaleThreshold
                ))
            }
        }

        guard !Task.isCancelled, targetGen == self.generation else { return }

        // A late or cancelled request must never mutate the shared route cache.
        // Publish bounded vehicles before the slower shape fetches complete.
        var nextVehicles = vehicleCache
        for v in freshVehicles {
            if let old = nextVehicles[v.id],
               let oldDate = old.lastUpdateTime,
               let newDate = v.lastUpdateTime, oldDate > newDate {
                continue
            }
            nextVehicles[v.id] = v
        }
        let retainedVehicles = Self.boundedVehicles(
            Array(nextVehicles.values), viewport: visibleRect, now: Date(),
            staleThreshold: vehicleStaleThreshold, limit: maxCachedVehicles
        )
        activeVehicles = retainedVehicles

        // Keep already-visible geometry first, then consider newly discovered routes.
        // Use a stable order for results from concurrent arrival requests.
        let routeIDs = Self.boundedRouteIDs(
            cachedPolylines: polylineCache,
            candidateIDs: candidateRoutes.prefix(nearbyRouteCount).map(\.id)
                + candidateRoutes.dropFirst(nearbyRouteCount).map(\.id).sorted(),
            viewport: visibleRect, limit: maxCachedRoutes
        )
        let allowedIDs = Set(routeIDs)
        var nextRoutes = routeCache
        nextRoutes.merge(freshRoutes) { _, fresh in fresh }
        nextRoutes = nextRoutes.filter { allowedIDs.contains($0.key) }
        var nextPolylines = polylineCache.filter { allowedIDs.contains($0.key) }

        if let shapeCache {
            for routeID in routeIDs {
                guard !Task.isCancelled, targetGen == generation else { return }
                if nextPolylines[routeID] == nil {
                    let rawID = routeID
                        .replacingOccurrences(of: "mot:route:", with: "")
                        .replacingOccurrences(of: "mot:shape:", with: "")
                    let shapeID = "mot:shape:\(rawID)"
                    if let coords = try? await shapeCache.coordinates(forShapeID: shapeID), !coords.isEmpty {
                        nextPolylines[routeID] = coords
                    }
                }
            }
        }

        guard !Task.isCancelled, targetGen == generation else { return }

        vehicleCache = Dictionary(uniqueKeysWithValues: retainedVehicles.map { ($0.id, $0) })
        routeCache = nextRoutes
        polylineCache = nextPolylines
        activePolylines = nextPolylines
        currentEnvelope = envelope
        pendingEnvelope = nil
        lastFetchTime = Date()
        isLoading = false

        currentSnapshot = IsraelViewportSnapshot(
            timestamp: Date(),
            queryEnvelope: envelope,
            routes: routeIDs.compactMap { nextRoutes[$0] },
            vehicles: retainedVehicles
        )
    }

    /// Maps stop observations before applying the viewport cache budget.
    static func selectVehicles(
        arrivals: [ArrivalDeparture], now: Date = Date(),
        staleThreshold: TimeInterval = 300
    ) -> [AmbientLiveVehicle] {
        var vehicles: [AmbientLiveVehicle] = []
        for dep in arrivals {
            guard let status = dep.tripStatus,
                  status.isRealTime,
                  let loc = (status.lastKnownLocation?.coordinate ?? status.position?.coordinate)
            else { continue }

            guard loc.latitude >= 29.0 && loc.latitude <= 33.5 &&
                  loc.longitude >= 34.0 && loc.longitude <= 36.0 else { continue }

            let lastUpdate = status.lastUpdate ?? now
            guard abs(now.timeIntervalSince(lastUpdate)) <= staleThreshold else { continue }

            let routeColor = dep.route?.color.map { Color(uiColor: $0) } ?? Color.green
            let routeType = dep.route?.routeType ?? .bus
            let shortName = dep.route?.shortName ?? dep.routeShortName
            let headsign = dep.tripHeadsign ?? ""
            let agency = dep.route?.agency.name ?? ""
            let nextStop = status.nextStop?.name ?? status.closestStop?.name
            let convertible = TripConvertible(arrivalDeparture: dep)

            vehicles.append(
                AmbientLiveVehicle(
                    id: dep.id,
                    coordinate: loc,
                    routeColor: routeColor,
                    orientation: status.orientation,
                    routeType: routeType,
                    routeShortName: shortName,
                    headsign: headsign,
                    agencyName: agency,
                    nextStopName: nextStop,
                    etaDate: dep.arrivalDepartureDate,
                    lastUpdateTime: lastUpdate,
                    tripID: dep.tripID,
                    routeID: dep.routeID,
                    serviceDate: dep.serviceDate,
                    vehicleID: status.vehicleID,
                    tripConvertible: convertible,
                    arrivalDeparture: dep
                )
            )
        }
        return vehicles
    }

    /// Retain visible route geometry before new candidates, with a deterministic cap.
    /// Segment bounds also retain lines crossing the viewport without a vertex inside it.
    static func boundedRouteIDs(
        cachedPolylines: [RouteID: [CLLocationCoordinate2D]],
        candidateIDs: [RouteID],
        viewport: MKMapRect,
        limit: Int
    ) -> [RouteID] {
        let visibleIDs = cachedPolylines.keys.filter { routeID in
            let points = (cachedPolylines[routeID] ?? []).map(MKMapPoint.init)
            if points.contains(where: { viewport.contains($0) }) { return true }
            return zip(points, points.dropFirst()).contains { pair in
                let (a, b) = pair
                let bounds = MKMapRect(
                    x: min(a.x, b.x), y: min(a.y, b.y),
                    width: max(abs(a.x - b.x), 1),
                    height: max(abs(a.y - b.y), 1)
                )
                return viewport.intersects(bounds)
            }
        }.sorted()
        var seen = Set<RouteID>()
        return Array((visibleIDs + candidateIDs).filter { seen.insert($0).inserted }
            .prefix(max(0, limit)))
    }

    /// Bound the backing store, not just the visible array. Prefer viewport vehicles
    /// and newer authentic timestamps, with stable identity as the final tie-breaker.
    static func boundedVehicles(
        _ vehicles: [AmbientLiveVehicle],
        viewport: MKMapRect,
        now: Date,
        staleThreshold: TimeInterval,
        limit: Int
    ) -> [AmbientLiveVehicle] {
        let ranked = vehicles.compactMap { vehicle -> (AmbientLiveVehicle, Date, Bool)? in
            guard let update = vehicle.lastUpdateTime,
                  abs(now.timeIntervalSince(update)) <= staleThreshold else { return nil }
            return (vehicle, update, viewport.contains(MKMapPoint(vehicle.coordinate)))
        }.sorted { lhs, rhs in
            if lhs.2 != rhs.2 { return lhs.2 && !rhs.2 }
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.id < rhs.0.id
        }
        return ranked.prefix(max(0, limit)).map { $0.0 }
    }

    /// Clears all cached viewport data on explicit region switch.
    public func reset() {
        fetchTask?.cancel()
        fetchTask = nil
        generation += 1
        currentEnvelope = nil
        pendingEnvelope = nil
        lastFetchTime = nil
        routeCache.removeAll()
        polylineCache.removeAll()
        vehicleCache.removeAll()
        activeVehicles.removeAll()
        activePolylines.removeAll()
        currentSnapshot = nil
        isLoading = false
    }

    private func expand(rect: MKMapRect, ratio: Double) -> MKMapRect {
        let dx = rect.size.width * ratio
        let dy = rect.size.height * ratio
        return MKMapRect(
            x: rect.origin.x - dx,
            y: rect.origin.y - dy,
            width: rect.size.width + (2 * dx),
            height: rect.size.height + (2 * dy)
        )
    }
}
