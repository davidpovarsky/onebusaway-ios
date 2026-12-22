//
//  StopPageAccessibilityCopyTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import Testing
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct StopPageAccessibilityCopyTests {

    @Test func `First stop VoiceOver says departs not arrives`() {
        let text = StopPageAccessibilityCopy.upcomingIdentity(
            routeShortName: "8",
            headsign: "Seattle Center",
            minutes: 5,
            arrivalDepartureStatus: .departing,
            adherence: "on time"
        )
        #expect(text.contains("departs"))
        #expect(!text.contains("arrives"))
    }

    @Test func `Mid route VoiceOver says arrives not departs`() {
        let text = StopPageAccessibilityCopy.upcomingIdentity(
            routeShortName: "8",
            headsign: "Seattle Center",
            minutes: 5,
            arrivalDepartureStatus: .arriving,
            adherence: "on time"
        )
        #expect(text.contains("arrives"))
        #expect(!text.contains("departs"))
    }

    @Test func `Grouped card VoiceOver says next arrival when the vehicle is arriving`() {
        let text = StopPageAccessibilityCopy.groupedCardIdentity(
            routeShortName: "8",
            headsign: "Seattle Center",
            minutes: 5,
            arrivalDepartureStatus: .arriving,
            adherence: "on time",
            moreCount: 3
        )
        #expect(text.contains("next arrival"))
        #expect(!text.contains("next departure"))
    }

    @Test func `Grouped card VoiceOver says next departure when the vehicle is leaving`() {
        let text = StopPageAccessibilityCopy.groupedCardIdentity(
            routeShortName: "8",
            headsign: "Seattle Center",
            minutes: 5,
            arrivalDepartureStatus: .departing,
            adherence: "on time",
            moreCount: 3
        )
        #expect(text.contains("next departure"))
        #expect(!text.contains("next arrival"))
    }

    // Exercise the bundled Hebrew plural formats with the same argument types
    // as the production callers. Parsing the XML alone would not detect a
    // sentence nested into the minutes clause or a String rendered as a count.
    @MainActor
    @Test(arguments: [0, 1, 2, 4, 10])
    func hebrewTripAndStopCountdownsKeepFourArgumentContract(_ minutes: Int) throws {
        let entries: [(key: String, timing: String)] = [
            ("trip_page.card.a11y_fmt", "הגעה בעוד"),
            ("stop_page.row.a11y_arrives_fmt", "הגעה בעוד"),
            ("stop_page.row.a11y_fmt", "יציאה בעוד"),
            ("stop_page.row.a11y_past_fmt", "יצא לפני")
        ]
        let minuteText = minutes == 1 ? "דקה אחת" : "\(minutes) דקות"
        for entry in entries {
            let format = try hebrewPluralFormat(entry.key)
            let rendered = String(
                format: format, locale: Locale(identifier: "he"),
                "71", "יעד בדיקה", minutes, "STATUS_SENTINEL"
            )
            let expected = "קו 71 לכיוון יעד בדיקה, \(entry.timing) \(minuteText), STATUS_SENTINEL"
            #expect(spokenContent(rendered) == expected, "\(entry.key): \(rendered)")
        }
    }

    @MainActor
    @Test(arguments: [0, 1, 2, 4, 10], [0, 1, 2])
    func hebrewGroupedCountdownKeepsMinutesAndAdditionalTripsSeparate(
        _ minutes: Int, _ moreCount: Int
    ) throws {
        let entries: [(key: String, timing: String)] = [
            ("stop_page.grouped.a11y_arrives_fmt", "ההגעה הבאה בעוד"),
            ("stop_page.grouped.a11y_fmt", "היציאה הבאה בעוד")
        ]
        let minuteText = minutes == 1 ? "דקה אחת" : "\(minutes) דקות"
        let departureText = moreCount == 1 ? "נטענה יציאה נוספת אחת" : "נטענו \(moreCount) יציאות נוספות"
        for entry in entries {
            let format = try hebrewPluralFormat(entry.key)
            let rendered = String(
                format: format, locale: Locale(identifier: "he"),
                "71", "יעד בדיקה", minutes, "STATUS_SENTINEL", moreCount
            )
            let expected = "קו 71 לכיוון יעד בדיקה, \(entry.timing) \(minuteText), STATUS_SENTINEL. \(departureText)."
            #expect(spokenContent(rendered) == expected, "\(entry.key): \(rendered)")
        }
    }

    @MainActor
    @Test(arguments: [0, 1, 2, 4, 10])
    func hebrewTripDistanceKeepsDistanceStringAndStopCountSeparate(_ stopsAway: Int) throws {
        let stopText = stopsAway == 1 ? "תחנה אחת" : "\(stopsAway) תחנות"
        let entries: [(key: String, expected: String)] = [
            ("trip_page.card.distance_stops_fmt", "מרחק DISTANCE_SENTINEL · \(stopText)"),
            ("trip_page.card.distance_stops_a11y_fmt", "מרחק DISTANCE_SENTINEL, \(stopText) עד התחנה")
        ]
        for entry in entries {
            let format = try hebrewPluralFormat(entry.key)
            let rendered = String(
                format: format, locale: Locale(identifier: "he"),
                "DISTANCE_SENTINEL", stopsAway
            )
            #expect(spokenContent(rendered) == entry.expected, "\(entry.key): \(rendered)")
        }
    }

    @MainActor
    private func hebrewPluralFormat(_ key: String) throws -> String {
        let path = try #require(Bundle(for: DonationCell.self).path(forResource: "he", ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        // Bundle lookup retains the stringsdict rules attached to the format.
        let format = bundle.localizedString(forKey: key, value: "MISSING_HEBREW_FORMAT", table: nil)
        try #require(format != "MISSING_HEBREW_FORMAT")
        return format
    }

    private func spokenContent(_ text: String) -> String {
        // Foundation may isolate interpolated RTL/LTR runs. Compare the spoken
        // content without those boundary markers; do not discard any words,
        // numbers, punctuation or whitespace, or change production rendering.
        text.replacingOccurrences(of: "\u{2066}", with: "")
            .replacingOccurrences(of: "\u{2067}", with: "")
            .replacingOccurrences(of: "\u{2068}", with: "")
            .replacingOccurrences(of: "\u{2069}", with: "")
    }

    // MARK: - Route-mode chips

    /// The chips after a route card's next departure ("12m 25m") were tinted by
    /// status and never spoken at all.
    @Test func `Following departures are spoken with their status`() throws {
        let formatters = Formatters(locale: Locale(identifier: "en_US"), calendar: Calendar(identifier: .gregorian), themeColors: ThemeColors())
        let departures = Array(try Fixtures.loadRESTAPIPayload(type: StopArrivals.self, fileName: "arrivals-and-departures_1_1121.json").arrivalsAndDepartures.prefix(2))
        try #require(departures.count == 2)

        let text = try #require(StopPageAccessibilityCopy.followingDepartures(departures, formatters: formatters) { DepartureStatus(arrivalDeparture: $0) })
        for departure in departures {
            #expect(text.contains(DepartureStatus(arrivalDeparture: departure).accessibilityStatusDescription))
            #expect(text.contains(String(abs(departure.arrivalDepartureMinutes))))
        }
        #expect(StopPageAccessibilityCopy.followingDepartures([], formatters: formatters) { DepartureStatus(arrivalDeparture: $0) } == nil)
    }
}
