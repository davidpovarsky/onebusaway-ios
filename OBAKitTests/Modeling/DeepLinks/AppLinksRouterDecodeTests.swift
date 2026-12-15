//
//  AppLinksRouterDecodeTests.swift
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

/// The receiving end of a shared trip link. `AppLinksRouterDeepLinkFormatTests`
/// covers the URL shape without an `Application`; this covers the decode that
/// turns a real shared link back into the model the trip screen is opened with.
/// See: https://github.com/OneBusAway/onebusaway-ios/issues/449
@MainActor
@Suite(.serialized)
final class AppLinksRouterDecodeTests: OBATestCase {

    private func makeRouter() throws -> AppLinksRouter {
        let queue = OperationQueue()
        let dataLoader = MockDataLoader(testName: name)
        let application = buildApplication(queue: queue, dataLoader: dataLoader)
        return try #require(AppLinksRouter(application: application))
    }

    /// The URL is one the app actually produced, so a change to the share format
    /// that drops the parameter fails here rather than in someone's Messages.
    @Test func `A shared link carries its destination stop into the deep link`() throws {
        let url = try #require(URL(string: "https://onebusaway.co/regions/1/stops/1_660/trips?trip_id=1_694514730&service_date=1774854000.0&stop_sequence=19&destination_stop_id=1_1040"))

        let link = try #require(makeRouter().decode(url: url))

        #expect(link.destinationStopID == "1_1040")
        #expect(link.stopID == "1_660")
        #expect(link.stopSequence == 19)
        #expect(link.regionID == 1)
    }

    /// Sharing without choosing a destination is still supported, and must not
    /// invent one.
    @Test func `A link with no destination decodes without one`() throws {
        let url = try #require(URL(string: "https://onebusaway.co/regions/1/stops/1_660/trips?trip_id=1_694514730&service_date=1774854000.0&stop_sequence=19"))

        let link = try #require(makeRouter().decode(url: url))

        #expect(link.destinationStopID == nil)
        #expect(link.stopID == "1_660")
    }
    // MARK: - Supplied and unknown sequence links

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
    func sequenceEncodingAndDecodingPreserveKnownValuesAndOmitUnknown(_ variant: String) throws {
        let arrival = try sequenceFixtureArrival(variant)
        let expectedSequence: Int? = variant == "zero" ? 0 : (variant == "positive" ? 5 : nil)
        #expect(arrival.stopSequence == expectedSequence)

        let queue = OperationQueue()
        defer { queue.cancelAllOperations() }
        let dataLoader = MockDataLoader(testName: name)
        let application = buildApplication(queue: queue, dataLoader: dataLoader)
        let region = try #require(application.regionsService.currentRegion)
        _ = try #require(region.sidecarBaseURL)
        let router = try #require(application.appLinksRouter)
        let url = try #require(router.encode(
            arrivalDeparture: arrival, region: region, destinationStopID: "1_10916"
        ))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = try #require(components.queryItems)
        var expectedNames = ["trip_id", "service_date"]
        if expectedSequence != nil { expectedNames.append("stop_sequence") }
        expectedNames.append("destination_stop_id")

        #expect(items.map(\.name) == expectedNames)
        #expect(items.first(where: { $0.name == "trip_id" })?.value == arrival.tripID)
        #expect(items.first(where: { $0.name == "service_date" })?.value == String(arrival.serviceDate.timeIntervalSince1970))
        #expect(items.first(where: { $0.name == "destination_stop_id" })?.value == "1_10916")
        let sequenceItems = items.filter { $0.name == "stop_sequence" }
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
        #expect(decoded.regionID == region.regionIdentifier)
        #expect(decoded.destinationStopID == "1_10916")
    }

    @Test(arguments: ["stop_sequence", "stop_sequence=", "stop_sequence=not-a-number", "stop_sequence=1.5"])
    func suppliedInvalidSequenceIsRejectedInsteadOfBecomingUnknown(_ query: String) throws {
        let url = try #require(URL(string:
            "https://onebusaway.co/regions/1/stops/1_660/trips?trip_id=1_694514730&service_date=1774854000.0&\(query)"
        ))

        #expect(try makeRouter().decode(url: url) == nil)
    }

}
