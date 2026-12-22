//
//  MOTSpecialMessageDTO.swift
//  IsraelMOT
//

import Foundation

/// Provider message text uses full language names, unlike planner place names.
/// Keep the original text; an absent or blank translation falls back to Hebrew.
nonisolated public struct MOTSpecialMessageTextDTO: Codable, Hashable, Sendable {
    public let id: Int?
    public let hebrew: String?
    public let english: String?
    public let arabic: String?

    public init(id: Int? = nil, hebrew: String? = nil, english: String? = nil, arabic: String? = nil) {
        self.id = id
        self.hebrew = hebrew
        self.english = english
        self.arabic = arabic
    }

    public func localizedText(languageCode: String) -> String? {
        let language = Locale(identifier: languageCode).language.languageCode?.identifier ?? languageCode
        let preferred: String?
        switch language {
        case "he": preferred = hebrew
        case "en": preferred = english
        case "ar": preferred = arabic
        default: preferred = nil
        }
        return Self.nonBlank(preferred) ?? Self.nonBlank(hebrew)
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }
}

/// The known message fields supplied by existing full-data responses.
/// No publication timestamp or severity is inferred from event dates or effects.
nonisolated public struct MOTSpecialMessageDTO: Codable, Hashable, Sendable {
    public let id: Int?
    public let messageId: String?
    public let fromDate: String?
    public let toDate: String?
    public let fromDateToShow: String?
    public let toDateToShow: String?
    public let agencyId: Int?
    public let routeId: Int?
    public let routeDesc: String?
    public let stopId: Int?
    public let stopCode: Int?
    public let stopName: String?
    public let allAffectedRoutesNames: [String]?
    public let cause: MOTSpecialMessageTextDTO?
    public let effect: MOTSpecialMessageTextDTO?
    public let header: MOTSpecialMessageTextDTO?
    public let desc: MOTSpecialMessageTextDTO?

    public init(
        id: Int? = nil,
        messageId: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil,
        fromDateToShow: String? = nil,
        toDateToShow: String? = nil,
        agencyId: Int? = nil,
        routeId: Int? = nil,
        routeDesc: String? = nil,
        stopId: Int? = nil,
        stopCode: Int? = nil,
        stopName: String? = nil,
        allAffectedRoutesNames: [String]? = nil,
        cause: MOTSpecialMessageTextDTO? = nil,
        effect: MOTSpecialMessageTextDTO? = nil,
        header: MOTSpecialMessageTextDTO? = nil,
        desc: MOTSpecialMessageTextDTO? = nil
    ) {
        self.id = id
        self.messageId = messageId
        self.fromDate = fromDate
        self.toDate = toDate
        self.fromDateToShow = fromDateToShow
        self.toDateToShow = toDateToShow
        self.agencyId = agencyId
        self.routeId = routeId
        self.routeDesc = routeDesc
        self.stopId = stopId
        self.stopCode = stopCode
        self.stopName = stopName
        self.allAffectedRoutesNames = allAffectedRoutesNames
        self.cause = cause
        self.effect = effect
        self.header = header
        self.desc = desc
    }
}

/// Missing data is not a successful zero-message response.
nonisolated public enum MOTSpecialMessagesState: String, Codable, Sendable {
    case missing
    case explicitEmpty
    case supplied

    public static func classify(_ messages: [MOTSpecialMessageDTO]?) -> Self {
        guard let messages else { return .missing }
        return messages.isEmpty ? .explicitEmpty : .supplied
    }
}

/// Planner responses keep route and stop scopes separate. A null section
/// container and an explicitly empty container remain different after decoding.
nonisolated public struct MOTPlannerSpecialMessagesDTO: Codable, Hashable, Sendable {
    public let routeMessages: [MOTSpecialMessageDTO]?
    public let stopMessages: [MOTSpecialMessageDTO]?

    public init(routeMessages: [MOTSpecialMessageDTO]? = nil, stopMessages: [MOTSpecialMessageDTO]? = nil) {
        self.routeMessages = routeMessages
        self.stopMessages = stopMessages
    }

    private enum CodingKeys: String, CodingKey {
        case routeMessages, stopMessages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routeMessages = try? container.decode([MOTSpecialMessageDTO].self, forKey: .routeMessages)
        stopMessages = try? container.decode([MOTSpecialMessageDTO].self, forKey: .stopMessages)
    }

    public var routeMessagesState: MOTSpecialMessagesState {
        MOTSpecialMessagesState.classify(routeMessages)
    }

    public var stopMessagesState: MOTSpecialMessagesState {
        MOTSpecialMessagesState.classify(stopMessages)
    }
}
