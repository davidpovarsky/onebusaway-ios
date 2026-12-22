//
//  MOTFareMapperTests.swift
//  IsraelMOTTests
//

import Foundation
import Testing
import CoreLocation
@testable import OBAKit
@testable import OBAKitCore

#if canImport(OTPKit)
import OTPKit

@Suite(.serialized)
struct MOTFareMapperTests {
    private let decimalLocale = Locale(identifier: "en_US_POSIX")

    private func price(
        profileID: Int? = 1,
        names: MultiLanguageDTO? = MultiLanguageDTO(he: "רגיל", en: "Regular", ar: "الأساس"),
        single: Double? = nil,
        daily: Double? = nil,
        monthly: Double? = nil
    ) -> PriceDTO {
        PriceDTO(profileId: profileID, profileName: names, singleRidePrice: single,
                 dailyPrice: daily, monthlyPrice: monthly)
    }

    @Test
    func missingAndEmptyPricesHaveNoQuotes() {
        #expect(MOTFareMapper.quotes(from: nil) == nil)
        #expect(MOTFareMapper.quotes(from: []) == nil)
        #expect(MOTFareMapper.quotes(from: [price()]) == nil)
    }

    @Test(arguments: [
        #"{"profileId":1,"profileName":{"he":"רגיל"},"singleRidePrice":8}"#,
        #"{"profileId":1,"profileName":{"he":"רגיל"},"singleRidePrice":8,"dailyPrice":null,"monthlyPrice":null}"#
    ])
    func legacyPriceDTOWithoutPassesRemainsDecodable(_ json: String) throws {
        let decoded = try JSONDecoder().decode(PriceDTO.self, from: Data(json.utf8))
        #expect(decoded.singleRidePrice == 8)
        #expect(decoded.dailyPrice == nil)
        #expect(decoded.monthlyPrice == nil)
        let quotes = try #require(MOTFareMapper.quotes(from: [decoded], languageCode: "he"))
        #expect(quotes.map(\.id) == ["mot:fare:1:single"])
        #expect(quotes[0].amount == Decimal(8))
    }

