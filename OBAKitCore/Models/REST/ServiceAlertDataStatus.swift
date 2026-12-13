//
//  ServiceAlertDataStatus.swift
//  OBAKitCore
//

import Foundation

/// Optional provider metadata. A missing field preserves the original OBA
/// contract; an explicit missing state must not be presented as zero alerts.
nonisolated public struct ServiceAlertDataStatus: Codable, Hashable, Sendable {
    public enum State: String, Codable, Sendable {
        case missing
        case explicitEmpty
        case supplied
    }

    public let state: State
    public let isComplete: Bool

    public init(state: State, isComplete: Bool) {
        self.state = state
        self.isComplete = isComplete
    }

    /// An incomplete reference graph cannot establish an empty alert collection.
    public func resolving(expectedIDs: [String], resolvedIDs: [String]) -> Self {
        guard Set(expectedIDs) != Set(resolvedIDs) else { return self }
        return Self(state: resolvedIDs.isEmpty ? .missing : .supplied, isComplete: false)
    }
}
