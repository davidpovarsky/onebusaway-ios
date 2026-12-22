//
//  IsraelRouteDirectionFormatter.swift
//  IsraelMOT
//
//  Authoritative destination and origin parsing for Israeli transit headsigns.
//

import Foundation

public struct IsraelRouteDirectionResult: Sendable, Equatable {
    public let destination: String
    public let origin: String?
    public let rawText: String

    public init(destination: String, origin: String?, rawText: String) {
        self.destination = destination
        self.origin = origin
        self.rawText = rawText
    }

    /// Destination and optional origin for parent accessibility sentences that
    /// already supply their own localized "to" prefix.
    public var spokenDestination: String {
        if let origin, !origin.isEmpty {
            return "\(destination), מוצא: \(origin)"
        }
        return destination
    }

    /// Accessibility VoiceOver representation for a standalone title.
    public var accessibilityLabel: String {
        "אל \(spokenDestination)"
    }

}

public enum IsraelRouteDirectionFormatter {

    /// Standardizes headsign string by splitting distinct origin and destination names.
    /// Safely handles bidirectional markers ("<->", "↔", " - ") without corrupting single destinations.
    public static func format(headsign: String, routeLongName: String? = nil) -> IsraelRouteDirectionResult {
        let trimmedHeadsign = headsign.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackText = (routeLongName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let text = !trimmedHeadsign.isEmpty ? trimmedHeadsign : fallbackText

        guard !text.isEmpty else {
            return IsraelRouteDirectionResult(destination: "", origin: nil, rawText: "")
        }

        if let pair = endpoints(in: text) {
            return IsraelRouteDirectionResult(destination: pair.destination, origin: pair.origin, rawText: text)
        }

        // Some MOT arrivals carry only the destination in tripHeadsign. A full
        // route name can recover the origin, but only when the destination
        // exactly matches one verified endpoint. This also handles reverse
        // directions without guessing from the route's printed order.
        if !trimmedHeadsign.isEmpty, let pair = endpoints(in: fallbackText) {
            let destination = stripLeadingLineNumber(from: trimmedHeadsign)
            if pair.origin != pair.destination {
                if destination == pair.destination {
                    return IsraelRouteDirectionResult(destination: destination, origin: pair.origin, rawText: text)
                }
                if destination == pair.origin {
                    return IsraelRouteDirectionResult(destination: destination, origin: pair.destination, rawText: text)
                }
            }
        }
        return IsraelRouteDirectionResult(destination: text, origin: nil, rawText: text)
    }

    private static func endpoints(in text: String) -> (origin: String, destination: String)? {
        let normalized = text
            .replacingOccurrences(of: "<->", with: "↔")
            .replacingOccurrences(of: "< - >", with: "↔")
            .replacingOccurrences(of: "<—>", with: "↔")
            .replacingOccurrences(of: " - ", with: " ↔ ")
        let parts = normalized.split(separator: "↔", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2 else { return nil }
        let origin = stripLeadingLineNumber(from: parts[0])
        let destination = stripLeadingLineNumber(from: parts[1])
        guard !origin.isEmpty, !destination.isEmpty else { return nil }
        return (origin, destination)
    }

    private static func stripLeadingLineNumber(from string: String) -> String {
        let pattern = #"^[0-9]+[א-תa-zA-Z]?\s+"#
        if let range = string.range(of: pattern, options: .regularExpression) {
            return String(string[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return string
    }
}
