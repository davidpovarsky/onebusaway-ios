//
//  RouteResponseDTO.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation

nonisolated public struct RouteResponseDTOListServiceResponse: Codable, Sendable {
    public let data: [RouteResponseDTO]?
    public let success: Bool
    public let message: String?
    public let duration: Double?
}

nonisolated public struct RouteResponseDTO: Codable, Sendable {
    public let routeId: String
    public let sections: [SectionDTO]
    public let isFutureSearch: Bool?
    public let isRouteCanceled: Bool?
    public let routeCrowdedness: Int?
    public let travelSummary: TravelSummaryDTO?
    public let specialMessages: MOTPlannerSpecialMessagesDTO?

    public init(
        routeId: String,
        sections: [SectionDTO],
        isFutureSearch: Bool? = nil,
        isRouteCanceled: Bool? = nil,
        routeCrowdedness: Int? = nil,
        travelSummary: TravelSummaryDTO? = nil,
        specialMessages: MOTPlannerSpecialMessagesDTO? = nil
    ) {
        self.routeId = routeId
        self.sections = sections
        self.isFutureSearch = isFutureSearch
        self.isRouteCanceled = isRouteCanceled
        self.routeCrowdedness = routeCrowdedness
        self.travelSummary = travelSummary
        self.specialMessages = specialMessages
    }

    private enum CodingKeys: String, CodingKey {
        case routeId
        case sections
        case isFutureSearch
        case isRouteCanceled
        case routeCrowdedness
        case travelSummary
        case specialMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routeId = try container.decode(String.self, forKey: .routeId)
        sections = try container.decode([SectionDTO].self, forKey: .sections)
        isFutureSearch = try container.decodeIfPresent(Bool.self, forKey: .isFutureSearch)
        isRouteCanceled = try container.decodeIfPresent(Bool.self, forKey: .isRouteCanceled)
        routeCrowdedness = try container.decodeIfPresent(Int.self, forKey: .routeCrowdedness)
        travelSummary = try container.decodeIfPresent(TravelSummaryDTO.self, forKey: .travelSummary)
        // Invalid alert data is unknown; it must not discard valid transit data.
        specialMessages = try? container.decode(MOTPlannerSpecialMessagesDTO.self, forKey: .specialMessages)
    }
}

nonisolated public struct SectionDTO: Codable, Sendable {
    public let type: String?
    public let departure: StationDataDTO?
    public let arrival: StationDataDTO?
    public let polyline: String?
    public let transport: TransportDTO?
    public let agency: AgencyDTO?
    public let travelSummary: TravelSummaryDTO?
    public let intermediateStops: [IntermediateStopDTO]?
    public let actions: [MOTActionDTO]?
    public let arialDistance: Double?
    public let specialMessages: MOTPlannerSpecialMessagesDTO?

    public init(
        type: String? = nil,
        departure: StationDataDTO? = nil,
        arrival: StationDataDTO? = nil,
        polyline: String? = nil,
        transport: TransportDTO? = nil,
        agency: AgencyDTO? = nil,
        travelSummary: TravelSummaryDTO? = nil,
        intermediateStops: [IntermediateStopDTO]? = nil,
        actions: [MOTActionDTO]? = nil,
        arialDistance: Double? = nil,
        specialMessages: MOTPlannerSpecialMessagesDTO? = nil
    ) {
        self.type = type
        self.departure = departure
        self.arrival = arrival
        self.polyline = polyline
        self.transport = transport
        self.agency = agency
        self.travelSummary = travelSummary
        self.intermediateStops = intermediateStops
        self.actions = actions
        self.arialDistance = arialDistance
        self.specialMessages = specialMessages
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case departure
        case arrival
        case polyline
        case transport
        case agency
        case travelSummary
        case intermediateStops
        case actions
        case arialDistance
        case specialMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        departure = try container.decodeIfPresent(StationDataDTO.self, forKey: .departure)
        arrival = try container.decodeIfPresent(StationDataDTO.self, forKey: .arrival)
        polyline = try container.decodeIfPresent(String.self, forKey: .polyline)
        transport = try container.decodeIfPresent(TransportDTO.self, forKey: .transport)
        agency = try container.decodeIfPresent(AgencyDTO.self, forKey: .agency)
        travelSummary = try container.decodeIfPresent(TravelSummaryDTO.self, forKey: .travelSummary)
        intermediateStops = try container.decodeIfPresent([IntermediateStopDTO].self, forKey: .intermediateStops)
        actions = try container.decodeIfPresent([MOTActionDTO].self, forKey: .actions)
        arialDistance = try container.decodeIfPresent(Double.self, forKey: .arialDistance)
        // Invalid alert data is unknown; it must not discard valid transit data.
        specialMessages = try? container.decode(MOTPlannerSpecialMessagesDTO.self, forKey: .specialMessages)
    }
}

nonisolated public struct MOTActionDTO: Codable, Sendable {
    public let action: String?
    public let duration: Double?
    public let instruction: String?
    public let length: Double?
    public let offset: Int?
    public let direction: String?
    public let severity: String?
}

nonisolated public struct StationDataDTO: Codable, Sendable {
    public let time: String?
    public let hourTimeString: String?
    public let place: PlaceDTO?
    public let nextStopsTimes: [RouteStopAtStop]?
}

nonisolated public struct PlaceDTO: Codable, Sendable {
    public let name: String?
    public let type: String?
    public let location: CoordinateDTO?
    public let code: String?
    public let platformNumber: String?
}

nonisolated public struct TransportDTO: Codable, Sendable {
    public let mode: String?
    public let name: String?
    public let shortName: String?
    public let longName: String?
    public let headsign: String?
    public let color: String?
    public let routeId: Int?
}

nonisolated public struct AgencyDTO: Codable, Sendable {
    public let id: String?
    public let name: String?
    public let website: String?
}

nonisolated public struct TravelSummaryDTO: Codable, Sendable {
    public let duration: Int?
    public let length: Int?
    public let price: [PriceDTO]?
}

nonisolated public struct PriceDTO: Codable, Sendable {
    public let profileId: Int?
    public let profileName: MultiLanguageDTO?
    public let singleRidePrice: Double?
    public let dailyPrice: Double?
    public let monthlyPrice: Double?
}

nonisolated public struct IntermediateStopDTO: Codable, Sendable {
    public let departure: StationDataDTO?
}

nonisolated public struct MultiLanguageDTO: Codable, Sendable {
    public let he: String?
    public let en: String?
    public let ar: String?

    public init(he: String? = nil, en: String? = nil, ar: String? = nil) {
        self.he = he
        self.en = en
        self.ar = ar
    }
}

nonisolated public struct RouteStopAtStop: Codable, Sendable {
    public let tripIdToDate: Int?
    public let staticTripId: String?
    public let arrivalTime: String?
    public let minutesToArrival: Double?
    public let isRealTime: Bool?
    public let routeLocation: CoordinateDTO?
}
