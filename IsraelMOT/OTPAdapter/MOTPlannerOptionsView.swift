//
//  MOTPlannerOptionsView.swift
//  OBAKit
//

import SwiftUI
import OBAKitCore

/// Replaces OTP distance/optimization controls with the provider's actual units.
struct MOTPlannerOptionsView: View {
    @ObservedObject var store: MOTPlannerOptionsStore

    var body: some View {
        Group {
            Section(localized("sort.title", "Route order")) {
                Picker(localized("sort.title", "Route order"), selection: $store.options.sortOrder) {
                    ForEach(MOTPlannerOptions.SortOrder.allCases, id: \.rawValue) { order in
                        Text(title(for: order)).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("israel.planner.options.sort")

                Toggle(localized("transfers", "Allow transfers"), isOn: $store.options.allowsTransfers)
                    .accessibilityIdentifier("israel.planner.options.transfers")
            }

            Section(localized("time_limits", "Time limits")) {
                Stepper(value: $store.options.maxWalkMinutes, in: MOTPlannerOptions.walkMinutesRange) {
                    LabeledContent(
                        localized("walk_minutes", "Maximum walking time (minutes)"),
                        value: store.options.maxWalkMinutes.formatted()
                    )
                }
                .accessibilityIdentifier("israel.planner.options.walk_minutes")

                Stepper(value: $store.options.maxTravelMinutes, in: MOTPlannerOptions.travelMinutesRange) {
                    LabeledContent(
                        localized("travel_minutes", "Maximum journey time (minutes)"),
                        value: store.options.maxTravelMinutes.formatted()
                    )
                }
                .accessibilityIdentifier("israel.planner.options.travel_minutes")
            }

            Section(localized("transport.title", "Transport types")) {
                ForEach(MOTPlannerOptions.Transportation.allCases, id: \.rawValue) { transportation in
                    Toggle(title(for: transportation), isOn: selection(for: transportation))
                        .accessibilityIdentifier("israel.planner.options.transport." + transportation.rawValue)
                }
                if store.options.selectedTransportations.isEmpty {
                    Text(MOTPlannerOptions.ValidationError.noTransportations.localizedDescription)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("israel.planner.options.validation")
                }
            }

            Section {
                Button(localized("reset", "Reset journey options")) {
                    store.reset()
                }
                .accessibilityIdentifier("israel.planner.options.reset")
            }
        }
    }

    private func selection(for transportation: MOTPlannerOptions.Transportation) -> Binding<Bool> {
        Binding(
            get: { store.options.selectedTransportations.contains(transportation) },
            set: { selected in
                var selections = Set(store.options.selectedTransportations)
                if selected {
                    selections.insert(transportation)
                } else {
                    selections.remove(transportation)
                }
                store.options.selectedTransportations = MOTPlannerOptions.Transportation.allCases.filter {
                    selections.contains($0)
                }
            }
        )
    }

    private func title(for order: MOTPlannerOptions.SortOrder) -> String {
        switch order {
        case .frequencyAndTravelTime: localized("sort.recommended", "Frequency and journey time")
        case .shortestTime: localized("sort.fastest", "Fastest journey")
        case .leastWalkingTime: localized("sort.least_walking", "Least walking")
        case .fewestTransfers: localized("sort.fewest_transfers", "Fewest transfers")
        }
    }

    private func title(for transportation: MOTPlannerOptions.Transportation) -> String {
        switch transportation {
        case .bus: localized("transport.bus", "Bus")
        case .carmelit: localized("transport.carmelit", "Carmelit")
        case .lightRail: localized("transport.light_rail", "Light rail")
        case .publicTaxi: localized("transport.public_taxi", "Shared taxi")
        case .rahbalit: localized("transport.cable_car", "Cable car")
        case .train: localized("transport.train", "Train")
        }
    }

    private func localized(_ suffix: String, _ fallback: String) -> String {
        OBALoc(
            "mot_planner_options." + suffix,
            value: fallback,
            comment: "Israel Ministry of Transport journey option."
        )
    }
}
