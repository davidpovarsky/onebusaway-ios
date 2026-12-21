//
//  MOTCompatibilityDataLoaderTests.swift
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

private typealias URLDataLoader = OBAKitCore.URLDataLoader

private nonisolated final class TestMockDataLoader: NSObject, OBAKitCore.URLDataLoader, @unchecked Sendable {
    var handledRequests: [URLRequest] = []
    var responseData: Data = "{\"code\": 200, \"text\": \"OK\"}".data(using: .utf8)!

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        handledRequests.append(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (responseData, response)
    }
}

/// In-memory official-MOT reply, served through URLSession so this test
/// exercises the real OBA REST API -> MOT loader -> MOTHTTPClient -> MOT
/// JSON -> OBA model pipeline without relying on a live external server.
private nonisolated final class MOTRouteSearchStubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "api.bus.gov.il"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let isExpected = url.path.hasSuffix("/AutoComplete/SearchLines")
            && components?.queryItems?.contains(where: {
                $0.name == "searchTerm" && $0.value == "31"
            }) == true

        let body = isExpected
            ? #"{"data":[{"routeId":33287,"agencyId":16,"agencyName":"סופרבוס","routeName":"31","routeLongName":"מסוף גילה/המרגלית<->רמות","cityName":"ירושלים"}],"success":true,"message":""}"#
            : #"{"error":"Unexpected MOT endpoint"}"#
        let response = HTTPURLResponse(
            url: url,
            statusCode: isExpected ? 200 : 404,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// No network access: exercise the real stop-search adapter through URLSession
/// against distinct, deterministic service and HTTP response fixtures.
private nonisolated final class MOTStopSearchAcceptanceProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, url.host == "api.bus.gov.il" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first { $0.name == "searchTerm" }?.value ?? ""
        let status: Int
        let body: String
        if url.path.hasSuffix("/AutoComplete/SearchLocations") {
            switch query {
            case "ZZZTransitQAEmpty90876":
                status = 200; body = #"{"success":true,"data":[]}"#
            case "ZZZTransitQAMissing90876":
                status = 200; body = #"{"success":true,"data":null}"#
            case "ZZZTransitQAFalse90876":
                status = 200; body = #"{"success":false,"message":"fixture service error","data":[]}"#
            case "ZZZTransitQAMalformed90876":
                status = 200; body = "not JSON"
            case "ZZZTransitQAForbidden90876":
                status = 403; body = #"{"message":"Forbidden"}"#
            case "ZZZTransitQAUnavailable90876":
                status = 503; body = #"{"message":"Unavailable"}"#
            default:
                status = 400; body = #"{"message":"Unexpected fixture query"}"#
            }
        } else {
            // A numeric stop lookup outside the local catalogue must not
            // swallow a service outage and fall through to autocomplete.
            status = 503; body = #"{"message":"Unavailable"}"#
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Each ephemeral session selects its own reply through a header. There is no
/// process-global mutable handler and no live network in these acceptance cases.
private nonisolated final class MOTDetailAcceptanceProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "api.bus.gov.il" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        let scenario = request.value(forHTTPHeaderField: "X-MOT-Fixture") ?? ""
        let isTimes = url.path.hasSuffix("/Routes/GetNextStopTimesAndLocation")
        let isRouteStops = url.path.hasSuffix("/Routes/GetRouteStops")
        let variant: String
        if scenario.hasPrefix("times-") {
            variant = isTimes ? String(scenario.dropFirst("times-".count)) : ""
        } else if scenario.hasPrefix("routeStops-") {
            variant = isRouteStops ? String(scenario.dropFirst("routeStops-".count)) : ""
        } else {
            variant = scenario
        }

        switch variant {
        case "offline", "timeout", "cancelled":
            let code: URLError.Code = variant == "offline" ? .notConnectedToInternet
                : (variant == "timeout" ? .timedOut : .cancelled)
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        default: break
        }

        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        let stopCode = query?.first(where: { $0.name == "stopCode" })?.value.flatMap(Int.init) ?? 987654321
        let stop: [String: Any] = [
            "stopcode": stopCode, "stopid": 987654322, "lat": 31.8, "lng": 35.2,
            "name": ["he": "תחנת בדיקה"]
        ]
        let route: [String: Any] = [
            "routeId": 33285, "routeName": "31", "routeDesc": "15031-1-0",
            "agencyId": 16, "agencyName": "סופרבוס"
        ]
        let alert: [String: Any] = [
            "messageId": "fixture-alert",
            "header": ["hebrew": "הודעת שירות"],
            "desc": ["hebrew": "תוכן ההודעה המקורי"]
        ]
        let suppliesAlerts = ["alerts", "partialAlerts"].contains(variant)
        var data: Any
        if url.path.hasSuffix("/Stops/GetStopFullData") {
            var stopData = stop
            if variant == "alerts" { stopData["specialMessages"] = [] as [[String: Any]] }
            if variant != "missingRoutes" {
                var arrivalRoute = route
                if suppliesAlerts { arrivalRoute["specialMessages"] = [alert] }
                if variant == "missingDesc" { arrivalRoute.removeValue(forKey: "routeDesc") }
                stopData["routesInStop"] = variant == "noRoutes" ? [] : [arrivalRoute]
            }
            data = stopData
        } else if url.path.hasSuffix("/Routes/GetRouteFullData") {
            var routeData = route
            routeData["routeId"] = 987654321
            if suppliesAlerts { routeData["specialMessages"] = [alert] }
            if variant == "directStops" { routeData["stops"] = [stop] }
            if variant == "emptyStops" { routeData["stops"] = [] as [[String: Any]] }
            if variant == "shape" {
                routeData["polyline"] = GooglePolylineEncoder.encode([
                    CLLocationCoordinate2D(latitude: 31.8, longitude: 35.2),
                    CLLocationCoordinate2D(latitude: 31.81, longitude: 35.21)
                ])
            }
            data = routeData
        } else if isRouteStops {
            var routeData = route
            routeData["routeId"] = 987654321
            if variant != "missingStops" {
                routeData["stops"] = variant == "emptyStops" ? [] : [stop]
            }
            data = ["route": routeData]
        } else if isTimes {
            let time: [String: Any] = [
                "arrivalTime": variant == "invalidTime" ? "invalid timestamp" : "2030-12-12T10:00:00+02:00",
                "staticTripId": "12345", "isRealTime": false, "stopOrder": 1
            ]
            let times: [[String: Any]] = variant == "empty" ? [] : [time]
            switch variant {
            case "missingKey": data = [:] as [String: Any]
            case "nullStop": data = ["987654321": NSNull()]
            case "missingTimes": data = ["987654321": [:] as [String: Any]]
            default: data = ["987654321": ["stopTimes": times]]
            }
        } else if url.path.hasSuffix("/AutoComplete/SearchLines") {
            data = [] as [[String: Any]]
        } else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }

        var status = 200
        switch variant {
        case "notFound": status = 404
        case "forbidden": status = 403
        case "unavailable": status = 503
        case "rateLimited": status = 429
        default: break
        }
        // A complete direct stops array must avoid this secondary request.
        if isRouteStops && ["directStops", "emptyStops"].contains(scenario) { status = 503 }
        let payload: [String: Any] = [
            "success": variant != "false",
            "message": "fixture service error",
            "data": variant == "missing" ? NSNull() : data
        ]
        do {
            let bytes: Data
            if variant == "malformed" {
                bytes = Data("not JSON".utf8)
            } else {
                bytes = try JSONSerialization.data(withJSONObject: payload)
            }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json", "Retry-After": "3"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: bytes)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct MOTCompatibilityDataLoaderTests {

    private func detailFixture(
        endpoint: String, scenario: String, stopCode: Int = 987654321, cache: MOTCache = MOTCache(),
        throughRESTAPI: Bool = false
    ) async throws -> (Data, URLResponse) {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTDetailAcceptanceProtocol.self]
        config.httpAdditionalHeaders = ["X-MOT-Fixture": scenario]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = MOTHTTPClient(session: session,
            policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: 0))
        let loader = MOTCompatibilityDataLoader(client: client, fallbackLoader: TestMockDataLoader(), cache: cache)
        let path: String
        if endpoint == "routes-for-location" {
            path = "routes-for-location.json?query=31"
        } else {
            let id: String
            switch endpoint {
            case "route", "stops-for-route", "schedule-for-route": id = "mot:route:987654321"
            case "shape": id = "mot:shape:987654321"
            case "trip-details": id = "mot:trip:987654321_12345"
            default: id = "mot:stop:\(stopCode)"
            }
            path = "\(endpoint)/\(id).json?tripId=mot:trip:33285_12345&stopSequence=1"
        }
        let url = try #require(URL(string: "https://fixture.invalid/api/where/" + path))
        if throughRESTAPI {
            let configuration = APIServiceConfiguration(baseURL: url, uuid: "detail-fixture", regionIdentifier: 972)
            let appAPI = RESTAPIService(configuration, dataLoader: loader)
            return try await appAPI.getData(for: url)
        }
        return try await loader.data(for: URLRequest(url: url))
    }

    private func expectDetailFailure(
        endpoint: String, scenario: String, stopCode: Int = 987654321, throughRESTAPI: Bool = false
    ) async throws {
        let cache = MOTCache()
        let variant = scenario.split(separator: "-").last.map(String.init) ?? scenario
        do {
            _ = try await detailFixture(
                endpoint: endpoint, scenario: scenario, stopCode: stopCode, cache: cache, throughRESTAPI: throughRESTAPI
            )
            Issue.record("Failed or incomplete \(scenario) response must not become success/404")
        } catch is CancellationError {
            #expect(variant == "cancelled")
        } catch let error as MOTHTTPError {
            switch (variant, error) {
            case ("false", .serviceError),
                 ("missing", .invalidResponse), ("missingRoutes", .invalidResponse),
                 ("missingDesc", .invalidResponse), ("missingStops", .invalidResponse),
                 ("missingKey", .invalidResponse), ("nullStop", .invalidResponse),
                 ("missingTimes", .invalidResponse), ("invalidTime", .invalidResponse),
                 ("malformed", .decodingError),
                 ("forbidden", .httpError(statusCode: 403, responseBody: _)),
                 ("notFound", .httpError(statusCode: 404, responseBody: _)),
                 ("unavailable", .serviceUnavailable(statusCode: 503, message: _)),
                 ("rateLimited", .rateLimited),
                 ("timeout", .networkFailure), ("offline", .networkFailure):
                break
            default:
                Issue.record("Incorrect classification for \(scenario): \(error)")
            }
        }
        let cachedArrivals = await cache.getArrivals(stopCode: MOTStopCode(stopCode))
        #expect(cachedArrivals == nil, "Failed requests must never populate an empty arrivals cache")
    }

    @Test(arguments: ["stop", "route", "stops-for-route"], ["missing", "false"])
    func testDetailsRejectMissingDataAndUnsuccessfulPayloads(_ endpoint: String, _ scenario: String) async throws {
        try await expectDetailFailure(endpoint: endpoint, scenario: scenario)
    }

    @Test(arguments: ["schedule-for-route", "shape", "trip-details"], ["missing", "false"])
    func testScheduleShapeAndTripRejectFailedRoutePayloads(_ endpoint: String, _ scenario: String) async throws {
        try await expectDetailFailure(endpoint: endpoint, scenario: scenario, throughRESTAPI: true)
    }

    @Test(arguments: ["schedule-for-route", "shape", "trip-details"])
    func testScheduleShapeAndTripPreservePrimaryNotFound(_ endpoint: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: endpoint, scenario: "notFound")
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
        #expect(bytes.isEmpty)
        do {
            _ = try await detailFixture(endpoint: endpoint, scenario: "notFound", throughRESTAPI: true)
            Issue.record("A true primary HTTP 404 must remain not found")
        } catch APIError.requestNotFound(let notFoundResponse) {
            #expect(notFoundResponse.statusCode == 404)
        }
    }

    @Test(arguments: ["schedule-for-route", "trip-details"],
          ["false", "missingStops", "timeout", "notFound", "cancelled"])
    func testScheduleAndTripDoNotHideRequiredStopFailure(_ endpoint: String, _ variant: String) async throws {
        // The primary route has no direct stops. Its secondary failure must
        // reach the OBA consumer, rather than becoming a successful empty route.
        try await expectDetailFailure(endpoint: endpoint, scenario: "routeStops-" + variant, throughRESTAPI: true)
    }

    @Test(arguments: ["schedule-for-route", "trip-details"],
          ["directStops", "emptyStops", "routeStops-emptyStops"])
    func testScheduleAndTripPreserveCompleteStops(_ endpoint: String, _ scenario: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: endpoint, scenario: scenario, throughRESTAPI: true)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let expectedStopIDs = scenario == "directStops" ? ["mot:stop:987654321_987654322"] : []
        let decoder = JSONDecoder.RESTDecoder(regionIdentifier: 972)
        if endpoint == "schedule-for-route" {
            let decoded = try decoder.decode(RESTAPIResponse<ScheduleForRoute>.self, from: bytes)
            #expect(decoded.entry.routeID == "mot:route:987654321")
            #expect(decoded.entry.stopTripGroupings.count == 1)
            let group = try #require(decoded.entry.stopTripGroupings.first)
            #expect(group.stopIDs == expectedStopIDs)
            #expect(group.stops.map(\.id) == expectedStopIDs)
            // Optional timetable metadata is unavailable in this fixture.
            // Valid stops still load without fabricating departure times.
            #expect(group.tripIDs.isEmpty)
            #expect(group.tripsWithStopTimes.isEmpty)
        } else {
            let decoded = try decoder.decode(RESTAPIResponse<TripDetails>.self, from: bytes)
            #expect(decoded.entry.tripID == "mot:trip:987654321_12345")
            #expect(decoded.entry.stopTimes.map(\.stopID) == expectedStopIDs)
            #expect(decoded.references?.stops.map(\.id) == expectedStopIDs)
            for stopTime in decoded.entry.stopTimes {
                #expect(stopTime.arrivalDate == nil)
                #expect(stopTime.departureDate == nil)
            }
        }
    }

    @Test
    func testShapeRetainsValidGeometry() async throws {
        let (bytes, response) = try await detailFixture(endpoint: "shape", scenario: "shape", throughRESTAPI: true)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<PolylineEntity>.self, from: bytes)
        let coordinates = GooglePolylineEncoder.decode(decoded.entry.points)
        #expect(coordinates.count == 2)
        let first = try #require(coordinates.first)
        let last = try #require(coordinates.last)
        #expect(abs(first.latitude - 31.8) < 0.000001)
        #expect(abs(first.longitude - 35.2) < 0.000001)
        #expect(abs(last.latitude - 31.81) < 0.000001)
        #expect(abs(last.longitude - 35.21) < 0.000001)
    }

    @Test
    func testShapeWithoutGeometryRemainsNotFound() async throws {
        // A successful, present route without geometry is distinct from a
        // missing route payload or an unsuccessful provider response.
        let (bytes, response) = try await detailFixture(endpoint: "shape", scenario: "")
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
        #expect(bytes.isEmpty)
    }

    @Test(arguments: ["missing", "false", "malformed", "forbidden", "unavailable", "cancelled"])
    func testKnownStopMetadataDoesNotHideProtocolFailures(_ scenario: String) async throws {
        _ = try #require(IsraelStopCatalogRepository.shared.stop(forCode: MOTStopCode(5997)))
        try await expectDetailFailure(endpoint: "stop", scenario: scenario, stopCode: 5997)
    }

    @Test(arguments: ["offline", "notFound"])
    func testKnownStopMetadataRemainsAvailableOffline(_ scenario: String) async throws {
        let knownStop = try #require(IsraelStopCatalogRepository.shared.stop(forCode: MOTStopCode(5997)))
        let (bytes, response) = try await detailFixture(endpoint: "stop", scenario: scenario, stopCode: 5997)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<Stop>.self, from: bytes)
        #expect(decoded.entry.id == "mot:stop:5997")
        // The bridge uses the device locale when presenting preserved stop metadata.
        #expect(decoded.entry.name == knownStop.name.localizedName())
        #expect(!decoded.entry.name.isEmpty)
        #expect(abs(decoded.entry.location.coordinate.latitude - knownStop.location.latitude) < 0.000001)
        #expect(abs(decoded.entry.location.coordinate.longitude - knownStop.location.longitude) < 0.000001)
    }

    @Test(arguments: ["stop", "route", "stops-for-route", "arrivals-and-departures-for-stop", "arrival-and-departure-for-stop"])
    func testPrimaryLookupPreservesRealNotFound(_ endpoint: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: endpoint, scenario: "notFound")
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
        #expect(bytes.isEmpty)

        // The OBA consumer recognizes HTTP 404 before trying to decode its empty body.
        do {
            _ = try await detailFixture(endpoint: endpoint, scenario: "notFound", throughRESTAPI: true)
            Issue.record("The OBA consumer must preserve a true HTTP 404")
        } catch APIError.requestNotFound(let notFoundResponse) {
            #expect(notFoundResponse.statusCode == 404)
        }
    }

    @Test(arguments: ["arrivals-and-departures-for-stop", "arrival-and-departure-for-stop"],
          ["missing", "false", "missingRoutes", "missingDesc"])
    func testArrivalsRejectMissingStopInputs(_ endpoint: String, _ scenario: String) async throws {
        try await expectDetailFailure(endpoint: endpoint, scenario: scenario)
    }

    @Test(arguments: ["arrivals-and-departures-for-stop", "arrival-and-departure-for-stop"],
          ["false", "missing", "missingKey", "nullStop", "missingTimes", "invalidTime", "malformed",
           "forbidden", "unavailable", "rateLimited", "timeout", "cancelled", "notFound"])
    func testArrivalServiceFailuresAreNotEmptyOrCached(_ endpoint: String, _ variant: String) async throws {
        try await expectDetailFailure(endpoint: endpoint, scenario: "times-" + variant)
    }

    @Test(arguments: ["noRoutes", "times-empty"])
    func testGenuineEmptyArrivalsRemainSuccessful(_ scenario: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: "arrivals-and-departures-for-stop", scenario: scenario)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        #expect(decoded.entry.arrivalsAndDepartures.isEmpty)
    }

    @Test
    func testGenuineEmptySingleArrivalRemainsNotFound() async throws {
        let (_, response) = try await detailFixture(endpoint: "arrival-and-departure-for-stop", scenario: "times-empty")
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
    }

    @Test
    func testSuccessfulArrivalRetainsServiceTimestamp() async throws {
        let (bytes, _) = try await detailFixture(endpoint: "arrivals-and-departures-for-stop", scenario: "")
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        let arrival = try #require(decoded.entry.arrivalsAndDepartures.first)
        #expect(decoded.entry.arrivalsAndDepartures.count == 1)
        #expect(arrival.tripID == "mot:trip:33285_12345")
        #expect(!arrival.predicted)
        let expected = try #require(MOTDateParser.parse("2030-12-12T10:00:00+02:00"))
        #expect(abs(arrival.arrivalDepartureDate.timeIntervalSince(expected)) < 0.001)
    }

    @Test(arguments: ["missing", "false", "missingStops", "unavailable", "cancelled", "notFound"])
    func testRouteDetailDoesNotHideSecondaryStopFailure(_ variant: String) async throws {
        try await expectDetailFailure(endpoint: "route", scenario: "routeStops-" + variant)
    }

    @Test(arguments: ["directStops", "emptyStops"])
    func testRouteDetailUsesCompleteDirectStopsWithoutSecondaryRequest(_ scenario: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: "route", scenario: scenario)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let envelope = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let data = try #require(envelope["data"] as? [String: Any])
        let references = try #require(data["references"] as? [String: Any])
        let stops = try #require(references["stops"] as? [[String: Any]])
        #expect(stops.count == (scenario == "directStops" ? 1 : 0))
    }

    @Test(arguments: ["missing", "false"])
    func testRouteSearchMissingDataIsNotAnEmptySuccess(_ scenario: String) async throws {
        try await expectDetailFailure(endpoint: "routes-for-location", scenario: scenario)
    }

    @Test
    func testRouteSearchGenuineEmptyRemainsSuccessful() async throws {
        let (bytes, response) = try await detailFixture(endpoint: "routes-for-location", scenario: "")
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<[Route]>.self, from: bytes)
        #expect(decoded.list.isEmpty)
    }



    @Test(arguments: ["missing", "false", "missingStops", "offline", "unavailable", "cancelled", "notFound"])
    func testStopsForRouteDoesNotHideSecondaryFailureThroughREST(_ variant: String) async throws {
        try await expectDetailFailure(
            endpoint: "stops-for-route", scenario: "routeStops-" + variant, throughRESTAPI: true
        )
    }

    @Test(arguments: ["directStops", "emptyStops"])
    func testStopsForRouteUsesCompleteDirectStopsWithoutSecondaryRequest(_ scenario: String) async throws {
        let (bytes, response) = try await detailFixture(
            endpoint: "stops-for-route", scenario: scenario, throughRESTAPI: true
        )
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopsForRoute>.self, from: bytes)
        #expect(decoded.entry.hasCompleteStopReferences)
        #expect(decoded.entry.stops.count == (scenario == "directStops" ? 1 : 0))
    }

    @Test
    func testStopsForRoutePreservesExplicitEmptySecondaryStops() async throws {
        let (bytes, _) = try await detailFixture(
            endpoint: "stops-for-route", scenario: "routeStops-emptyStops", throughRESTAPI: true
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopsForRoute>.self, from: bytes)
        #expect(decoded.entry.hasCompleteStopReferences)
        #expect(decoded.entry.stops.isEmpty)
        #expect(decoded.entry.serviceAlertsStatus?.state == .missing)
    }

    @Test(arguments: ["arrivals-and-departures-for-stop", "stops-for-route"])
    func testSuppliedServiceAlertsReachTheOBAConsumer(_ endpoint: String) async throws {
        let (bytes, response) = try await detailFixture(endpoint: endpoint, scenario: "alerts")
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoder = JSONDecoder.RESTDecoder(regionIdentifier: 972)
        let alerts: [ServiceAlert]
        let status: ServiceAlertDataStatus?
        if endpoint == "stops-for-route" {
            let decoded = try decoder.decode(RESTAPIResponse<StopsForRoute>.self, from: bytes)
            alerts = decoded.entry.serviceAlerts
            status = decoded.entry.serviceAlertsStatus
        } else {
            let decoded = try decoder.decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
            alerts = decoded.entry.serviceAlerts
            status = decoded.entry.serviceAlertsStatus
        }
        #expect(alerts.map(\.id) == ["mot:alert:fixture-alert"])
        #expect(status == ServiceAlertDataStatus(state: .supplied, isComplete: true))
        #expect(alerts.first?.createdAt == nil)
        #expect(alerts.first?.activeWindows.isEmpty == true)
    }

    @Test
    func testPartialStopAlertsRemainVisibleAndMarkedIncomplete() async throws {
        let (bytes, _) = try await detailFixture(endpoint: "arrivals-and-departures-for-stop", scenario: "partialAlerts")
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        #expect(decoded.entry.serviceAlerts.map(\.id) == ["mot:alert:fixture-alert"])
        #expect(decoded.entry.serviceAlertsStatus == ServiceAlertDataStatus(state: .supplied, isComplete: false))
    }

    @Test
    func testSingleArrivalCarriesItsSuppliedServiceAlert() async throws {
        let (bytes, _) = try await detailFixture(endpoint: "arrival-and-departure-for-stop", scenario: "alerts")
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)
        #expect(decoded.entry.serviceAlerts.map(\.id) == ["mot:alert:fixture-alert"])
    }

    @Test
    func testCachedArrivalsRetainTheSameAlertSnapshotWhileOffline() async throws {
        let cache = MOTCache()
        _ = try await detailFixture(endpoint: "arrivals-and-departures-for-stop", scenario: "alerts", cache: cache)
        // The offline fixture must not be requested while this complete cache entry is fresh.
        let (bytes, response) = try await detailFixture(
            endpoint: "arrivals-and-departures-for-stop", scenario: "offline", cache: cache
        )
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        #expect(decoded.entry.serviceAlerts.map(\.id) == ["mot:alert:fixture-alert"])
        #expect(decoded.entry.serviceAlertsStatus == ServiceAlertDataStatus(state: .supplied, isComplete: true))
    }

    private func stopSearchFixture(_ query: String) async throws -> [Stop] {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTStopSearchAcceptanceProtocol.self]
        let client = MOTHTTPClient(session: URLSession(configuration: config),
            policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: 0))
        let loader = MOTCompatibilityDataLoader(client: client, fallbackLoader: TestMockDataLoader())
        var components = try #require(URLComponents(string: "https://fixture.invalid/api/where/stops-for-location.json"))
        components.queryItems = [URLQueryItem(name: "query", value: query)]
        let url = try #require(components.url)
        let (bytes, _) = try await loader.data(for: URLRequest(url: url))
        return try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<[Stop]>.self, from: bytes).list
    }

    @Test
    func testStopSearchGenuineEmptyIsNotAnError() async throws {
        let stops = try await stopSearchFixture("ZZZTransitQAEmpty90876")
        #expect(stops.isEmpty)
    }

    @Test(arguments: ["Missing", "False", "Malformed", "Forbidden", "Unavailable"])
    func testStopSearchDoesNotHideFailedServerResponse(_ variant: String) async throws {
        do {
            _ = try await stopSearchFixture("ZZZTransitQA" + variant + "90876")
            Issue.record("A failed or malformed search must not become an empty success")
        } catch let error as MOTHTTPError {
            switch (variant, error) {
            case ("Missing", .invalidResponse), ("False", .serviceError),
                 ("Malformed", .decodingError), ("Forbidden", .httpError(statusCode: 403, responseBody: _)),
                 ("Unavailable", .serviceUnavailable(statusCode: 503, message: _)):
                break
            default: Issue.record("Incorrect error classification: \(error)")
            }
        }
    }

    @Test
    func testUnknownNumericStopOutageIsNotAnEmptySearch() async throws {
        do {
            _ = try await stopSearchFixture("987654321")
            Issue.record("A numeric lookup outage must remain an error")
        } catch MOTHTTPError.serviceUnavailable(let code, _) {
            #expect(code == 503)
        }
    }

    @Test
    func testNonInterceptedRequestPassesToFallback() async throws {
        let fallback = TestMockDataLoader()
        let loader = MOTCompatibilityDataLoader(fallbackLoader: fallback)

        let pugetSoundURL = URL(string: "https://api.pugetsound.onebusaway.org/api/where/agencies-with-coverage.json?key=TEST")!
        let request = URLRequest(url: pugetSoundURL)

        let (data, response) = try await loader.data(for: request)

        #expect(fallback.handledRequests.count == 1)
        #expect(fallback.handledRequests.first?.url == pugetSoundURL)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(data == fallback.responseData)
    }

    @Test
    func testOBACompatibilityBridgeStopsEnvelopeStructure() {
        let dummyStop = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: "Sarei Yisrael", ar: nil),
            cityName: "ירושלים",
            streetName: "שרי ישראל",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465),
            platformNumber: nil,
            isAccessible: true,
            routes: [
                TransitRouteSummary(
                    routeID: MOTRouteID(33285),
                    lineName: "15",
                    routeDesc: MOTRouteDesc("15015-1-0"),
                    destinationName: "תלפיות",
                    agencyID: MOTAgencyID(16),
                    agencyName: "סופרבוס"
                )
            ]
        )

        let envelope = OBACompatibilityBridge.stopsForLocationResponse(stops: [dummyStop])

        #expect(envelope["code"] as? Int == 200)
        #expect(envelope["text"] as? String == "OK")
        guard let data = envelope["data"] as? [String: Any] else {
            Issue.record("Expected data dictionary")
            return
        }

        guard let list = data["list"] as? [[String: Any]] else {
            Issue.record("Expected list array")
            return
        }
        #expect(list.count == 1)
        #expect(list[0]["id"] as? String == "mot:stop:5997_11622")
        #expect(list[0]["code"] as? String == "5997")

        guard let references = data["references"] as? [String: Any] else {
            Issue.record("Expected references dictionary")
            return
        }
        guard let routes = references["routes"] as? [[String: Any]] else {
            Issue.record("Expected referenced routes")
            return
        }
        #expect(routes.contains { ($0["id"] as? String) == "mot:route:33285" })
    }

    @Test
    func testOBACompatibilityBridgeArrivalsEnvelopeStructure() {
        let dummyStop = TransitStop(
            code: MOTStopCode(5997),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: nil, ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465),
            routes: []
        )

        let arrival = TransitArrival(
            routeID: MOTRouteID(101),
            lineName: "31",
            destination: "גילה",
            scheduledTime: Date().addingTimeInterval(300),
            estimatedTime: Date().addingTimeInterval(300),
            minutesToArrival: 5,
            isRealTime: true,
            vehicleLocation: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.20)
        )

        let envelope = OBACompatibilityBridge.stopArrivalsResponse(stop: dummyStop, arrivals: [arrival])

        #expect(envelope["code"] as? Int == 200)
        guard let data = envelope["data"] as? [String: Any],
              let entry = data["entry"] as? [String: Any],
              let arrivalsAndDepartures = entry["arrivalsAndDepartures"] as? [[String: Any]] else {
            Issue.record("Expected arrivals and departures entry")
            return
        }

        #expect(arrivalsAndDepartures.count == 1)
        let firstArr = arrivalsAndDepartures[0]
        #expect(firstArr["routeShortName"] as? String == "31")
        #expect(firstArr["predicted"] as? Bool == true)
        #expect(firstArr["tripStatus"] != nil)
        #expect(firstArr["predictedArrivalTime"] != nil)
    }

    @Test
    func testOBACompatibilityBridgeStopDetailEntryEnvelope() {
        let dummyStop = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: "Sarei Yisrael", ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465),
            routes: []
        )

        let envelope = OBACompatibilityBridge.stopDetailResponse(stop: dummyStop)

        #expect(envelope["code"] as? Int == 200)
        guard let data = envelope["data"] as? [String: Any] else {
            Issue.record("Expected data dictionary")
            return
        }

        // Single stop MUST be in "entry", NOT "list"
        #expect(data["entry"] != nil)
        #expect(data["list"] == nil)

        guard let entry = data["entry"] as? [String: Any] else {
            Issue.record("Expected entry dictionary")
            return
        }
        #expect(entry["id"] as? String == "mot:stop:5997_11622")
        #expect(entry["code"] as? String == "5997")
    }

    @Test
    func testStableTripIDAcrossRefreshes() {
        let dummyStop = TransitStop(
            code: MOTStopCode(5997),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: nil, ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465),
            routes: []
        )

        let fixedDate = Date(timeIntervalSince1970: 1700000000)
        let arrival = TransitArrival(
            routeID: MOTRouteID(33285),
            lineName: "15",
            destination: "תלפיות",
            scheduledTime: fixedDate,
            isRealTime: false
        )

        let envelope1 = OBACompatibilityBridge.stopArrivalsResponse(stop: dummyStop, arrivals: [arrival])
        let envelope2 = OBACompatibilityBridge.stopArrivalsResponse(stop: dummyStop, arrivals: [arrival])

        let entry1 = (envelope1["data"] as? [String: Any])?["entry"] as? [String: Any]
        let entry2 = (envelope2["data"] as? [String: Any])?["entry"] as? [String: Any]

        let arrs1 = entry1?["arrivalsAndDepartures"] as? [[String: Any]]
        let arrs2 = entry2?["arrivalsAndDepartures"] as? [[String: Any]]

        let tripId1 = arrs1?.first?["tripId"] as? String
        let tripId2 = arrs2?.first?["tripId"] as? String

        #expect(tripId1 != nil)
        #expect(tripId1 == tripId2)
        #expect(tripId1 == "mot:trip:33285_1700000000")
    }

    @Test
    func testScheduledArrivalNeverPresentedAsRealTime() {
        let dummyStop = TransitStop(
            code: MOTStopCode(5997),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: nil, ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465),
            routes: []
        )

        let arrival = TransitArrival(
            routeID: MOTRouteID(33285),
            lineName: "15",
            destination: "תלפיות",
            scheduledTime: Date().addingTimeInterval(600),
            estimatedTime: nil,
            minutesToArrival: nil,
            isRealTime: false,
            vehicleLocation: nil
        )

        let envelope = OBACompatibilityBridge.stopArrivalsResponse(stop: dummyStop, arrivals: [arrival])
        let entry = (envelope["data"] as? [String: Any])?["entry"] as? [String: Any]
        let arrs = entry?["arrivalsAndDepartures"] as? [[String: Any]]
        let record = arrs?.first

        #expect(record?["predicted"] as? Bool == false)
        #expect(record?["status"] as? String == "scheduled")
        #expect(record?["predictedArrivalTime"] == nil)
        #expect(record?["tripStatus"] == nil)
    }

    // These are INTEGRATION decoder tests, not just JSON-shape assertions.
    // They exercise exactly the OneBusAway RESTAPIResponse<...> classes used
    // by the real map, stop page, arrival panel and route-search UI.
    private func decodeAppResponse<T: Decodable>(
        _ envelope: [String: Any], as type: T.Type
    ) throws -> RESTAPIResponse<T> {
        let bytes = try JSONSerialization.data(withJSONObject: envelope)
        return try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<T>.self, from: bytes)
    }

    private var jerusalemStop: TransitStop {
        TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "סילבר/שכטמן", en: "Silver/Shechtman", ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.81642, longitude: 35.20312),
            routes: [
                TransitRouteSummary(
                    routeID: MOTRouteID(33287),
                    lineName: "31",
                    routeDesc: MOTRouteDesc("15031-1-0"),
                    destinationName: "רמות",
                    agencyID: MOTAgencyID(16),
                    agencyName: "סופרבוס"
                )
            ]
        )
    }

    @Test
    func testNativeRouteSearchAcrossEntireMOTAdapterPipeline() async throws {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [MOTRouteSearchStubProtocol.self]
        let session = URLSession(configuration: sessionConfiguration)
        defer { session.invalidateAndCancel() }

        let client = MOTHTTPClient(session: session)
        let fallback = TestMockDataLoader()
        let bridge = MOTCompatibilityDataLoader(
            client: client, fallbackLoader: fallback
        )
        let config = APIServiceConfiguration(
            baseURL: URL(string: "https://api.bus.gov.il/prod/")!,
            apiKey: "org.onebusaway.iphone",
            uuid: "test-user",
            appVersion: "26.4.0",
            regionIdentifier: 972
        )
        let appAPI = RESTAPIService(config, dataLoader: bridge)
        let searchRegion = CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: 31.8164, longitude: 35.2031),
            radius: 3_000,
            identifier: "Jerusalem"
        )
        let result = try await appAPI.getRoute(query: "31", region: searchRegion)
        let route = try #require(result.list.first)
        #expect(route.id == "mot:route:33287")
        #expect(route.shortName == "31")
        #expect(route.agency?.name == "סופרבוס")
        #expect(fallback.handledRequests.isEmpty)
    }

    @Test
    func testFallbackAgencyReferenceIsAlwaysResolved() throws {
        let anonymousOperator = TransitRouteSummary(
            routeID: MOTRouteID(33287),
            lineName: "31",
            destinationName: "רמות",
            agencyID: nil,
            agencyName: nil
        )
        let stop = TransitStop(
            code: MOTStopCode(5997),
            name: TransitMultiLanguageName(he: "סילבר/שכטמן", en: nil, ar: nil),
            location: CLLocationCoordinate2D(latitude: 31.8164, longitude: 35.2031),
            routes: [anonymousOperator]
        )
        let decoded = try decodeAppResponse(
            OBACompatibilityBridge.stopsForLocationResponse(stops: [stop]),
            as: [Stop].self
        )
        let route = try #require(decoded.list.first?.routes.first)
        #expect(route.agencyID == "mot:agency:1")
        #expect(route.agency?.name == "משרד התחבורה")
    }

    @Test
    func testNativeOBAStopListDecoderResolvesAgencyAndRoutes() throws {
        let json = OBACompatibilityBridge.stopsForLocationResponse(stops: [jerusalemStop])
        let response = try decodeAppResponse(json, as: [Stop].self)
        let stop = try #require(response.list.first)
        #expect(stop.code == "5997")
        #expect(stop.name.contains("סילבר") || stop.name.contains("Silver"))
        #expect(stop.regionIdentifier == 972)

        // This failed on the real iPad when agency.privateService was missing.
        let route = try #require(stop.routes.first)
        #expect(route.shortName == "31")
        let agency = try #require(route.agency)
        #expect(agency.name == "סופרבוס")
        #expect(!agency.isPrivateService)
        #expect(agency.timeZone == "Asia/Jerusalem")
    }

    @Test
    func testNativeOBAStopDetailDecoderWithReferences() throws {
        let payload = OBACompatibilityBridge.stopDetailResponse(stop: jerusalemStop)
        let response = try decodeAppResponse(payload, as: Stop.self)
        #expect(response.entry.id == "mot:stop:5997_11622")
        #expect(response.entry.code == "5997")
        #expect(response.entry.routes.count == 1)
        #expect(response.entry.routes[0].agency?.name == "סופרבוס")

        // Backward compatibility for legacy requested ID without internal ID
        let legacyPayload = OBACompatibilityBridge.stopDetailResponse(stop: jerusalemStop, requestedStopID: "mot:stop:5997")
        let legacyResponse = try decodeAppResponse(legacyPayload, as: Stop.self)
        #expect(legacyResponse.entry.id == "mot:stop:5997")
        #expect(legacyResponse.entry.code == "5997")
    }

    @Test
    func testNativeOBARouteSearchDecoderAndAgencyReference() throws {
        let payload = OBACompatibilityBridge.routesForLocationResponse(routes: jerusalemStop.routes)
        let response = try decodeAppResponse(payload, as: [Route].self)
        #expect(response.list.count == 1)
        let route = try #require(response.list.first)
        #expect(route.id == "mot:route:33287")
        #expect(route.shortName == "31")
        #expect(route.agency?.name == "סופרבוס")
    }

    @Test
    func testNativeOBAArrivalsDecoderAndTripReferences() throws {
        let scheduled = Date().addingTimeInterval(300)
        let arrival = TransitArrival(
            routeID: MOTRouteID(33287),
            lineName: "31",
            destination: "רמות",
            scheduledTime: scheduled,
            estimatedTime: scheduled.addingTimeInterval(60),
            minutesToArrival: 5,
            isRealTime: true,
            vehicleLocation: CLLocationCoordinate2D(latitude: 31.82, longitude: 35.20)
        )
        let json = OBACompatibilityBridge.stopArrivalsResponse(
            stop: jerusalemStop, arrivals: [arrival]
        )
        let response = try decodeAppResponse(json, as: StopArrivals.self)
        #expect(response.entry.stop?.id == "mot:stop:5997_11622")
        let first = try #require(response.entry.arrivalsAndDepartures.first)
        #expect(first.predicted)
        #expect(first.route?.shortName == "31")
        #expect(first.trip?.shortName == "31")
        #expect(first.trip?.route?.agency?.name == "סופרבוס")
        #expect(first.lastUpdated.timeIntervalSince1970 > 0)
        // Authoritative TripStatus generated when real-time vehicleLocation is present.
        #expect(first.tripStatus != nil)

        // Backward compatibility for legacy requested stop ID
        let legacyJson = OBACompatibilityBridge.stopArrivalsResponse(
            stop: jerusalemStop, arrivals: [arrival], requestedStopID: "mot:stop:5997"
        )
        let legacyResponse = try decodeAppResponse(legacyJson, as: StopArrivals.self)
        #expect(legacyResponse.entry.stop?.id == "mot:stop:5997")
    }

    @Test
    func testNativeOBAScheduledArrivalsDecodeWithoutRealTimeData() throws {
        let when = Date().addingTimeInterval(300)
        let scheduled = TransitArrival(
            routeID: MOTRouteID(33287),
            lineName: "31",
            destination: "רמות",
            scheduledTime: when,
            isRealTime: false
        )
        let payload = OBACompatibilityBridge.stopArrivalsResponse(
            stop: jerusalemStop, arrivals: [scheduled]
        )
        let decoded = try decodeAppResponse(payload, as: StopArrivals.self)
        let arrival = try #require(decoded.entry.arrivalsAndDepartures.first)
        #expect(!arrival.predicted)
        #expect(arrival.route?.shortName == "31")
        #expect(arrival.trip?.shortName == "31")
    }

    @Test
    func testNativeOBARouteDetailDecoderWithStopReferences() throws {
        let route = TransitRoute(
            routeID: MOTRouteID(33287),
            lineName: "31",
            longName: "גילה – רמות",
            routeDesc: MOTRouteDesc("15031-1-0"),
            agencyID: MOTAgencyID(16),
            agencyName: "סופרבוס",
            cityName: "ירושלים",
            polyline: nil,
            stops: [jerusalemStop]
        )
        let decoded = try decodeAppResponse(
            OBACompatibilityBridge.routeDetailResponse(route: route),
            as: Route.self
        )
        #expect(decoded.entry.id == "mot:route:33287")
        #expect(decoded.entry.agency?.name == "סופרבוס")
    }

    @Test
    func testIsraelAgencyCoverageCompatibilityDoesNotLeakToMinistry() async throws {
        let fallback = TestMockDataLoader()
        let loader = MOTCompatibilityDataLoader(fallbackLoader: fallback)
        let configuration = APIServiceConfiguration(
            baseURL: URL(string: "https://api.bus.gov.il/prod/")!,
            apiKey: "org.onebusaway.iphone",
            uuid: "test-user",
            appVersion: "26.4.0",
            regionIdentifier: 972
        )
        let appAPI = RESTAPIService(configuration, dataLoader: loader)
        let result = try await appAPI.getAgenciesWithCoverage()
        #expect(result.list.isEmpty)
        #expect(fallback.handledRequests.isEmpty)
    }

    @Test
    func testUnsupportedOBAEndpointNeverGoesToMinistry() async {
        let fallback = TestMockDataLoader()
        let loader = MOTCompatibilityDataLoader(fallbackLoader: fallback)
        let url = URL(string: "https://api.bus.gov.il/prod/api/ondemand/services-for-location.json?lat=31.78&lon=35.20")!
        do {
            _ = try await loader.data(for: URLRequest(url: url))
            Issue.record("Expected rejection of a nonexistent OBA endpoint")
        } catch is MOTCompatibilityError {
            // Expected: a capability error, not a fabricated F5 rejection.
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        #expect(fallback.handledRequests.isEmpty)
    }

    @Test
    func testIsraelSearchLinesBridgeWithOfficialResponseShape() throws {
        let sample = """
        {"data":[{"routeId":33287,"agencyId":16,"agencyName":"סופרבוס","routeName":"31","routeLongName":"מסוף גילה/המרגלית<->רמות","cityName":"ירושלים"}],"success":true,"message":""}
        """
        let decoded = try JSONDecoder().decode(
            MOTSearchLinesServiceResponse.self, from: Data(sample.utf8)
        )
        #expect(decoded.success)
        let routes = (decoded.data ?? []).map { $0.toTransitRouteSummary() }
        #expect(routes.count == 1)

        let envelope = OBACompatibilityBridge.routesForLocationResponse(routes: routes)
        let data = try JSONSerialization.data(withJSONObject: envelope)
        let output = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let responseData = output?["data"] as? [String: Any]
        let results = responseData?["list"] as? [[String: Any]]
        let references = responseData?["references"] as? [String: Any]
        #expect(results?.count == 1)
        #expect(results?.first?["id"] as? String == "mot:route:33287")
        #expect(results?.first?["shortName"] as? String == "31")
        #expect((results?.first?["longName"] as? String)?.contains("ירושלים") == true)
        #expect((references?["routes"] as? [[String: Any]])?.count == 1)
        #expect((references?["agencies"] as? [[String: Any]])?.count == 1)
    }

    @Test
    func testStopsForRouteEnvelopeDecoding() throws {
        let stop1 = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "סילבר/שכטמן", en: nil, ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.815188, longitude: 35.203022)
        )
        let stop2 = TransitStop(
            code: MOTStopCode(2899),
            internalID: MOTStopInternalID(10168),
            name: TransitMultiLanguageName(he: "בר לב/שבטי ישראל", en: nil, ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.787760, longitude: 35.227006)
        )

        let domainRoute = TransitRoute(
            routeID: MOTRouteID(33285),
            lineName: "31",
            longName: "רמות - גילה",
            routeDesc: MOTRouteDesc("15031-1-0"),
            agencyID: MOTAgencyID(16),
            agencyName: "סופרבוס",
            cityName: "ירושלים",
            polyline: nil,
            stops: [stop1, stop2]
        )

        let envelope = OBACompatibilityBridge.stopsForRouteResponse(route: domainRoute)
        let jsonData = try JSONSerialization.data(withJSONObject: envelope)

        let decoder = JSONDecoder()
        let response = try decoder.decode(RESTAPIResponse<StopsForRoute>.self, from: jsonData)
        #expect(response.code == 200)

        let entry = response.entry

        #expect(entry.id == "mot:route:33285")
        #expect(entry.stopGroupings.count == 1)
        #expect(entry.stopGroupings[0].stopGroups.count == 1)
        #expect(entry.stopGroupings[0].stopGroups[0].stopIDs.count == 2)
        #expect(response.references?.stops.count == 2)
        #expect(response.references?.routes.count == 1)
        #expect(response.references?.agencies.count == 1)
    }

    @Test
    func testScheduleForRouteEnvelopeDecoding() throws {
        let stop = TransitStop(
            code: MOTStopCode(5997),
            name: TransitMultiLanguageName(he: "סילבר/שכטמן", en: nil, ar: nil),
            location: CLLocationCoordinate2D(latitude: 31.815188, longitude: 35.203022)
        )
        let domainRoute = TransitRoute(
            routeID: MOTRouteID(33285),
            lineName: "31",
            longName: "רמות - גילה",
            routeDesc: MOTRouteDesc("15031-1-0"),
            agencyID: MOTAgencyID(16),
            agencyName: "סופרבוס",
            cityName: "ירושלים",
            polyline: nil,
            stops: [stop]
        )

        let decoder = JSONDecoder()

        // 1. Truth-first: empty departures must yield zero synthetic trips (no fabricated 06:00-23:00)
        let emptyEnvelope = OBACompatibilityBridge.scheduleForRouteResponse(route: domainRoute, departures: [])
        let emptyJsonData = try JSONSerialization.data(withJSONObject: emptyEnvelope)
        let emptyResponse = try decoder.decode(RESTAPIResponse<ScheduleForRoute>.self, from: emptyJsonData)
        #expect(emptyResponse.code == 200)
        #expect(emptyResponse.entry.id == "mot:route:33285")
        #expect(emptyResponse.entry.stopTripGroupings.count == 1)
        #expect(emptyResponse.entry.stopTripGroupings[0].tripsWithStopTimes.isEmpty)
        #expect(emptyResponse.entry.stopTripGroupings[0].tripIDs.isEmpty)

        // 2. Real departure: creates authentic schedule entry and tripsWithStopTimes
        let departure = DailyCalendarDepartureDTO(
            tripId: "mot:trip:33285_12345",
            stopid: 11622,
            stopcode: 5997,
            departureTime: "10:00:00",
            departureTimeString: "10:00"
        )
        let realEnvelope = OBACompatibilityBridge.scheduleForRouteResponse(route: domainRoute, departures: [departure])
        let realJsonData = try JSONSerialization.data(withJSONObject: realEnvelope)
        let realResponse = try decoder.decode(RESTAPIResponse<ScheduleForRoute>.self, from: realJsonData)
        #expect(realResponse.code == 200)
        let realEntry = realResponse.entry
        #expect(realEntry.id == "mot:route:33285")
        #expect(realEntry.stopTripGroupings.count == 1)
        #expect(realEntry.stopTripGroupings[0].stopIDs.count == 1)
        #expect(!realEntry.stopTripGroupings[0].tripsWithStopTimes.isEmpty)
        #expect(!realEntry.stopTripGroupings[0].tripIDs.isEmpty)
        let firstTrip = realEntry.stopTripGroupings[0].tripsWithStopTimes[0]
        #expect(firstTrip.stopTimes.count == 1)
        #expect(firstTrip.stopTimes[0].departureTime > 0)
    }

    @Test
    func testShapeEnvelopeDecoding() throws {
        let routeResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_fulldata.json",
            as: RouteFullDataResponseDTOServiceResponse.self
        )
        let stopsResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_stops.json",
            as: RouteStopsResponseDTOServiceResponse.self
        )
        guard let routeDTO = routeResponse.data else {
            Issue.record("Expected route DTO")
            return
        }
        let domainRoute = MOTRouteMapper.map(
            routeDTO: routeDTO,
            stopsDTO: stopsResponse.data?.route
        )

        guard let envelope = OBACompatibilityBridge.shapeResponse(
            routeID: domainRoute.routeID,
            polyline: domainRoute.polyline
        ) else {
            Issue.record("Expected shape envelope")
            return
        }
        let jsonData = try JSONSerialization.data(withJSONObject: envelope)

        let decoder = JSONDecoder()
        let response = try decoder.decode(RESTAPIResponse<PolylineEntity>.self, from: jsonData)
        #expect(response.code == 200)
        #expect(!response.entry.points.isEmpty)

        // Decode the points to ensure it's a valid Google E5 polyline with all points in Israel
        let coords = GooglePolylineEncoder.decode(response.entry.points)
        #expect(coords.count == 1488)
        for coord in coords {
            #expect(coord.latitude >= 29.0 && coord.latitude <= 34.0)
            #expect(coord.longitude >= 34.0 && coord.longitude <= 36.5)
        }
    }

    @Test
    func testTripDetailsEnvelopeDecoding() throws {
        let routeResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_fulldata.json",
            as: RouteFullDataResponseDTOServiceResponse.self
        )
        let stopsResponse = try MOTTestFixtures.decode(
            fixture: "route_33285_stops.json",
            as: RouteStopsResponseDTOServiceResponse.self
        )
        guard let routeDTO = routeResponse.data else {
            Issue.record("Expected route DTO")
            return
        }
        let domainRoute = MOTRouteMapper.map(
            routeDTO: routeDTO,
            stopsDTO: stopsResponse.data?.route
        )

        let tripID = "mot:trip:33285_12345_20261020"
        let serviceDate = Date(timeIntervalSince1970: 1700000000)
        let stopTimes: [(stop: TransitStop, arrivalSec: Int, departureSec: Int)] = domainRoute.stops.enumerated().map { idx, stop in
            (stop: stop, arrivalSec: 36000 + idx * 60, departureSec: 36000 + idx * 60)
        }

        let envelope = OBACompatibilityBridge.tripDetailsResponse(
            tripID: tripID,
            route: domainRoute,
            stopTimes: stopTimes,
            serviceDate: serviceDate
        )
        let jsonData = try JSONSerialization.data(withJSONObject: envelope)

        let decoder = JSONDecoder()
        let response = try decoder.decode(RESTAPIResponse<TripDetails>.self, from: jsonData)
        #expect(response.code == 200)

        let tripDetails = response.entry
        #expect(tripDetails.tripID == tripID)
        #expect(tripDetails.timeZone == "Asia/Jerusalem")
        #expect(!tripDetails.stopTimes.isEmpty)
        #expect(tripDetails.trip != nil)
        #expect(tripDetails.trip.routeID == "mot:route:33285")
        #expect(tripDetails.trip.shapeID == "mot:shape:33285")

        // Verify strictly resolvable references
        #expect(response.references?.routes.count == 1)
        #expect(response.references?.agencies.count == 1)
        #expect(response.references?.trips.count == 1)
        #expect(response.references?.stops.count == domainRoute.stops.count)
    }

    @Test
    func testArrivalAndDepartureForStopEnvelopeDecoding() throws {
        let stop = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "סילבר/שכטמן", en: "Silver/Shekhtman", ar: nil),
            cityName: "ירושלים",
            location: CLLocationCoordinate2D(latitude: 31.815188, longitude: 35.203022)
        )

        let arrival = TransitArrival(
            routeID: MOTRouteID(rawValue: 33285),
            lineName: "31",
            destination: "רמות",
            scheduledTime: Date(timeIntervalSince1970: 1700000000),
            estimatedTime: Date(timeIntervalSince1970: 1700000300),
            minutesToArrival: 5,
            isRealTime: true,
            vehicleLocation: CLLocationCoordinate2D(latitude: 31.81, longitude: 35.20),
            staticTripId: "12345",
            tripIdToDate: 67890,
            routeDesc: MOTRouteDesc(rawValue: "15031-1-0"),
            stopSequence: 1,
            agencyID: MOTAgencyID(rawValue: 16),
            agencyName: "סופרבוס"
        )

        let envelope = OBACompatibilityBridge.arrivalAndDepartureForStopResponse(
            stop: stop,
            arrival: arrival
        )
        let jsonData = try JSONSerialization.data(withJSONObject: envelope)

        let decoder = JSONDecoder()
        let response = try decoder.decode(RESTAPIResponse<ArrivalDeparture>.self, from: jsonData)
        #expect(response.code == 200)

        let arrDep = response.entry
        #expect(arrDep.stopID == "mot:stop:5997_11622")
        #expect(arrDep.tripID == "mot:trip:33285_12345")
        #expect(arrDep.routeID == "mot:route:33285")
        #expect(arrDep.routeShortName == "31")
        #expect(arrDep.tripHeadsign == "רמות")
        #expect(arrDep.stop != nil)
        #expect(arrDep.trip != nil)
        #expect(arrDep.route != nil)
        #expect(arrDep.shapeID == "mot:shape:33285")
        #expect(arrDep.predicted == true)
        #expect(arrDep.arrivalDepartureDate > Date(timeIntervalSince1970: 0))
    }

    @Test
    func testLegStyleResolverPaletteAndContrast() {
        // Walking leg always receives neutral Apple gray
        let walkColor = MOTLegStyleResolver.resolveColor(transportColor: nil, transitLegIndex: 0, isWalk: true)
        #expect(walkColor == "#8E8E93")

        // First transit leg defaults to Blue (#007AFF)
        let leg0Color = MOTLegStyleResolver.resolveColor(transportColor: nil, transitLegIndex: 0, isWalk: false)
        #expect(leg0Color == "#007AFF")

        // Second transit leg defaults to Forest Green (#2E7D32)
        let leg1Color = MOTLegStyleResolver.resolveColor(transportColor: nil, transitLegIndex: 1, isWalk: false)
        #expect(leg1Color == "#2E7D32")
        #expect(leg0Color != leg1Color)

        // Official color is normalized to uppercase hex
        let customColor = MOTLegStyleResolver.resolveColor(transportColor: "ff5500", transitLegIndex: 0, isWalk: false)
        #expect(customColor == "#FF5500")

        // Contrast calculation: bright colors get black text, dark colors get white text
        #expect(MOTLegStyleResolver.resolveTextColor(forBackgroundColor: "#FFFFFF") == "#000000")
        #expect(MOTLegStyleResolver.resolveTextColor(forBackgroundColor: "#FFFF00") == "#000000")
        #expect(MOTLegStyleResolver.resolveTextColor(forBackgroundColor: "#007AFF") == "#FFFFFF")
        #expect(MOTLegStyleResolver.resolveTextColor(forBackgroundColor: "#2E7D32") == "#FFFFFF")
        #expect(MOTLegStyleResolver.resolveTextColor(forBackgroundColor: "#000000") == "#FFFFFF")
    }

    #if canImport(OTPKit)
    @Test
    func testItineraryMapperIntermediateStopsAndColors() throws {
        let fixtureData = try MOTTestFixtures.loadFixture(named: "ministry_getroutes_live.json")
        let responseDTO = try JSONDecoder().decode(RouteResponseDTOListServiceResponse.self, from: fixtureData)
        guard let routeDTO = responseDTO.data?.first else {
            Issue.record("Expected route DTO in fixture")
            return
        }

        let itinerary = MOTItineraryMapper.mapItinerary(
            from: routeDTO,
            fallbackOrigin: CLLocationCoordinate2D(latitude: 31.815, longitude: 35.203),
            fallbackDest: CLLocationCoordinate2D(latitude: 31.789, longitude: 35.204)
        )

        guard let itinerary = itinerary else {
            Issue.record("Expected mapped itinerary")
            return
        }

        #expect(!itinerary.legs.isEmpty)
        let transitLegs = itinerary.legs.filter { $0.transitLeg == true }
        #expect(!transitLegs.isEmpty)

        // Consecutive transit legs must have distinct colors
        if transitLegs.count >= 2 {
            #expect(transitLegs[0].routeColor != transitLegs[1].routeColor)
        }

        // Sections with intermediateStops in fixture must be mapped to Place objects
        let legWithIntermediateStops = itinerary.legs.first { ($0.intermediateStops?.count ?? 0) > 0 }
        #expect(legWithIntermediateStops != nil)
        if let stops = legWithIntermediateStops?.intermediateStops {
            #expect(!stops.isEmpty)
            for stop in stops {
                #expect(!stop.name.isEmpty)
                #expect(stop.lat >= 29.0 && stop.lat <= 34.0)
                #expect(stop.lon >= 34.0 && stop.lon <= 36.5)
                #expect(stop.vertexType == "STOP")
            }
        }
    }
    #endif
    // MARK: - Arrival identity with optional stop sequence

    private func sequenceFixtureResponse(
        scenario: String, tripID: String? = nil, stopSequence: Int? = nil
    ) async throws -> Data {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [MOTSequenceAcceptanceProtocol.self]
        sessionConfiguration.httpAdditionalHeaders = ["X-MOT-Sequence-Fixture": scenario]
        let session = URLSession(configuration: sessionConfiguration)
        defer { session.invalidateAndCancel() }
        let client = MOTHTTPClient(
            session: session,
            policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: 0),
            runtimeRegistry: TransitProviderRegistry()
        )
        let loader = MOTCompatibilityDataLoader(
            client: client, fallbackLoader: TestMockDataLoader(), cache: MOTCache()
        )
        let baseURL = try #require(URL(string: "https://sequence-fixture.invalid"))
        let url: URL
        if let tripID {
            let builder = RESTAPIURLBuilder(
                baseURL: baseURL, defaultQueryItems: [], surveyBaseURL: baseURL
            )
            url = builder.getTripArrivalDepartureAtStop(
                stopID: "mot:stop:987654321", tripID: tripID,
                serviceDate: Date(timeIntervalSince1970: 1_923_264_000),
                vehicleID: nil, stopSequence: stopSequence
            )
        } else {
            url = try #require(URL(string:
                "https://sequence-fixture.invalid/api/where/arrivals-and-departures-for-stop/mot:stop:987654321.json"
            ))
        }
        let configuration = APIServiceConfiguration(
            baseURL: baseURL, uuid: "sequence-fixture", regionIdentifier: 972
        )
        let appAPI = RESTAPIService(configuration, dataLoader: loader)
        let (bytes, _) = try await appAPI.getData(for: url)
        return bytes
    }

    @Test(arguments: ["missing", "null"])
    func testUnknownArrivalSequencesRetainBothVisitsAndTimes(_ scenario: String) async throws {
        let bytes = try await sequenceFixtureResponse(scenario: scenario)
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        let arrivals = decoded.entry.arrivalsAndDepartures

        #expect(arrivals.count == 2)
        #expect(arrivals.map(\.tripID) == [
            "mot:trip:33285_1923292800", "mot:trip:33285_1923293400"
        ])
        #expect(arrivals.allSatisfy { $0.stopSequence == nil })
        #expect(arrivals.map(\.scheduledArrival) == [
            Date(timeIntervalSince1970: 1_923_292_800),
            Date(timeIntervalSince1970: 1_923_293_400)
        ])
        let later = try #require(arrivals.last)
        #expect(later.predictedArrival == Date(timeIntervalSince1970: 1_923_293_520))
        #expect(later.predicted)
        #expect(Set(arrivals.map(\.id)).count == 2)

        let envelope = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let data = try #require(envelope["data"] as? [String: Any])
        let entry = try #require(data["entry"] as? [String: Any])
        let records = try #require(entry["arrivalsAndDepartures"] as? [[String: Any]])
        #expect(records.allSatisfy { $0["stopSequence"] == nil })
    }

    @Test(arguments: ["missing", "null"])
    func testSingleArrivalMatchesTheSecondCanonicalTripExactly(_ scenario: String) async throws {
        let bytes = try await sequenceFixtureResponse(
            scenario: scenario, tripID: "mot:trip:33285_1923293400"
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)
        let arrival = decoded.entry

        #expect(arrival.tripID == "mot:trip:33285_1923293400")
        #expect(arrival.stopSequence == nil)
        #expect(arrival.scheduledArrival == Date(timeIntervalSince1970: 1_923_293_400))
        #expect(arrival.predictedArrival == Date(timeIntervalSince1970: 1_923_293_520))
        let envelope = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let data = try #require(envelope["data"] as? [String: Any])
        let entry = try #require(data["entry"] as? [String: Any])
        #expect(entry["stopSequence"] == nil)
    }

    @Test(arguments: ["mot:trip:33285_absent", "33285_absent"])
    func testUnknownTripIdentityNeverFallsBackToTheRoute(_ tripID: String) async throws {
        do {
            _ = try await sequenceFixtureResponse(scenario: "missing", tripID: tripID)
            Issue.record("An absent trip identity must not select the route's first arrival")
        } catch APIError.requestNotFound(let response) {
            #expect(response.statusCode == 404)
        }
    }

    @Test func testKnownArrivalSequencesStayNumericIncludingZero() async throws {
        let bytes = try await sequenceFixtureResponse(scenario: "known")
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        let arrivals = decoded.entry.arrivalsAndDepartures

        #expect(arrivals.map(\.stopSequence) == [0, 3])
        let first = try #require(arrivals.first)
        #expect(first.arrivalDepartureStatus == .departing)
        let envelope = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let data = try #require(envelope["data"] as? [String: Any])
        let entry = try #require(data["entry"] as? [String: Any])
        let records = try #require(entry["arrivalsAndDepartures"] as? [[String: Any]])
        #expect(records.first?["stopSequence"] as? Int == 0)
    }

    @Test(arguments: ["mot:trip:33285_12345", "33285_12345", "12345"])
    func testExactKnownCanonicalAndLegacyAliasesRemainValid(_ tripID: String) async throws {
        let bytes = try await sequenceFixtureResponse(
            scenario: "alias", tripID: tripID, stopSequence: 3
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)

        #expect(decoded.entry.tripID == "mot:trip:33285_12345")
        #expect(decoded.entry.stopSequence == 3)
        #expect(decoded.entry.scheduledArrival == Date(timeIntervalSince1970: 1_923_292_800))
    }

    @Test(arguments: [
        "loop", "loop-known", "loop-mixed",
        "conflicting-known", "no-matching-known", "unknown-competitor"
    ])
    func testAmbiguousOrConflictingVisitIsNotNotFoundOrFirst(_ variant: String) async throws {
        let scenario: String
        let sequence: Int?
        let tripID: String
        switch variant {
        case "conflicting-known":
            scenario = "unique-known"; sequence = 9
            tripID = "mot:trip:33285_1923292800"
        case "no-matching-known":
            scenario = "loop-known"; sequence = 9
            tripID = "mot:trip:33285_loop"
        case "unknown-competitor":
            scenario = "loop-mixed"; sequence = 3
            tripID = "mot:trip:33285_loop"
        default:
            scenario = variant; sequence = nil
            tripID = "mot:trip:33285_loop"
        }

        do {
            _ = try await sequenceFixtureResponse(
                scenario: scenario, tripID: tripID, stopSequence: sequence
            )
            Issue.record("An ambiguous or conflicting visit must not select the first arrival")
        } catch let error as MOTHTTPError {
            guard case .invalidResponse = error else {
                Issue.record("Expected invalidResponse for \(variant), got \(error)")
                return
            }
        }
    }

    @Test func testKnownSequenceDisambiguatesOnlyWithinTheExactTrip() async throws {
        let bytes = try await sequenceFixtureResponse(
            scenario: "loop-known", tripID: "mot:trip:33285_loop", stopSequence: 3
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)

        #expect(decoded.entry.tripID == "mot:trip:33285_loop")
        #expect(decoded.entry.stopSequence == 3)
        #expect(decoded.entry.scheduledArrival == Date(timeIntervalSince1970: 1_923_293_400))
        #expect(decoded.entry.predictedArrival == Date(timeIntervalSince1970: 1_923_293_520))
    }

    @Test func testUnknownVisitsWithEqualSchedulesRemainDistinct() async throws {
        let bytes = try await sequenceFixtureResponse(scenario: "loop-coincident")
        let envelope = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let data = try #require(envelope["data"] as? [String: Any])
        let entry = try #require(data["entry"] as? [String: Any])
        let records = try #require(entry["arrivalsAndDepartures"] as? [[String: Any]])
        #expect(records.count == 2, "The provider and compatibility bridge supplied both observations")
        #expect(records.allSatisfy { $0["stopSequence"] == nil })

        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopArrivals>.self, from: bytes)
        let arrivals = decoded.entry.arrivalsAndDepartures
        #expect(arrivals.count == 2, "Equal schedules do not prove that unknown observations are one visit")
        #expect(Set(arrivals.map(\.id)).count == 2, "Identity-keyed rows must retain both observations")
    }

    @Test func testKnownZeroSequenceSelectsTheFirstVisitWithinTheExactTrip() async throws {
        let bytes = try await sequenceFixtureResponse(
            scenario: "loop-known", tripID: "mot:trip:33285_loop", stopSequence: 0
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)

        #expect(decoded.entry.tripID == "mot:trip:33285_loop")
        #expect(decoded.entry.stopSequence == 0)
        #expect(decoded.entry.scheduledArrival == Date(timeIntervalSince1970: 1_923_292_800))
        #expect(!decoded.entry.predicted)
    }

    @Test func testUniqueExactTripDoesNotInventARequestedSequence() async throws {
        let bytes = try await sequenceFixtureResponse(
            scenario: "unique-unknown", tripID: "mot:trip:33285_1923292800", stopSequence: 9
        )
        let decoded = try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<ArrivalDeparture>.self, from: bytes)

        #expect(decoded.entry.tripID == "mot:trip:33285_1923292800")
        #expect(decoded.entry.stopSequence == nil)
        #expect(decoded.entry.scheduledArrival == Date(timeIntervalSince1970: 1_923_292_800))
    }

}

