//
//  MOTServiceAlertMapperTests.swift
//  IsraelMOTTests
//

import Foundation
import Testing
import CoreLocation
@testable import OBAKit
@testable import OBAKitCore
#if canImport(OTPKit)
import OTPKit
#endif

@Suite(.serialized)
@MainActor
struct MOTServiceAlertMapperTests {
    private func message(
        id: String? = "qa-message",
        title: String? = "הודעת מקור",
        body: String? = "תוכן ההודעה המקורי",
        from: String? = nil,
        until: String? = nil
    ) -> MOTSpecialMessageDTO {
        MOTSpecialMessageDTO(
            messageId: id,
            fromDate: from,
            toDate: until,
            header: title.map { MOTSpecialMessageTextDTO(hebrew: $0) },
            desc: body.map { MOTSpecialMessageTextDTO(hebrew: $0) }
        )
    }

    private func snapshot(_ messages: [MOTSpecialMessageDTO]?) -> MOTServiceAlertSnapshot {
        MOTServiceAlertSnapshot(collections: [MOTServiceAlertCollection(messages: messages)])
    }

    @Test(arguments: [
        #"{"stopcode":5997,"stopid":5997,"lat":31.7,"lng":35.2,"routesInStop":[]}"#,
        #"{"stopcode":5997,"stopid":5997,"lat":31.7,"lng":35.2,"routesInStop":[],"specialMessages":null}"#
    ])
    func omittedAndNullCollectionsRemainUnknown(_ json: String) throws {
        let dto = try JSONDecoder().decode(StopFullDataResponseDTO.self, from: Data(json.utf8))
        #expect(dto.specialMessagesState == .missing)
        let payload = MOTServiceAlertMapper.map(.stop(dto), languageCode: "he")
        #expect(payload.state == .missing)
        #expect(!payload.isComplete)
        #expect(payload.alerts.isEmpty)
    }


