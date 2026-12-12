//
//  MOTPlannerOptionsStoreTests.swift
//  OBAKitTests
//

import Foundation
import Testing
@testable import OBAKit

@MainActor
@Suite(.serialized)
struct MOTPlannerOptionsStoreTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "MOTPlannerOptionsStoreTests." + UUID().uuidString
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test
    func selectedMinutesAndTransportTypesSurviveStoreRecreation() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MOTPlannerOptionsStore(defaults: defaults)
        store.options = MOTPlannerOptions(
            allowsTransfers: false,
            maxWalkMinutes: 17,
            maxTravelMinutes: 92,
            sortOrder: .leastWalkingTime,
            selectedTransportations: [.bus, .train]
        )

        let restored = MOTPlannerOptionsStore(defaults: defaults)
        #expect(restored.options == store.options)
        #expect(restored.options.maxWalkMinutes == 17)
        #expect(restored.options.transportations == ["bus", "privateBus", "regionalTrain"])
    }

    @Test
    func invalidSelectionsDoNotReplaceLastValidPreferences() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MOTPlannerOptionsStore(defaults: defaults)
        store.options.maxWalkMinutes = 23
        store.options.selectedTransportations = []
        #expect(store.options.selectedTransportations.isEmpty)
        let restored = MOTPlannerOptionsStore(defaults: defaults)
        #expect(restored.options.maxWalkMinutes == 23)
        #expect(restored.options.selectedTransportations == MOTPlannerOptions.default.selectedTransportations)
    }

    @Test
    func corruptPreferencesFallbackAndResetPreserveOtherRegionSettings() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("kept", forKey: "other.region.preference")
        let originalBytes = Data("invalid saved preferences".utf8)
        defaults.set(originalBytes, forKey: MOTPlannerOptionsStore.preferenceKey)

        let store = MOTPlannerOptionsStore(defaults: defaults)
        #expect(store.options == .default)
        #expect(defaults.data(forKey: MOTPlannerOptionsStore.preferenceKey) == originalBytes)
        store.options.maxTravelMinutes = 45
        store.reset()

        let restored = MOTPlannerOptionsStore(defaults: defaults)
        #expect(restored.options == .default)
        #expect(defaults.string(forKey: "other.region.preference") == "kept")
    }
}
