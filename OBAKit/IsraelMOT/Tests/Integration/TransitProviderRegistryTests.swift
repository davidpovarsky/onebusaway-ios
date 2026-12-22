//
//  TransitProviderRegistryTests.swift
//  IsraelMOTTests
//
//  Created for OneBusAway Israel (Multi-Provider Architecture)
//

import Foundation
import Combine
import Testing
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct TransitProviderRegistryTests {

    @Test
    func testRegisteredProvidersList() {
        let registry = TransitProviderRegistry()
        let providers = registry.allProviders

        #expect(providers.count >= 3)
        let ids = Set(providers.map { $0.id })
        #expect(ids.contains(.israelMOT))
        #expect(ids.contains(.busNearby))
        #expect(ids.contains(.oneBusAwayNative))
    }

    @Test
    func testDefaultProviderIsIsraelMOT() {
        let registry = TransitProviderRegistry()
        let mot = registry.provider(for: .israelMOT)

        #expect(mot != nil)
        #expect(mot?.isAvailable == true)
        #expect(mot?.capabilities.mapViewportStops.isSupported == true)
        #expect(mot?.capabilities.planJourney.isSupported == true)
        #expect(mot?.capabilities.searchLines.isSupported == true)
    }

    @MainActor
    @Test
    func testBusNearbyIsFuturePlaceholderAndNotAvailable() async throws {
        let registry = TransitProviderRegistry()
        let busNearby = registry.provider(for: .busNearby)

        #expect(busNearby != nil)
        #expect(busNearby?.isAvailable == false)
        #expect(busNearby?.isExperimental == true)
        #expect(busNearby?.capabilities.planJourney.isSupported == false)

        // Verify selection store rejects activating unavailable provider
        let suite = "TransitProviderRegistryTests.disabled.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TransitProviderSelectionStore(userDefaults: defaults, registry: registry, notificationCenter: NotificationCenter())
        let activated = store.selectProvider(.busNearby)
        #expect(activated == false)
        #expect(store.activeProviderID != .busNearby)
    }

    @MainActor
    @Test
    func testProviderSwitchingEndToEnd() async throws {
        let suite = "TransitProviderRegistryTests.selection.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let registry = TransitProviderRegistry()
        let store = TransitProviderSelectionStore(userDefaults: defaults, registry: registry, notificationCenter: NotificationCenter())

        // Initial default is Israel MOT
        #expect(store.activeProviderID == .israelMOT)
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults, registry: registry) == .israelMOT)

        // Switch to OneBusAway Native
        let switched = store.selectProvider(.oneBusAwayNative)
        #expect(switched == true)
        #expect(store.activeProviderID == .oneBusAwayNative)
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults, registry: registry) == .oneBusAwayNative)

        // Switch back to Israel MOT
        let restored = store.selectProvider(.israelMOT)
        #expect(restored == true)
        #expect(store.activeProviderID == .israelMOT)
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults, registry: registry) == .israelMOT)
    }

    @MainActor
    @Test(arguments: [nil, "retired-provider", "bus-nearby", "israel-mot", "onebusaway-native"] as [String?])
    func testPersistedProviderResolutionAgreesWithSettingsAndWidget(savedRaw: String?) throws {
        let appSuite = "TransitProviderRegistryTests.app.\(UUID().uuidString)"
        let widgetSuite = "TransitProviderRegistryTests.widget.\(UUID().uuidString)"
        let appDefaults = try #require(UserDefaults(suiteName: appSuite))
        let widgetDefaults = try #require(UserDefaults(suiteName: widgetSuite))
        defer {
            appDefaults.removePersistentDomain(forName: appSuite)
            widgetDefaults.removePersistentDomain(forName: widgetSuite)
        }
        if let savedRaw {
            appDefaults.set(savedRaw, forKey: TransitProviderSelectionStore.userDefaultsKey)
        }

        let expected: TransitProviderID = savedRaw == "onebusaway-native" ? .oneBusAwayNative : .israelMOT
        let registry = TransitProviderRegistry()
        let store = TransitProviderSelectionStore(userDefaults: appDefaults, registry: registry, notificationCenter: NotificationCenter())
        #expect(TransitProviderSelectionStore.currentProviderID(in: appDefaults, registry: registry) == expected)
        #expect(store.activeProviderID == expected)
        #expect(store.activeDescriptor.id == expected)
        #expect(store.activeDescriptor.isAvailable)

        store.publishWidgetSelection(to: widgetDefaults)
        #expect(TransitProviderSelectionStore.currentProviderID(in: widgetDefaults, registry: registry) == expected)
        #expect(widgetDefaults.string(forKey: TransitProviderSelectionStore.userDefaultsKey) == expected.rawValue)
        #expect(appDefaults.string(forKey: TransitProviderSelectionStore.userDefaultsKey) == savedRaw,
                "Resolving an invalid saved value must not erase or rewrite the user's preference")
    }

    @Test
    func testCapabilityStatusInspection() {
        let motCaps = TransitProviderCapabilities.israelMOT
        #expect(motCaps.nearbyStops.isSupported)
        #expect(motCaps.mapViewportStops.isSupported)
        #expect(motCaps.searchLines.isSupported)
        #expect(motCaps.predictions.isSupported)

        if case .degraded(let reason) = motCaps.vehicleLocations {
            #expect(!reason.isEmpty)
        } else {
            Issue.record("Expected vehicleLocations to be degraded with note")
        }
    }
    @Test
    func testRuntimeStartsUnknownWithoutTreatingCapabilityAsNetworkEvidence() throws {
        let registry = TransitProviderRegistry()
        let mot = try #require(registry.provider(for: .israelMOT))
        #expect(mot.isAvailable)
        #expect(mot.capabilities.planJourney.isSupported)
        #expect(MOTFeatureCapabilities.current.supportsNativeTripPlanning)
        #expect(mot.runtimeHealth == TransitProviderRuntimeHealth())
        #expect(mot.statusMessage == nil, "No fixed active message may imply a successful request")
    }

    @Test
    func testNewerMeaningfulResultWinsAcrossServiceObservations() throws {
        let registry = TransitProviderRegistry()
        let older = registry.beginObservation(for: .planner)
        let newer = registry.beginObservation(for: .planner)
        let scheduler = registry.beginObservation(for: .scheduler)
        registry.record(.failure(.providerFailure), for: newer)
        registry.record(.success, for: older)
        registry.record(.success, for: scheduler)
        let observed = try #require(registry.provider(for: .israelMOT))
        #expect(observed.runtimeHealth.planner == .unavailable(.providerFailure))
        #expect(observed.runtimeHealth.scheduler == .available)
        #expect(observed.runtimeHealth.catalog == .unknown)

        let recovery = registry.beginObservation(for: .planner)
        registry.record(.success, for: recovery)
        registry.record(.failure(.transport), for: newer)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .available)
    }

    @Test
    func testAbandonedNewerObservationDoesNotSuppressUsefulOlderResult() {
        let registry = TransitProviderRegistry()
        let older = registry.beginObservation(for: .planner)
        _ = registry.beginObservation(for: .planner) // Cancellation produces no result.
        registry.record(.success, for: older)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .available)
    }

    @MainActor
    @Test(.timeLimit(.minutes(1)))
    func testHealthPublishesDescriptorWithoutDisablingSelectionOrChangingPreference() async throws {
        let suite = "TransitProviderRegistryTests.runtime.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(TransitProviderID.israelMOT.rawValue, forKey: TransitProviderSelectionStore.userDefaultsKey)
        let registry = TransitProviderRegistry()
        let store = TransitProviderSelectionStore(userDefaults: defaults, registry: registry, notificationCenter: NotificationCenter())
        let observation = registry.beginObservation(for: .planner)
        var subscription: AnyCancellable?
        let publications = AsyncStream<TransitProviderDescriptor>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            subscription = store.$activeDescriptor.dropFirst().first().sink {
                continuation.yield($0)
                continuation.finish()
            }
            registry.record(.failure(.transport), for: observation)
        }
        defer { subscription?.cancel() }
        // AsyncStream ends on task cancellation, so the Testing time limit can
        // terminate this wait if descriptor publication regresses.
        var iterator = publications.makeAsyncIterator()
        let next = await iterator.next()
        let published = try #require(next)
        #expect(published.runtimeHealth.planner == .unavailable(.transport))
        #expect(store.activeDescriptor == published)
        #expect(store.providers.first(where: { $0.id == .israelMOT }) == published)
        #expect(store.activeProviderID == .israelMOT)
        #expect(store.activeDescriptor.isAvailable)
        #expect(store.selectProvider(.israelMOT), "A temporary failure must leave the retry/selection path available")
        #expect(defaults.string(forKey: TransitProviderSelectionStore.userDefaultsKey) == "israel-mot")
        #expect(TransitProviderSelectionStore.currentProviderID(in: defaults, registry: registry) == .israelMOT)
    }

    @MainActor
    @Test(.timeLimit(.minutes(1)))
    func testRegistryConfigurationChangePublishesWithoutSwitchingNativeSelection() async throws {
        let suite = "TransitProviderRegistryTests.native.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("onebusaway-native", forKey: TransitProviderSelectionStore.userDefaultsKey)
        let registry = TransitProviderRegistry()
        let store = TransitProviderSelectionStore(userDefaults: defaults, registry: registry, notificationCenter: NotificationCenter())
        let motObservation = registry.beginObservation(for: .scheduler)
        registry.record(.failure(.httpResponse), for: motObservation)
        var native = try #require(registry.provider(for: .oneBusAwayNative))
        native.statusMessage = "fixture configuration update"
        var subscription: AnyCancellable?
        let publications = AsyncStream<TransitProviderDescriptor>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            subscription = store.$activeDescriptor.dropFirst().first().sink {
                continuation.yield($0)
                continuation.finish()
            }
            registry.register(descriptor: native)
        }
        defer { subscription?.cancel() }
        // AsyncStream ends on task cancellation, so the Testing time limit can
        // terminate this wait if descriptor publication regresses.
        var iterator = publications.makeAsyncIterator()
        let next = await iterator.next()
        let published = try #require(next)
        #expect(published.id == .oneBusAwayNative)
        #expect(published.statusMessage == "fixture configuration update")
        #expect(published.runtimeHealth == TransitProviderRuntimeHealth())
        #expect(store.activeProviderID == .oneBusAwayNative)
        #expect(defaults.string(forKey: TransitProviderSelectionStore.userDefaultsKey) == "onebusaway-native")
    }

    @Test
    func testInjectedRegistriesKeepFixtureObservationsIsolated() {
        let first = TransitProviderRegistry()
        let other = TransitProviderRegistry()
        first.record(.failure(.invalidPayload), for: first.beginObservation(for: .scheduler))
        #expect(first.provider(for: .israelMOT)?.runtimeHealth.scheduler == .unavailable(.invalidPayload))
        #expect(other.provider(for: .israelMOT)?.runtimeHealth == TransitProviderRuntimeHealth())
    }

}
