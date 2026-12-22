//
//  UserActivityBuilderTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import AppIntents
import Foundation
import Testing
@testable import OBAKit
@testable import OBAKitCore

@MainActor
@Suite(.serialized)
final class UserActivityBuilderTests: OBATestCase {
    private var queue: OperationQueue!

    override init() async throws {
        try await super.init()
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
    }

    isolated deinit {
        queue.cancelAllOperations()
    }

    @Test func `Stop user activity sets target content identifier`() async throws {
        let dataLoader = MockDataLoader(testName: name)
        let app = buildApplication(queue: queue, dataLoader: dataLoader)
        let builder = try #require(UserActivityBuilder(application: app, validatingActivityTypes: false))
        let stop = try #require(Fixtures.loadSomeStops().first)
        let region = Fixtures.pugetSoundRegion

        let activity = builder.userActivity(for: stop, region: region)
        let expectedIdentifier = "region_\(region.regionIdentifier)_stop_\(stop.id)"
        #expect(activity.persistentIdentifier == expectedIdentifier)
        #expect(activity.targetContentIdentifier == expectedIdentifier)
        #expect(activity.isEligibleForHandoff == true)
        #expect(activity.isEligibleForSearch == true)
        // Stops are predicted from the `OpenStopIntent` donation instead.
        #expect(activity.isEligibleForPrediction == false)
        #expect(activity.userInfo?[UserActivityBuilder.UserInfoKeys.stopID] as? String == stop.id)
        #expect(activity.userInfo?[UserActivityBuilder.UserInfoKeys.regionID] as? Int == region.regionIdentifier)
    }

    /// Lets Siri and Spotlight treat a viewed stop as the same `StopEntity`
    /// that Shortcuts and the index use.
    @available(iOS 18.2, *)
    @Test func `Stop user activity names its stop entity`() async throws {
        let dataLoader = MockDataLoader(testName: name)
        let app = buildApplication(queue: queue, dataLoader: dataLoader)
        let builder = try #require(UserActivityBuilder(application: app, validatingActivityTypes: false))
        let stop = try #require(Fixtures.loadSomeStops().first)

        let activity = builder.userActivity(for: stop, region: Fixtures.pugetSoundRegion)
        #expect(activity.appEntityIdentifier == EntityIdentifier(for: StopEntity.self, identifier: "region_1_stop_1_10914"))
    }

    @Test func `Trip user activity sets target content identifier`() async throws {
        let dataLoader = MockDataLoader(testName: name)
        let app = buildApplication(queue: queue, dataLoader: dataLoader)
        let builder = try #require(UserActivityBuilder(application: app, validatingActivityTypes: false))
        let arrivalData: [String: Any] = [
            "arrivalEnabled": true,
            "blockTripSequence": 1,
            "departureEnabled": true,
            "distanceFromStop": 100.0,
            "lastUpdateTime": 1_700_000_000,
            "numberOfStopsAway": 1,
            "predicted": true,
            "routeId": "route_1",
            "routeShortName": "10",
            "scheduledArrivalTime": 1_700_000_000,
            "scheduledDepartureTime": 1_700_000_000,
            "serviceDate": 1_700_000_000,
            "situationIds": [],
            "status": "SCHEDULED",
            "stopId": "stop_1",
            "stopSequence": 5,
            "tripHeadsign": "Downtown",
            "tripId": "trip_1",
            "vehicleId": "vehicle_1"
        ]
        let arrivalDeparture = try Fixtures.dictionaryToModel(type: ArrivalDeparture.self, dictionary: arrivalData)
        let trip = TripConvertible(arrivalDeparture: arrivalDeparture)
        let region = Fixtures.pugetSoundRegion

        let activity = builder.userActivity(for: trip, region: region)
        let unwrappedActivity = try #require(activity)

        let expectedIdentifier = "region_\(region.regionIdentifier)_trip_\(arrivalDeparture.tripID)"
        #expect(unwrappedActivity.persistentIdentifier == expectedIdentifier)
        #expect(unwrappedActivity.targetContentIdentifier == expectedIdentifier)
        #expect(unwrappedActivity.isEligibleForHandoff == true)
        #expect(unwrappedActivity.title == arrivalDeparture.routeAndHeadsign)
    }
    // MARK: - Trip sequence handoff contract

