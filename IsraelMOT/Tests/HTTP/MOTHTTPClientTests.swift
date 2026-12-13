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

    private func fixtureClient(retries: Int = 0, registry: TransitProviderRegistry = TransitProviderRegistry()) -> MOTHTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTHTTPAcceptanceURLProtocol.self]
        return MOTHTTPClient(session: URLSession(configuration: config),
                             policy: MOTRequestPolicy(timeoutInterval: 1, maxRetryAttempts: retries),
                             runtimeRegistry: registry)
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


    @Test(arguments: ["route-planner-prod", "mot-scheduler-prod"])
    func testHealthUsesDecodedEmptySuccessAndReportsFailureRecovery(servicePath: String) async throws {
        let registry = TransitProviderRegistry()
        let client = fixtureClient(registry: registry)
        let service: TransitProviderService = servicePath == "route-planner-prod" ? .planner : .scheduler
        let other: TransitProviderService = service == .planner ? .scheduler : .planner
        func endpoint(_ name: String) throws -> URL {
            try fixtureURL("prod/\(servicePath)/api/he/\(name)")
        }
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth[service] == .unknown)
        let empty: MOTHTTPRuntimePayload = try await client.get(endpoint("success-empty"))
        #expect(empty.data == [])
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth[service] == .available)

        let failure: MOTHTTPRuntimePayload = try await client.get(endpoint("service-false"))
        #expect(!failure.success, "Runtime reporting must preserve the caller's original envelope")
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth[service] == .unavailable(.providerFailure))

        let recovered: MOTHTTPRuntimePayload = try await client.post(
            endpoint("success-empty"), body: ["fixture": true])
        #expect(recovered.data == [])
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth[service] == .available)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth[other] == .unknown)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .unknown)
        #expect(registry.provider(for: .israelMOT)?.isAvailable == true)
    }

    @Test(arguments: ["invalid-json", "invalid-data", "success-missing", "success-null", "timeout", "status-503", "status-403"])
    func testFailureDoesNotBecomeAnAvailableService(path: String) async throws {
        let registry = TransitProviderRegistry()
        let client = fixtureClient(registry: registry)
        let url = try fixtureURL("prod/route-planner-prod/api/he/\(path)")
        do {
            let _: MOTHTTPRuntimePayload = try await client.get(url)
            #expect(path == "success-missing" || path == "success-null",
                    "Only optional data may preserve a decoded envelope for the caller's own guard")
        } catch {
            #expect(path != "success-missing" && path != "success-null")
        }
        let reason: TransitServiceFailure
        switch path {
        case "timeout": reason = .transport
        case "status-503", "status-403": reason = .httpResponse
        default: reason = .invalidPayload
        }
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .unavailable(reason))
    }

    @Test
    func testCancellationAndLocalEncodingOrURLFailureKeepPriorHealth() async throws {
        let registry = TransitProviderRegistry()
        let client = fixtureClient(registry: registry)
        registry.record(.success, for: registry.beginObservation(for: .planner))
        do {
            let _: MOTHTTPRuntimePayload = try await client.get(
                fixtureURL("prod/route-planner-prod/api/he/cancelled"))
            Issue.record("Expected cancellation")
        } catch is CancellationError {
        }
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .available)
        do {
            let _: MOTHTTPRuntimePayload = try await client.post(
                fixtureURL("prod/route-planner-prod/api/he/invalid-json"),
                body: MOTUnencodableRuntimeBody())
            Issue.record("Expected local body encoding failure")
        } catch is EncodingError {
        }
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .available)
        do {
            let _: MOTHTTPRuntimePayload = try await client.get(
                fixtureURL("prod/route-planner-prod/api/he/bad-url"))
            Issue.record("Expected local URL failure")
        } catch let error as URLError {
            #expect(error.code == .badURL)
        }
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .available)
    }

    @Test
    func testOtherEndpointsDoNotChangeMOTHealth() async throws {
        let registry = TransitProviderRegistry()
        let _: MOTHTTPRuntimePayload = try await fixtureClient(registry: registry).get(fixtureURL("success-empty"))
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth == TransitProviderRuntimeHealth())
    }

    @Test
    func testRawTransportDoesNotTreatMalformedSuccessBodyAsHealthy() async throws {
        let registry = TransitProviderRegistry()
        let client = fixtureClient(registry: registry)
        let url = try fixtureURL("prod/mot-scheduler-prod/api/he/invalid-json")
        let (bytes, response) = try await client.execute(request: URLRequest(url: url))
        #expect(response.statusCode == 200)
        #expect(String(data: bytes, encoding: .utf8) == "not JSON")
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.scheduler == .unavailable(.invalidPayload))
    }

    @Test(arguments: ["success-empty", "invalid-data"])
    func testRawWellFormedUntypedPayloadDoesNotInventAvailability(path: String) async throws {
        let registry = TransitProviderRegistry()
        let client = fixtureClient(registry: registry)
        let url = try fixtureURL("prod/mot-scheduler-prod/api/he/\(path)")
        let expectedBody = path == "success-empty"
            ? #"{"success":true,"data":[]}"#
            : #"{"success":true,"data":"invalid"}"#
        let (bytes, response) = try await client.execute(request: URLRequest(url: url))
        #expect(response.statusCode == 200)
        #expect(String(data: bytes, encoding: .utf8) == expectedBody)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.scheduler == .unknown)

        registry.record(.failure(.transport), for: registry.beginObservation(for: .scheduler))
        let (repeatedBytes, repeatedResponse) = try await client.execute(request: URLRequest(url: url))
        #expect(repeatedResponse.statusCode == 200)
        #expect(repeatedBytes == bytes, "Raw callers must retain the exact transport response")
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.scheduler == .unavailable(.transport))
    }

    @Test(.timeLimit(.minutes(1)))
    func testOlderResponseAcrossClientsCannotReplaceNewerFailure() async throws {
        let registry = TransitProviderRegistry()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MOTRuntimeGatedProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let olderClient = MOTHTTPClient(session: session, policy: MOTRequestPolicy(timeoutInterval: 5, maxRetryAttempts: 0), runtimeRegistry: registry)
        let newerClient = MOTHTTPClient(session: session, policy: MOTRequestPolicy(timeoutInterval: 5, maxRetryAttempts: 0), runtimeRegistry: registry)
        let id = UUID().uuidString
        let olderURL = try #require(URL(string: "https://mot-health.invalid/prod/route-planner-prod/api/he/older-\(id)"))
        let newerURL = try #require(URL(string: "https://mot-health.invalid/prod/route-planner-prod/api/he/newer-\(id)"))
        async let older = olderClient.get(olderURL, decodeAs: MOTHTTPRuntimePayload.self)
        try await MOTRuntimeGatedProtocol.gate.waitForRequest(olderURL)
        async let newer = newerClient.get(newerURL, decodeAs: MOTHTTPRuntimePayload.self)
        try await MOTRuntimeGatedProtocol.gate.waitForRequest(newerURL)
        MOTRuntimeGatedProtocol.gate.complete(newerURL, body: #"{"success":false,"data":[]}"#)
        let newerPayload = try await newer
        #expect(newerPayload.success == false)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .unavailable(.providerFailure))
        MOTRuntimeGatedProtocol.gate.complete(olderURL, body: #"{"success":true,"data":[]}"#)
        let olderPayload = try await older
        #expect(olderPayload.data == [])
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .unavailable(.providerFailure))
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
        if ["timeout", "cancelled", "bad-url"].contains(url.lastPathComponent) {
            let code: URLError.Code = url.lastPathComponent == "timeout" ? .timedOut : (url.lastPathComponent == "cancelled" ? .cancelled : .badURL)
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        }

        let status: Int
        let body: String
        var headers = ["Content-Type": "application/json"]
        switch url.lastPathComponent {
        case "success":
            status = 200
            body = #"{"success":true}"#
        case "success-empty":
            status = 200
            body = #"{"success":true,"data":[]}"#
        case "success-missing":
            status = 200
            body = #"{"success":true}"#
        case "success-null":
            status = 200
            body = #"{"success":true,"data":null}"#
        case "invalid-data":
            status = 200
            body = #"{"success":true,"data":"invalid"}"#
        case "service-false":
            status = 200
            body = #"{"success":false,"message":"fixture service unavailable"}"#
        case "invalid-json":
            status = 200
            body = "not JSON"
        case "rate-limit":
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


private nonisolated struct MOTHTTPRuntimePayload: Decodable, Sendable {
    let success: Bool
    let data: [Int]?
}

private nonisolated struct MOTUnencodableRuntimeBody: Encodable, Sendable {
    func encode(to encoder: Encoder) throws {
        throw EncodingError.invalidValue("fixture", .init(codingPath: [], debugDescription: "Local fixture cannot encode"))
    }
}

/// A separate transport gate keeps ordering deterministic without sleeps, remote requests or shared registry state.
private nonisolated final class MOTRuntimeGatedProtocol: URLProtocol, @unchecked Sendable {
    static let gate = MOTRuntimeRequestGate()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard request.url?.host == "mot-health.invalid" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self.gate.accept(self)
    }
    override func stopLoading() {
        if let url = request.url { Self.gate.remove(url) }
    }

    func complete(body: String) {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private nonisolated final class MOTRuntimeRequestGate: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URL: MOTRuntimeGatedProtocol] = [:]
    private var waiters: [URL: AsyncStream<Void>.Continuation] = [:]

    func accept(_ request: MOTRuntimeGatedProtocol) {
        guard let url = request.request.url else { return }
        lock.lock()
        requests[url] = request
        let waiter = waiters.removeValue(forKey: url)
        lock.unlock()
        waiter?.yield(())
        waiter?.finish()
    }

    func waitForRequest(_ url: URL) async throws {
        let arrivals = AsyncStream<Void>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            lock.lock()
            if requests[url] != nil {
                lock.unlock()
                continuation.yield(())
                continuation.finish()
            } else {
                waiters[url] = continuation
                lock.unlock()
            }
        }
        defer { removeWaiter(url) }
        var iterator = arrivals.makeAsyncIterator()
        guard await iterator.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
    }

    private func removeWaiter(_ url: URL) {
        lock.lock()
        let waiter = waiters.removeValue(forKey: url)
        lock.unlock()
        waiter?.finish()
    }

    func complete(_ url: URL, body: String) {
        lock.lock()
        let request = requests.removeValue(forKey: url)
        lock.unlock()
        request?.complete(body: body)
    }

    func remove(_ url: URL) {
        lock.lock()
        requests.removeValue(forKey: url)
        let waiter = waiters.removeValue(forKey: url)
        lock.unlock()
        waiter?.finish()
    }
}