    @Test
    func decimalAmountsAndAllProductsSurviveCodableRoundTrip() throws {
        let original = price(single: 5.36, daily: 17.5, monthly: 211.05)
        let decoded = try JSONDecoder().decode(PriceDTO.self, from: JSONEncoder().encode(original))
        let quotes = try #require(MOTFareMapper.quotes(from: [decoded], languageCode: "en"))
        #expect(quotes.map(\.id) == ["mot:fare:1:single", "mot:fare:1:daily", "mot:fare:1:monthly"])
        #expect(quotes.map(\.amount) == [
            Decimal(string: "5.36", locale: decimalLocale)!, Decimal(string: "17.5", locale: decimalLocale)!, Decimal(string: "211.05", locale: decimalLocale)!
        ])
        #expect(quotes.allSatisfy { $0.currencyCode == "ILS" && $0.riderCategoryName == "Regular" })
        #expect(quotes.allSatisfy { !$0.productName.isEmpty })
        #expect(Set(quotes.map(\.productName)).count == 3)
        let roundTrip = try JSONDecoder().decode([FareQuote].self, from: JSONEncoder().encode(quotes))
        #expect(roundTrip == quotes)
    }

    @Test
    func explicitZeroIsPreservedForEveryProduct() throws {
        let quotes = try #require(MOTFareMapper.quotes(from: [
            price(single: 0, daily: 0, monthly: 0)
        ]))
        #expect(quotes.count == 3)
        #expect(quotes.allSatisfy { $0.amount == .zero && $0.currencyCode == "ILS" })
    }

    @Test
    func missingProductsAreNotInvented() throws {
        let quotes = try #require(MOTFareMapper.quotes(from: [price(daily: 17.5)]))
        #expect(quotes.map(\.id) == ["mot:fare:1:daily"])
        #expect(quotes[0].amount == Decimal(string: "17.5", locale: decimalLocale))
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity, -0.01,
                      Double.greatestFiniteMagnitude, Double.leastNonzeroMagnitude])
    func invalidOrUnrepresentableAmountsCannotBecomeFree(_ amount: Double) {
        #expect(MOTFareMapper.quotes(from: [
            price(single: amount, daily: amount, monthly: amount)
        ]) == nil)
    }

    @Test
    func invalidProductsDoNotReplaceAnotherExplicitZeroPrice() throws {
        let quotes = try #require(MOTFareMapper.quotes(from: [
            price(single: -1, daily: 0, monthly: .infinity)
        ]))
        #expect(quotes.map(\.id) == ["mot:fare:1:daily"])
        #expect(quotes[0].amount == .zero)
    }

    @Test
    func missingProfileIDOrNameCannotBecomeAnAnonymousQuote() {
        let rows = [
            price(profileID: nil, single: 8),
            price(names: nil, single: 8),
            price(names: MultiLanguageDTO(he: " \n", en: "\t", ar: ""), single: 8)
        ]
        #expect(MOTFareMapper.quotes(from: rows, languageCode: "en") == nil)
        // An unsupported language falls back only to Hebrew, as the website does.
        #expect(MOTFareMapper.quotes(from: [
            price(names: MultiLanguageDTO(en: "English only"), single: 8)
        ], languageCode: "fr") == nil)
    }

    @Test(arguments: ["he", "en-US", "ar", "fr"])
    func profileNamesFollowTheRequestedLanguageThenHebrew(_ language: String) throws {
        let names = MultiLanguageDTO(he: "שם עברי", en: "Original English", ar: "اسم أصلي")
        let expected = ["he": "שם עברי", "en-US": "Original English", "ar": "اسم أصلي", "fr": "שם עברי"]
        let quote = try #require(MOTFareMapper.quotes(from: [
            price(names: names, single: 8)
        ], languageCode: language)?.first)
        #expect(quote.riderCategoryName == expected[language])
    }

    @Test
    func blankTranslationFallsBackWithoutRewritingTheProviderName() throws {
        let name = "שם  מקורי"
        let quote = try #require(MOTFareMapper.quotes(from: [
            price(names: MultiLanguageDTO(he: name, en: " \n"), single: 8)
        ], languageCode: "en")?.first)
        #expect(quote.riderCategoryName == name)
    }

    @Test
    func profileOneIsFirstAndIdenticalDuplicatesPreserveOtherSourceOrder() throws {
        let rows = [
            price(profileID: 5),
            price(profileID: 3, single: 5),
            price(profileID: 1, single: 8),
            price(profileID: 9, single: 4),
            price(profileID: 5, single: 4),
            price(profileID: 3, single: 5)
        ]
        let quotes = try #require(MOTFareMapper.quotes(from: rows, languageCode: "en"))
        #expect(quotes.map(\.riderCategoryID) == ["1", "5", "3", "9"])
        #expect(Set(quotes.map(\.id)).count == quotes.count)
    }

    @Test(arguments: [false, true])
    func conflictingDuplicatePricesNeverChooseFirstOrLast(reverse: Bool) throws {
        var rows = [
            price(single: 8, daily: 17.5),
            price(single: 9, daily: 17.5, monthly: 315),
            price(single: 8),
            price(profileID: 2, single: 6)
        ]
        if reverse { rows.reverse() }
        let quotes = try #require(MOTFareMapper.quotes(from: rows, languageCode: "en"))
        #expect(quotes.map(\.id) == ["mot:fare:1:daily", "mot:fare:1:monthly", "mot:fare:2:single"])
        #expect(quotes.map(\.amount) == [Decimal(string: "17.5", locale: decimalLocale)!, Decimal(315), Decimal(6)])
    }

    @Test
    func conflictingProfileNamesCannotChooseAnArbitraryRiderLabel() throws {
        let quotes = try #require(MOTFareMapper.quotes(from: [
            price(names: MultiLanguageDTO(he: "שם ראשון"), single: 8),
            price(names: MultiLanguageDTO(he: "שם אחר"), daily: 17.5),
            price(profileID: 2, names: MultiLanguageDTO(he: "פרופיל אחר"), single: 6)
        ], languageCode: "he"))
        #expect(quotes.map(\.id) == ["mot:fare:2:single"])
        #expect(quotes[0].riderCategoryName == "פרופיל אחר")
    }

    @Test
    func historicalFixturePreservesNineteenProfilesAndTheirProducts() throws {
        // This is a preserved provider response, not a current tariff or eligibility assertion.
        let response = try MOTTestFixtures.decode(
            fixture: "ministry_getroutes_live.json", as: RouteResponseDTOListServiceResponse.self
        )
        let prices = try #require(response.data?.first?.travelSummary?.price)
        #expect(prices.count == 19)
        let quotes = try #require(MOTFareMapper.quotes(from: prices, languageCode: "he"))
        #expect(quotes.count == 57)
        #expect(Set(quotes.map(\.riderCategoryID)).count == 19)
        #expect(quotes.filter { $0.id.hasSuffix(":single") }.map(\.riderCategoryID) == [
            "1", "5", "26", "24", "20", "27", "30", "18", "15", "9",
            "13", "3", "11", "28", "19", "16", "17", "25", "29"
        ])
        #expect(quotes.first?.riderCategoryName == "רגיל")
        #expect(quotes.first?.amount == Decimal(8))
        #expect(quotes.first { $0.id == "mot:fare:13:single" }?.amount == Decimal(string: "5.36", locale: decimalLocale))
        #expect(quotes.filter { $0.riderCategoryID == "26" }.allSatisfy { $0.amount == .zero })
    }

    @Test(arguments: [false, true])
    func itineraryUsesOnlyRoutePricesWithoutSummingSections(includeRoutePrice: Bool) throws {
        let itinerary = try itineraryFixture(includeRoutePrice: includeRoutePrice)
        if includeRoutePrice {
            let quotes = try #require(itinerary.fareQuotes)
            #expect(quotes.map(\.id) == ["mot:fare:1:single"])
            #expect(quotes[0].amount == Decimal(string: "5.36", locale: decimalLocale))
        } else {
            #expect(itinerary.fareQuotes == nil)
        }
    }

    @Test
    func anItineraryEncodedWithoutFaresRemainsDecodable() throws {
        let itinerary = try itineraryFixture(includeRoutePrice: true)
        let data = try JSONEncoder().encode(itinerary)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "fareQuotes")
        let legacy = try JSONDecoder().decode(
            Itinerary.self, from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(legacy.fareQuotes == nil)
        #expect(legacy.legs == itinerary.legs)
        #expect(legacy.duration == itinerary.duration)
    }

    @Test
    func stableQuoteIDsDoNotDependOnProfileLanguage() throws {
        let rows = [price(single: 8, daily: 17.5)]
        let english = try #require(MOTFareMapper.quotes(from: rows, languageCode: "en"))
        let hebrew = try #require(MOTFareMapper.quotes(from: rows, languageCode: "he"))
        #expect(english.map(\.id) == hebrew.map(\.id))
        #expect(english.map(\.amount) == hebrew.map(\.amount))
        #expect(english.first?.riderCategoryName != hebrew.first?.riderCategoryName)
    }

    private func itineraryFixture(includeRoutePrice: Bool) throws -> Itinerary {
        let data = MOTTestFixtures.loadData(named: "route_planning_success_fixture.json")
        let envelope = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let routes = try #require(envelope["data"] as? [[String: Any]])
        var route = try #require(routes.first)
        var summary = route["travelSummary"] as? [String: Any] ?? [:]
        if includeRoutePrice {
            summary["price"] = [
                ["profileId": 1, "profileName": ["he": "רגיל"], "singleRidePrice": 5.36]
            ]
        } else {
            summary.removeValue(forKey: "price")
        }
        route["travelSummary"] = summary
        var sections = try #require(route["sections"] as? [[String: Any]])
        for index in sections.indices {
            var sectionSummary = sections[index]["travelSummary"] as? [String: Any] ?? [:]
            sectionSummary["price"] = [
                ["profileId": 1, "profileName": ["he": "רגיל"], "singleRidePrice": 999]
            ]
            sections[index]["travelSummary"] = sectionSummary
        }
        route["sections"] = sections
        let dto = try JSONDecoder().decode(
            RouteResponseDTO.self, from: JSONSerialization.data(withJSONObject: route)
        )
        return try #require(MOTItineraryMapper.mapItinerary(
            from: dto,
            fallbackOrigin: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.21),
            fallbackDest: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.22)
        ))
    }
}
#endif
