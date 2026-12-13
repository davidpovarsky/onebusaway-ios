//
//  MOTServiceAlertMapper.swift
//  IsraelMOT
//

import Foundation

#if canImport(OTPKit)
import OTPKit
#endif

/// One provider collection retains its scope and its missing-versus-empty state.
/// Snapshots keep the original languages, so a cache hit is localized when read.
nonisolated public struct MOTServiceAlertCollection: Sendable {
    public let messages: [MOTSpecialMessageDTO]?
    public let routeIDs: Set<Int>
    public let stopCodes: Set<Int>

    public init(messages: [MOTSpecialMessageDTO]?, routeIDs: Set<Int> = [], stopCodes: Set<Int> = []) {
        self.messages = messages
        self.routeIDs = routeIDs
        self.stopCodes = stopCodes
    }
}

nonisolated public struct MOTServiceAlertSnapshot: Sendable {
    public let collections: [MOTServiceAlertCollection]

    public init(collections: [MOTServiceAlertCollection]) {
        self.collections = collections
    }

    public static let missing = MOTServiceAlertSnapshot(collections: [])

    public static func stop(_ dto: StopFullDataResponseDTO) -> Self {
        var collections = [
            MOTServiceAlertCollection(messages: dto.specialMessages, stopCodes: [dto.stopcode])
        ]
        if let routes = dto.routesInStop {
            collections += routes.map {
                MOTServiceAlertCollection(
                    messages: $0.specialMessages,
                    routeIDs: [$0.routeId],
                    stopCodes: [dto.stopcode]
                )
            }
        } else {
            collections.append(MOTServiceAlertCollection(messages: nil))
        }
        return Self(collections: collections)
    }


    /// The route aggregate is authoritative for an itinerary. Section collections
    /// remain separate DTO data and do not establish route-level completeness.
    public static func planner(_ dto: RouteResponseDTO) -> Self {
        Self(collections: [
            MOTServiceAlertCollection(messages: dto.specialMessages?.routeMessages),
            MOTServiceAlertCollection(messages: dto.specialMessages?.stopMessages)
        ])
    }

    public static func route(_ dto: RouteFullDataResponseDTO) -> Self {
        Self(collections: [
            MOTServiceAlertCollection(messages: dto.specialMessages, routeIDs: [dto.routeId])
        ])
    }
}

nonisolated public struct MOTServiceAlertText: Hashable, Sendable {
    public let value: String
    public let language: String
}

nonisolated public struct MOTServiceAlert: Sendable {
    public let id: String
    public let title: MOTServiceAlertText?
    public let message: MOTServiceAlertText?
    public let reason: String?
    public let effect: String?
    public let validFrom: Date?
    public let validUntil: Date?
    public var routeIDs: Set<Int>
    public var stopCodes: Set<Int>
}

nonisolated public struct MOTServiceAlertsPayload: Sendable {
    public let alerts: [MOTServiceAlert]
    public let isComplete: Bool

    public var state: MOTSpecialMessagesState {
        if !alerts.isEmpty { return .supplied }
        return isComplete ? .explicitEmpty : .missing
    }
}

