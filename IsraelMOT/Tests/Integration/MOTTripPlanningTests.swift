//
//  MOTTripPlanningTests.swift
//  IsraelMOTTests
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation
import Testing
import CoreLocation
@testable import OBAKit
@testable import OBAKitCore
#if canImport(OTPKit)
@testable import OTPKit
#endif

#if canImport(OTPKit)
/// All planner acceptance requests are intercepted locally. Each host selects an
/// immutable reply, so the tests need neither shared mutable handlers nor MOT.
private nonisolated final class MOTPlannerAcceptanceProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static let validResponse = #"""
    {"success":true,"data":[{"routeId":"fixture-planner-route","sections":[
      {"type":"bus","departure":{"time":"2026-12-15T16:10:00","place":{"name":"מוצא","location":{"lat":31.79,"lng":35.21}}},
       "arrival":{"time":"2026-12-15T16:20:00","place":{"name":"יעד","location":{"lat":31.78,"lng":35.22}}},
       "transport":{"mode":"bus","shortName":"31","routeId":33287},
       "travelSummary":{"duration":600,"length":1500}}
    ]}]}
    """#

    override func startLoading() {
        guard let url = request.url,
              let host = url.host,
              host.hasSuffix(".planner-fixture.invalid"),
              request.httpMethod == "POST",
              url.path == "/he/RoutePlanning/GetRoutes" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let scenario = String(host.dropLast(".planner-fixture.invalid".count))
        if scenario == "cancelled" {
            client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            return
        }

        let body: String
        switch scenario {
        case "must-not-send":
            Issue.record("An unsupported planner request reached the HTTP transport")
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        case "time-contract":
            guard let encoded = request.value(forHTTPHeaderField: "X-MOT-Expected-Time"),
                  let expectedData = Data(base64Encoded: encoded),
                  let expected = try? JSONSerialization.jsonObject(with: expectedData) as? [String: Any],
                  let payload = requestJSON(),
                  let route = payload["route"] as? [String: Any],
                  let options = route["options"] as? [String: Any],
                  let returned = payload["returnedRouteOptions"] as? [String: Any],
                  let arriveBy = expected["arriveBy"] as? Bool,
                  options[arriveBy ? "arrivalTime" : "departureTime"] as? String == expected["time"] as? String,
                  options[arriveBy ? "departureTime" : "arrivalTime"] is NSNull,
                  returned["isFutureSearch"] as? Bool == expected["isFutureSearch"] as? Bool else {
                send(#"{"success":false,"message":"Planner time POST differs from fixture contract","data":[]}"#, url: url)
                return
            }
            body = Self.validResponse
        case "options":
            guard let encoded = request.value(forHTTPHeaderField: "X-MOT-Expected-Options"),
                  let expectedData = Data(base64Encoded: encoded),
                  let expected = try? JSONSerialization.jsonObject(with: expectedData) as? [String: Any],
                  let actual = requestOptions(),
                  let actualData = try? JSONSerialization.data(
                    withJSONObject: actual.filter { expected[$0.key] != nil }, options: [.sortedKeys]),
                  let normalizedExpected = try? JSONSerialization.data(withJSONObject: expected, options: [.sortedKeys]),
                  actualData == normalizedExpected else {
                send(#"{"success":false,"message":"Planner options POST differs from fixture contract","data":[]}"#, url: url)
                return
            }
            body = Self.validResponse
        case "supported-transit":
            // Verify the existing MOT transit request contract remains intact.
            guard let options = requestOptions(),
                  options["transportations"] as? [String] == ["bus", "privateBus", "lightRail", "regionalTrain"],
                  options["changes"] as? Bool == true,
                  options["maxWalkTime"] as? Int == 120 else {
                send(#"{"success":false,"message":"Transit request options changed","data":[]}"#, url: url)
                return
            }
            body = Self.validResponse
        case "service-false":
            body = #"{"success":false,"message":"planner fixture service failure","data":[]}"#
        case "missing-data":
            body = #"{"success":true}"#
        case "null-data":
            body = #"{"success":true,"data":null}"#
        case "empty":
            body = #"{"success":true,"data":[]}"#
        case "empty-sections":
            body = #"{"success":true,"data":[{"routeId":"incomplete","sections":[]}]}"#
        case "missing-times":
            body = #"{"success":true,"data":[{"routeId":"incomplete","sections":[{"type":"bus","departure":{},"arrival":{}}]}]}"#
        case "recovery":
            let options = requestOptions()
            body = options?["isAccessible"] as? Bool == true
                ? Self.validResponse
                : #"{"success":false,"message":"planner fixture service failure","data":[]}"#
        default:
            // Inspect the actual HTTP body produced by fetchPlan. A date-only
            // formatter or swapped ArriveBy/DepartAt field fails this reply.
            let expectedInstants = [
                "winter": "2027-01-15T14:10:20.000Z",
                "summer": "2027-07-15T13:10:20.000Z",
                "spring-before": "2026-03-26T14:10:20.000Z",
                "spring-after": "2026-03-27T13:10:20.000Z",
                "autumn-before": "2026-10-24T13:10:20.000Z",
                "autumn-after": "2026-10-25T14:10:20.000Z"
            ]
            let arriveBy = scenario.hasSuffix("-arrive")
            let suffix = arriveBy ? "-arrive" : "-depart"
            let season = String(scenario.dropLast(suffix.count))
            guard let expectedInstant = expectedInstants[season], let options = requestOptions(),
                  options[arriveBy ? "arrivalTime" : "departureTime"] as? String == expectedInstant,
                  options[arriveBy ? "departureTime" : "arrivalTime"] is NSNull else {
                send(#"{"success":false,"message":"Incorrect selected date/time in actual POST payload","data":[]}"#, url: url)
                return
            }
            body = Self.validResponse
        }
        send(body, url: url)
    }

    private func requestJSON() -> [String: Any]? {
        let data: Data
        if let body = request.httpBody {
            data = body
        } else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var bytes = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count >= 0 else { return nil }
                if count == 0 { break }
                bytes.append(buffer, count: count)
            }
            data = bytes
        } else {
            return nil
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func requestOptions() -> [String: Any]? {
        guard let route = requestJSON()?["route"] as? [String: Any] else { return nil }
        return route["options"] as? [String: Any]
    }

    private func send(_ body: String, url: URL) {
        guard let response = HTTPURLResponse(
            url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private actor MOTPlannerOptionsSnapshotProbe {
    private(set) var reads = 0

    func snapshot() -> MOTPlannerOptions {
        reads += 1
        return MOTPlannerOptions(
            allowsTransfers: false, maxWalkMinutes: 15, maxTravelMinutes: 90,
            sortOrder: .leastWalkingTime, selectedTransportations: [.train]
        )
    }
}

#endif

@Suite(.serialized)
struct MOTTripPlanningTests {

    #if canImport(OTPKit)
    @Test
    func testMapItineraryFromFixture() throws {
        let response = try MOTTestFixtures.decode(
            fixture: "route_planning_success_fixture.json",
            as: RouteResponseDTOListServiceResponse.self
        )

        let origin = CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465)
        let destination = CLLocationCoordinate2D(latitude: 31.77800, longitude: 35.21000)

        let otpResponse = MOTItineraryMapper.map(
            from: response,
            requestOrigin: origin,
            requestDest: destination
        )

        #expect(otpResponse.plan != nil)
        guard let itineraries = otpResponse.plan?.itineraries else {
            Issue.record("Expected itineraries in plan")
            return
        }

        #expect(!itineraries.isEmpty)
        let firstItinerary = itineraries[0]
        #expect(!firstItinerary.legs.isEmpty)

        // Validate first leg
        let leg = firstItinerary.legs[0]
        #expect(leg.from != nil)
        #expect(leg.to != nil)
        #expect(leg.duration > 0)
    }

    @Test
    func testMapLiveScriptableGetRoutesFixture() throws {
        let response = try MOTTestFixtures.decode(
            fixture: "ministry_getroutes_live.json",
            as: RouteResponseDTOListServiceResponse.self
        )

        #expect(response.success == true)
        guard let routes = response.data else {
            Issue.record("Expected routes in data")
            return
        }

        #expect(routes.count == 6)

        let allSections = routes.flatMap { $0.sections }
        #expect(allSections.count == 24)

        let pedestrianSections = allSections.filter { MOTSectionModeMapper.isWalkSection($0) }
        #expect(pedestrianSections.count == 14)

        let transitSections = allSections.filter { !MOTSectionModeMapper.isWalkSection($0) }
        #expect(transitSections.count == 10)

        let totalActions = allSections.compactMap { $0.actions }.flatMap { $0 }.count
        #expect(totalActions == 87)

        var totalVertices = 0
        for section in allSections {
            if let poly = section.polyline {
                let coords = (try? HEREFlexiblePolylineDecoder.decode(poly)) ?? []
                totalVertices += coords.count
            }
        }
        #expect(totalVertices == 1724)

        let nextStopsRealTimeFlags = allSections.compactMap { $0.departure?.nextStopsTimes }.flatMap { $0 }.compactMap { $0.isRealTime }
        #expect(!nextStopsRealTimeFlags.isEmpty)
        for flag in nextStopsRealTimeFlags {
            #expect(flag == false)
        }

        let origin = CLLocationCoordinate2D(latitude: 31.815188, longitude: 35.203022)
        let destination = CLLocationCoordinate2D(latitude: 31.787547, longitude: 35.202639)

        let otpResponse = MOTItineraryMapper.map(
            from: response,
            requestOrigin: origin,
            requestDest: destination
        )

        #expect(otpResponse.plan != nil)
        guard let itineraries = otpResponse.plan?.itineraries else {
            Issue.record("Expected itineraries in plan")
            return
        }

        #expect(itineraries.count == 6)

        // Route 1 (index 0): direct line 71 -> 0 transfers
        let directItinerary = itineraries[0]
        #expect(directItinerary.transfers == 0)
        #expect(directItinerary.legs.count == 3) // walk -> transit -> walk
        #expect(directItinerary.legs[0].mode == "WALK")
        #expect(directItinerary.legs[0].transitLeg == false)
        #expect(directItinerary.legs[1].mode == "BUS")
        #expect(directItinerary.legs[1].transitLeg == true)
        #expect(directItinerary.legs[2].mode == "WALK")
        #expect(directItinerary.legs[0].steps?.count == 9)

        // Route 3 (index 2): multi-leg transit 31 -> 78 -> 34 -> 2 transfers
        let multiTransferItinerary = itineraries[2]
        #expect(multiTransferItinerary.transfers == 2)
        #expect(multiTransferItinerary.legs.count == 6)
    }
    #endif

    @Test
    func testWafBlockedErrorFormatting() {
        let supportID = "12345-67890-abcdef"
        let error = MOTTripPlanningError.wafBlocked(supportID: supportID)

        let desc = error.errorDescription ?? ""
        #expect(desc.contains(supportID))
        #expect(desc.contains("חומת אש F5"))
    }

    @Test
    func testNoRoutesFoundErrorFormatting() {
        let error = MOTTripPlanningError.noRoutesFound
        let desc = error.errorDescription ?? ""
        #expect(desc.contains("לא נמצאו מסלולים"))
    }

    @Test
    func testServerErrorFormatting() {
        let error = MOTTripPlanningError.serverError("HTTP 503 Service Unavailable")
        let desc = error.errorDescription ?? ""
        #expect(desc.contains("503"))
    }

    @Test
    func testOpenAPIRequestPayloadSerialization() throws {
        let origin = AddressResponseDTO(
            coordinates: CoordinateDTO(lat: 31.78913, lng: 35.20465)
        )
        let destination = AddressResponseDTO(
            coordinates: CoordinateDTO(lat: 31.77800, lng: 35.21000)
        )
        let options = GetRoutesOptionsDTO(
            isAccessible: false,
            changes: true,
            departureTime: "2026-10-15T12:00:00Z"
        )
        let route = RequestedRouteDTO(
            origin: origin,
            destination: destination,
            options: options
        )
        let returnedOptions = ReturnedRouteOptionsDTO(
            language: "he",
            isFutureSearch: false
        )
        let requestDTO = GetRoutesRequestDTO(
            route: route,
            returnedRouteOptions: returnedOptions,
            userIp: nil
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(requestDTO)
        let jsonObject = try JSONSerialization.jsonObject(with: data)
        guard let json = jsonObject as? [String: Any],
              let routeDict = json["route"] as? [String: Any] else {
            Issue.record("Expected JSON dictionary")
            return
        }

        #expect(json["route"] != nil)
        #expect(json["returnedRouteOptions"] != nil)
        #expect(routeDict["origin"] != nil)
        #expect(routeDict["destination"] != nil)
        #expect(routeDict["options"] != nil)
    }

    @Test
    func testF5WafRejectionDetection() {
        let wafHtml = """
        <html><head><title>Request Rejected</title></head><body>
        The requested URL was rejected. Please consult with your administrator.<br><br>
        Your support ID is 18273645-9876-4321-abcd-ef0123456789<br><br>
        <a href='javascript:history.back();'>[Go Back]</a></body></html>
        """

        let supportID = "18273645-9876-4321-abcd-ef0123456789"
        #expect(wafHtml.contains("Your support ID is \(supportID)"))

        let error = MOTTripPlanningError.wafBlocked(supportID: supportID)
        #expect(error.errorDescription?.contains(supportID) == true)
        #expect(error.errorDescription?.contains("חומת אש F5") == true)
    }

    @Test
    func testTimezoneFormattingAsiaJerusalem() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Jerusalem")!

        var components = DateComponents()
        components.year = 2026
        components.month = 10
        components.day = 18
        components.hour = 16
        components.minute = 10
        components.second = 0

        guard let targetDate = cal.date(from: components) else {
            Issue.record("Failed to create target test date")
            return
        }

        let formatted = MOTTripPlanningAPIService.formatRequestDate(targetDate)
        // The selected Israel clock time must reach the planner as a UTC instant.
        #expect(formatted == "2026-10-18T13:10:00.000Z")
    }
    #if canImport(OTPKit)
    private func plannerFixture(
        _ scenario: String,
        optionsProvider: @escaping @Sendable () async -> MOTPlannerOptions = { .default },
        expectedOptionsJSON: String? = nil,
        now: Date = Date(),
        expectedTimeJSON: String? = nil
    ) -> MOTTripPlanningAPIService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTPlannerAcceptanceProtocol.self]
        var headers: [String: String] = [:]
        if let expectedOptionsJSON {
            headers["X-MOT-Expected-Options"] = Data(expectedOptionsJSON.utf8).base64EncodedString()
        }
        if let expectedTimeJSON {
            headers["X-MOT-Expected-Time"] = Data(expectedTimeJSON.utf8).base64EncodedString()
        }
        config.httpAdditionalHeaders = headers
        let client = MOTHTTPClient(
            session: URLSession(configuration: config),
            policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: 0)
        )
        return MOTTripPlanningAPIService(
            baseURL: URL(string: "https://\(scenario).planner-fixture.invalid/")!,
            client: client,
            now: { now },
            optionsProvider: optionsProvider
        )
    }

    private func plannerRequest(
        date: Date = Date(timeIntervalSince1970: 1_800_000_000),
        time: Date = Date(timeIntervalSince1970: 1_700_000_000),
        arriveBy: Bool = false,
        accessible: Bool = false,
        transportModes: [TransportMode] = [.transit, .walk],
        viaPoint: CLLocationCoordinate2D? = nil
    ) -> TripPlanRequest {
        TripPlanRequest(
            origin: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21),
            destination: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.22),
            date: date, time: time,
            transportModes: transportModes,
            wheelchairAccessible: accessible, arriveBy: arriveBy, viaPoint: viaPoint
        )
    }

    /// Expected wire values are independent of the production mapping.
    private func expectedPlannerOptions(
        sortBy: Int = 0, changes: Bool = true, walkingMinutes: Int = 120, travelMinutes: Int = 600,
        transportations: [String] = ["bus", "privateBus", "lightRail", "regionalTrain"],
        initialTransportations: [String] = ["bus", "carmelit", "lightRail", "publicTaxi", "rahbalit", "train"],
        accessible: Bool = false
    ) throws -> String {
        let values: [String: Any] = [
            "sortBy": sortBy, "changes": changes, "maxWalkTime": walkingMinutes,
            "maxTravelTime": travelMinutes, "transportations": transportations,
            "transportationsForInitialUse": initialTransportations, "isAccessible": accessible
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: values), as: UTF8.self)
    }

    @Test
    func testPlannerOptionsDefaultPOSTMatchesOfficialContract() async throws {
        let result = try await plannerFixture("options", expectedOptionsJSON: expectedPlannerOptions())
            .fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: [0, 1, 2, 3])
    func testPlannerSortOrderReachesPOST(_ expectedValue: Int) async throws {
        let orders: [MOTPlannerOptions.SortOrder] = [
            .frequencyAndTravelTime, .shortestTime, .leastWalkingTime, .fewestTransfers
        ]
        let options = MOTPlannerOptions(sortOrder: orders[expectedValue])
        let service = plannerFixture("options", optionsProvider: { options },
            expectedOptionsJSON: try expectedPlannerOptions(sortBy: expectedValue))
        let result = try await service.fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: [false, true])
    func testPlannerTransferChoiceReachesPOST(_ allowsTransfers: Bool) async throws {
        let options = MOTPlannerOptions(allowsTransfers: allowsTransfers)
        let service = plannerFixture("options", optionsProvider: { options },
            expectedOptionsJSON: try expectedPlannerOptions(changes: allowsTransfers))
        let result = try await service.fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: [0, 15, 120])
    func testPlannerWalkingMinutesAreNotDistanceOrSeconds(_ minutes: Int) async throws {
        let options = MOTPlannerOptions(maxWalkMinutes: minutes)
        let service = plannerFixture("options", optionsProvider: { options },
            expectedOptionsJSON: try expectedPlannerOptions(walkingMinutes: minutes))
        let result = try await service.fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: [0, 90, 600])
    func testPlannerTravelMinuteBoundsReachPOST(_ minutes: Int) async throws {
        let options = MOTPlannerOptions(maxTravelMinutes: minutes)
        let service = plannerFixture("options", optionsProvider: { options },
            expectedOptionsJSON: try expectedPlannerOptions(travelMinutes: minutes))
        let result = try await service.fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: ["bus", "train", "lightRail", "carmelit", "rahbalit", "publicTaxi", "mixed-rail"])
    func testPlannerTransportMappingReachesPOST(_ scenario: String) async throws {
        let selections: [MOTPlannerOptions.Transportation]
        let wire: [String]
        let original: [String]
        switch scenario {
        case "bus":
            selections = [.bus]
            wire = ["bus", "privateBus"]
            original = ["bus"]
        case "train":
            selections = [.train]
            wire = ["regionalTrain"]
            original = ["train"]
        case "lightRail":
            selections = [.lightRail]
            wire = ["lightRail"]
            original = ["lightRail"]
        case "carmelit":
            selections = [.carmelit]
            wire = ["lightRail"]
            original = ["carmelit"]
        case "rahbalit":
            selections = [.rahbalit]
            wire = ["lightRail"]
            original = ["rahbalit"]
        case "publicTaxi":
            selections = [.publicTaxi]
            wire = []
            original = ["publicTaxi"]
        default:
            selections = [.rahbalit, .carmelit, .lightRail, .train, .bus, .publicTaxi]
            wire = ["lightRail", "regionalTrain", "bus", "privateBus"]
            original = ["rahbalit", "carmelit", "lightRail", "train", "bus", "publicTaxi"]
        }
        let options = MOTPlannerOptions(selectedTransportations: selections)
        let service = plannerFixture("options", optionsProvider: { options },
            expectedOptionsJSON: try expectedPlannerOptions(
                transportations: wire, initialTransportations: original))
        let result = try await service.fetchPlan(plannerRequest())
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test(arguments: ["empty", "walk-negative", "walk-above", "travel-negative", "travel-above"])
    func testPlannerInvalidOptionsFailLocallyBeforePOST(_ scenario: String) async throws {
        let options: MOTPlannerOptions
        let expected: MOTPlannerOptions.ValidationError
        switch scenario {
        case "empty":
            options = MOTPlannerOptions(selectedTransportations: [])
            expected = .noTransportations
        case "walk-negative":
            options = MOTPlannerOptions(maxWalkMinutes: -1)
            expected = .invalidWalkMinutes(-1)
        case "walk-above":
            options = MOTPlannerOptions(maxWalkMinutes: 121)
            expected = .invalidWalkMinutes(121)
        case "travel-negative":
            options = MOTPlannerOptions(maxTravelMinutes: -1)
            expected = .invalidTravelMinutes(-1)
        default:
            options = MOTPlannerOptions(maxTravelMinutes: 601)
            expected = .invalidTravelMinutes(601)
        }
        do {
            _ = try await plannerFixture("must-not-send", optionsProvider: { options })
                .fetchPlan(plannerRequest())
            Issue.record("Invalid local options must not reach HTTP or become a successful plan")
        } catch let error as MOTPlannerOptions.ValidationError {
            #expect(error == expected)
            #expect(!error.localizedDescription.isEmpty)
        }
    }

    @Test
    func testPlannerReadsOneOptionsSnapshotPerRequest() async throws {
        let probe = MOTPlannerOptionsSnapshotProbe()
        let service = plannerFixture("options", optionsProvider: { await probe.snapshot() },
            expectedOptionsJSON: try expectedPlannerOptions(
                sortBy: 2, changes: false, walkingMinutes: 15, travelMinutes: 90,
                transportations: ["regionalTrain"], initialTransportations: ["train"], accessible: true))
        let result = try await service.fetchPlan(plannerRequest(accessible: true))
        #expect(result.plan?.itineraries.count == 1)
        let reads = await probe.reads
        #expect(reads == 1)
    }

    @Test
    func testPlannerOptionsCodablePreservesSelectedValues() throws {
        let options = MOTPlannerOptions(
            allowsTransfers: false, maxWalkMinutes: 15, maxTravelMinutes: 90,
            sortOrder: .leastWalkingTime, selectedTransportations: [.train, .publicTaxi]
        )
        let encoded = try JSONEncoder().encode(options)
        let decoded = try JSONDecoder().decode(MOTPlannerOptions.self, from: encoded)
        #expect(decoded == options)
        try decoded.validate()
        let json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(json["sortOrder"] as? Int == 2)
        #expect(json["selectedTransportations"] as? [String] == ["train", "publicTaxi"])
    }

    @Test(arguments: ["walk", "bike", "car", "bike-rental", "transit-bike-rental", "mixed-car", "empty"])
    func testPlannerRejectsUnsupportedModeBeforePOST(_ scenario: String) async throws {
        let modes: [TransportMode]
        switch scenario {
        case "walk": modes = [.walk]
        case "bike": modes = [.bike, .walk]
        case "car": modes = [.car]
        case "bike-rental": modes = [.bikeRental, .walk]
        case "transit-bike-rental": modes = [.transitBikeRental]
        case "mixed-car": modes = [.transit, .walk, .car]
        default: modes = []
        }

        do {
            _ = try await plannerFixture("must-not-send").fetchPlan(plannerRequest(transportModes: modes))
            Issue.record("An unsupported transport mode must not become a transit journey")
        } catch MOTTripPlanningError.unsupportedTravelMode(let description) {
            #expect(!description.isEmpty)
        }
    }

    @Test
    func testPlannerRejectsViaPointBeforePOST() async throws {
        do {
            _ = try await plannerFixture("must-not-send").fetchPlan(
                plannerRequest(viaPoint: CLLocationCoordinate2D(latitude: 31.785, longitude: 35.215))
            )
            Issue.record("An unsupported via point must not be silently dropped")
        } catch MOTTripPlanningError.unsupportedTravelMode(let description) {
            #expect(description.contains("נקודת ביניים"))
        }
    }

    @Test
    func testPlannerEnabledModesAndTransitOnlyReachPOST() async throws {
        let enabledModes = MOTTripPlanningAPIService.enabledTransportModes
        #expect(!enabledModes.isEmpty) // An empty picker must not make this a vacuous pass.
        let requests = enabledModes.map(\.apiModes) + [[TransportMode.transit]]
        for modes in requests {
            let response = try await plannerFixture("supported-transit").fetchPlan(
                plannerRequest(transportModes: modes)
            )
            #expect(response.plan?.itineraries.count == 1)
        }
    }

    @Test(arguments: ["service-false", "missing-data", "null-data", "empty-sections", "missing-times"])
    func testPlannerFailureOrIncompleteDataIsNotNoRoutes(_ scenario: String) async throws {
        do {
            _ = try await plannerFixture(scenario).fetchPlan(plannerRequest())
            Issue.record("Failed or incomplete planner data must not produce an empty successful plan")
        } catch MOTTripPlanningError.serverError(let message) {
            #expect(!message.isEmpty)
            if scenario == "service-false" {
                #expect(message.contains("planner fixture service failure"))
            } else {
                #expect(message.contains("GetRoutes"))
            }
        }
    }

    @Test
    func testPlannerGenuineEmptyResponseIsNoRoutes() async throws {
        do {
            _ = try await plannerFixture("empty").fetchPlan(plannerRequest())
            Issue.record("A successful empty routes array must be classified as no routes")
        } catch MOTTripPlanningError.noRoutesFound {
            // A genuine empty search is deliberately different from server failure.
        }
    }

    @Test
    func testPlannerFailureDoesNotPoisonNextSuccessfulRequest() async throws {
        let service = plannerFixture("recovery")
        do {
            _ = try await service.fetchPlan(plannerRequest())
            Issue.record("First fixture request must fail")
        } catch MOTTripPlanningError.serverError {
            // The same service and HTTP client are reused for the successful retry.
        }
        let result = try await service.fetchPlan(plannerRequest(accessible: true))
        #expect(result.plan?.itineraries.count == 1)
        #expect(result.plan?.itineraries.first?.legs.first?.route == "31")
    }

    @Test
    func testPlannerCancellationRemainsCancellation() async throws {
        do {
            _ = try await plannerFixture("cancelled").fetchPlan(plannerRequest())
            Issue.record("Cancellation must propagate through the planner")
        } catch is CancellationError {
            // A cancelled request must not be presented as a failed or empty search.
        }
    }

    @Test(arguments: [
        (0.0, false, false, "2030-12-12T08:00:00.000Z"),
        (600.0, false, false, "2030-12-12T08:10:00.000Z"),
        (3600.0, false, false, "2030-12-12T09:00:00.000Z"),
        (3601.0, false, true, "2030-12-12T09:00:01.000Z"),
        (-60.0, false, false, "2030-12-12T07:59:00.000Z"),
        (0.0, true, true, "2030-12-12T08:00:00.000Z"),
        (-60.0, true, true, "2030-12-12T07:59:00.000Z"),
        (600.125, false, false, "2030-12-12T08:10:00.125Z"),
        (3600.125, false, true, "2030-12-12T09:00:00.125Z")
    ])
    func testPlannerPOSTUsesUTCAndExactFutureSearchBoundary(
        _ delay: TimeInterval, _ arriveBy: Bool, _ expectedFuture: Bool, _ expectedTime: String
    ) async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2030-12-12T08:00:00Z"))
        let selected = now.addingTimeInterval(delay)
        let expected: [String: Any] = [
            "time": expectedTime, "arriveBy": arriveBy, "isFutureSearch": expectedFuture
        ]
        let json = try JSONSerialization.data(withJSONObject: expected)
        let result = try await plannerFixture(
            "time-contract", now: now, expectedTimeJSON: String(decoding: json, as: UTF8.self)
        ).fetchPlan(plannerRequest(date: selected, time: selected, arriveBy: arriveBy))
        #expect(result.plan?.itineraries.count == 1)
    }

    @Test
    func testPlannerPOSTUsesSelectedDayAndClockAcrossDST() async throws {
        let scenarios: [(String, String, String, Bool)] = [
            ("winter-depart", "2027-01-15T08:42:00Z", "2026-07-02T13:10:20Z", false),
            ("winter-arrive", "2027-01-15T08:42:00Z", "2026-07-02T13:10:20Z", true),
            ("summer-depart", "2027-07-15T08:42:00Z", "2026-12-02T14:10:20Z", false),
            ("summer-arrive", "2027-07-15T08:42:00Z", "2026-12-02T14:10:20Z", true),
            ("spring-before-depart", "2026-03-26T08:42:00Z", "2026-12-02T14:10:20Z", false),
            ("spring-after-depart", "2026-03-27T08:42:00Z", "2026-12-02T14:10:20Z", false),
            ("autumn-before-arrive", "2026-10-24T08:42:00Z", "2026-07-02T13:10:20Z", true),
            ("autumn-after-arrive", "2026-10-25T08:42:00Z", "2026-07-02T13:10:20Z", true)
        ]
        let parser = ISO8601DateFormatter()
        for (scenario, selectedDay, clockCarrier, arriveBy) in scenarios {
            let date = try #require(parser.date(from: selectedDay))
            let time = try #require(parser.date(from: clockCarrier))
            let result = try await plannerFixture(scenario).fetchPlan(
                plannerRequest(date: date, time: time, arriveBy: arriveBy)
            )
            #expect(result.plan?.itineraries.count == 1, "Actual POST body: \(scenario)")
        }
    }
    #endif

}
