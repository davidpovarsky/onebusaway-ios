//
//  MapCanvasView+Israel.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import MapKit
import OBAKitCore
import SwiftUI

/// Israel's nearby routes and live vehicles on the map panel.
extension MapCanvasView {

    /// The selected route's own vehicles while one is selected, else the ambient ones.
    static func displayedIsraelVehicles(
        searchDisplay: MapSearchDisplayModel,
        layersModel: MapPanelLayersModel
    ) -> [AmbientLiveVehicle] {
        searchDisplay.hasSelectedIsraelRoute ? searchDisplay.selectedRouteVehicles : layersModel.ambientVehicles
    }

    @MapContentBuilder
    var israelNearbyRoutesContent: some MapContent {
        if tripFocusDisplay.display == nil && !searchDisplay.hasSelectedIsraelRoute {
            ForEach(layersModel.ambientPolylines) { polyline in
                MapPolyline(MKPolyline(coordinates: polyline.coordinates, count: polyline.coordinates.count))
                    .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                MapPolyline(MKPolyline(coordinates: polyline.coordinates, count: polyline.coordinates.count))
                    .stroke(polyline.color, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))

                ForEach(Array(polyline.arrows.enumerated()), id: \.offset) { _, arrow in
                    Annotation("", coordinate: arrow.coordinate, anchor: .center) {
                        TripDirectionArrow(headingDegrees: arrow.headingDegrees, color: polyline.color)
                    }
                }
            }
        }

        ForEach(Self.displayedIsraelVehicles(searchDisplay: searchDisplay, layersModel: layersModel)) { vehicle in
            Annotation(vehicle.routeShortName, coordinate: vehicle.coordinate, anchor: .center) {
                Button {
                    mapSelection = .vehicle(vehicle.id)
                } label: {
                    TripNearbyVehicleMarker(vehicle: vehicle)
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(vehicle.accessibilityDescription)
                .accessibilityIdentifier("oba.map.ambient_vehicle.\(vehicle.id)")
            }
            .tag(MapPinSelection.vehicle(vehicle.id))
        }
    }

    #if DEBUG
    func updateStressProbe(_ context: MapCameraUpdateContext) {
        guard IsraelMapStressProbe.isEnabled else { return }
        let isShowingStops = context.rect.height <= MapRegionManager.requiredHeightToShowStops
        IsraelMapStressProbe.shared.update(
            mapMode: "swiftui",
            regionID: application.currentRegion?.regionIdentifier ?? 0,
            providerID: TransitProviderSelectionStore.currentProviderID().rawValue,
            centerLatitude: context.region.center.latitude,
            centerLongitude: context.region.center.longitude,
            latitudeSpan: context.region.span.latitudeDelta,
            longitudeSpan: context.region.span.longitudeDelta,
            visibleMapRectHeight: context.rect.height,
            catalogAvailable: IsraelStopCatalogRepository.shared.isAvailable,
            loadedStopsCount: isShowingStops ? application.mapRegionManager.stops.count : 0,
            renderedStopsCount: isShowingStops ? stopsObserver.renderStops.count + stopsObserver.bookmarks.count : 0
        )
        stressProbeStatus = IsraelMapStressProbe.shared.serializedStatus()
    }
    #endif
}

#if DEBUG
/// Publishes the panel map's state to the Israel map stress UI tests.
struct IsraelMapStressProbeModifier: ViewModifier {
    let application: Application
    let stopsObserver: MapStopsObserver
    @Binding var status: String

    func body(content: Content) -> some View {
        if IsraelMapStressProbe.isEnabled {
            content
                .accessibilityValue(status)
                .onAppear(perform: requestStops)
                .onReceive(stopsObserver.$renderStops) { _ in
                    IsraelMapStressProbe.shared.update(
                        loadedStopsCount: application.mapRegionManager.stops.count,
                        renderedStopsCount: stopsObserver.renderStops.count + stopsObserver.bookmarks.count
                    )
                    status = IsraelMapStressProbe.shared.serializedStatus()
                }
                .overlay {
                    Color.primary.opacity(0.01)
                        .frame(width: 20, height: 20)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(IsraelMapStressProbe.statusAccessibilityIdentifier)
                        .accessibilityValue(status)
                        .accessibilityLabel(status)
                        .allowsHitTesting(false)
                }
        } else {
            content
        }
    }

    private func requestStops() {
        guard application.currentRegion?.regionIdentifier == 972 else { return }
        application.mapRegionManager.scheduleStopsRequest(in: MKCoordinateRegion(
            center: IsraelMapStressProbe.testCenter, latitudinalMeters: 1000, longitudinalMeters: 1000
        ))
    }
}
#endif