nonisolated public enum MOTServiceAlertMapper {
    /// A message ID is never resolved by first/last-write wins. Identical content
    /// can refer to several routes; conflicting content is omitted as incomplete.
    public static func map(
        _ snapshot: MOTServiceAlertSnapshot,
        languageCode: String = Locale.current.language.languageCode?.identifier ?? "he"
    ) -> MOTServiceAlertsPayload {
        var isComplete = !snapshot.collections.isEmpty
        var order: [String] = []
        var alerts: [String: MOTServiceAlert] = [:]
        var contents: [String: Content] = [:]
        var conflicts = Set<String>()

        for collection in snapshot.collections {
            guard let messages = collection.messages else {
                isComplete = false
                continue
            }
            for dto in messages {
                guard let rawID = nonblank(dto.messageId) else {
                    isComplete = false
                    continue
                }
                let id = "mot:alert:\(rawID.trimmingCharacters(in: .whitespacesAndNewlines))"
                let content = Content(dto)
                if let previous = contents[id], previous != content {
                    conflicts.insert(id)
                    alerts.removeValue(forKey: id)
                    isComplete = false
                }
                guard !conflicts.contains(id) else { continue }
                contents[id] = content

                let title = translated(dto.header, languageCode: languageCode)
                let message = translated(dto.desc, languageCode: languageCode)
                guard title != nil || message != nil else {
                    isComplete = false
                    continue
                }

                var routeIDs = collection.routeIDs
                var stopCodes = collection.stopCodes
                if let routeID = dto.routeId { routeIDs.insert(routeID) }
                if let stopCode = dto.stopCode { stopCodes.insert(stopCode) }

                if var previous = alerts[id] {
                    previous.routeIDs.formUnion(routeIDs)
                    previous.stopCodes.formUnion(stopCodes)
                    alerts[id] = previous
                    continue
                }

                let window = validWindow(from: dto.fromDate, until: dto.toDate)
                alerts[id] = MOTServiceAlert(
                    id: id,
                    title: title,
                    message: message,
                    reason: translated(dto.cause, languageCode: languageCode)?.value,
                    effect: translated(dto.effect, languageCode: languageCode)?.value,
                    validFrom: window?.0,
                    validUntil: window?.1,
                    routeIDs: routeIDs,
                    stopCodes: stopCodes
                )
                order.append(id)
            }
        }

        return MOTServiceAlertsPayload(alerts: order.compactMap { alerts[$0] }, isComplete: isComplete)
    }


    #if canImport(OTPKit)
    public static func plannerAlerts(
        from dto: RouteResponseDTO,
        languageCode: String = Locale.current.language.languageCode?.identifier ?? "he"
    ) -> ItineraryServiceAlerts {
        let payload = map(.planner(dto), languageCode: languageCode)
        return ItineraryServiceAlerts(
            alerts: payload.alerts.map {
                ItineraryServiceAlert(
                    id: $0.id,
                    title: $0.title?.value,
                    message: $0.message?.value,
                    validFrom: $0.validFrom,
                    validUntil: $0.validUntil
                )
            },
            isComplete: payload.isComplete
        )
    }
    #endif

    private nonisolated struct Content: Equatable, Sendable {
        let header: MOTSpecialMessageTextDTO?
        let message: MOTSpecialMessageTextDTO?
        let cause: MOTSpecialMessageTextDTO?
        let effect: MOTSpecialMessageTextDTO?
        let from: String?
        let until: String?
        let fromToShow: String?
        let untilToShow: String?

        init(_ dto: MOTSpecialMessageDTO) {
            header = dto.header
            message = dto.desc
            cause = dto.cause
            effect = dto.effect
            from = dto.fromDate
            until = dto.toDate
            fromToShow = dto.fromDateToShow
            untilToShow = dto.toDateToShow
        }
    }

    private static func nonblank(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }

    private static func translated(_ text: MOTSpecialMessageTextDTO?, languageCode: String) -> MOTServiceAlertText? {
        guard let text else { return nil }
        let language = languageCode.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "he"
        let preferred: String?
        switch language {
        case "en": preferred = text.english
        case "ar": preferred = text.arabic
        default: preferred = text.hebrew
        }
        if let value = nonblank(preferred) {
            return MOTServiceAlertText(value: value, language: ["en", "ar"].contains(language) ? language : "he")
        }
        return nonblank(text.hebrew).map { MOTServiceAlertText(value: $0, language: "he") }
    }

    private static func validWindow(from: String?, until: String?) -> (Date, Date)? {
        // Scheduler alert bounds are full timestamps, not arrival-time-only
        // strings. A missing end must not activate OBA's distantFuture fallback.
        func timestamp(_ raw: String?) -> Date? {
            guard let raw = nonblank(raw)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  raw.range(of: #"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}"#, options: .regularExpression) != nil else { return nil }
            return MOTDateParser.parse(raw)
        }
        guard let start = timestamp(from), let end = timestamp(until), end >= start else { return nil }
        return (start, end)
    }
}