    /// Changes only the first real fixture arrival's sequence before decoding the
    /// full REST envelope, so references and all supplied trip times stay intact.
    private func sequenceFixtureArrival(_ variant: String) throws -> ArrivalDeparture {
        let fixture = Fixtures.loadData(file: "arrivals-and-departures-for-stop-1_10914.json")
        var envelope = try #require(JSONSerialization.jsonObject(with: fixture) as? [String: Any])
        var data = try #require(envelope["data"] as? [String: Any])
        var entry = try #require(data["entry"] as? [String: Any])
        let arrivals = try #require(entry["arrivalsAndDepartures"] as? [[String: Any]])
        var fields = try #require(arrivals.first)
        fields.removeValue(forKey: "stopSequence")
        if variant == "null" {
            fields["stopSequence"] = NSNull()
        } else if variant == "zero" {
            fields["stopSequence"] = 0
        } else if variant == "positive" {
            fields["stopSequence"] = 5
        }
        entry["arrivalsAndDepartures"] = [fields]
        data["entry"] = entry
        envelope["data"] = data

        let bytes = try JSONSerialization.data(withJSONObject: envelope)
        let response = try JSONDecoder.RESTDecoder(regionIdentifier: 1)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        #expect(response.entry.arrivalsAndDepartures.count == 1)
        return try #require(response.entry.arrivalsAndDepartures.first)
    }

    @Test(arguments: ["missing", "null", "zero", "positive"])
    func tripHandoffPublishesOnlySuppliedSequenceAndKeepsAUsableLink(_ variant: String) throws {
        let arrival = try sequenceFixtureArrival(variant)
        let expectedSequence: Int? = variant == "zero" ? 0 : (variant == "positive" ? 5 : nil)
        #expect(arrival.stopSequence == expectedSequence)

        let dataLoader = MockDataLoader(testName: name)
        let app = buildApplication(queue: queue, dataLoader: dataLoader)
        let builder = try #require(UserActivityBuilder(application: app, validatingActivityTypes: false))
        let region = try #require(app.regionsService.currentRegion)
        _ = try #require(region.sidecarBaseURL)
        let router = try #require(app.appLinksRouter)
        let trip = TripConvertible(arrivalDeparture: arrival)
        let activity = try #require(builder.userActivity(for: trip, region: region))
        let userInfo = try #require(activity.userInfo)
        var expectedKeys: Set<String> = [
            UserActivityBuilder.UserInfoKeys.regionID,
            UserActivityBuilder.UserInfoKeys.serviceDate,
            UserActivityBuilder.UserInfoKeys.stopID,
            UserActivityBuilder.UserInfoKeys.tripID
        ]
        if let expectedSequence {
            expectedKeys.insert(UserActivityBuilder.UserInfoKeys.stopSequence)
            #expect(userInfo[UserActivityBuilder.UserInfoKeys.stopSequence] as? Int == expectedSequence)
        } else {
            #expect(userInfo[UserActivityBuilder.UserInfoKeys.stopSequence] == nil)
        }

        #expect(activity.requiredUserInfoKeys == expectedKeys)
        #expect(userInfo[UserActivityBuilder.UserInfoKeys.regionID] as? Int == region.regionIdentifier)
        #expect(userInfo[UserActivityBuilder.UserInfoKeys.serviceDate] as? Date == arrival.serviceDate)
        #expect(userInfo[UserActivityBuilder.UserInfoKeys.stopID] as? String == arrival.stopID)
        #expect(userInfo[UserActivityBuilder.UserInfoKeys.tripID] as? String == arrival.tripID)
        #expect(userInfo[UserActivityBuilder.UserInfoKeys.vehicleID] as? String == arrival.vehicleID)
        #expect(PropertyListSerialization.propertyList(userInfo, isValidFor: .binary))
        #expect(activity.activityType == builder.tripActivityType)
        #expect(activity.title == arrival.routeAndHeadsign)
        #expect(activity.isEligibleForHandoff)
        let expectedIdentifier = "region_\(region.regionIdentifier)_trip_\(arrival.tripID)"
        #expect(activity.persistentIdentifier == expectedIdentifier)
        #expect(activity.targetContentIdentifier == expectedIdentifier)

        let url = try #require(activity.webpageURL)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let sequenceItems = (components.queryItems ?? []).filter { $0.name == "stop_sequence" }
        if let expectedSequence {
            #expect(sequenceItems.count == 1)
            #expect(sequenceItems.first?.value == String(expectedSequence))
        } else {
            #expect(sequenceItems.isEmpty)
        }
        let decoded = try #require(router.decode(url: url))
        #expect(decoded.stopSequence == expectedSequence)
        #expect(decoded.stopID == arrival.stopID)
        #expect(decoded.tripID == arrival.tripID)
        #expect(decoded.serviceDate == arrival.serviceDate)
    }

}
