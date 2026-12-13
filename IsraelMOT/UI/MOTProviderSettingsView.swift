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
    @State private var catalogRequestID = UUID()

    private enum CatalogState {
        case loading
        case available(Int)
        case unavailable
    }

    public init() {}

    public var body: some View {
        List {
            Section(header: Text("ספקי תחבורה ונותני שירות")) {
                ForEach(store.providers) { provider in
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

            if let mot = store.providers.first(where: { $0.id == .israelMOT }) {
                Section {
                    runtimeRow(
                        title: OBALoc("israel.runtime.planner", value: "Journey planning and search", comment: "MOT planner service"),
                        health: mot.runtimeHealth.planner)
                    runtimeRow(
                        title: OBALoc("israel.runtime.scheduler", value: "Stops, schedules and arrivals", comment: "MOT scheduler service"),
                        health: mot.runtimeHealth.scheduler)
                    runtimeRow(
                        title: OBALoc("israel.catalog.title", value: "Local stop catalog", comment: "Local stop catalog section"),
                        health: mot.runtimeHealth.catalog)
                } header: {
                    Text(OBALoc("israel.runtime.title", value: "Latest service results", comment: "Runtime service health section"))
                } footer: {
                    Text(OBALoc("israel.runtime.footer", value: "Results come from your latest app requests and local catalog read. A failed request does not change your selected provider; you can try again.", comment: "Runtime results do not disable provider selection"))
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
                    Button(OBALoc("israel.catalog.retry", value: "Read catalog again", comment: "Retry a failed local catalog read")) {
                        Task { await loadCatalog() }
                    }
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
        .task { await loadCatalog() }
    }

    private func loadCatalog() async {
        let requestID = UUID()
        catalogRequestID = requestID
        catalogState = .loading
        let readTask = Task.detached(priority: .utility) {
            IsraelStopCatalogRepository.shared.totalStopCount()
        }
        let count = await withTaskCancellationHandler {
            await readTask.value
        } onCancel: {
            readTask.cancel()
        }
        guard !Task.isCancelled, catalogRequestID == requestID else { return }
        if let count {
            catalogState = .available(count)
        } else {
            catalogState = .unavailable
        }
    }

    @ViewBuilder
    private func runtimeRow(title: String, health: TransitServiceHealth) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            switch health {
            case .unknown:
                Text(OBALoc("israel.runtime.unknown", value: "Not checked yet", comment: "No meaningful service result has been observed"))
                    .foregroundStyle(.secondary)
            case .available:
                Label(OBALoc("israel.runtime.available", value: "Last action succeeded", comment: "The last meaningful service result succeeded"), systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            case .unavailable(let reason):
                Label(runtimeFailureText(reason), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func runtimeFailureText(_ reason: TransitServiceFailure) -> String {
        switch reason {
        case .transport:
            return OBALoc("israel.runtime.connection_failed", value: "The last connection failed.", comment: "A service connection failed")
        case .httpResponse:
            return OBALoc("israel.runtime.request_failed", value: "The last request failed.", comment: "A service returned an HTTP failure")
        case .invalidPayload:
            return OBALoc("israel.runtime.invalid_payload", value: "The response could not be read.", comment: "Service response was missing or invalid")
        case .providerFailure:
            return OBALoc("israel.runtime.provider_failed", value: "The service reported an error.", comment: "Service response explicitly reported failure")
        case .catalogRead:
            return OBALoc("israel.catalog.unavailable", value: "Local stop data is unavailable.", comment: "Local stop data could not be read")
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
