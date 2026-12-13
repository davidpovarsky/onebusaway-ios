//
//  RoutePickerViewModelTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import Testing
import Combine
@testable import OBAKit
@testable import OBAKitCore

// swiftlint:disable force_try

/// Tests for `RoutePickerViewModel`. Covers initial state, the API-fallback load
/// path, missing-location error path, API failure surfacing, search filtering
/// (case-insensitivity, short vs long name match, empty-query reset), and sort order.
@Suite(.serialized)
final class RoutePickerViewModelTests: OBATestCase {

    var queue: OperationQueue!

    override init() async throws {
        try await super.init()

        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
    }

    isolated deinit {
        queue.cancelAllOperations()
    }

    // MARK: - Application Builder

    /// Builds an `Application` with a real API service routing through the supplied
    /// `MockDataLoader`. The location service authorizes immediately and reports
    /// the canned Seattle location.
    private func createApplication(dataLoader: MockDataLoader, transport: URLDataLoader? = nil) -> Application {
        stubRegions(dataLoader: dataLoader)
        stubAgenciesWithCoverage(dataLoader: dataLoader, baseURL: Fixtures.pugetSoundRegion.OBABaseURL)
        Fixtures.stubAllAgencyAlerts(dataLoader: dataLoader)

        let locManager = MockAuthorizedLocationManager(
            updateLocation: TestData.mockSeattleLocation,
            updateHeading: TestData.mockHeading
        )
        let locationService = LocationService(userDefaults: userDefaults, locationManager: locManager)
        locationService.startUpdates()

        return makeApp(dataLoader: transport ?? dataLoader, locationService: locationService)
    }

    /// Like `createApplication`, but with a location manager that never reports a
    /// location — used to exercise the "no current location" error path.
    private func createApplicationWithoutLocation(dataLoader: MockDataLoader) -> Application {
        stubRegions(dataLoader: dataLoader)
        stubAgenciesWithCoverage(dataLoader: dataLoader, baseURL: Fixtures.pugetSoundRegion.OBABaseURL)
        Fixtures.stubAllAgencyAlerts(dataLoader: dataLoader)

        let locManager = LocationManagerMock() // notDetermined; .location stays nil
        let locationService = LocationService(userDefaults: userDefaults, locationManager: locManager)
        // Intentionally do NOT call startUpdates — no authorization, no location.

        return makeApp(dataLoader: dataLoader, locationService: locationService)
    }

    private func makeApp(dataLoader: URLDataLoader, locationService: LocationService) -> Application {
        let config = AppConfig(
            regionsBaseURL: regionsURL,
            apiKey: apiKey,
            appVersion: appVersion,
            userDefaults: userDefaults,
            analytics: AnalyticsMock(),
            queue: queue,
            locationService: locationService,
            bundledRegionsFilePath: bundledRegionsPath,
            regionsAPIPath: regionsAPIPath,
            dataLoader: dataLoader,
            fixedRegionName: Fixtures.pugetSoundRegion.name
        )
        return Application(config: config)
    }

    // MARK: - Stubs

    private func stubStopsForLocation(dataLoader: MockDataLoader) {
        let data = Fixtures.loadData(file: "stops_for_location_seattle.json")
        dataLoader.mock(data: data) { request in
            request.url?.path.contains("/api/where/stops-for-location.json") ?? false
        }
    }

    private func stubStopsForLocationWithError(dataLoader: MockDataLoader) {
        // Mock with invalid JSON to force a decoding error.
        let data = "not json".data(using: .utf8)!
        dataLoader.mock(data: data) { request in
            request.url?.path.contains("/api/where/stops-for-location.json") ?? false
        }
    }

    // MARK: - Initial State

    /// Before `loadRoutes()` runs, the VM exposes empty lists and a `false` finished flag.
    @Test @MainActor
    func `Initial state is empty and not loaded`() {
        let dataLoader = MockDataLoader(testName: name)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        #expect(vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.isEmpty)
        #expect(!vm.didFinishLoading)
        #expect(vm.loadError == nil)
    }

    // MARK: - API fallback load

    /// With no cached stops, the VM fetches via the API service, deduplicates and sorts
    /// routes, and flips `didFinishLoading` to `true`.
    @Test @MainActor
    func `Load routes api fallback populates filtered routes`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        #expect(vm.didFinishLoading)
        #expect(vm.loadError == nil)
        #expect(!vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.count == vm.allRoutes.count)

