//
//  MOTHTTPClient.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation

/// HTTP client responsible for executing requests against MOT APIs with resilience,
/// F5 WAF detection, and structured error propagation.
public actor MOTHTTPClient {
    private let session: URLSession
    private let policy: MOTRequestPolicy
    private let backoff: MOTBackoff
    private let runtimeRegistry: TransitProviderRegistry

    public init(
        session: URLSession = .shared,
        policy: MOTRequestPolicy = .standard,
        runtimeRegistry: TransitProviderRegistry = .shared
    ) {
        self.session = session
        self.policy = policy
        self.backoff = MOTBackoff()
        self.runtimeRegistry = runtimeRegistry
    }

    private func profile(for url: URL) -> MOTHeaderProfile {
        let path = url.path.lowercased()
        if path.contains("route-planner-prod") {
            return .planner
        } else if path.contains("mot-scheduler-prod") {
            return .scheduler
        }
        return .default
    }

    /// Performs a GET request and decodes the response into the specified Decodable type.
    public func get<T: Decodable>(_ url: URL, decodeAs: T.Type = T.self) async throws -> T {
        let request = MOTRequestBuilder.buildRequest(
            url: url,
            method: "GET",
            profile: profile(for: url),
            timeoutInterval: policy.timeoutInterval
        )

        return try await decodedResponse(for: request, as: T.self)
    }

    /// Performs a POST request with an Encodable body and decodes the response.
    public func post<B: Encodable, T: Decodable>(_ url: URL, body: B, decodeAs: T.Type = T.self) async throws -> T {
        let bodyData = try JSONEncoder().encode(body)
        let request = MOTRequestBuilder.buildRequest(
            url: url,
            method: "POST",
            profile: profile(for: url),
            body: bodyData,
            timeoutInterval: policy.timeoutInterval
        )

        return try await decodedResponse(for: request, as: T.self)
    }

    private func observation(for request: URLRequest) -> TransitServiceObservation? {
        guard let url = request.url,
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        let service: TransitProviderService
        switch profile(for: url) {
        case .planner: service = .planner
        case .scheduler: service = .scheduler
        case .default: return nil
        }
        return runtimeRegistry.beginObservation(for: service)
    }

    private func decodedResponse<T: Decodable>(for request: URLRequest, as type: T.Type) async throws -> T {
        try Task.checkCancellation()
        let observation = observation(for: request)
        do {
            let (data, _) = try await executeTransport(request: request)
            let value = try decode(data: data, as: T.self)
            try Task.checkCancellation()
            recordEnvelope(data, for: observation, decodedPayload: true)
            return value
        } catch {
            recordFailure(error, for: observation)
            throw error
        }
    }

    private func recordEnvelope(_ data: Data, for observation: TransitServiceObservation?, decodedPayload: Bool) {
        guard let observation else { return }
        let result: TransitServiceResult
        if let envelope = try? JSONDecoder().decode(RuntimeEnvelope.self, from: data) {
            if !envelope.success {
                result = .failure(.providerFailure)
            } else if !envelope.hasData {
                result = .failure(.invalidPayload)
            } else {
                // Raw transport has not checked the requested payload type. Only
                // typed get/post may turn a well-formed envelope into availability.
                guard decodedPayload else { return }
                result = .success
            }
        } else {
            result = .failure(.invalidPayload)
        }
        runtimeRegistry.record(result, for: observation)
    }

    private func recordFailure(_ error: Error, for observation: TransitServiceObservation?) {
        guard let observation, !Task.isCancelled, !(error is CancellationError),
              (error as? URLError)?.code != .cancelled else { return }
        // Body encoding occurs before an observation is issued. URL construction
        // errors are local input failures, not evidence of service health.
        if let urlError = error as? URLError,
           urlError.code == .badURL || urlError.code == .unsupportedURL {
            return
        }
        let reason: TransitServiceFailure
        switch error {
        case MOTHTTPError.networkFailure: reason = .transport
        case MOTHTTPError.decodingError, MOTHTTPError.invalidResponse: reason = .invalidPayload
        case MOTHTTPError.serviceError: reason = .providerFailure
        default: reason = .httpResponse
        }
        runtimeRegistry.record(.failure(reason), for: observation)
    }

    /// Executes a raw URLRequest, preserving its transport contract. Known MOT
    /// endpoints report proven failures; availability requires typed get/post decoding.
    public func execute(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        let observation = observation(for: request)
        do {
            let result = try await executeTransport(request: request)
            try Task.checkCancellation()
            recordEnvelope(result.0, for: observation, decodedPayload: false)
            return result
        } catch {
            recordFailure(error, for: observation)
            throw error
        }
    }

    private func executeTransport(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var currentAttempt = 0
        while true {
            try Task.checkCancellation()
            currentAttempt += 1
            do {
                let (data, response) = try await session.data(for: request)
                try Task.checkCancellation()
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw MOTHTTPError.invalidResponse(expected: "HTTPURLResponse", actual: nil)
                }

                // HTTP 403 alone does not establish F5/WAF interference.
                // F5 HTML includes "The requested URL was rejected" and a
                // support ID; normal APIs can also return 403 for other reasons.
                if httpResponse.statusCode == 403 {
                    throw Self.classifyForbiddenResponse(String(data: data, encoding: .utf8) ?? "")
                }

                // Check for Rate Limiting 429
                if httpResponse.statusCode == 429 {
                    let seconds = Self.retryAfterSeconds(
                        httpResponse.value(forHTTPHeaderField: "Retry-After")
                    )
                    let budget = max(0, min(policy.timeoutInterval, backoff.maxDelay))
                    // Never retry sooner than a valid server instruction. Return a
                    // typed rate-limit result when the wait exceeds this request's budget.
                    if currentAttempt <= policy.maxRetryAttempts,
                       seconds.map({ TimeInterval($0) <= budget }) ?? true {
                        let delay = seconds.map { TimeInterval($0) }
                            ?? min(budget, backoff.delay(forAttempt: currentAttempt))
                        try await Task.sleep(for: .seconds(delay))
                        continue
                    }
                    throw MOTHTTPError.rateLimited(retryAfterSeconds: seconds)
                }

                // Check for Service Unavailable 503
                if httpResponse.statusCode == 503 {
                    if currentAttempt <= policy.maxRetryAttempts {
                        let delay = backoff.delay(forAttempt: currentAttempt)
                        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        continue
                    }
                    let bodyString = String(data: data, encoding: .utf8)
                    throw MOTHTTPError.serviceUnavailable(statusCode: 503, message: bodyString)
                }

                guard (200...299).contains(httpResponse.statusCode) else {
                    let bodyString = String(data: data, encoding: .utf8)
                    throw MOTHTTPError.httpError(statusCode: httpResponse.statusCode, responseBody: bodyString)
                }

                return (data, httpResponse)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as MOTHTTPError {
                throw error
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                if let urlError = error as? URLError,
                   urlError.code == .badURL || urlError.code == .unsupportedURL {
                    throw urlError
                }
                if currentAttempt <= policy.maxRetryAttempts {
                    let delay = backoff.delay(forAttempt: currentAttempt)
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    continue
                }
                throw MOTHTTPError.networkFailure(message: error.localizedDescription)
            }
        }
    }

    private nonisolated struct RuntimeEnvelope: Decodable {
        let success: Bool
        let hasData: Bool

        private enum CodingKeys: String, CodingKey { case success, data }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            success = try container.decode(Bool.self, forKey: .success)
            if container.contains(.data) {
                let isNull = try container.decodeNil(forKey: .data)
                hasData = !isNull
            } else {
                hasData = false
            }
        }
    }

    /// Parse Retry-After delta-seconds or the standard HTTP date, without
    /// allowing invalid durations to reach the sleep API.
    nonisolated static func retryAfterSeconds(_ raw: String?, now: Date = Date()) -> Int? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        if let seconds = Int(value) {
            return seconds >= 0 ? seconds : nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = formatter.date(from: value) else { return nil }
        return Int(exactly: max(0, ceil(date.timeIntervalSince(now))))
    }

    private func decode<T: Decodable>(data: Data, as type: T.Type) throws -> T {
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(T.self, from: data)
        } catch {
            throw MOTHTTPError.decodingError(message: error.localizedDescription)
        }
    }

    /// Offline-testable classification: an HTTP 403 is not necessarily F5.
    public nonisolated static func classifyForbiddenResponse(_ body: String) -> MOTHTTPError {
        let looksLikeF5 = body.localizedCaseInsensitiveContains("The requested URL was rejected")
            || body.localizedCaseInsensitiveContains("F5 site:")
            || body.localizedCaseInsensitiveContains("Please consult with your administrator")
        if looksLikeF5 {
            return .wafBlocked(supportID: extractF5SupportID(from: body))
        }
        return .httpError(statusCode: 403, responseBody: body)
    }

    private nonisolated static func extractF5SupportID(from body: String) -> String? {
        guard body.localizedCaseInsensitiveContains("support ID") else { return nil }
        // Real F5 responses can use hexadecimal UUIDs, not only digits.
        let pattern = "support\\s+ID(?:\\s+is)?\\s*[:#]?\\s*([A-Fa-f0-9-]{8,})"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: body, options: [], range: NSRange(location: 0, length: body.utf16.count)) else {
            return nil
        }
        guard let range = Range(match.range(at: 1), in: body) else { return nil }
        return String(body[range])
    }
}
