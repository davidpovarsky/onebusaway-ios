//
//  ArrivalDepartureDeepLinkTests.swift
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

// swiftlint:disable force_try

@Suite(.serialized)
final class ArrivalDepartureDeepLinkTests: OBATestCase {

    // MARK: - Codable Round-Trip

    @Test func `Round tripping success`() {
        let deepLink1 = ArrivalDepartureDeepLink(title: "Title", regionID: 1, stopID: "1234", tripID: "9876", serviceDate: Date(timeIntervalSinceReferenceDate: 0), stopSequence: 7, vehicleID: "3456")
        let deepLink2 = try! Fixtures.roundtripCodable(type: ArrivalDepartureDeepLink.self, model: deepLink1)

        #expect(deepLink2 == deepLink1)

        #expect(deepLink2.title == deepLink1.title)
        #expect(deepLink2.regionID == deepLink1.regionID)
        #expect(deepLink2.stopID == deepLink1.stopID)
        #expect(deepLink2.tripID == deepLink1.tripID)
        #expect(deepLink2.serviceDate == deepLink1.serviceDate)
        #expect(deepLink2.stopSequence == deepLink1.stopSequence)
        #expect(deepLink2.vehicleID == deepLink1.vehicleID)
    }

    @Test func `Round tripping with destination stop ID`() {
        let deepLink1 = ArrivalDepartureDeepLink(
            title: "Route 550 - Bellevue",
            regionID: 1,
            stopID: "1_75403",
            tripID: "1_550_trip",
            serviceDate: Date(timeIntervalSince1970: 1_710_273_600),
            stopSequence: 12,
            vehicleID: "1_v100",
            destinationStopID: "1_431"
        )
        let deepLink2 = try! Fixtures.roundtripCodable(type: ArrivalDepartureDeepLink.self, model: deepLink1)

        #expect(deepLink2 == deepLink1)
        #expect(deepLink2.destinationStopID == "1_431")
        #expect(deepLink2.title == "Route 550 - Bellevue")
        #expect(deepLink2.regionID == 1)
        #expect(deepLink2.stopID == "1_75403")
        #expect(deepLink2.tripID == "1_550_trip")
        #expect(deepLink2.serviceDate == Date(timeIntervalSince1970: 1_710_273_600))
        #expect(deepLink2.stopSequence == 12)
        #expect(deepLink2.vehicleID == "1_v100")
    }

    @Test func `Round tripping without destination stop ID is nil`() {
        let deepLink1 = ArrivalDepartureDeepLink(
            title: "Route 545",
            regionID: 2,
            stopID: "1_29261",
            tripID: "1_545_trip",
            serviceDate: Date(timeIntervalSince1970: 1_710_360_000),
            stopSequence: 3,
            vehicleID: nil
        )
        let deepLink2 = try! Fixtures.roundtripCodable(type: ArrivalDepartureDeepLink.self, model: deepLink1)

        #expect(deepLink2 == deepLink1)
        #expect(deepLink2.destinationStopID == nil)
        #expect(deepLink2.vehicleID == nil)
    }

    // MARK: - Equality

    @Test func `Is equal matching destination stop ID`() {
        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Z"
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Z"
        )
        #expect(link1.isEqual(link2) == true)
    }

    @Test func `Is equal different destination stop ID`() {
        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Z"
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Y"
        )
        #expect(link1.isEqual(link2) == false)
    }

    @Test func `Is equal nil vs non nil destination stop ID`() {
        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: nil
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Z"
        )
        #expect(link1.isEqual(link2) == false)
    }

    // MARK: - Hashing

    @Test func `Hash includes destination stop ID`() {
        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Z"
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil, destinationStopID: "Y"
        )
        #expect(link1.hash != link2.hash)
    }

    @Test func `Hash nil destination stop ID consistent with equality`() {
        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: Date(timeIntervalSince1970: 1_500_000_000),
            stopSequence: 1, vehicleID: nil
        )
        #expect(link1.isEqual(link2) == true)
        #expect(link1.hash == link2.hash)
    }
    // MARK: - Unknown stop sequence

    private func sequenceLinkDictionary() throws -> [String: Any] {
        let link = ArrivalDepartureDeepLink(
            title: "T", regionID: 1, stopID: "S", tripID: "R",
            serviceDate: Date(timeIntervalSinceReferenceDate: 0),
            stopSequence: 7, vehicleID: nil
        )
        let data = try JSONEncoder().encode(link)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test(arguments: ["missing", "null"])
    func unknownSequenceRoundTripsWithoutInventingAnIndex(_ variant: String) throws {
        var fields = try sequenceLinkDictionary()
        if variant == "null" {
            fields["stopSequence"] = NSNull()
        } else {
            fields.removeValue(forKey: "stopSequence")
        }
        let data = try JSONSerialization.data(withJSONObject: fields)
        let link = try JSONDecoder().decode(ArrivalDepartureDeepLink.self, from: data)
        let encoded = try JSONEncoder().encode(link)
        let encodedFields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let roundTrip = try JSONDecoder().decode(ArrivalDepartureDeepLink.self, from: encoded)

        #expect(link.stopSequence == nil)
        #expect(encodedFields["stopSequence"] == nil)
        #expect(roundTrip.stopSequence == nil)
        #expect(roundTrip == link)
        #expect(roundTrip.hash == link.hash)
        #expect(roundTrip.stopID == "S")
        #expect(roundTrip.tripID == "R")
    }

    @Test(arguments: [0, 7])
    func knownSequenceKeepsItsEncodedInteger(_ sequence: Int) throws {
        let link = ArrivalDepartureDeepLink(
            title: "T", regionID: 1, stopID: "S", tripID: "R",
            serviceDate: Date(timeIntervalSinceReferenceDate: 0),
            stopSequence: sequence, vehicleID: nil
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let encoded = try encoder.encode(link)
        let expected = "{\"regionID\":1,\"serviceDate\":0,\"stopID\":\"S\",\"stopSequence\":\(sequence),\"title\":\"T\",\"tripID\":\"R\"}"
        let decoded = try JSONDecoder().decode(ArrivalDepartureDeepLink.self, from: encoded)

        #expect(encoded == Data(expected.utf8))
        #expect(decoded.stopSequence == sequence)
        #expect(decoded == link)
    }

    @Test func malformedSequenceStillFailsDeepLinkDecode() throws {
        var fields = try sequenceLinkDictionary()
        fields["stopSequence"] = "not an integer"
        let data = try JSONSerialization.data(withJSONObject: fields)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ArrivalDepartureDeepLink.self, from: data)
        }
    }


    @Test func `Equality and hash normalize serviceDate via timeIntervalSince1970`() throws {
        let baseDate = Date(timeIntervalSinceReferenceDate: 100.0)
        let driftedDate = Date(timeIntervalSinceReferenceDate: 100.0 + 1e-12)
        try #require(baseDate != driftedDate)
        try #require(baseDate.timeIntervalSince1970 == driftedDate.timeIntervalSince1970)

        let link1 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: baseDate,
            stopSequence: 1, vehicleID: "V1"
        )
        let link2 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: driftedDate,
            stopSequence: 1, vehicleID: "V1"
        )

        #expect(link1.isEqual(link2))
        #expect(link1.hash == link2.hash)

        let distinctDate = Date(timeIntervalSinceReferenceDate: 101.0)
        let link3 = ArrivalDepartureDeepLink(
            title: "10", regionID: 1, stopID: "A", tripID: "T",
            serviceDate: distinctDate,
            stopSequence: 1, vehicleID: "V1"
        )
        #expect(!link1.isEqual(link3))
    }
}
