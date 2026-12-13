//
//  ServiceAlertPresentation.swift
//  OBAKit
//

import SwiftUI
import OBAKitCore

/// The notice is independent of the number of supplied messages. No count is
/// shown for missing data, while a partial collection keeps its useful messages.
enum ServiceAlertNotice: Equatable {
    case unavailable
    case partial

    init?(status: ServiceAlertDataStatus?) {
        guard let status else { return nil }
        switch status.state {
        case .missing:
            self = .unavailable
        case .supplied where !status.isComplete:
            self = .partial
        case .explicitEmpty where !status.isComplete:
            self = .unavailable
        default:
            return nil
        }
    }

    var text: String {
        switch self {
        case .unavailable:
            return OBALoc(
                "mot_alerts.unavailable",
                value: "Service alert information is unavailable.",
                comment: "Neutral notice when MOT did not supply service alert information."
            )
        case .partial:
            return OBALoc(
                "mot_alerts.partial",
                value: "Some service alert information is unavailable.",
                comment: "Neutral notice shown alongside supplied MOT alerts when collection is incomplete."
            )
        }
    }
}

/// The route sheet already owns a navigation stack. A local detail sheet carries
/// the supplied alert object instead of looking it up in an unrelated alert store.
struct RouteServiceAlertDetailSheet: View {
    let alert: ServiceAlert

    @Environment(\.dismiss) private var dismiss

    static func displayableWindows(for alert: ServiceAlert) -> [ServiceAlert.TimeWindow] {
        // The legacy OBA decoder uses distantFuture for an omitted end. It is
        // not a provider-supplied date, and reversed bounds are not a range.
        alert.activeWindows.filter { $0.to != .distantFuture && $0.to >= $0.from }.sorted()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let title = alert.summary?.value, !title.isEmpty {
                        Text(title)
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let message = alert.situationDescription?.value, !message.isEmpty {
                        Text(message)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("serviceAlertMessage")
                    }
                    ForEach(Self.displayableWindows(for: alert), id: \.self) { window in
                        Text(
                            window.from.formatted(date: .abbreviated, time: .shortened)
                                + " – " + window.to.formatted(date: .abbreviated, time: .shortened)
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle(Strings.serviceAlert)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Strings.close) { dismiss() }
                }
            }
        }
    }
}