    @Test(arguments: ["42", #"{"unexpected":true}"#, #"[{"messageId":7}]"#])
    func malformedAlertBlockDoesNotDiscardValidStopData(_ block: String) throws {
        let prefix = #"{"stopcode":5997,"stopid":5997,"lat":31.7,"lng":35.2,"routesInStop":[{"routeId":33285,"routeName":"31","specialMessages":[{"messageId":"valid-route-message","header":{"hebrew":"הודעה תקינה"}}]}],"specialMessages":"#
        let dto = try JSONDecoder().decode(StopFullDataResponseDTO.self, from: Data((prefix + block + "}").utf8))
        #expect(dto.stopcode == 5997)
        #expect(dto.routesInStop?.first?.routeId == 33285)
        #expect(dto.specialMessagesState == .missing)
        let payload = MOTServiceAlertMapper.map(.stop(dto), languageCode: "he")
        #expect(payload.alerts.map(\.id) == ["mot:alert:valid-route-message"])
        #expect(payload.state == .supplied)
        #expect(!payload.isComplete)
    }

    @Test
    func malformedPlannerCollectionDoesNotTurnIntoAnEmptySuccess() throws {
        let json = #"{"routeMessages":"invalid","stopMessages":[{"messageId":"stop-message","header":{"hebrew":"הודעה"}}]}"#
        let dto = try JSONDecoder().decode(MOTPlannerSpecialMessagesDTO.self, from: Data(json.utf8))
        #expect(dto.routeMessagesState == .missing)
        #expect(dto.stopMessagesState == .supplied)
        let payload = MOTServiceAlertMapper.map(MOTServiceAlertSnapshot(collections: [
            MOTServiceAlertCollection(messages: dto.routeMessages),
            MOTServiceAlertCollection(messages: dto.stopMessages)
        ]), languageCode: "he")
        #expect(payload.alerts.map(\.id) == ["mot:alert:stop-message"])
        #expect(!payload.isComplete)
    }

    @Test
    func explicitEmptyRequiresEveryStopCollection() throws {
        let complete = StopFullDataResponseDTO(
            stopcode: 5997, stopid: 5997, lat: 31.7, lng: 35.2,
            routesInStop: [], specialMessages: []
        )
        let payload = MOTServiceAlertMapper.map(.stop(complete))
        #expect(payload.state == .explicitEmpty)
        #expect(payload.isComplete)

        let routeWithoutMessages = RouteInStopDTO(routeId: 33285, routeName: "31")
        let incomplete = StopFullDataResponseDTO(
            stopcode: 5997, stopid: 5997, lat: 31.7, lng: 35.2,
            routesInStop: [routeWithoutMessages], specialMessages: []
        )
        let missing = MOTServiceAlertMapper.map(.stop(incomplete))
        #expect(missing.state == .missing)
        #expect(!missing.isComplete)
    }

    @Test
    func suppliedMessagesRemainVisibleAlongsideMissingCollections() {
        let input = MOTServiceAlertSnapshot(collections: [
            MOTServiceAlertCollection(messages: [message()], routeIDs: [33285]),
            MOTServiceAlertCollection(messages: nil)
        ])
        let payload = MOTServiceAlertMapper.map(input, languageCode: "he")
        #expect(payload.state == .supplied)
        #expect(!payload.isComplete)
        #expect(payload.alerts.map(\.id) == ["mot:alert:qa-message"])
        #expect(payload.alerts.first?.message?.value == "תוכן ההודעה המקורי")
    }

    @Test
    func identicalDuplicatesRetainTheirKnownScopes() throws {
        let input = MOTServiceAlertSnapshot(collections: [
            MOTServiceAlertCollection(messages: [message()], routeIDs: [33285], stopCodes: [5997]),
            MOTServiceAlertCollection(messages: [message()], routeIDs: [33287], stopCodes: [5998])
        ])
        let payload = MOTServiceAlertMapper.map(input, languageCode: "he")
        let alert = try #require(payload.alerts.first)
        #expect(payload.isComplete)
        #expect(payload.alerts.count == 1)
        #expect(alert.routeIDs == [33285, 33287])
        #expect(alert.stopCodes == [5997, 5998])
    }

    @Test
    func conflictingDuplicateCannotBeRestoredByALaterCopy() {
        let input = snapshot([
            message(body: "ראשון"),
            message(body: "תוכן סותר"),
            message(body: "ראשון"),
            message(id: "uncontested", body: "נשמר")
        ])
        let payload = MOTServiceAlertMapper.map(input, languageCode: "he")
        #expect(payload.alerts.map(\.id) == ["mot:alert:uncontested"])
        #expect(payload.state == .supplied)
        #expect(!payload.isComplete)
    }

    @Test
    func invalidRecordsDoNotBecomeSuccessfulEmpty() {
        let invalid = [
            message(id: nil),
            message(id: " \n "),
            message(id: "no-content", title: " ", body: nil)
        ]
        let payload = MOTServiceAlertMapper.map(snapshot(invalid), languageCode: "he")
        #expect(payload.state == .missing)
        #expect(!payload.isComplete)
        #expect(payload.alerts.isEmpty)
    }

    @Test
    func originalLanguageAndHebrewFallbackArePreserved() throws {
        let dto = MOTSpecialMessageDTO(
            messageId: "languages",
            header: MOTSpecialMessageTextDTO(hebrew: "עברית", english: "English", arabic: "العربية"),
            desc: MOTSpecialMessageTextDTO(hebrew: "תוכן עברי", english: "   ")
        )
        let english = try #require(MOTServiceAlertMapper.map(snapshot([dto]), languageCode: "en-US").alerts.first)
        #expect(english.title?.value == "English")
        #expect(english.title?.language == "en")
        #expect(english.message?.value == "תוכן עברי")
        #expect(english.message?.language == "he")
        let arabic = try #require(MOTServiceAlertMapper.map(snapshot([dto]), languageCode: "ar").alerts.first)
        #expect(arabic.title?.value == "العربية")
        let fallback = try #require(MOTServiceAlertMapper.map(snapshot([dto]), languageCode: "fr").alerts.first)
        #expect(fallback.title?.value == "עברית")
    }

    @Test
    func onlyTwoValidOrderedBoundsCreateAWindow() throws {
        let valid = message(from: "2026-10-15T00:00:00Z", until: "2026-10-16T05:00:00Z")
        let alert = try #require(MOTServiceAlertMapper.map(snapshot([valid])).alerts.first)
        #expect(alert.validFrom == ISO8601DateFormatter().date(from: "2026-10-15T00:00:00Z"))
        #expect(alert.validUntil == ISO8601DateFormatter().date(from: "2026-10-16T05:00:00Z"))

        let invalid: [(String?, String?)] = [
            (nil, "2026-10-16T05:00:00Z"),
            ("2026-10-15T00:00:00Z", nil),
            ("2026-10-16T05:00:00Z", "2026-10-15T00:00:00Z"),
            ("00:00:00", "05:00:00"),
            ("invalid", "2026-10-16T05:00:00Z")
        ]
        for bounds in invalid {
            let candidate = try #require(MOTServiceAlertMapper.map(snapshot([
                message(from: bounds.0, until: bounds.1)
            ])).alerts.first)
            #expect(candidate.validFrom == nil)
            #expect(candidate.validUntil == nil)
        }
    }

    @Test
    func historicalSchedulerFixturesExposeTheirOriginalAlert() throws {
        // These preserved October responses are contract fixtures, not live alert assertions.
        let routeResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_fulldata.json", as: RouteFullDataResponseDTOServiceResponse.self
        )
        let stopResponse = try MOTTestFixtures.decode(
            fixture: "stop_5997_fulldata.json", as: StopFullDataResponseDTOServiceResponse.self
        )
        let route = try #require(routeResponse.data)
        let stop = try #require(stopResponse.data)
        let routePayload = MOTServiceAlertMapper.map(.route(route), languageCode: "he")
        let stopPayload = MOTServiceAlertMapper.map(.stop(stop), languageCode: "he")
        #expect(routePayload.alerts.map(\.id) == ["mot:alert:14550568170"])
        #expect(stopPayload.alerts.map(\.id) == ["mot:alert:14550568170"])
        #expect(routePayload.isComplete)
        #expect(stopPayload.isComplete)
        #expect(routePayload.alerts.first?.title?.value == route.specialMessages?.first?.header?.hebrew)
        #expect(stopPayload.alerts.first?.message?.value == route.specialMessages?.first?.desc?.hebrew)
    }

    @Test
    func bridgeResolvesStopAndRouteAlertsWithoutInventedMetadata() throws {
        let response = try MOTTestFixtures.decode(
            fixture: "stop_5997_fulldata.json", as: StopFullDataResponseDTOServiceResponse.self
        )
        let dto = try #require(response.data)
        let stop = MOTStopMapper.map(from: dto)
        let stopEnvelope = OBACompatibilityBridge.stopArrivalsResponse(
            stop: stop, arrivals: [], serviceAlerts: .stop(dto)
        )
        let decoded: StopArrivals = try decodeEntry(stopEnvelope)
        let alert = try #require(decoded.serviceAlerts.first)
        #expect(decoded.serviceAlertsStatus == ServiceAlertDataStatus(state: .supplied, isComplete: true))
        #expect(alert.id == "mot:alert:14550568170")
        #expect(alert.createdAt == nil)
        #expect(alert.publicationWindows == nil)
        #expect(alert.severity == nil)
        #expect(alert.affectedRoutes.contains { $0.id == "mot:route:33285" })
        #expect(alert.affectedStops.contains { $0.code == "5997" })
        #expect(alert.affectedStops.count == 1, "A canonical alias must not duplicate the requested stop")
        #expect(alert.activeWindows.count == 1)

        let routeResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_fulldata.json", as: RouteFullDataResponseDTOServiceResponse.self
        )
        let routeDTO = try #require(routeResponse.data)
        let route = MOTRouteMapper.map(routeDTO: routeDTO, stopsDTO: nil)
        let routeEnvelope = OBACompatibilityBridge.stopsForRouteResponse(
            route: route, serviceAlerts: .route(routeDTO)
        )
        let routeResult: StopsForRoute = try decodeEntry(routeEnvelope)
        #expect(routeResult.serviceAlerts.map(\.id) == ["mot:alert:14550568170"])
        #expect(routeResult.serviceAlertsStatus?.isComplete == true)
        #expect(routeResult.serviceAlerts.first?.affectedRoutes.first?.id == routeResult.route.id)
    }

    @Test
    func bridgeUnknownAndExplicitEmptyHaveDifferentStatus() throws {
        let dto = StopFullDataResponseDTO(
            stopcode: 5997, stopid: 5997, lat: 31.7, lng: 35.2, routesInStop: []
        )
        let stop = MOTStopMapper.map(from: dto)
        let missing: StopArrivals = try decodeEntry(OBACompatibilityBridge.stopArrivalsResponse(
            stop: stop, arrivals: [], serviceAlerts: .missing
        ))
        let empty: StopArrivals = try decodeEntry(OBACompatibilityBridge.stopArrivalsResponse(
            stop: stop, arrivals: [], serviceAlerts: snapshot([])
        ))
        #expect(missing.serviceAlertsStatus == ServiceAlertDataStatus(state: .missing, isComplete: false))
        #expect(empty.serviceAlertsStatus == ServiceAlertDataStatus(state: .explicitEmpty, isComplete: true))
        #expect(missing.serviceAlerts.isEmpty && empty.serviceAlerts.isEmpty)
    }

    @Test
    func alertSnapshotSurvivesAnArrivalsCacheHit() async throws {
        let cache = MOTCache()
        let stopCode = MOTStopCode(rawValue: 5997)
        await cache.setArrivals([], stopCode: stopCode, ttl: 30, serviceAlerts: snapshot([message()]))
        let cachedValue = await cache.getArrivalsAndServiceAlerts(stopCode: stopCode)
        let cached = try #require(cachedValue)
        #expect(cached.arrivals.isEmpty)
        #expect(MOTServiceAlertMapper.map(cached.serviceAlerts, languageCode: "he").alerts.map(\.id) == ["mot:alert:qa-message"])
        await cache.clearAll()
        let cleared = await cache.getArrivalsAndServiceAlerts(stopCode: stopCode)
        #expect(cleared == nil)
    }

    #if canImport(OTPKit)
    @Test
    func historicalPlannerAggregateDoesNotBorrowMissingSectionMessages() throws {
        let response = try MOTTestFixtures.decode(
            fixture: "ministry_getroutes_live.json", as: RouteResponseDTOListServiceResponse.self
        )
        let routes = try #require(response.data)
        #expect(routes.count == 6)
        let sections: [SectionDTO] = routes.flatMap(\.sections)
        let sectionsWithoutMessages: [SectionDTO] = sections.filter { $0.specialMessages == nil }
        #expect(sectionsWithoutMessages.count == 14)
        for route in routes {
            let alerts = MOTServiceAlertMapper.plannerAlerts(from: route, languageCode: "he")
            #expect(alerts.isComplete)
            #expect(alerts.alerts.isEmpty)
        }
    }

    @Test(arguments: [false, true])
    func itineraryUsesTheRouteAggregateWithoutBorrowingSectionAlerts(supplyRoute: Bool) throws {
        let data = MOTTestFixtures.loadData(named: "route_planning_success_fixture.json")
        let envelope = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let routes = try #require(envelope["data"] as? [[String: Any]])
        var route = try #require(routes.first)
        let original: [String: Any] = [
            "messageId": "route-only",
            "header": ["hebrew": "התראת מסלול"],
            "desc": ["hebrew": "תוכן מקורי"]
        ]
        if supplyRoute {
            route["specialMessages"] = ["routeMessages": [original], "stopMessages": []]
        } else {
            route["specialMessages"] = NSNull()
        }
        var sections = try #require(route["sections"] as? [[String: Any]])
        for index in sections.indices {
            sections[index]["specialMessages"] = [
                "routeMessages": [["messageId": "section-only", "header": ["hebrew": "מקטע"]]],
                "stopMessages": []
            ]
        }
        route["sections"] = sections
        let dto = try JSONDecoder().decode(RouteResponseDTO.self, from: JSONSerialization.data(withJSONObject: route))
        let itinerary = try #require(MOTItineraryMapper.mapItinerary(
            from: dto,
            fallbackOrigin: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.21),
            fallbackDest: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.22)
        ))
        let alerts = try #require(itinerary.serviceAlerts)
        #expect(alerts.isComplete == supplyRoute)
        #expect(alerts.alerts.map(\.id) == (supplyRoute ? ["mot:alert:route-only"] : []))
    }
    #endif

    private func decodeEntry<T: Decodable & HasReferences>(_ envelope: [String: Any]) throws -> T {
        let data = try #require(envelope["data"] as? [String: Any])
        let referencesJSON = try #require(data["references"] as? [String: Any])
        let entryJSON = try #require(data["entry"] as? [String: Any])
        let decoder = JSONDecoder.RESTDecoder(regionIdentifier: 972)
        let references = try decoder.decode(References.self, from: JSONSerialization.data(withJSONObject: referencesJSON))
        let entry = try decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: entryJSON))
        entry.loadReferences(references, regionIdentifier: 972)
        return entry
    }
}
