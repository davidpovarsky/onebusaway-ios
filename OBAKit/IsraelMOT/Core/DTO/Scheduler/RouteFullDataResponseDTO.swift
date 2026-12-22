//
//  RouteFullDataResponseDTO.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation

nonisolated public struct RouteFullDataResponseDTOServiceResponse: Codable, Sendable {
    public let data: RouteFullDataResponseDTO?
    public let success: Bool
    public let message: String?
}

nonisolated public struct RouteFullDataResponseDTO: Codable, Sendable {
    public let routeId: Int
    public let oppositeDirectionId: Int?
    public let routeName: String
    public let routeLongName: String?
    public let routeDesc: String?
    public let agencyId: Int
    public let agencyName: String
    public let cityName: String?
    public let polyline: String?
    public let stops: [StopOnRouteDTO]?
    public let specialMessages: [MOTSpecialMessageDTO]?

    public var specialMessagesState: MOTSpecialMessagesState {
        MOTSpecialMessagesState.classify(specialMessages)
    }

    public init(
        routeId: Int,
        oppositeDirectionId: Int? = nil,
        routeName: String,
        routeLongName: String? = nil,
        routeDesc: String? = nil,
        agencyId: Int,
        agencyName: String,
        cityName: String? = nil,
        polyline: String? = nil,
        stops: [StopOnRouteDTO]? = nil,
        specialMessages: [MOTSpecialMessageDTO]? = nil
    ) {
        self.routeId = routeId
        self.oppositeDirectionId = oppositeDirectionId
        self.routeName = routeName
        self.routeLongName = routeLongName
        self.routeDesc = routeDesc
        self.agencyId = agencyId
        self.agencyName = agencyName
        self.cityName = cityName
        self.polyline = polyline
        self.stops = stops
        self.specialMessages = specialMessages
    }

    private enum CodingKeys: String, CodingKey {
        case routeId
        case oppositeDirectionId
        case routeName
        case routeLongName
        case routeDesc
        case agencyId
        case agencyName
        case cityName
        case polyline
        case stops
        case specialMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routeId = try container.decode(Int.self, forKey: .routeId)
        oppositeDirectionId = try container.decodeIfPresent(Int.self, forKey: .oppositeDirectionId)
        routeName = try container.decode(String.self, forKey: .routeName)
        routeLongName = try container.decodeIfPresent(String.self, forKey: .routeLongName)
        routeDesc = try container.decodeIfPresent(String.self, forKey: .routeDesc)
        agencyId = try container.decode(Int.self, forKey: .agencyId)
        agencyName = try container.decode(String.self, forKey: .agencyName)
        cityName = try container.decodeIfPresent(String.self, forKey: .cityName)
        polyline = try container.decodeIfPresent(String.self, forKey: .polyline)
        stops = try container.decodeIfPresent([StopOnRouteDTO].self, forKey: .stops)
        // Invalid alert data is unknown; it must not discard valid transit data.
        specialMessages = try? container.decode([MOTSpecialMessageDTO].self, forKey: .specialMessages)
    }
}

nonisolated public struct RouteStopsResponseDTOServiceResponse: Codable, Sendable {
    public let data: RouteStopsContainerDTO?
    public let success: Bool
    public let message: String?
}

nonisolated public struct RouteStopsContainerDTO: Codable, Sendable {
    public let route: RouteWithStopsDTO?
}

nonisolated public struct RouteWithStopsDTO: Codable, Sendable {
    public let agencyId: Int?
    public let routeId: Int
    public let routeName: String
    public let routeLongName: String?
    public let cityName: String?
    public let stops: [StopOnRouteDTO]?
}

nonisolated public struct StopOnRouteDTO: Codable, Sendable {
    public let stopid: Int
    public let stopcode: Int
    public let name: MultiLanguageDTO?
    public let desc: String?
    public let lat: Double?
    public let lng: Double?
    public let stopSequence: Int?
    public let isPickup: Bool?
    public let isDropoff: Bool?
    public let platformNumber: String?
    public let nextStopsTimes: [NextStopTimeDTO]?
}
