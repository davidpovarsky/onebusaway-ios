//
//  MOTPlannerOptionsStore.swift
//  OBAKit
//

import Combine
import Foundation

/// Israel-only planning preferences. Request services read one value snapshot.
@MainActor
final class MOTPlannerOptionsStore: ObservableObject {
    static let shared = MOTPlannerOptionsStore()
    static let preferenceKey = "israel.mot.planner.options.v1"

    @Published var options: MOTPlannerOptions {
        didSet { persistIfValid() }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        options = .default
        if let data = defaults.data(forKey: Self.preferenceKey),
           let saved = try? JSONDecoder().decode(MOTPlannerOptions.self, from: data) {
            do {
                try saved.validate()
                options = saved
            } catch {
                // An unsupported saved value must not become a planning request.
                // Preserve the original bytes until the rider saves valid options.
            }
        }
    }

    func reset() {
        options = .default
    }

    private func persistIfValid() {
        do {
            try options.validate()
            let data = try JSONEncoder().encode(options)
            defaults.set(data, forKey: Self.preferenceKey)
        } catch {
            // The view exposes invalid local selection; keep the last valid save.
        }
    }
}
