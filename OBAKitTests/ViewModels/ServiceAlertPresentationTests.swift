//
//  ServiceAlertPresentationTests.swift
//  OBAKitTests
//

import Foundation
import Testing
@testable import OBAKit
@testable import OBAKitCore

@Suite
@MainActor
struct ServiceAlertPresentationTests {
    @Test
    func legacyMissingStatusPreservesExistingOBAAppearance() throws {
        #expect(ServiceAlertNotice(status: nil) == nil)
        let absent = try JSONDecoder().decode(StatusContainer.self, from: Data("{}".utf8))
        let null = try JSONDecoder().decode(StatusContainer.self, from: Data(#"{"serviceAlertsStatus":null}"#.utf8))
        #expect(absent.serviceAlertsStatus == nil)
        #expect(null.serviceAlertsStatus == nil)
        #expect(ServiceAlertNotice(status: absent.serviceAlertsStatus) == nil)
        #expect(ServiceAlertNotice(status: null.serviceAlertsStatus) == nil)
    }

    @Test
    func unavailableNeverUsesTheEmptyCollectionAppearance() {
        let missing = ServiceAlertDataStatus(state: .missing, isComplete: false)
        let empty = ServiceAlertDataStatus(state: .explicitEmpty, isComplete: true)
        #expect(ServiceAlertNotice(status: missing) == .unavailable)
        #expect(ServiceAlertNotice(status: empty) == nil)
        #expect(!ServiceAlertNotice.unavailable.text.isEmpty)
    }

    @Test
    func partialSuppliedMessagesKeepANotice() {
        let partial = ServiceAlertDataStatus(state: .supplied, isComplete: false)
        let complete = ServiceAlertDataStatus(state: .supplied, isComplete: true)
        #expect(ServiceAlertNotice(status: partial) == .partial)
        #expect(ServiceAlertNotice(status: complete) == nil)
        #expect(!ServiceAlertNotice.partial.text.isEmpty)
    }

    @Test
    func missingReferencesDowngradeAvailability() {
        let supplied = ServiceAlertDataStatus(state: .supplied, isComplete: true)
        let missing = supplied.resolving(expectedIDs: ["one"], resolvedIDs: [])
        let partial = supplied.resolving(expectedIDs: ["one", "two"], resolvedIDs: ["one"])
        #expect(ServiceAlertNotice(status: missing) == .unavailable)
        #expect(ServiceAlertNotice(status: partial) == .partial)
        #expect(supplied.resolving(expectedIDs: ["one"], resolvedIDs: ["one"]) == supplied)
    }


    @Test
    func routeDetailOmitsSyntheticAndReversedWindowEnds() throws {
        let windows: [[[String: Int64]]] = [
            [["from": 1_800_000_000]],
            [["from": 1_800_000_100, "to": 1_800_000_000]],
            [["from": 1_800_000_000, "to": 1_800_000_100]]
        ]
        for (index, activeWindows) in windows.enumerated() {
            let data: [String: Any] = [
                "id": "window-\(index)",
                "activeWindows": activeWindows,
                "allAffects": [], "consequences": []
            ]
            let alert = try JSONDecoder().decode(
                ServiceAlert.self, from: JSONSerialization.data(withJSONObject: data)
            )
            if index == 0 {
                #expect(alert.activeWindows.first?.to == .distantFuture, "Keep the legacy decoder contract")
            }
            let displayed = RouteServiceAlertDetailSheet.displayableWindows(for: alert)
            #expect(displayed.count == (index == 2 ? 1 : 0))
        }
    }

    private struct StatusContainer: Decodable {
        let serviceAlertsStatus: ServiceAlertDataStatus?
    }
}