        // Routes should be unique by ID.
        let ids = vm.allRoutes.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    /// Routes are sorted alphabetically (case-insensitive) — matches the existing VC behavior
    /// via `localizedCaseInsensitiveSort()`.
    @Test @MainActor
    func `Load routes sorts routes case insensitively`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()
        let sorted = vm.allRoutes
        let resorted = sorted.localizedCaseInsensitiveSort()

        // VM-stored order must equal a fresh sort of the same set.
        #expect(sorted.map(\.id) == resorted.map(\.id))
    }

    /// Calling `loadRoutes()` twice with a cache miss both times produces a stable, identical
    /// result — no duplication, no error, same route set.
    @Test @MainActor
    func `Load routes can be called repeatedly`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()
        let firstCount = vm.allRoutes.count
        let firstIDs = vm.allRoutes.map(\.id)

        await vm.loadRoutes()
        let secondCount = vm.allRoutes.count
        let secondIDs = vm.allRoutes.map(\.id)

        #expect(secondCount == firstCount)
        #expect(secondIDs == firstIDs)
        #expect(vm.loadError == nil)
    }

    // MARK: - Error paths

    /// With no current location, `loadRoutes()` surfaces a localized error message and
    /// flips `didFinishLoading` so the UI can render the error state.
    @Test @MainActor
    func `Load routes no location sets load error`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplicationWithoutLocation(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        #expect(vm.loadError != nil)
        #expect(vm.didFinishLoading)
        #expect(vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.isEmpty)
    }

    /// An API failure (invalid response payload) is surfaced as a `loadError` rather than
    /// crashing or leaving the UI stuck in a loading state.
    @Test @MainActor
    func `Load routes api error sets load error`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocationWithError(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        #expect(vm.loadError != nil)
        #expect(vm.didFinishLoading)
        #expect(vm.allRoutes.isEmpty)
    }

    // MARK: - Search filtering

    /// Empty query restores all routes; a non-matching query yields zero results;
    /// a matching prefix narrows the list and stays case-insensitive across upper/lower forms.
    @Test @MainActor
    func `Update search filters case insensitively`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()
        let total = vm.allRoutes.count
        #expect(total > 0)

        // Pick a real route to derive a guaranteed-matching substring.
        let sample = vm.allRoutes.first!
        let needle = String(sample.shortName.prefix(1))

        vm.updateSearch(needle.lowercased())
        #expect(!vm.filteredRoutes.isEmpty)
        let lowerCount = vm.filteredRoutes.count

        vm.updateSearch(needle.uppercased())
        #expect(vm.filteredRoutes.count == lowerCount)

        vm.updateSearch("zzzz_definitely_not_a_route")
        #expect(vm.filteredRoutes.isEmpty)

        vm.updateSearch("")
        #expect(vm.filteredRoutes.count == total)
    }

    /// A query that matches only a route's long name (not its short name) still hits.
    @Test @MainActor
    func `Update search matches long name`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        // Find a route with a longName that isn't trivially contained in its shortName.
        let candidate = vm.allRoutes.first { route in
            guard let longName = route.longName, !longName.isEmpty else { return false }
            return !route.shortName.lowercased().contains(longName.lowercased())
        }

        guard let route = candidate, let longName = route.longName else {
            // Fixture didn't have a suitable route — skip without failing the suite.
            return
        }

        // Take a chunk of the long name that doesn't appear in the short name.
        let needle = String(longName.prefix(min(longName.count, 5))).lowercased()
        guard !route.shortName.lowercased().contains(needle) else { return }

        vm.updateSearch(needle)
        #expect(vm.filteredRoutes.map(\.id).contains(route.id))
    }

    /// `updateSearch` called BEFORE `loadRoutes()` is a no-op (filteredRoutes stays empty),
    /// but stores the query so a later load honors it.
    @Test @MainActor
    func `Update search before load is honored after load`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        vm.updateSearch("zzzz_definitely_not_a_route")
        #expect(vm.filteredRoutes.isEmpty)

        await vm.loadRoutes()

        // Routes loaded, but the stored query filters everything out.
        #expect(!vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.isEmpty)
    }

    // MARK: - Publisher contracts

    /// `$filteredRoutes` emits whenever the search query changes the result set.
    @Test @MainActor
    func `Filtered routes publisher emits on search change`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        var emissions: [Int] = []
        let cancellable = vm.$filteredRoutes.sink { emissions.append($0.count) }
        defer { cancellable.cancel() }

        // First emission is the current value (post-load).
        let baseline = emissions.count
        vm.updateSearch("zzzz_definitely_not_a_route")
        vm.updateSearch("")

        // We expect at least two additional emissions after the baseline.
        #expect(emissions.count >= baseline + 2)
        // Final emission should match the full set (search reset to empty).
        #expect(emissions.last == vm.allRoutes.count)
    }

    /// `$didFinishLoading` emits `true` after a successful load.
    @Test @MainActor
    func `Did finish loading publisher flips after load`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        var seen: [Bool] = []
        let cancellable = vm.$didFinishLoading.sink { seen.append($0) }
        defer { cancellable.cancel() }

        await vm.loadRoutes()

        #expect(seen.first == false)
        #expect(seen.last == true)
    }

    // MARK: - loadError clear-on-retry

    /// A successful retry after a failed `loadRoutes()` clears `loadError` on the same VM.
    /// Without the `loadError = nil` clear at the top of `loadRoutes()`, the VC would
    /// short-circuit `items(for:)` to an empty list because of stale error state.
    ///
    /// Both runs operate on a single VM whose underlying `LocationService` starts with
    /// no location (error path) and then receives one (success path). This is the
    /// shape that actually exercises the clear-on-retry contract — a fresh VM would
    /// pass regardless of whether the clear line existed.
    @Test @MainActor
    func `Load routes retry clears prior load error`() async {
        let dataLoader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: dataLoader)
        stubRegions(dataLoader: dataLoader)
        stubAgenciesWithCoverage(dataLoader: dataLoader, baseURL: Fixtures.pugetSoundRegion.OBABaseURL)
        Fixtures.stubAllAgencyAlerts(dataLoader: dataLoader)

        // Authorized but not yet updating — `location` is nil so `LocationService.currentLocation`
        // starts nil. The VM exits via the locationUnavailable branch on the first call.
        let locManager = MockAuthorizedLocationManager(
            updateLocation: TestData.mockSeattleLocation,
            updateHeading: TestData.mockHeading
        )
        let locationService = LocationService(userDefaults: userDefaults, locationManager: locManager)

        let app = makeApp(dataLoader: dataLoader, locationService: locationService)
        let vm = RoutePickerViewModel(application: app)

        // Run #1: no location → loadError set.
        await vm.loadRoutes()
        #expect(vm.loadError != nil)
        #expect(vm.didFinishLoading)

        // Start updates: the mock manager publishes its canned location, which the
        // LocationService delegate ingests as `currentLocation`.
        locationService.startUpdates()
        #expect(locationService.currentLocation != nil)

        // Run #2 on the same VM: success path clears loadError.
        await vm.loadRoutes()
        #expect(vm.loadError == nil)
        #expect(!vm.allRoutes.isEmpty)
    }

    // MARK: - Cache-first branch

    /// When `mapRegionManager.stops` is already populated, `loadRoutes()` takes the
    /// cache path and does not hit the stops API.
    @Test @MainActor
    func `Load routes cache first does not hit API`() async {
        let dataLoader = MockDataLoader(testName: name)

        // Counter wrapping the stops-for-location matcher.
        final class HitCounter: @unchecked Sendable {
            nonisolated(unsafe) var hits = 0
        }
        let counter = HitCounter()
        let data = Fixtures.loadData(file: "stops_for_location_seattle.json")
        let url = URL(string: "https://mockdataloader.example.com")!
        let response = MockDataResponse(
            data: data,
            urlResponse: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "2", headerFields: ["Content-Type": "application/json"])!,
            error: nil
        ) { req in
            guard req.url?.path.contains("/api/where/stops-for-location.json") ?? false else { return false }
            counter.hits += 1
            return true
        }
        dataLoader.mock(response: response)

        let app = createApplication(dataLoader: dataLoader)

        // Prime mapRegionManager.stops via its real loading path. This hit counts
        // as #1.
        await app.mapRegionManager.requestDataForMapRegion()
        #expect(!app.mapRegionManager.stops.isEmpty)
        #expect(counter.hits == 1)

        let vm = RoutePickerViewModel(application: app)
        await vm.loadRoutes()

        // The cache branch must populate filteredRoutes from mapRegionManager.stops
        // without issuing another stops-for-location request.
        #expect(vm.didFinishLoading)
        #expect(vm.loadError == nil)
        #expect(!vm.allRoutes.isEmpty)
        #expect(counter.hits == 1)
    }

    // MARK: - Cancellation

    /// A cancelled `loadRoutes()` finalizes without setting `loadError`. The VM
    /// matches both `CancellationError` and `URLError(.cancelled)` so a re-observed
    /// VM doesn't get stuck on "Loading routes…".
    @Test @MainActor
    func `Load routes cancellation finalizes without error`() async {
        let dataLoader = MockDataLoader(testName: name)
        // Stub the stops endpoint to throw URLError(.cancelled) — the shape
        // URLSession surfaces when a data task is cancelled.
        let response = MockDataResponse(
            data: nil,
            urlResponse: nil,
            error: URLError(.cancelled)
        ) { req in
            req.url?.path.contains("/api/where/stops-for-location.json") ?? false
        }
        dataLoader.mock(response: response)

        let app = createApplication(dataLoader: dataLoader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()

        #expect(!vm.didFinishLoading)
        #expect(vm.loadError == nil)
        #expect(vm.allRoutes.isEmpty)
    }

    // MARK: - Search request ownership and recovery

    private func stubRouteSearch(dataLoader: MockDataLoader, query: String, empty: Bool = false) throws {
        let fixture = Fixtures.loadData(file: "routes-for-location-10.json")
        var envelope = try #require(JSONSerialization.jsonObject(with: fixture) as? [String: Any])
        var payload = try #require(envelope["data"] as? [String: Any])
        var routes = try #require(payload["list"] as? [[String: Any]])
        var route = try #require(routes.first)
        route["id"] = "1_\(query)"
        route["shortName"] = query
        routes = empty ? [] : [route]
        payload["list"] = routes
        envelope["data"] = payload
        let data = try JSONSerialization.data(withJSONObject: envelope)
        dataLoader.mock(data: data) { request in
            guard let url = request.url, url.path.contains("/api/where/routes-for-location.json") else { return false }
            return URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value == query
        }
    }

    private func stubRouteSearchError(dataLoader: MockDataLoader, query: String) {
        dataLoader.mock(response: MockDataResponse(data: nil, urlResponse: nil, error: URLError(.timedOut)) { request in
            guard let url = request.url, url.path.contains("/api/where/routes-for-location.json") else { return false }
            return URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value == query
        })
    }

    @Test @MainActor
    func nationwideSearchWithoutNearbyRoutesAndErrorRestoration() async throws {
        let loader = MockDataLoader(testName: name)
        try stubRouteSearch(dataLoader: loader, query: "31")
        let app = createApplicationWithoutLocation(dataLoader: loader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()
        #expect(vm.loadError != nil)
        await vm.performSearchAndWait("31")

        #expect(vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.map(\.id) == ["1_31"])
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)

        await vm.performSearchAndWait("   ")
        #expect(vm.filteredRoutes.isEmpty)
        #expect(vm.loadError != nil) // Nearby loading failed; this is not "zero routes".
        #expect(!vm.isSearching)
    }

    @Test @MainActor
    func searchFailureIsTerminalAndSameQueryCanRecover() async throws {
        let loader = MockDataLoader(testName: name)
        stubRouteSearchError(dataLoader: loader, query: "31")
        let app = createApplication(dataLoader: loader)
        let vm = RoutePickerViewModel(application: app)

        await vm.performSearchAndWait("31")
        #expect(vm.loadError != nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)

        loader.replaceMappedResponses { replacement in
            stubRegions(dataLoader: replacement)
            stubAgenciesWithCoverage(dataLoader: replacement, baseURL: Fixtures.pugetSoundRegion.OBABaseURL)
            Fixtures.stubAllAgencyAlerts(dataLoader: replacement)
            try! stubRouteSearch(dataLoader: replacement, query: "31")
        }
        await vm.performSearchAndWait("31")

        #expect(vm.filteredRoutes.map(\.id) == ["1_31"])
        #expect(vm.loadError == nil)
        #expect(!vm.isSearching)
    }

    @Test @MainActor
    func olderAwaitedSearchCannotReplaceNewerResult() async throws {
        let loader = MockDataLoader(testName: name)
        try stubRouteSearch(dataLoader: loader, query: "31")
        try stubRouteSearch(dataLoader: loader, query: "71")
        let gate = GatedDataLoader(loader, gating: { request in
            request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                .queryItems?.first(where: { $0.name == "query" })?.value == "31"
        }, holdsAfterResponse: true)
        defer { gate.releaseRequest() }
        let app = createApplication(dataLoader: loader, transport: gate)
        let vm = RoutePickerViewModel(application: app)

        let older = Task { await vm.performSearchAndWait("31") }
        await gate.waitForRequest()
        await vm.performSearchAndWait("71")
        #expect(vm.filteredRoutes.map(\.id) == ["1_71"])

        gate.releaseRequest()
        await older.value
        #expect(vm.filteredRoutes.map(\.id) == ["1_71"])
        #expect(vm.loadError == nil)
        #expect(!vm.isSearching)
    }

    @Test @MainActor
    func olderFailureCannotReplaceSuccessfulEmptySearch() async throws {
        let loader = MockDataLoader(testName: name)
        stubRouteSearchError(dataLoader: loader, query: "31")
        try stubRouteSearch(dataLoader: loader, query: "71", empty: true)
        let gate = GatedDataLoader(loader, gating: { request in
            request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                .queryItems?.first(where: { $0.name == "query" })?.value == "31"
        })
        defer { gate.releaseRequest() }
        let app = createApplication(dataLoader: loader, transport: gate)
        let vm = RoutePickerViewModel(application: app)

        let older = Task { await vm.performSearchAndWait("31") }
        await gate.waitForRequest()
        await vm.performSearchAndWait("71")
        gate.releaseRequest()
        await older.value

        #expect(vm.filteredRoutes.isEmpty)
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)
    }

    @Test @MainActor
    func clearingQueryPreventsInflightSearchFromRepopulatingIt() async throws {
        let loader = MockDataLoader(testName: name)
        try stubRouteSearch(dataLoader: loader, query: "31")
        let gate = GatedDataLoader(loader, gating: { request in
            request.url?.path.contains("/api/where/routes-for-location.json") ?? false
        }, holdsAfterResponse: true)
        defer { gate.releaseRequest() }
        let app = createApplication(dataLoader: loader, transport: gate)
        let vm = RoutePickerViewModel(application: app)

        let search = Task { await vm.performSearchAndWait("31") }
        await gate.waitForRequest()
        vm.updateSearch("   ")
        #expect(!vm.isSearching)
        gate.releaseRequest()
        await search.value

        #expect(vm.filteredRoutes.isEmpty)
        #expect(vm.loadError == nil)
        #expect(!vm.isSearching)
    }

    @Test @MainActor
    func explicitSearchReplacesPendingDebouncedQuery() async throws {
        let loader = MockDataLoader(testName: name)
        try stubRouteSearch(dataLoader: loader, query: "31")
        try stubRouteSearch(dataLoader: loader, query: "71")
        let app = createApplication(dataLoader: loader)
        let vm = RoutePickerViewModel(application: app)

        vm.updateSearch("31")
        #expect(vm.isSearching) // Debouncing is loading, not a terminal empty state.
        await vm.performSearchAndWait("71")
        #expect(vm.filteredRoutes.map(\.id) == ["1_71"])
        #expect(!vm.isSearching)

        let queries = loader.recordedRequestURLs.compactMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value
        }
        #expect(queries == ["71"])
    }

    @Test @MainActor
    func lateNearbyLoadingPreservesCurrentNationwideResult() async throws {
        let loader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: loader)
        try stubRouteSearch(dataLoader: loader, query: "99999")
        let gate = GatedDataLoader(loader, gating: { request in
            request.url?.path.contains("/api/where/stops-for-location.json") ?? false
        }, holdsAfterResponse: true)
        defer { gate.releaseRequest() }
        let app = createApplication(dataLoader: loader, transport: gate)
        let vm = RoutePickerViewModel(application: app)

        let nearby = Task { await vm.loadRoutes() }
        await gate.waitForRequest()
        await vm.performSearchAndWait("99999")
        #expect(vm.filteredRoutes.map(\.id) == ["1_99999"])
        gate.releaseRequest()
        await nearby.value

        #expect(!vm.allRoutes.isEmpty)
        #expect(vm.filteredRoutes.map(\.id) == ["1_99999"])
        #expect(vm.loadError == nil)
    }

    @Test @MainActor
    func queryCacheIsBoundedAndRetainsRecentlyUsedResults() async throws {
        let loader = MockDataLoader(testName: name)
        for index in 0...32 {
            try stubRouteSearch(dataLoader: loader, query: String(10000 + index))
        }
        let app = createApplication(dataLoader: loader)
        let vm = RoutePickerViewModel(application: app)

        for index in 0..<32 {
            await vm.performSearchAndWait(String(10000 + index))
        }
        await vm.performSearchAndWait("10000") // Refresh its position without a request.
        await vm.performSearchAndWait("10032") // Evicts the least-recently used 10001.
        await vm.performSearchAndWait("10000")
        await vm.performSearchAndWait("10001")

        let queries = loader.recordedRequestURLs.compactMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value
        }
        #expect(queries.count == 34)
        #expect(queries.filter { $0 == "10000" }.count == 1)
        #expect(queries.filter { $0 == "10001" }.count == 2)
        #expect(vm.filteredRoutes.map(\.id) == ["1_10001"])
    }

    /// A cached query must keep its generation and route identity when an older
    /// response arrives. This uses fixture requests, not live MOT or UI input.
    @Test(.timeLimit(.minutes(1))) @MainActor
    func cachedQueryKeepsOwnershipWhenOlderResponseCompletes() async throws {
        let loader = MockDataLoader(testName: name)
        try stubRouteSearch(dataLoader: loader, query: "3")
        try stubRouteSearch(dataLoader: loader, query: "31")
        try stubRouteSearch(dataLoader: loader, query: "64")
        let gate = GatedDataLoader(loader, gating: { request in
            guard let url = request.url, url.path.contains("/api/where/routes-for-location.json") else { return false }
            return URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value == "64"
        }, holdsAfterResponse: true)
        defer { gate.releaseRequest() }
        let app = createApplication(dataLoader: loader, transport: gate)
        let vm = RoutePickerViewModel(application: app)

        await vm.performSearchAndWait("3")
        #expect(vm.filteredRoutes.map(\.id) == ["1_3"])
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)

        await vm.performSearchAndWait("31")
        #expect(vm.filteredRoutes.map(\.id) == ["1_31"])
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)

        let older = Task { await vm.performSearchAndWait("64") }
        await gate.waitForRequest()
        #expect(vm.isSearching)
        #expect(vm.loadError == nil)

        // Revisit 31 from the cache while the actual 64 fixture response is held.
        await vm.performSearchAndWait("31")
        #expect(vm.filteredRoutes.map(\.id) == ["1_31"])
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)
        let queriesBeforeRelease = loader.recordedRequestURLs.filter {
            $0.path.contains("/api/where/routes-for-location.json")
        }.compactMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value
        }
        #expect(queriesBeforeRelease == ["3", "31", "64"])

        gate.releaseRequest()
        await older.value
        #expect(vm.filteredRoutes.map(\.id) == ["1_31"])
        #expect(vm.loadError == nil)
        #expect(vm.didFinishLoading)
        #expect(!vm.isSearching)
        let queriesAfterRelease = loader.recordedRequestURLs.filter {
            $0.path.contains("/api/where/routes-for-location.json")
        }.compactMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "query" })?.value
        }
        #expect(queriesAfterRelease == ["3", "31", "64"])
    }

    /// An unresolved agency reference must not hide an otherwise usable route
    /// or crash the synchronous local search path.
    @Test @MainActor
    func localSearchRetainsRoutesWithMissingAgencyReferences() async throws {
        let loader = MockDataLoader(testName: name)
        stubStopsForLocation(dataLoader: loader)
        let app = createApplication(dataLoader: loader)
        let vm = RoutePickerViewModel(application: app)

        await vm.loadRoutes()
        let originalIDs = vm.allRoutes.map(\.id)
        let candidate = vm.allRoutes.first { !$0.shortName.isEmpty }
        let route = try #require(candidate)
        let originalShortName = route.shortName
        let originalLongName = route.longName
        route.agency = nil
        #expect(route.agency == nil)

        // Filtering is immediate. Resetting cancels the deferred network search.
        defer { vm.updateSearch("") }
        vm.updateSearch(originalShortName)
        let matching = try #require(vm.filteredRoutes.first { $0.id == route.id })
        #expect(matching.shortName == originalShortName)
        #expect(matching.longName == originalLongName)
        #expect(matching.agency == nil)
        #expect(vm.loadError == nil)

        vm.updateSearch("zzzz_definitely_not_a_route")
        #expect(vm.filteredRoutes.isEmpty)
        vm.updateSearch("")
        #expect(vm.filteredRoutes.map(\.id) == originalIDs)
        #expect(vm.loadError == nil)
    }

}
