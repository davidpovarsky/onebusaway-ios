//
//  MapViewController+IsraelStressProbe.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

#if DEBUG
import MapKit
import OBAKitCore
import UIKit

/// Publishes the classic map's state to the Israel map stress UI tests.
extension MapViewController {
    func installStressProbeIfEnabled(over mapView: MKMapView) {
        guard IsraelMapStressProbe.isEnabled else { return }

        let probeView = UILabel(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        probeView.accessibilityIdentifier = IsraelMapStressProbe.statusAccessibilityIdentifier
        probeView.isAccessibilityElement = true
        let initialStatus = IsraelMapStressProbe.shared.serializedStatus()
        probeView.text = initialStatus
        probeView.accessibilityValue = initialStatus
        probeView.accessibilityLabel = initialStatus
        probeView.alpha = 0.05
        probeView.isUserInteractionEnabled = false
        view.addSubview(probeView)
        stressProbeLabel = probeView
        mapView.accessibilityValue = initialStatus
        mapView.accessibilityLabel = initialStatus

        if application.currentRegion?.regionIdentifier == 972 && !initialMapChangeMade {
            mapView.setRegion(MKCoordinateRegion(
                center: IsraelMapStressProbe.testCenter, latitudinalMeters: 200, longitudinalMeters: 200
            ), animated: false)
            initialMapChangeMade = true
        }
    }

    func updateStressProbe() {
        guard IsraelMapStressProbe.isEnabled else { return }
        let mapView = mapRegionManager.mapView
        let region = mapView.region
        let rectH = mapView.visibleMapRect.height
        let regID = application.currentRegion?.regionIdentifier ?? 0
        let prov = TransitProviderSelectionStore.currentProviderID().rawValue
        let catAvail = IsraelStopCatalogRepository.shared.isAvailable
        let loaded = mapRegionManager.stops.count
        let rendered = mapView.annotations.filter { $0 is Stop || $0 is Bookmark }.count

        IsraelMapStressProbe.shared.update(
            mapMode: "classic",
            regionID: regID,
            providerID: prov,
            centerLatitude: region.center.latitude,
            centerLongitude: region.center.longitude,
            latitudeSpan: region.span.latitudeDelta,
            longitudeSpan: region.span.longitudeDelta,
            visibleMapRectHeight: rectH,
            catalogAvailable: catAvail,
            loadedStopsCount: loaded,
            renderedStopsCount: rendered
        )
        let statusStr = IsraelMapStressProbe.shared.serializedStatus()
        stressProbeLabel?.text = statusStr
        stressProbeLabel?.accessibilityValue = statusStr
        stressProbeLabel?.accessibilityLabel = statusStr
        mapView.accessibilityValue = statusStr
        mapView.accessibilityLabel = statusStr
    }
}
#endif
