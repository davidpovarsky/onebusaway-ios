//
//  RoutePickerViewModel.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Combine
import CoreLocation
import Foundation
import OBAKitCore

/// Shared ViewModel for `RoutePickerViewController`.
///
/// Owns route loading (cache-first, API fallback), nationwide search filtering,
/// and load-error surfacing. The VC keeps `UISearchController` and `OBAListView` presentation.
@MainActor
final class RoutePickerViewModel: ObservableObject {

    /// Reasons `loadRoutes()` can fail short of a thrown network/decoding error.
    /// Conforms to `LocalizedError` so a SwiftUI consumer can read
    /// `errorDescription` without going through the typed enum.
    enum RoutePickerError: LocalizedError {
        case serviceUnavailable
        case locationUnavailable

        var errorDescription: String? {
            switch self {
            case .serviceUnavailable:
                return OBALoc(
                    "route_picker.error_no_service",
                    value: "Unable to connect to the transit service.",
                    comment: "Error when the API service is unavailable in the route picker."
                )
            case .locationUnavailable:
                return OBALoc(
                    "route_picker.error_no_location",
                    value: "Location unavailable. Please enable location services to find nearby routes.",
                    comment: "Error when location is unavailable in the route picker."
                )
            }
        }
    }

    // MARK: - Published State

    /// Routes matching the current search filter. Drives the list.
    @Published private(set) var filteredRoutes: [Route] = []

    /// `true` once nearby loading or an explicit search has resolved (success or failure).
    @Published private(set) var didFinishLoading: Bool = false

    /// `true` while a nationwide route search is debouncing or in flight.
    @Published private(set) var isSearching: Bool = false

    /// Error for the current nearby load or search, or `nil`. Kept as `Error` so a
    /// SwiftUI consumer can classify on type rather than parsing a flattened
    /// `String`. The VC reads `localizedDescription` for display.
    @Published private(set) var loadError: Error?

    // MARK: - Direct Reads (not observed)

    /// Nearby routes available for selection, sorted alphabetically.
    private(set) var allRoutes: [Route] = []

    // MARK: - Private

    private let application: Application
    private var searchQuery: String = ""
    private var searchTask: Task<Void, Never>?
    private var queryCache: [String: [Route]] = [:]
    private var cachedQueryOrder: [String] = []
    private static let maximumCachedQueries = 32
    private var searchGeneration: UInt64 = 0
    private var loadGeneration: UInt64 = 0
    private var nearbyLoadError: Error?

    // MARK: - Init

    init(application: Application) {
        self.application = application
    }

    // MARK: - Load

