//
//  IsraelLocalLiveActivityCoordinatorTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import Testing
import ActivityKit
@testable import OBAKit
@testable import OBAKitCore

@MainActor
@Suite(.serialized)
struct IsraelLocalLiveActivityCoordinatorTests {

    @Test
    func testTrackedActivityContextCodableRoundTrip() throws {
        let original = IsraelTrackedActivityContext(
            activityID: "act_12345",
            stopID: "5130",
            routeShortName: "71",
            routeHeadsign: "רמות",
            tripID: "trip_999",
            lastDepartureTime: 1774051200,
            lastUpdateTime: Date(timeIntervalSince1970: 1774050000)
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(IsraelTrackedActivityContext.self, from: data)

        #expect(decoded.activityID == original.activityID)
        #expect(decoded.stopID == original.stopID)
        #expect(decoded.routeShortName == original.routeShortName)
        #expect(decoded.routeHeadsign == original.routeHeadsign)
        #expect(decoded.tripID == original.tripID)
        #expect(decoded.lastDepartureTime == original.lastDepartureTime)
    }

    @Test
    func testCoordinatorReconcileCleansUpDeadContexts() throws {
        let userDefaults = UserDefaults(suiteName: "test.israel.live_activities.\(UUID().uuidString)")!
        let context = IsraelTrackedActivityContext(
            activityID: "dead_activity_999",
            stopID: "5130",
            routeShortName: "71",
            routeHeadsign: "רמות",
            tripID: "trip_1"
        )
        let data = try JSONEncoder().encode([context])
        userDefaults.set(data, forKey: "org.onebusaway.israel.live_activities.tracked")

        let coordinator = IsraelLocalLiveActivityCoordinator(
            apiServiceProvider: { nil },
            userDefaults: userDefaults
        )

        // Since dead_activity_999 is not in Activity<TripAttributes>.activities, reconcile removes it
        #expect(!coordinator.isTracking(activityID: "dead_activity_999"))
        #expect(coordinator.trackedContexts.isEmpty)
    }

    @Test
    func testRefreshWithNilAPIServiceDoesNotCrash() async {
        let userDefaults = UserDefaults(suiteName: "test.israel.live_activities.\(UUID().uuidString)")!
        let coordinator = IsraelLocalLiveActivityCoordinator(
            apiServiceProvider: { nil },
            userDefaults: userDefaults
        )

        await coordinator.refreshTrackedActivities()
        #expect(coordinator.trackedContexts.isEmpty)
    }

    @Test
    func testLifecycleServiceInitializationAndDiagnostics() {
        let service = IsraelActivityLifecycleService.shared
        service.configure(apiServiceProvider: { nil })

        #expect(service.localCoordinator != nil)
        #expect(service.trackingCoordinator != nil)

        let snapshot = IsraelActivityDiagnostics.shared.snapshot(
            trackedCount: 0,
            isBackgroundTrackingActive: false,
            tripID: nil,
            stopID: nil
        )
        #expect(snapshot.trackedCount == 0)
        #expect(snapshot.isBackgroundTrackingActive == false)
    }

#if DEBUG && targetEnvironment(simulator)
    private func fixtureArrivals() async throws -> [ArrivalDeparture] {
        let loader = IsraelRouteAcceptanceFixtureLoader()
        let url = try #require(URL(string: "https://fixture.invalid/api/where/arrivals-and-departures-for-stop/mot:stop:99172.json"))
        let (bytes, _) = try await loader.data(for: URLRequest(url: url))
        return try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes).entry.arrivalsAndDepartures
    }

    @Test
    func testPinnedActivityNeverSubstitutesSameNumberRouteOrTrip() async throws {
        let arrivals = try await fixtureArrivals()
        let target = try #require(arrivals.first { $0.routeID == "mot:route:99007101" })
        let other = try #require(arrivals.first { $0.routeID == "mot:route:99007102" })
        let staticData = TripAttributes.StaticData(routeShortName: "71", routeHeadsign: "יעד בדיקה",
            stopID: target.stopID, regionID: 972, tripID: target.tripID)
        let context = IsraelLocalLiveActivityCoordinator.makeContext(
            activityID: "pin", staticData: staticData, arrivals: [other, target])
        #expect(context.routeID == target.routeID)
        #expect(context.serviceDate == target.serviceDate)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: context, from: arrivals + arrivals)
            .map(\.tripID) == [target.tripID])
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: context, from: [other]).isEmpty)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: context, from: arrivals,
            now: target.arrivalDepartureDate.addingTimeInterval(61)).isEmpty)
        var wrongDay = context
        wrongDay.serviceDate = target.serviceDate.addingTimeInterval(86400)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: wrongDay, from: arrivals).isEmpty)
        let missing = IsraelLocalLiveActivityCoordinator.makeContext(
            activityID: "missing", staticData: staticData, arrivals: [other])
        #expect(missing.lastDepartureTime == nil)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: missing, from: arrivals).isEmpty)
    }

    @Test
    func testUnpinnedActivityUsesExactRouteAndRejectsAmbiguousLegacyIdentity() async throws {
        let arrivals = try await fixtureArrivals()
        let target = try #require(arrivals.first { $0.routeID == "mot:route:99007101" })
        let other = try #require(arrivals.first { $0.routeID == "mot:route:99007102" })
        let staticData = TripAttributes.StaticData(routeShortName: target.routeShortName,
            routeHeadsign: target.tripHeadsign ?? "", stopID: target.stopID, regionID: 972)
        let context = IsraelLocalLiveActivityCoordinator.makeContext(
            activityID: "bookmark", staticData: staticData, arrivals: [target])
        #expect(context.tripID.isEmpty)
        #expect(context.routeID == target.routeID)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: context, from: [other, target])
            .map(\.routeID) == [target.routeID])
        let ambiguous = IsraelLocalLiveActivityCoordinator.makeContext(
            activityID: "ambiguous", staticData: staticData, arrivals: arrivals)
        #expect(ambiguous.routeID == nil)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: ambiguous, from: arrivals).isEmpty)
        let legacyJSON = """
        {"activityID":"legacy","stopID":"mot:stop:99172","routeShortName":"71",
         "routeHeadsign":"יעד בדיקה","tripID":""}
        """
        let legacy = try JSONDecoder().decode(IsraelTrackedActivityContext.self, from: Data(legacyJSON.utf8))
        #expect(legacy.routeID == nil)
        #expect(legacy.serviceDate == nil)
        #expect(IsraelLocalLiveActivityCoordinator.matchingArrivals(for: legacy, from: arrivals).isEmpty)
    }
#endif

}
