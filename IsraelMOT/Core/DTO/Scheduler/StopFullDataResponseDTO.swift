//
//  StopFullDataResponseDTO.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation

nonisolated public struct StopFullDataResponseDTOServiceResponse: Codable, Sendable {
    public let data: StopFullDataResponseDTO?
    public let success: Bool
    public let message: String?
}

nonisolated public struct StopFullDataResponseDTO: Codable, Sendable {
    public let name: MultiLanguageDTO?
    public let cityName: String?
    public let streetName: String?
    public let streetNumber: String?
    public let stopcode: Int
    public let stopid: Int
    public let lat: Double
    public let lng: Double
    public let routesInStop: [RouteInStopDTO]?
    public let isCanceled: Bool?
    public let platformNumber: String?
    public let specialMessages: [MOTSpecialMessageDTO]?

    public var specialMessagesState: MOTSpecialMessagesState {
        MOTSpecialMessagesState.classify(specialMessages)
    }

    public init(
        name: MultiLanguageDTO? = nil,
        cityName: String? = nil,
        streetName: String? = nil,
        streetNumber: String? = nil,
        stopcode: Int,
        stopid: Int,
        lat: Double,
        lng: Double,
        routesInStop: [RouteInStopDTO]? = nil,
        isCanceled: Bool? = nil,
        platformNumber: String? = nil,
        specialMessages: [MOTSpecialMessageDTO]? = nil
    ) {
        self.name = name
        self.cityName = cityName
        self.streetName = streetName
        self.streetNumber = streetNumber
        self.stopcode = stopcode
        self.stopid = stopid
        self.lat = lat
        self.lng = lng
        self.routesInStop = routesInStop
        self.isCanceled = isCanceled
        self.platformNumber = platformNumber
        self.specialMessages = specialMessages
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case cityName
        case streetName
        case streetNumber
        case stopcode
        case stopid
        case lat
        case lng
        case routesInStop
        case isCanceled
        case platformNumber
        case specialMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(MultiLanguageDTO.self, forKey: .name)
        cityName = try container.decodeIfPresent(String.self, forKey: .cityName)
        streetName = try container.decodeIfPresent(String.self, forKey: .streetName)
        streetNumber = try container.decodeIfPresent(String.self, forKey: .streetNumber)
        stopcode = try container.decode(Int.self, forKey: .stopcode)
        stopid = try container.decode(Int.self, forKey: .stopid)
        lat = try container.decode(Double.self, forKey: .lat)
        lng = try container.decode(Double.self, forKey: .lng)
        routesInStop = try container.decodeIfPresent([RouteInStopDTO].self, forKey: .routesInStop)
        isCanceled = try container.decodeIfPresent(Bool.self, forKey: .isCanceled)
        platformNumber = try container.decodeIfPresent(String.self, forKey: .platformNumber)
        // Invalid alert data is unknown; it must not discard valid transit data.
        specialMessages = try? container.decode([MOTSpecialMessageDTO].self, forKey: .specialMessages)
    }
}

nonisolated public struct RouteInStopDTO: Codable, Sendable {
    public let routeId: Int
    public let oppositeDirectionId: Int?
    public let routeName: String // e.g. "31"
    public let routeLongName: String?
    public let routeDesc: String? // e.g. "15031-1-0"
    public let agencyId: Int?
    public let agencyName: String?
    public let destinationName: String?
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
        agencyId: Int? = nil,
        agencyName: String? = nil,
        destinationName: String? = nil,
        specialMessages: [MOTSpecialMessageDTO]? = nil
    ) {
        self.routeId = routeId
        self.oppositeDirectionId = oppositeDirectionId
        self.routeName = routeName
        self.routeLongName = routeLongName
        self.routeDesc = routeDesc
        self.agencyId = agencyId
        self.agencyName = agencyName
        self.destinationName = destinationName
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
        case destinationName
        case specialMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routeId = try container.decode(Int.self, forKey: .routeId)
        oppositeDirectionId = try container.decodeIfPresent(Int.self, forKey: .oppositeDirectionId)
        routeName = try container.decode(String.self, forKey: .routeName)
        routeLongName = try container.decodeIfPresent(String.self, forKey: .routeLongName)
        routeDesc = try container.decodeIfPresent(String.self, forKey: .routeDesc)
        agencyId = try container.decodeIfPresent(Int.self, forKey: .agencyId)
        agencyName = try container.decodeIfPresent(String.self, forKey: .agencyName)
        destinationName = try container.decodeIfPresent(String.self, forKey: .destinationName)
        // Invalid alert data is unknown; it must not discard valid transit data.
        specialMessages = try? container.decode([MOTSpecialMessageDTO].self, forKey: .specialMessages)
    }
}

nonisolated public struct NearbyStopsResponseDTOServiceResponse: Codable, Sendable {
    public let data: [StopFullDataResponseDTO]?
    public let success: Bool
    public let message: String?
}
