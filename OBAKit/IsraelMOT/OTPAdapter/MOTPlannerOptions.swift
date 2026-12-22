//
//  MOTPlannerOptions.swift
//  IsraelMOT
//

import Foundation

private nonisolated final class MOTPlannerOptionsBundleToken: NSObject {}

/// Options used by the official MOT planner. Time limits are minutes, not
/// OTPKit's maximum walking distance in meters.
/// Contract: route.bus.gov.il/chunk-PCGESSUS.js, SHA-256
/// fd43352d2fb5e65e09067977f603a2996e38efbc215d6fa4434eef23fadcb35e.
nonisolated public struct MOTPlannerOptions: Codable, Equatable, Sendable {
    nonisolated public enum SortOrder: Int, Codable, CaseIterable, Sendable {
        case frequencyAndTravelTime = 0
        case shortestTime = 1
        case leastWalkingTime = 2
        case fewestTransfers = 3
    }

    /// Original UI keys, in the official default selection order.
    nonisolated public enum Transportation: String, Codable, CaseIterable, Sendable {
        case bus
        case carmelit
        case lightRail
        case publicTaxi
        case rahbalit
        case train
    }

    nonisolated public enum ValidationError: LocalizedError, Equatable, Sendable {
        case noTransportations
        case invalidWalkMinutes(Int)
        case invalidTravelMinutes(Int)

        public var errorDescription: String? {
            let bundle = Bundle(for: MOTPlannerOptionsBundleToken.self)
            switch self {
            case .noTransportations:
                return NSLocalizedString(
                    "mot_planner_options.validation.no_transportations",
                    bundle: bundle,
                    value: "Select at least one transport type.",
                    comment: "Local MOT planner validation: no transport type is selected."
                )
            case .invalidWalkMinutes:
                return NSLocalizedString(
                    "mot_planner_options.validation.walk_minutes",
                    bundle: bundle,
                    value: "Maximum walking time must be between 0 and 120 minutes.",
                    comment: "Local MOT planner validation: walking time is outside the supported UI range."
                )
            case .invalidTravelMinutes:
                return NSLocalizedString(
                    "mot_planner_options.validation.travel_minutes",
                    bundle: bundle,
                    value: "Maximum travel time must be between 0 and 600 minutes.",
                    comment: "Local MOT planner validation: total travel time is outside the supported UI range."
                )
            }
        }
    }

    public static let walkMinutesRange = 0...120
    public static let travelMinutesRange = 0...600
    public static let `default` = MOTPlannerOptions()

    public var allowsTransfers: Bool
    public var maxWalkMinutes: Int
    public var maxTravelMinutes: Int
    public var sortOrder: SortOrder
    public var selectedTransportations: [Transportation]

    public init(
        allowsTransfers: Bool = true,
        maxWalkMinutes: Int = 120,
        maxTravelMinutes: Int = 600,
        sortOrder: SortOrder = .frequencyAndTravelTime,
        selectedTransportations: [Transportation] = Transportation.allCases
    ) {
        self.allowsTransfers = allowsTransfers
        self.maxWalkMinutes = maxWalkMinutes
        self.maxTravelMinutes = maxTravelMinutes
        self.sortOrder = sortOrder
        self.selectedTransportations = selectedTransportations
    }

    /// These are the official web UI's bounds; backend behavior beyond them,
    /// and any conversion from a walking distance, are deliberately not assumed.
    public func validate() throws {
        guard !selectedTransportations.isEmpty else {
            throw ValidationError.noTransportations
        }
        guard Self.walkMinutesRange.contains(maxWalkMinutes) else {
            throw ValidationError.invalidWalkMinutes(maxWalkMinutes)
        }
        guard Self.travelMinutesRange.contains(maxTravelMinutes) else {
            throw ValidationError.invalidTravelMinutes(maxTravelMinutes)
        }
    }

    public var transportationsForInitialUse: [String] {
        selectedTransportations.map(\.rawValue)
    }

    /// Reproduce the official setTransportations mapping. The initial choices
    /// are also sent separately, including publicTaxi, whose behavior must not
    /// be inferred from the absence of an explicit mapping arm.
    public var transportations: [String] {
        var result: [String] = []
        for transportation in selectedTransportations {
            switch transportation {
            case .bus:
                result.append(contentsOf: ["bus", "privateBus"])
            case .train:
                result.append("regionalTrain")
            case .carmelit, .lightRail, .rahbalit:
                if !result.contains("lightRail") {
                    result.append("lightRail")
                }
            case .publicTaxi:
                break
            }
        }
        return result
    }
}
