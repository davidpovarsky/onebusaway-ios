//
//  TripAttributesContentStateTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import Testing
@testable import OBAKitCore

/// Contract test: decodes the exact fixture that obacloud's
/// LiveActivityContentState builder emits (the same JSON file exists in both
/// repos). Uses a default-configuration JSONDecoder because Apple decodes
/// pushed content-state with default strategies — no convertFromSnakeCase.
@MainActor
@Suite(.serialized)
final class TripAttributesContentStateTests {
    @Test func `Decodes server fixture with default decoder`() throws {
        let url = Bundle(for: type(of: self)).url(forResource: "live_activity_content_state", withExtension: "json")!
        let data = try Data(contentsOf: url)

        let state = try JSONDecoder().decode(TripAttributes.ContentState.self, from: data)

        #expect(state.arrivals.count == 3)

        let first = state.arrivals[0]
        #expect(first.departureTime == 1767980460)
        #expect(first.scheduleStatus == .onTime)
        #expect(first.scheduleDeviation == 60)
        #expect(!first.isArrival)
        #expect(first.departureDate == Date(timeIntervalSince1970: 1767980460))

        #expect(state.arrivals[1].scheduleStatus == .delayed)
        #expect(state.arrivals[2].scheduleStatus == .unknown)
    }

    @Test func `Schedule status bridges to existing enum`() {
        #expect(TripAttributes.ContentState.ScheduleStatusValue.onTime.scheduleStatus == ScheduleStatus.onTime)
        #expect(TripAttributes.ContentState.ScheduleStatusValue.early.scheduleStatus == ScheduleStatus.early)
        #expect(TripAttributes.ContentState.ScheduleStatusValue.delayed.scheduleStatus == ScheduleStatus.delayed)
        #expect(TripAttributes.ContentState.ScheduleStatusValue.unknown.scheduleStatus == ScheduleStatus.unknown)
    }

    // MARK: - Upcoming departure window

    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func arrival(offsetSeconds: Int) -> TripAttributes.ContentState.ArrivalInfo {
        TripAttributes.ContentState.ArrivalInfo(
            departureTime: Int(now.timeIntervalSince1970) + offsetSeconds,
            scheduleStatus: .onTime, scheduleDeviation: 0, isArrival: false
        )
    }

    @Test(arguments: [-60, -61])
    func upcomingArrivalsHonorsDocumentedGraceBoundary(offsetSeconds: Int) {
        let departure = arrival(offsetSeconds: offsetSeconds)
        let state = TripAttributes.ContentState(arrivals: [departure])
        let expected = offsetSeconds == -60 ? [departure] : []
        #expect(state.upcomingArrivals(now: now) == expected)
    }

    @Test
    func upcomingArrivalsDoesNotReviveLastExpiredDeparture() {
        let state = TripAttributes.ContentState(arrivals: [
            arrival(offsetSeconds: -600),
            arrival(offsetSeconds: -300),
            arrival(offsetSeconds: -120)
        ])
        #expect(state.upcomingArrivals(now: now).isEmpty)
    }

    @Test
    func upcomingArrivalsSelectsFutureDeparturesFromMixedState() {
        let firstFuture = arrival(offsetSeconds: 120)
        let nextFuture = arrival(offsetSeconds: 300)
        let state = TripAttributes.ContentState(arrivals: [
            arrival(offsetSeconds: -300),
            arrival(offsetSeconds: -61),
            firstFuture,
            nextFuture
        ])
        #expect(state.upcomingArrivals(now: now) == [firstFuture, nextFuture])
    }
}
