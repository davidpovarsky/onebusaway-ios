//
//  RouteStopsSheetView.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import SwiftUI
import MapKit
import OBAKitCore

/// A decoded payload without its references is unavailable, not a successful
/// response containing zero stops. Both map surfaces use this distinction.
enum RouteStopsPresentation: Equatable {
    case unavailable
    case empty
    case loaded

    init(stopsForRoute: StopsForRoute) {
        guard stopsForRoute.hasCompleteStopReferences, let stops = stopsForRoute.stops else {
            self = .unavailable
            return
        }
        self = stops.isEmpty ? .empty : .loaded
    }

    var emptyTitle: String? {
        switch self {
        case .unavailable:
            return OBALoc(
                "route_stops_sheet.unavailable.title",
                value: "Unable to load stops for this route.",
                comment: "Error shown when a route's stop references are unavailable."
            )
        case .empty:
            return OBALoc(
                "route_stops_sheet.empty.title",
                value: "No stops",
                comment: "Title shown when a successfully loaded route has no stops."
            )
        case .loaded:
            return nil
        }
    }
}

/// One row of the route-stops list. A plain value so the mapping — including the
/// direction formatting and the unresolved-stops case — is testable without a view.
struct RouteStopsRow: Identifiable {
    let stopID: Stop.ID
    let title: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D

    var id: Stop.ID { stopID }

    /// `StopsForRoute.stops` is an implicitly-unwrapped optional filled in by
    /// `HasReferences`; an unresolved payload yields no rows rather than a crash.
    static func rows(from stopsForRoute: StopsForRoute) -> [RouteStopsRow] {
        (stopsForRoute.stops ?? []).map { stop in
            RouteStopsRow(
                stopID: stop.id,
                title: stop.name,
                subtitle: Formatters.adjectiveFormOfCardinalDirection(stop.direction) ?? "",
                coordinate: stop.coordinate
            )
        }
    }
}

/// `AppSheetRoute.routeStops` — the stop list for a searched route, opening at the
/// medium detent so the polyline stays on screen. Native replacement for
/// `RouteStopsViewController`.
///
/// The polyline itself is drawn by `MapPanelRootView` and dropped when this route
/// leaves the sheet stack — the sheet doesn't clear the map on its own way out. See
/// `MapSearchDisplayModel.owner`.
struct RouteStopsSheetView: View {
    let stopsForRoute: StopsForRoute

    /// Only used to pan the map alongside the list; the drawn route's lifetime is
    /// not this view's business.
    let displayModel: MapSearchDisplayModel

    @EnvironmentObject var coordinator: SheetCoordinator<AppSheetRoute>
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAlert: ServiceAlert?

    private var rows: [RouteStopsRow] { RouteStopsRow.rows(from: stopsForRoute) }
    var presentation: RouteStopsPresentation { RouteStopsPresentation(stopsForRoute: stopsForRoute) }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 0) {
                            Text(stopsForRoute.route?.shortName ?? "")
                                .font(.headline)
                            if let subtitle = routeSubtitle {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button(Strings.close) { dismiss() }
                    }
                }
        }
        .searchSheetBackground()
        .sheet(item: $selectedAlert) { alert in
            RouteServiceAlertDetailSheet(alert: alert)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if !stopsForRoute.serviceAlerts.isEmpty || ServiceAlertNotice(status: stopsForRoute.serviceAlertsStatus) != nil {
                ServiceAlertsSection(
                    alerts: stopsForRoute.serviceAlerts,
                    status: stopsForRoute.serviceAlertsStatus,
                    onSelect: { selectedAlert = $0 }
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            stopsContent
        }
    }

    @ViewBuilder
    private var stopsContent: some View {
        if let title = presentation.emptyTitle {
            EmptyStateView(title: title, systemImage: AppSymbol.error)
        } else if IsraelProviderBootstrap.isIsraelContext(routeID: stopsForRoute.route?.id) {
            IsraelRouteStopsTimelineView(
                stopsForRoute: stopsForRoute,
                displayModel: displayModel,
                onSelectStop: { stopID, _ in
                    coordinator.push(.stopDetails(stopID: stopID))
                }
            )
        } else {
            List(rows) { row in
                Button {
                    // Keep the map in step with the list — something the UIKit
                    // controller can't do, since it has no handle on the map.
                    displayModel.focus(coordinate: row.coordinate)
                    coordinator.push(.stopDetails(stopID: row.stopID))
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title)
                            if !row.subtitle.isEmpty {
                                Text(row.subtitle)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color(uiColor: ThemeColors.shared.brand))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .searchListChrome()
        }
    }

    private var routeSubtitle: String? {
        guard let route = stopsForRoute.route else { return nil }
        return route.longName ?? route.agency?.name
    }
}