    func loadRoutes() async {
        loadGeneration &+= 1
        let generation = loadGeneration
        didFinishLoading = false
        nearbyLoadError = nil
        if Self.normalizeQuery(searchQuery).isEmpty {
            loadError = nil
        }

        // Primary: extract routes from stops already loaded by MapRegionManager.
        let cachedStops = application.mapRegionManager.stops
        if !cachedStops.isEmpty {
            applyRoutes(from: cachedStops)
            return
        }

        // Fallback: fetch nearby stops from the API.
        guard let apiService = application.apiService else {
            recordNearbyLoadError(RoutePickerError.serviceUnavailable)
            didFinishLoading = true
            return
        }

        guard let location = application.locationService.currentLocation else {
            recordNearbyLoadError(RoutePickerError.locationUnavailable)
            didFinishLoading = true
            return
        }

        do {
            let stops = try await apiService.getStops(coordinate: location.coordinate).list
            guard generation == loadGeneration, !Task.isCancelled else { return }
            applyRoutes(from: stops)
        } catch {
            guard generation == loadGeneration else { return }
            let nsError = error as NSError
            let isCancelled = Task.isCancelled
                || error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)

            if isCancelled {
                return
            }
            Logger.error("Failed to load routes for picker: \(error)")
            recordNearbyLoadError(error)
            didFinishLoading = true
        }
    }

    private func recordNearbyLoadError(_ error: Error) {
        nearbyLoadError = error
        // Nearby loading must not replace a newer nationwide search outcome.
        if Self.normalizeQuery(searchQuery).isEmpty {
            loadError = error
        }
    }

    // MARK: - Search

    /// Updates the search filter. Performs immediate local filtering on `allRoutes`
    /// for instant feedback, then triggers a debounced nationwide route search
    /// against the transit API.
    func updateSearch(_ query: String) {
        let (normalized, generation) = beginSearch(query)
        guard !normalized.isEmpty else { return }

        searchTask = Task { [weak self] in
            // Debounce for 250ms.
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.performSearch(normalized, generation: generation)
        }
    }

    /// Directly awaitable search method for testing and explicit submission.
    func performSearchAndWait(_ query: String) async {
        let (normalized, generation) = beginSearch(query)
        guard !normalized.isEmpty else { return }
        await performSearch(normalized, generation: generation)
    }

    private func beginSearch(_ query: String) -> (String, UInt64) {
        searchTask?.cancel()
        searchTask = nil
        searchGeneration &+= 1
        searchQuery = query
        let normalized = Self.normalizeQuery(query)
        loadError = normalized.isEmpty ? nearbyLoadError : nil
        recomputeLocalFilteredRoutes()
        // Includes the debounce so an empty list never briefly looks terminal.
        isSearching = !normalized.isEmpty
        return (normalized, searchGeneration)
    }

    private func performSearch(_ query: String, generation: UInt64) async {
        guard generation == searchGeneration else { return }
        defer {
            // A superseded request must not stop the current request's spinner.
            if generation == searchGeneration {
                isSearching = false
            }
        }

        guard !Task.isCancelled else { return }
        if let cached = queryCache[query] {
            touchCachedQuery(query)
            applySearchResults(cached, for: query)
            return
        }

        guard let apiService = application.apiService else {
            loadError = RoutePickerError.serviceUnavailable
            didFinishLoading = true
            return
        }

        let circularRegion = resolveSearchRegion()

        do {
            let response = try await apiService.getRoute(query: query, region: circularRegion)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            let results = response.list
            queryCache[query] = results
            touchCachedQuery(query)
            applySearchResults(results, for: query)
        } catch {
            guard generation == searchGeneration, !Task.isCancelled else { return }
            let nsError = error as NSError
            let isCancelled = error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
            if isCancelled { return }

            Logger.error("RoutePickerViewModel: search error for '\(query)': \(error)")
            if filteredRoutes.isEmpty {
                loadError = error
            }
            didFinishLoading = true
        }
    }

    private func touchCachedQuery(_ query: String) {
        cachedQueryOrder.removeAll { $0 == query }
        cachedQueryOrder.append(query)
        while cachedQueryOrder.count > Self.maximumCachedQueries {
            queryCache.removeValue(forKey: cachedQueryOrder.removeFirst())
        }
    }

    private func resolveSearchRegion() -> CLCircularRegion {
        if let mapRect = application.mapRegionManager.lastVisibleMapRect {
            return CLCircularRegion(mapRect: mapRect)
        } else if let serviceRect = application.regionsService.currentRegion?.serviceRect {
            return CLCircularRegion(mapRect: serviceRect)
        } else if let currentRegion = application.regionsService.currentRegion {
            return CLCircularRegion(
                center: currentRegion.centerCoordinate,
                radius: 40000.0,
                identifier: "DefaultRegionalRadius"
            )
        } else if let location = application.locationService.currentLocation {
            return CLCircularRegion(
                center: location.coordinate,
                radius: 40000.0,
                identifier: "DefaultLocationRadius"
            )
        } else {
            return CLCircularRegion(
                center: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.21),
                radius: 50000.0,
                identifier: "FallbackIsraelRadius"
            )
        }
    }

    private func applySearchResults(_ results: [Route], for query: String) {
        loadError = nil
        recomputeLocalFilteredRoutes()
        var seenIDs = Set<RouteID>()
        var combined: [Route] = []

        // Local matches that start with query or exact match
        for r in filteredRoutes where seenIDs.insert(r.id).inserted {
            combined.append(r)
        }

        // Add network results
        for r in results where seenIDs.insert(r.id).inserted {
            combined.append(r)
        }

        // Rank results: exact match first, prefix second, then localized compare
        if application.currentRegion?.regionIdentifier == IsraelProviderBootstrap.israelRegionIdentifier {
            filteredRoutes = IsraelRouteSearchService.shared.rankRoutes(combined, for: query)
        } else {
            let target = query.lowercased()
            filteredRoutes = combined.sorted { first, second in
                let firstExact = first.shortName.lowercased() == target
                let secondExact = second.shortName.lowercased() == target
                if firstExact != secondExact { return firstExact }

                let firstPrefix = first.shortName.lowercased().hasPrefix(target)
                let secondPrefix = second.shortName.lowercased().hasPrefix(target)
                if firstPrefix != secondPrefix { return firstPrefix }

                return first.shortName.localizedStandardCompare(second.shortName) == .orderedAscending
            }
        }
        didFinishLoading = true
    }

    // MARK: - Normalization

    static func normalizeQuery(_ raw: String) -> String {
        IsraelRouteQueryNormalizer.normalize(raw)
    }

    // MARK: - Private

    /// Extracts unique routes from stops, sorts, and refreshes the filtered list.
    private func applyRoutes(from stops: [Stop]) {
        var seen = Set<RouteID>()
        var uniqueRoutes = [Route]()

        for stop in stops {
            for route in stop.routes where seen.insert(route.id).inserted {
                uniqueRoutes.append(route)
            }
        }

        allRoutes = uniqueRoutes.localizedCaseInsensitiveSort()
        nearbyLoadError = nil
        didFinishLoading = true
        recomputeLocalFilteredRoutes()
        let normalized = Self.normalizeQuery(searchQuery)
        if let cached = queryCache[normalized] {
            applySearchResults(cached, for: normalized)
        } else if normalized.isEmpty || !filteredRoutes.isEmpty {
            loadError = nil
        }
    }

    private func recomputeLocalFilteredRoutes() {
        let normalized = Self.normalizeQuery(searchQuery).lowercased()
        if normalized.isEmpty {
            filteredRoutes = allRoutes
            return
        }
        let query = searchQuery.lowercased()

        filteredRoutes = allRoutes.filter { route in
            let short = route.shortName.lowercased()
            let long = route.longName?.lowercased() ?? ""
            let agency = route.agency?.name.lowercased() ?? ""
            return short.contains(normalized) || short.contains(query)
                || long.contains(normalized) || long.contains(query)
                || agency.contains(normalized) || agency.contains(query)
        }
    }
}
