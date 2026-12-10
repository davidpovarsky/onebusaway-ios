//
//  MOTHTTPClientTests.swift
//  IsraelMOTTests
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation
import Testing
import CoreLocation
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct MOTHTTPClientTests {

    @Test
    func testMOTEndpointsURLs() {
        let endpoints = MOTEndpoints()

        // 1. Stop full data URL
        let stopURL = endpoints.stopFullDataURL(stopCode: MOTStopCode(5997))
        #expect(stopURL.absoluteString.contains("Stops/GetStopFullData"))
        #expect(stopURL.absoluteString.contains("stopCode=5997"))

        // 2. Route full data URL
        let routeURL = endpoints.routeFullDataURL(routeID: MOTRouteID(33285))
        #expect(routeURL.absoluteString.contains("Routes/GetRouteFullData"))
        #expect(routeURL.absoluteString.contains("routeId=33285"))

        // 3. Route stops URL
        let stopsURL = endpoints.routeStopsURL(routeID: MOTRouteID(33285))
        #expect(stopsURL.absoluteString.contains("Routes/GetRouteStops"))
        #expect(stopsURL.absoluteString.contains("RouteId=33285"))

        // 4. Search locations URL
        let searchURL = endpoints.searchLocationsURL(query: "ירושלים")
        #expect(searchURL.absoluteString.contains("AutoComplete/SearchLocations"))

        // 5. Trip planning URL
        let planningURL = endpoints.getRoutesURL()
        #expect(planningURL.absoluteString.contains("RoutePlanning/GetRoutes"))
    }

    @Test
    func testMOTBackoffIntervals() {
        let backoff = MOTBackoff(baseDelay: 0.5, maxDelay: 5.0)

        let d1 = backoff.delay(forAttempt: 1)
        let d2 = backoff.delay(forAttempt: 2)
        let d10 = backoff.delay(forAttempt: 10)

        #expect(d1 >= 0.35)
        #expect(d2 >= d1 || d2 > 0)
        #expect(d10 <= 6.5) // capped at maxDelay + jitter (5.0 * 1.2 = 6.0)
    }

    @Test
    func testMOTCacheStoreAndRetrieve() async {
        let cache = MOTCache()
        let stop = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "שרי ישראל", en: "Sarei Yisrael", ar: nil),
            cityName: "ירושלים",
            streetName: "שרי ישראל",
            location: CLLocationCoordinate2D(latitude: 31.78913, longitude: 35.20465)
        )

        await cache.setStop(stop, code: stop.code, ttl: 60)
        let retrieved = await cache.getStop(code: stop.code)
        #expect(retrieved?.code == stop.code)

        let missing = await cache.getStop(code: MOTStopCode(99999))
        #expect(missing == nil)
    }

    @Test
    func testMOTIdentityStore() async {
        let store = MOTIdentityStore()
        let code = MOTStopCode(5997)
        let internalID = MOTStopInternalID(11622)

        await store.register(code: code, internalID: internalID)
        let resolvedInternal = await store.internalID(for: code)
        let resolvedCode = await store.code(for: internalID)

        #expect(resolvedInternal == internalID)
        #expect(resolvedCode == code)
    }

    @Test
    func testNormal403IsNotMisclassifiedAsF5() {
        let result = MOTHTTPClient.classifyForbiddenResponse(
            #"{"error":"Forbidden","status":403}"#
        )
        if case .httpError(let statusCode, _) = result {
            #expect(statusCode == 403)
        } else {
            Issue.record("An ordinary JSON 403 was incorrectly reported as an F5 firewall block")
        }
    }

    @Test
    func testRealF5HTMLExtractsUUIDSupportID() {
        let body = """
        The requested URL was rejected. Please consult with your administrator.
        Your support ID is 4a23d2ee-e048-4ca2-9c91-661591630882
        Error 403 - Forbidden
        F5 site: sds3-tel
        """
        let result = MOTHTTPClient.classifyForbiddenResponse(body)
        if case .wafBlocked(let supportID) = result {
            #expect(supportID == "4a23d2ee-e048-4ca2-9c91-661591630882")
        } else {
            Issue.record("Genuine F5 HTML must be classified as a firewall block")
        }
    }

    @Test
    func testMOTHTTPErrorDescriptions() {
        let wafError = MOTHTTPError.wafBlocked(supportID: "test-support-1234")
        #expect(wafError.localizedDescription.contains("test-support-1234") || wafError.localizedDescription.contains("F5"))

        let rateLimitError = MOTHTTPError.rateLimited(retryAfterSeconds: 30)
        #expect(rateLimitError.localizedDescription.contains("30") || rateLimitError.localizedDescription.contains("בקשות"))
    }

    // MARK: - Deterministic HTTP transport acceptance (no live MOT requests)

    private func fixtureClient(retries: Int = 0) -> MOTHTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTHTTPAcceptanceURLProtocol.self]
        return MOTHTTPClient(session: URLSession(configuration: config),
                             policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: retries))
    }

    private func fixtureURL(_ path: String) throws -> URL {
        try #require(URL(string: "https://mot-fixtures.invalid/" + path))
    }

    @Test
    func testTransportReturnsActualSuccessAndServiceFailureEnvelopes() async throws {
        let client = fixtureClient()
        let success: MOTHTTPAcceptancePayload = try await client.get(fixtureURL("success"))
        #expect(success.success)
        let failure: MOTHTTPAcceptancePayload = try await client.get(fixtureURL("service-false"))
        #expect(!failure.success)
        #expect(failure.message == "fixture service unavailable")
    }

    @Test(arguments: [400, 403, 404])
    func testTransportPreservesHTTPErrorStatus(_ code: Int) async throws {
        let client = fixtureClient()
        do {
            let _: MOTHTTPAcceptancePayload = try await client.get(fixtureURL("status-\(code)"))
            Issue.record("Expected HTTP failure, not successful data")
        } catch MOTHTTPError.httpError(let status, _) {
            #expect(status == code)
        } catch {
            Issue.record("Wrong error type: \(error)")
        }
    }

    @Test
    func testTransportPreservesRateLimitAndServerWait() async throws {
        let client = fixtureClient(retries: 2)
        do {
            let _: MOTHTTPAcceptancePayload = try await client.get(fixtureURL("rate-limit"))
            Issue.record("Expected typed rate-limit response")
        } catch MOTHTTPError.rateLimited(let seconds) {
            #expect(seconds == 60)
        } catch {
            Issue.record("Wrong error type: \(error)")
        }
    }

    @Test
    func testTransportPreservesUnavailableService() async throws {
        do {
            let _: MOTHTTPAcceptancePayload = try await fixtureClient().get(fixtureURL("status-503"))
            Issue.record("Expected typed unavailable-service response")
        } catch MOTHTTPError.serviceUnavailable(let code, _) {
            #expect(code == 503)
        } catch {
            Issue.record("Wrong error type: \(error)")
        }
    }

    @Test
    func testTransportReportsTimeoutInsteadOfEmptyData() async throws {
        do {
            let _: MOTHTTPAcceptancePayload = try await fixtureClient().get(fixtureURL("timeout"))
            Issue.record("Expected a network error")
        } catch MOTHTTPError.networkFailure(let message) {
            #expect(!message.isEmpty)
        } catch {
            Issue.record("Wrong error type: \(error)")
        }
    }

    @Test
    func testTransportReportsMalformedResponse() async throws {
        do {
            let _: MOTHTTPAcceptancePayload = try await fixtureClient().get(fixtureURL("invalid-json"))
            Issue.record("Expected a decoding error")
        } catch MOTHTTPError.decodingError(let message) {
            #expect(!message.isEmpty)
        } catch {
            Issue.record("Wrong error type: \(error)")
        }
    }

    @Test
    func testTransportPreservesCancellation() async throws {
        do {
            let _: MOTHTTPAcceptancePayload = try await fixtureClient(retries: 2).get(fixtureURL("cancelled"))
            Issue.record("Cancellation must not become successful data")
        } catch is CancellationError {
            // Expected; do not retry a cancelled URLSession request.
        } catch {
            Issue.record("Cancellation was incorrectly translated: \(error)")
        }
    }

    @Test
    func testRetryAfterSupportsStandardFormats() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(MOTHTTPClient.retryAfterSeconds(" 60 ", now: now) == 60)
        #expect(MOTHTTPClient.retryAfterSeconds("0", now: now) == 0)
        #expect(MOTHTTPClient.retryAfterSeconds(nil, now: now) == nil)
        #expect(MOTHTTPClient.retryAfterSeconds("unknown", now: now) == nil)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        #expect(MOTHTTPClient.retryAfterSeconds(formatter.string(from: now.addingTimeInterval(45)), now: now) == 45)
        #expect(MOTHTTPClient.retryAfterSeconds(formatter.string(from: now.addingTimeInterval(-1)), now: now) == 0)
    }

}


private nonisolated struct MOTHTTPAcceptancePayload: Decodable, Sendable {
    let success: Bool
    let message: String?
}

/// Immutable local response fixtures; URLSession never accesses a public endpoint.
private nonisolated final class MOTHTTPAcceptanceURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "mot-fixtures.invalid" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        if url.path == "/timeout" || url.path == "/cancelled" {
            client?.urlProtocol(self, didFailWithError: URLError(url.path == "/timeout" ? .timedOut : .cancelled))
            return
        }

        let status: Int
        let body: String
        var headers = ["Content-Type": "application/json"]
        switch url.path {
        case "/success":
            status = 200
            body = #"{"success":true}"#
        case "/service-false":
            status = 200
            body = #"{"success":false,"message":"fixture service unavailable"}"#
        case "/invalid-json":
            status = 200
            body = "not JSON"
        case "/rate-limit":
            status = 429
            headers["retry-after"] = "60"
            body = #"{"success":false}"#
        default:
            status = Int(url.lastPathComponent.replacingOccurrences(of: "status-", with: "")) ?? 500
            body = #"{"success":false}"#
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
