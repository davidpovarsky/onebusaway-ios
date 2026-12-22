//
//  IsraelTargetMembershipTests.swift
//  IsraelMOTTests
//
//  Automated target boundary and extension safety regression verification.
//

import Foundation
import Testing
import CoreLocation
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct IsraelTargetMembershipTests {

    @Test
    func testWidgetConfigurationExclusions() throws {
        // Read OBAWidget/project.yml to ensure required exclusions remain enforced in XcodeGen spec
        let ymlCandidates = [
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Integration
                .deletingLastPathComponent() // Tests
                .deletingLastPathComponent() // IsraelMOT
                .deletingLastPathComponent() // OBAKit
                .deletingLastPathComponent() // repository root
                .appendingPathComponent("OBAWidget")
                .appendingPathComponent("project.yml"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("OBAWidget")
                .appendingPathComponent("project.yml")
        ]

        let ymlURL = try #require(
            ymlCandidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
            "OBAWidget/project.yml must be present to verify widget target exclusions."
        )
        let contents = try? String(contentsOf: ymlURL, encoding: .utf8)
        let ymlContent = try #require(
            contents,
            "OBAWidget/project.yml must be readable as UTF-8 to verify widget target exclusions."
        )

        #expect(ymlContent.contains("APPLICATION_EXTENSION_API_ONLY: true"))
        #expect(ymlContent.contains("- \"Map\""))
        #expect(ymlContent.contains("- \"Routes\""))
        #expect(ymlContent.contains("- \"OTPAdapter\""))
        #expect(ymlContent.contains("- \"UI\""))
        #expect(ymlContent.contains("- \"Weather\""))
        #expect(ymlContent.contains("- \"Search\""))
    }

    @Test
    func testIsraelWidgetArrivalsClientIsInstantiableAndGuardsRegion() async {
        let client = IsraelWidgetArrivalsClient.shared
        #expect(client != nil)

        // Non-Israel region must return empty departures immediately
        let nonIsraelRegion = Fixtures.customMinneapolisRegion

        let departures = await client.loadDepartures(
            for: [],
            in: nonIsraelRegion,
            apiKey: "TEST",
            appVersion: "1.0",
            uuid: UUID().uuidString
        )
        #expect(departures.isEmpty)
    }

    @Test
    @MainActor
    func testViewportRouteRepositoryAndAmbientVehiclesResideInOBAKit() {
        let repo = IsraelViewportRouteRepository.shared
        #expect(repo.maxCachedRoutes == 24)
        #expect(repo.maxCachedVehicles == 32)
        #expect(repo.envelopePaddingRatio == 0.25)
        #expect(repo.activeVehicles.isEmpty)
        #expect(repo.activePolylines.isEmpty)
    }

    @Test
    func testSelectedRouteSessionAndFeedResideInOBAKit() {
        let feed = IsraelRouteVehicleFeed.shared
        #expect(feed != nil)
    }

    @Test
    @MainActor
    func testAppServicesCompositionRoot() {
        let services = IsraelAppServices.shared
        #expect(services != nil)
    }

#if DEBUG && targetEnvironment(simulator)
    @Test
    @MainActor
    func testWidgetClientDecodesLiveMOTBookmarkAndKeepsExactRouteScope() async throws {
        let loader = IsraelRouteAcceptanceFixtureLoader()
        let url = try #require(URL(string: "https://fixture.invalid/api/where/arrivals-and-departures-for-stop/mot:stop:99172.json"))
        let (bytes, _) = try await loader.data(for: URLRequest(url: url))
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes).entry
        let stop = try #require(decoded.stop)
        let target = try #require(decoded.arrivalsAndDepartures.first { $0.routeID == "mot:route:99007101" })
        let region = try JSONDecoder().decode(Region.self,
            from: JSONSerialization.data(withJSONObject: MOTRegionFactory.makeIsraelRegionJSON()))
        #expect(region.regionIdentifier == 972)
        let all = Bookmark(name: "QA stop", regionIdentifier: 972, stop: stop)
        let pinned = try #require(Bookmark(name: "QA route", regionIdentifier: 972, arrivalDeparture: target))
        let wrong = Bookmark(name: "Other region", regionIdentifier: 1, stop: stop)
        let result = await IsraelWidgetArrivalsClient.shared.loadDepartures(
            for: [all, pinned, wrong], in: region, apiKey: "fixture", appVersion: "1.0",
            uuid: "fixture", dataLoader: loader)
        let stopArrivals = try #require(result[all.id])
        #expect(stopArrivals.count == 2)
        #expect(stopArrivals.allSatisfy { $0.predicted && $0.stopID == stop.id })
        let routeArrivals = try #require(result[pinned.id])
        #expect(routeArrivals.count == 1)
        #expect(routeArrivals.first?.routeID == target.routeID)
        #expect(result[wrong.id] == nil)
    }
#endif

    @Test
    @MainActor
    func testWidgetProviderPreferenceReadsInjectedSharedSuite() {
        let name = "IsraelWidgetProviderTest." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults) == .israelMOT)
        defaults.set(TransitProviderID.oneBusAwayNative.rawValue, forKey: TransitProviderSelectionStore.userDefaultsKey)
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults) == .oneBusAwayNative)
        TransitProviderSelectionStore.shared.publishWidgetSelection(to: defaults)
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults) == TransitProviderSelectionStore.shared.activeProviderID)
    }

}
