//
//  MOTProviderSettingsView.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (Multi-Provider Architecture)
//

import SwiftUI

public struct MOTProviderSettingsView: View {
    @ObservedObject private var store = TransitProviderSelectionStore.shared
    @State private var catalogState: CatalogState = .loading

    private enum CatalogState {
        case loading
        case available(Int)
        case unavailable
    }

    public init() {}

    public var body: some View {
        List {
            Section(header: Text("ספקי תחבורה ונותני שירות")) {
                ForEach(TransitProviderRegistry.shared.allProviders) { provider in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(provider.displayName)
                                .font(.headline)
                            Spacer()
                            if store.activeProviderID == provider.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.blue)
                            } else if !provider.isAvailable {
                                Text("לא זמין")
                                    .font(.caption)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.2))
                                    .cornerRadius(4)
                            }
                        }

                        Text(provider.localizedDescription)
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        if let status = provider.statusMessage {
                            HStack {
                                Text("מצב:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(status)
                                    .font(.caption)
                                    .bold()
                                    .foregroundColor(provider.isAvailable ? .green : .orange)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if provider.isAvailable {
                            _ = store.selectProvider(provider.id)
                        }
                    }
                    .opacity(provider.isAvailable ? 1.0 : 0.6)
                }
            }

            Section(header: Text(OBALoc("israel.catalog.title", value: "Local stop catalog", comment: "Local stop catalog section"))) {
                switch catalogState {
                case .loading:
                    ProgressView(OBALoc("israel.catalog.loading", value: "Reading the installed catalog…", comment: "Loading local catalog information"))
                case .available(let count):
                    HStack {
                        Text(OBALoc("israel.catalog.source", value: "Data source", comment: "Catalog data source"))
                        Spacer()
                        Text(OBALoc("israel.catalog.mot_source", value: "Ministry of Transport GTFS", comment: "MOT GTFS catalog attribution"))
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text(OBALoc("israel.catalog.count", value: "Stops in this catalog", comment: "Number of stops in the installed catalog"))
                        Spacer()
                        Text(count.formatted())
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .accessibilityIdentifier("israel.catalog.stop_count")
                    }
                    Label(OBALoc("israel.catalog.offline", value: "Stop locations are available offline", comment: "Installed stop catalog is available offline"),
                          systemImage: "checkmark.circle")
                        .foregroundColor(.secondary)
                case .unavailable:
                    Label(OBALoc("israel.catalog.unavailable", value: "Local stop data is unavailable.", comment: "Local stop data could not be read"),
                          systemImage: "exclamationmark.triangle")
                        .foregroundColor(.secondary)
                        .accessibilityIdentifier("israel.catalog.unavailable")
                }
            }

            Section(header: Text("יכולות הספק הפעיל")) {
                capabilityRow(title: "שליפת תחנות במפה", status: store.activeDescriptor.capabilities.mapViewportStops)
                capabilityRow(title: "חיפוש קווים ותחנות", status: store.activeDescriptor.capabilities.searchLines)
                capabilityRow(title: "תחנות ולוח זמנים של קו", status: store.activeDescriptor.capabilities.routeStops)
                capabilityRow(title: "תכנון מסלול (GetRoutes)", status: store.activeDescriptor.capabilities.planJourney)
                capabilityRow(title: "תכנון לפי שעת הגעה (Arrive By)", status: store.activeDescriptor.capabilities.arriveBy)
                capabilityRow(title: "זמני אמת וספירה לאחור", status: store.activeDescriptor.capabilities.predictions)
                capabilityRow(title: "מיקום רכב פעיל בקו", status: store.activeDescriptor.capabilities.vehicleLocations)
            }

            Section(footer: Text("תשתית OneBusAway ישראל מפרידה בין מאגר התחנות הארצי המקומי לבין ספקי נתוני הנסיעה, ומאפשרת הרחבה עתידית לספקים נוספים כגון Bus Nearby.")) {
                EmptyView()
            }
        }
        .navigationTitle("ספקי תחבורה ונתונים")
        .task {
            let count = await Task.detached(priority: .utility) {
                IsraelStopCatalogRepository.shared.totalStopCount()
            }.value
            guard !Task.isCancelled else { return }
            if let count {
                catalogState = .available(count)
            } else {
                catalogState = .unavailable
            }
        }
    }

    @ViewBuilder
    private func capabilityRow(title: String, status: CapabilityStatus) -> some View {
        HStack {
            Text(title)
            Spacer()
            switch status {
            case .supported:
                Label("נתמך", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
            case .degraded(let reason):
                Label(reason, systemImage: "info.circle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            case .temporarilyUnavailable(let reason):
                Label(reason, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.red)
            case .futurePlaceholder(let desc):
                Label(desc, systemImage: "clock.badge.questionmark")
                    .font(.caption)
                    .foregroundColor(.secondary)
            case .unsupported:
                Label("לא נתמך", systemImage: "xmark.circle")
                    .foregroundColor(.secondary)
            }
        }
    }
}
