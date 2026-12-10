//
//  IsraelSelectedRouteSession.swift
//  IsraelMOT
//
//  Authoritative session manager maintaining state and real-time vehicle feeds
//  for a selected Israeli route.
//

import Foundation
import Combine
import CoreLocation
import OBAKitCore

@MainActor
public final class IsraelSelectedRouteSession: ObservableObject {
    public let route: Route
    public let stopsForRoute: StopsForRoute?

    @Published public private(set) var vehicles: [AmbientLiveVehicle] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var lastUpdated: Date?
    @Published public private(set) var lastError: Error?

    typealias VehicleLoader = @MainActor () async throws -> [AmbientLiveVehicle]
    private let loadVehicles: VehicleLoader?
    private var refreshTask: Task<[AmbientLiveVehicle], Error>?
    private var periodicTask: Task<Void, Never>?
    private var generation: UInt64 = 0

    public convenience init(
        route: Route,
        stopsForRoute: StopsForRoute? = nil,
        apiService: RESTAPIService? = nil
    ) {
        let loader: VehicleLoader?
        if let apiService, let stops = stopsForRoute?.stops, !stops.isEmpty {
            loader = {
                try await IsraelRouteVehicleFeed.shared.fetchVehicles(
                    routeID: route.id, routeShortName: route.shortName,
                    stops: stops, apiService: apiService
                )
            }
        } else {
            loader = nil
        }
        self.init(route: route, stopsForRoute: stopsForRoute, loadVehicles: loader)
    }

    init(route: Route, stopsForRoute: StopsForRoute? = nil, loadVehicles: VehicleLoader?) {
        self.route = route
        self.stopsForRoute = stopsForRoute
        self.loadVehicles = loadVehicles
    }

    deinit {
        refreshTask?.cancel()
        periodicTask?.cancel()
    }

    /// Await the actual refresh, so periodic refreshes cannot overlap and a
    /// cancelled older request cannot publish after a route or generation changes.
    public func refreshVehicles() async {
        guard let loadVehicles, !Task.isCancelled else { return }
        refreshTask?.cancel()
        generation &+= 1
        let targetGeneration = generation
        isLoading = true
        let task = Task { try await loadVehicles() }
        refreshTask = task
        defer {
            if targetGeneration == generation {
                refreshTask = nil
                isLoading = false
            }
        }
        do {
            let result = try await withTaskCancellationHandler(operation: {
                try await task.value
            }, onCancel: {
                task.cancel()
            })
            guard !Task.isCancelled, !task.isCancelled, targetGeneration == generation else { return }
            vehicles = result
            lastUpdated = Date()
            lastError = nil
        } catch {
            guard !Task.isCancelled, !task.isCancelled, targetGeneration == generation else { return }
            if !(error is CancellationError) {
                lastError = error
                let now = Date()
                vehicles = vehicles.filter { vehicle in
                    guard let date = vehicle.lastUpdateTime else { return false }
                    return abs(now.timeIntervalSince(date)) <= 300
                }
            }
        }
    }

    /// Refresh only while this route's sheet is in the owning stack.
    public func startPeriodicRefresh() {
        guard periodicTask == nil, loadVehicles != nil else { return }
        periodicTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                await self?.refreshVehicles()
                guard !Task.isCancelled else { return }
                do { try await Task.sleep(for: .seconds(20)) }
                catch { return }
            }
        }
    }

    public func stopPeriodicRefresh() {
        generation &+= 1
        periodicTask?.cancel()
        periodicTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        isLoading = false
    }
}