// Per-session synthetic input for the real MOT DTO -> mapper -> bridge -> OBA
// REST decoder path. It never loads a live provider endpoint.
private nonisolated final class MOTSequenceAcceptanceProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "api.bus.gov.il" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let scenario = request.value(forHTTPHeaderField: "X-MOT-Sequence-Fixture") ?? ""
        let scenarios = [
            "missing", "null", "known", "loop", "loop-known", "loop-mixed", "loop-coincident",
            "unique-known", "unique-unknown", "alias"
        ]
        guard scenarios.contains(scenario) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let data: [String: Any]
        if url.path.hasSuffix("/Stops/GetStopFullData"), request.httpMethod == "GET" {
            data = [
                "stopcode": 987654321, "stopid": 987654322,
                "lat": 31.8, "lng": 35.2, "name": ["he": "תחנת בדיקת רצף"],
                "routesInStop": [[
                    "routeId": 33285, "routeName": "31", "routeDesc": "15031-1-0",
                    "agencyId": 16, "agencyName": "סופרבוס"
                ]]
            ]
        } else if url.path.hasSuffix("/Routes/GetNextStopTimesAndLocation"), request.httpMethod == "POST" {
            var first: [String: Any] = [
                "arrivalTime": "2030-12-12T10:00:00+02:00",
                "staticArrivalTime": "2030-12-12T10:00:00+02:00",
                "isRealTime": false, "staticTripId": NSNull(), "tripIdToDate": NSNull()
            ]
            var second: [String: Any] = [
                "arrivalTime": "2030-12-12T10:12:00+02:00",
                "staticArrivalTime": "2030-12-12T10:10:00+02:00",
                "isRealTime": true, "staticTripId": NSNull(), "tripIdToDate": NSNull()
            ]
            if scenario == "null" {
                first["stopOrder"] = NSNull()
                second["stopOrder"] = NSNull()
            }
            if scenario == "known" || scenario == "loop-known" {
                first["stopOrder"] = 0
                second["stopOrder"] = 3
            }
            if scenario.hasPrefix("loop") {
                first["staticTripId"] = "loop"
                second["staticTripId"] = "loop"
            }
            if scenario == "loop-coincident" { second["staticArrivalTime"] = first["staticArrivalTime"] }
            if scenario == "loop-mixed" { second["stopOrder"] = 3 }
            if scenario == "unique-known" || scenario == "alias" { first["stopOrder"] = 3 }
            if scenario == "alias" { first["staticTripId"] = "12345" }
            let times: [[String: Any]] = scenario.hasPrefix("unique") || scenario == "alias"
                ? [first] : [first, second]
            data = ["987654321": ["routeId": 33285, "stopTimes": times]]
        } else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        do {
            let body = try JSONSerialization.data(withJSONObject: [
                "success": true, "message": "", "data": data
            ])
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
