//
//  MOTTripPlanningAPIService.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation
import CoreLocation

#if canImport(OTPKit)
import OTPKit
#endif

/// Adapter conforming to OTPKit's APIService protocol, dispatching requests
/// to the MOT route planner backend at api.bus.gov.il.
nonisolated public final class MOTTripPlanningAPIService: Sendable {
    private let client: MOTHTTPClient
    private let endpoints: MOTEndpoints
    private let optionsProvider: @Sendable () async -> MOTPlannerOptions
    private let now: @Sendable () -> Date
    public let baseURL: URL

    public init(
        baseURL: URL = URL(string: "https://api.bus.gov.il/prod/route-planner-prod/api/")!,
        client: MOTHTTPClient = MOTHTTPClient(),
        now: @escaping @Sendable () -> Date = { Date() },
        optionsProvider: @escaping @Sendable () async -> MOTPlannerOptions = { .default }
    ) {
        self.baseURL = baseURL
        self.endpoints = MOTEndpoints(plannerBase: baseURL)
        self.client = client
        self.now = now
        self.optionsProvider = optionsProvider
    }

    /// Serializes the selected instant like the MOT passenger UI: UTC with
    /// milliseconds. Calendar-day and clock selection remain in Israel time.
    public static func formatRequestDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

#if canImport(OTPKit)
nonisolated extension MOTTripPlanningAPIService: APIService {
    /// The current MOT adapter implements public transit with walking access.
    /// Standalone walking, driving and cycling must not silently become transit.
    static var enabledTransportModes: [TransportMode] { [.transit] }

    public func fetchPlan(_ request: TripPlanRequest) async throws -> OTPResponse {
        try Task.checkCancellation()
        let modes = request.wireTransportModes
        guard modes.contains(.transit), modes.allSatisfy({ $0 == .transit || $0 == .walk }) else {
            let description = request.transportModes.isEmpty
                ? "לא נבחרה תחבורה ציבורית"
                : request.transportModes.map(\.displayName).joined(separator: ", ")
            throw MOTTripPlanningError.unsupportedTravelMode(description)
        }
        guard request.viaPoint == nil else {
            throw MOTTripPlanningError.unsupportedTravelMode("מסלול דרך נקודת ביניים")
        }

        // Read a single coherent snapshot. UI/store mutation during a request
        // cannot mix fields from different option selections.
        let plannerOptions = await optionsProvider()
        try Task.checkCancellation()
        try plannerOptions.validate()

        let originDTO = AddressResponseDTO(
            addressDetails: AddressLocationDTO(label: "Origin"),
            coordinates: CoordinateDTO(lat: request.origin.latitude, lng: request.origin.longitude)
        )
        let destinationDTO = AddressResponseDTO(
            addressDetails: AddressLocationDTO(label: "Destination"),
            coordinates: CoordinateDTO(lat: request.destination.latitude, lng: request.destination.longitude)
        )

        // OTPKit keeps the selected calendar day and clock time separately.
        // Preserve both in the MOT service's timezone, even when the time
        // picker's carrier date falls in a different daylight-saving season.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem") ?? TimeZone(secondsFromGMT: 7200)!
        var components = calendar.dateComponents([.year, .month, .day], from: request.date)
        let clock = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: request.time)
        components.hour = clock.hour
        components.minute = clock.minute
        components.second = clock.second
        components.nanosecond = clock.nanosecond
        guard let selectedDateTime = calendar.date(from: components) else {
            throw MOTTripPlanningError.serverError("לא ניתן לעבד את התאריך והשעה שנבחרו.")
        }
        let isoDate = Self.formatRequestDate(selectedDateTime)

        let isFuture = request.arriveBy || selectedDateTime.timeIntervalSince(now()) > 60 * 60

        let optionsDTO = GetRoutesOptionsDTO(
            isAccessible: request.wheelchairAccessible,
            changes: plannerOptions.allowsTransfers,
            transportations: plannerOptions.transportations,
            sortBy: plannerOptions.sortOrder.rawValue,
            maxTravelTime: plannerOptions.maxTravelMinutes,
            maxWalkTime: plannerOptions.maxWalkMinutes,
            transportationsForInitialUse: plannerOptions.transportationsForInitialUse,
            arrivalTime: request.arriveBy ? isoDate : nil,
            departureTime: request.arriveBy ? nil : isoDate
        )

        let requestedRoute = RequestedRouteDTO(
            origin: originDTO,
            destination: destinationDTO,
            stop: nil,
            options: optionsDTO
        )

        let returnedOptions = ReturnedRouteOptionsDTO(
            language: "he",
            isFutureSearch: isFuture
        )

        let requestDTO = GetRoutesRequestDTO(
            route: requestedRoute,
            returnedRouteOptions: returnedOptions,
            userIp: nil
        )

        let url = endpoints.getRoutesURL()

        do {
            let response: RouteResponseDTOListServiceResponse = try await client.post(url, body: requestDTO)
            guard response.success else {
                throw MOTHTTPError.serviceError(message: response.message ?? "")
            }
            guard let routes = response.data else {
                throw MOTHTTPError.invalidResponse(expected: "GetRoutes data array", actual: nil)
            }
            guard !routes.isEmpty else {
                throw MOTTripPlanningError.noRoutesFound
            }
            let result = MOTItineraryMapper.map(
                from: response,
                requestOrigin: request.origin,
                requestDest: request.destination
            )
            // A nonempty payload whose routes cannot be mapped is incomplete
            // server data, not evidence that no journey exists.
            guard let itineraries = result.plan?.itineraries, !itineraries.isEmpty else {
                throw MOTHTTPError.invalidResponse(
                    expected: "GetRoutes routes with usable sections and times",
                    actual: "No usable itineraries"
                )
            }
            return result
        } catch let error as MOTHTTPError {
            switch error {
            case .wafBlocked(let supportID):
                throw MOTTripPlanningError.wafBlocked(supportID: supportID)
            default:
                throw MOTTripPlanningError.serverError(error.localizedDescription)
            }
        }
    }
}
#endif
