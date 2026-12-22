//
//  IsraelNearbyRoutesMapLayer.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Combine
import CoreLocation
import MapKit
import OBAKitCore
import SwiftUI
import UIKit

/// Ambient polyline and chevrons for SwiftUI and tests.
struct AmbientRoutePolyline: Identifiable, Sendable {
    let id: String
    let coordinates: [CLLocationCoordinate2D]
    let color: Color
    let arrows: [PolylineArrowPlacement]

    init(id: String, coordinates: [CLLocationCoordinate2D], color: Color, arrows: [PolylineArrowPlacement]) {
        self.id = id
        self.coordinates = coordinates
        self.color = color
        self.arrows = arrows
    }
}

/// Overlay representing a route polyline in the ambient nearby routes map layer.
final class IsraelNearbyRouteOverlay: MKPolyline {
    nonisolated override init() {
        super.init()
    }

    var routeID: RouteID = ""
    var isCasing: Bool = false
    var color: UIColor = .systemBlue

    static func make(coordinates: [CLLocationCoordinate2D], routeID: RouteID, isCasing: Bool, color: UIColor) -> IsraelNearbyRouteOverlay {
        var coords = coordinates
        let overlay = IsraelNearbyRouteOverlay(coordinates: &coords, count: coords.count)
        overlay.routeID = routeID
        overlay.isCasing = isCasing
        overlay.color = color
        return overlay
    }
}

/// Live vehicle annotation on the ambient nearby routes map layer.
/// Guaranteed to represent a genuine, verified real-time vehicle with valid coordinates and human details.
final class IsraelNearbyVehicleAnnotation: VehicleAnnotation {
    let id: String
    private(set) var routeID: RouteID
    var routeColor: UIColor
    private(set) var routeShortName: String
    private(set) var headsign: String
    private(set) var agencyName: String
    private(set) var nextStopName: String?
    private(set) var etaDate: Date?
    private(set) var lastUpdateTime: Date?
    private(set) var tripID: String
    private(set) var arrivalDeparture: ArrivalDeparture?
    private(set) var tripConvertible: TripConvertible?

    nonisolated override init() {
        fatalError("Use init(id:routeID:routeColor:tripStatus:...)")
    }

    init(
        id: String,
        coordinate: CLLocationCoordinate2D = CLLocationCoordinate2D(latitude: 0, longitude: 0),
        routeID: RouteID,
        routeColor: UIColor,
        tripStatus: TripStatus? = nil,
        routeShortName: String = "",
        headsign: String = "",
        agencyName: String = "",
        nextStopName: String? = nil,
        etaDate: Date? = nil,
        lastUpdateTime: Date? = nil,
        tripID: String = "",
        arrivalDeparture: ArrivalDeparture? = nil,
        tripConvertible: TripConvertible? = nil
    ) {
        self.id = id
        self.routeID = routeID
        self.routeColor = routeColor
        self.routeShortName = routeShortName
        self.headsign = headsign
        self.agencyName = agencyName
        self.nextStopName = nextStopName
        self.etaDate = etaDate
        self.lastUpdateTime = lastUpdateTime
        self.tripID = tripID
        self.arrivalDeparture = arrivalDeparture
        self.tripConvertible = tripConvertible
        if let tripStatus {
            super.init(tripStatus: tripStatus)
        } else {
            super.init()
        }
        if coordinate.latitude != 0 || coordinate.longitude != 0 {
            self.coordinate = coordinate
        }
        updateTitles()
    }

    func update(from vehicle: AmbientLiveVehicle) {
        guard id == vehicle.id else { return }
        routeID = vehicle.routeID
        routeColor = UIColor(vehicle.routeColor)
        routeShortName = vehicle.routeShortName
        headsign = vehicle.headsign
        agencyName = vehicle.agencyName
        nextStopName = vehicle.nextStopName
        etaDate = vehicle.etaDate
        lastUpdateTime = vehicle.lastUpdateTime
        tripID = vehicle.tripID
        arrivalDeparture = vehicle.arrivalDeparture
        tripConvertible = vehicle.tripConvertible ?? vehicle.arrivalDeparture.map { TripConvertible(arrivalDeparture: $0) }
        if let status = vehicle.arrivalDeparture?.tripStatus {
            tripStatus = status
        } else if tripStatus != nil {
            tripStatus = nil
        }
        // The validated coordinate is authoritative, including the position fallback.
        if coordinate.latitude != vehicle.coordinate.latitude || coordinate.longitude != vehicle.coordinate.longitude {
            coordinate = vehicle.coordinate
        }
        updateTitles()
    }

    private func updateTitles() {
        if !headsign.isEmpty && !routeShortName.isEmpty {
            self.title = "קו \(routeShortName) אל \(headsign)"
        } else if !routeShortName.isEmpty {
            self.title = "קו \(routeShortName)"
        } else {
            self.title = "אוטובוס"
        }

        var parts: [String] = []
        if !agencyName.isEmpty {
            parts.append(agencyName)
        }
        if let nextStop = nextStopName, !nextStop.isEmpty {
            parts.append("לתחנה: \(nextStop)")
        }
        if let eta = etaDate {
            let df = DateFormatter()
            df.timeStyle = .short
            df.locale = Locale(identifier: "he_IL")
            parts.append("הגעה: \(df.string(from: eta))")
        }
        if let update = lastUpdateTime {
            let rel = RelativeDateTimeFormatter()
            rel.locale = Locale(identifier: "he_IL")
            parts.append("עודכן: \(rel.localizedString(for: update, relativeTo: Date()))")
        }
        self.subtitle = parts.joined(separator: " • ")
    }
}

/// Performance instrumentation for the ambient Israel routes and live buses layer.
public struct IsraelMapMetrics: Sendable {
    public let viewportChangeAt: Date
    public var firstStopAt: Date?
    public var firstVehicleAt: Date?
    public var firstRouteAt: Date?
    public var allCompleteAt: Date?
    public var requestCount: Int = 0
    public var cacheHits: Int = 0
    public var failureCount: Int = 0
}

/// A bounded, viewport-aware ambient route and live bus layer for Region 972 (Israel).
/// Shows relevant nearby routes and authentic live vehicle positions at pedestrian zoom
/// without requiring the rider to tap and open an individual stop sheet first.
@MainActor
final class IsraelNearbyRoutesMapLayer: NSObject, MapLayer {
    /// Sparser than a focused trip's arrows: many routes share the ambient map.
    static func arrowPlacements(along coordinates: [CLLocationCoordinate2D]) -> [PolylineArrowPlacement] {
        PolylineDirectionArrows.placements(along: coordinates, spacing: 1200, maximumCount: 6)
    }


    static let layerID = "israelNearbyRoutes"
    static let routeCap: Int = 6

    var id: String { Self.layerID }
    var title: String {
        OBALoc("map_layers.israel_nearby_routes", value: "Nearby Routes & Live Buses", comment: "Map sheet row for ambient Israel active routes and buses")
    }
    var iconName: String { "bus.fill" }
    var tintColor: UIColor { ThemeColors.shared.brand }
    var group: MapLayerGroup { .transit }
    var isEnabledByDefault: Bool { true }

    var availability: MapLayerAvailability {
        if application.currentRegion?.regionIdentifier == 972 {
            return .available
        }
        return .unsupported
    }

    var zoomWindow: MapLayerZoomWindow {
        MapLayerZoomWindow(maxVisibleHeight: MapRegionManager.requiredHeightToShowStops)
    }

    var densityBudget: Int { 16 }
    var isClusterable: Bool { false }
    var refreshPolicy: MapLayerRefreshPolicy { .onViewportChange }
    var staleAfter: Duration? { .seconds(60) }

    // MARK: - Dependencies
    private let mapView: MKMapView
    private let shapeCache: ShapeCache
    private let apiService: RESTAPIService
    private let application: Application
    private weak var mapRegionManager: MapRegionManager?

    // MARK: - State
    private var overlays: [IsraelNearbyRouteOverlay] = []
    private var vehicleAnnotations: [IsraelNearbyVehicleAnnotation] = []
    private var arrowAnnotations: [PolylineArrowAnnotation] = []

    private(set) var ambientPolylines: [AmbientRoutePolyline] = []
    private(set) var ambientVehicles: [AmbientLiveVehicle] = []
    private(set) var viewportRoutes: [Route] = []
    public private(set) var lastMetrics: IsraelMapMetrics?
    var onContentDidChange: (() -> Void)?

    private var debounceTask: Task<Void, Never>?
    private var repositoryObservation: AnyCancellable?
    private var selectedRouteObservation: AnyCancellable?
    private(set) var selectedRouteSession: IsraelSelectedRouteSession?
    private(set) var selectedRouteID: Route.ID?
    private var isActive = false
    private var hasVisibleViewport = false

    init(
        mapView: MKMapView,
        shapeCache: ShapeCache,
        apiService: RESTAPIService,
        application: Application,
        mapRegionManager: MapRegionManager
    ) {
        self.mapView = mapView
        self.shapeCache = shapeCache
        self.apiService = apiService
        self.application = application
        self.mapRegionManager = mapRegionManager
        super.init()

        mapView.register(
            PolylineArrowAnnotationView.self,
            forAnnotationViewWithReuseIdentifier: PolylineArrowAnnotationView.reuseIdentifier
        )
        mapView.register(
            PulsingVehicleAnnotationView.self,
            forAnnotationViewWithReuseIdentifier: MKMapView.reuseIdentifier(for: PulsingVehicleAnnotationView.self)
        )
    }

    /// UIKit's searched route owns this scope until the search is cancelled.
    /// `routeID` also suppresses ambient content for an unresolved route payload.
    func setSelectedRouteSession(_ session: IsraelSelectedRouteSession?, routeID: Route.ID? = nil) {
        let scope = session?.route.id ?? routeID
        guard selectedRouteSession !== session || selectedRouteID != scope else { return }
        selectedRouteObservation?.cancel()
        selectedRouteObservation = nil
        selectedRouteSession?.stopPeriodicRefresh()
        selectedRouteSession = session
        selectedRouteID = scope
        debounceTask?.cancel()
        removeAllContent(resetRepository: false)
        guard isActive else { return }
        if scope != nil {
            observeSelectedRoute()
        } else if hasVisibleViewport {
            applyRepositorySnapshot()
            if let rect = mapRegionManager?.lastVisibleMapRect {
                viewportDidChange(rect)
            }
        }
    }

    private func observeSelectedRoute() {
        guard isActive, let session = selectedRouteSession,
              selectedRouteObservation == nil else { return }
        selectedRouteObservation = session.$vehicles.sink { [weak self, weak session] vehicles in
            guard let self, let session, self.isActive,
                  self.selectedRouteSession === session,
                  self.selectedRouteID == session.route.id else { return }
            // Use the emitted value: @Published sends before assigning the property.
            let now = Date()
            let selected = vehicles.filter { vehicle in
                guard vehicle.routeID == session.route.id, let updated = vehicle.lastUpdateTime else { return false }
                return abs(now.timeIntervalSince(updated)) <= 300
            }
            self.applyVehicleAnnotations(selected)
            self.onContentDidChange?()
        }
        session.startPeriodicRefresh()
    }

    // MARK: - MapLayer Protocol

    func activate() {
        isActive = true
        if repositoryObservation == nil {
            let repository = IsraelViewportRouteRepository.shared
            repositoryObservation = repository.$activeVehicles
                .combineLatest(repository.$currentSnapshot)
                .receive(on: RunLoop.main)
                .sink { [weak self] _, _ in
                    guard let self, self.isActive, self.hasVisibleViewport else { return }
                    // @Published emits before assignment. Delivery on the main run loop
                    // lets the repository finish applying the accepted snapshot first.
                    self.applyRepositorySnapshot()
                }
        }
        observeSelectedRoute()
        if let rect = mapRegionManager?.lastVisibleMapRect {
            viewportDidChange(rect)
        }
    }

    func deactivate() {
        isActive = false
        hasVisibleViewport = false
        repositoryObservation?.cancel()
        repositoryObservation = nil
        selectedRouteObservation?.cancel()
        selectedRouteObservation = nil
        selectedRouteSession?.stopPeriodicRefresh()
        debounceTask?.cancel()
        debounceTask = nil
        removeAllContent()
    }

    func viewportDidChange(_ mapRect: MKMapRect?) {
        debounceTask?.cancel()
        guard isActive else { return }
        guard application.currentRegion?.regionIdentifier == 972 else {
            hasVisibleViewport = false
            setSelectedRouteSession(nil)
            removeAllContent()
            return
        }
        hasVisibleViewport = mapRect != nil
        // A selected route owns its vehicles even outside the ambient zoom window.
        // Missing GPS must not reveal unrelated viewport vehicles.
        guard selectedRouteID == nil else { return }
        guard let mapRect else {
            removeAllContent()
            return
        }

        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms settle debounce
            guard !Task.isCancelled, let self = self else { return }
            self.refreshNearbyRoutes(for: mapRect)
        }
    }

    func mapAnnotationsWereCleared() {
        mapView.addAnnotations(vehicleAnnotations)
        mapView.addAnnotations(arrowAnnotations)
    }

    func mapOverlaysWereCleared() {
        mapView.addOverlays(overlays, level: .aboveRoads)
    }

    func recedesBehindStopSheet(_ annotation: MKAnnotation) -> Bool {
        return true
    }

    func detailViewController(for annotation: MKAnnotation) -> UIViewController? {
        guard let vehicleAnnotation = annotation as? IsraelNearbyVehicleAnnotation else { return nil }
        let ambient = AmbientLiveVehicle(
            id: vehicleAnnotation.id,
            coordinate: vehicleAnnotation.coordinate,
            routeColor: Color(uiColor: vehicleAnnotation.routeColor),
            orientation: vehicleAnnotation.tripStatus?.orientation,
            routeType: .bus,
            routeShortName: vehicleAnnotation.routeShortName,
            headsign: vehicleAnnotation.headsign,
            agencyName: vehicleAnnotation.agencyName,
            nextStopName: vehicleAnnotation.nextStopName,
            etaDate: vehicleAnnotation.etaDate,
            lastUpdateTime: vehicleAnnotation.lastUpdateTime,
            tripID: vehicleAnnotation.tripID,
            routeID: vehicleAnnotation.routeID,
            vehicleID: vehicleAnnotation.tripStatus?.vehicleID,
            tripConvertible: vehicleAnnotation.tripConvertible,
            arrivalDeparture: vehicleAnnotation.arrivalDeparture
        )

        let hosting = UIHostingController(
            rootView: AmbientVehicleDetailCard(
                vehicle: ambient,
                onOpenTrip: { [weak self] in
                    guard let self = self else { return }
                    self.openTripDetails(for: vehicleAnnotation)
                },
                onClose: { [weak self] in
                    self?.mapView.deselectAnnotation(annotation, animated: true)
                }
            )
        )
        return hosting
    }

    private var presentingViewController: UIViewController? {
        var responder: UIResponder? = mapView
        while let next = responder?.next {
            if let vc = next as? UIViewController {
                return vc
            }
            responder = next
        }
        return mapView.window?.rootViewController
    }

    /// Opens the vehicle's trip page: from its detail card, or from its callout's
    /// accessory, which `MapRegionManager` forwards.
    func openTripDetails(for vehicleAnnotation: IsraelNearbyVehicleAnnotation) {
        guard let host = presentingViewController else { return }
        if let convertible = vehicleAnnotation.tripConvertible {
            let tripPage = TripPageViewController(application: application, tripConvertible: convertible)
            application.viewRouter.navigate(to: tripPage, from: host)
        } else if let arrDep = vehicleAnnotation.arrivalDeparture {
            let tripPage = TripPageViewController(application: application, arrivalDeparture: arrDep)
            application.viewRouter.navigate(to: tripPage, from: host)
        }
    }

    func annotationView(for annotation: MKAnnotation, in mapView: MKMapView) -> MKAnnotationView? {
        if annotation is PolylineArrowAnnotation {
            return mapView.dequeueReusableAnnotationView(
                withIdentifier: PolylineArrowAnnotationView.reuseIdentifier,
                for: annotation
            )
        }

        guard let vehicleAnnotation = annotation as? IsraelNearbyVehicleAnnotation else { return nil }
        let view = mapView.dequeueReusableAnnotationView(
            withIdentifier: MKMapView.reuseIdentifier(for: PulsingVehicleAnnotationView.self),
            for: vehicleAnnotation
        ) as? PulsingVehicleAnnotationView
        view?.realTimeAnnotationColor = vehicleAnnotation.routeColor
        view?.isSelectable = true
        view?.canShowCallout = true

        let disclosureBtn = UIButton(type: .detailDisclosure)
        disclosureBtn.accessibilityLabel = "פתח פרטי נסיעה"
        view?.rightCalloutAccessoryView = disclosureBtn

        return view
    }

    func renderer(for overlay: MKOverlay, in mapView: MKMapView) -> MKOverlayRenderer? {
        guard let routeOverlay = overlay as? IsraelNearbyRouteOverlay else { return nil }
        let renderer = MKPolylineRenderer(polyline: routeOverlay)
        let coreWidth: CGFloat = 4.5
        let casingExtra: CGFloat = 3.5
        renderer.lineWidth = routeOverlay.isCasing ? coreWidth + casingExtra : coreWidth
        renderer.strokeColor = routeOverlay.isCasing ? .white : routeOverlay.color
        renderer.lineCap = .round
        renderer.lineJoin = .round
        renderer.alpha = 0.95
        return renderer
    }

    // MARK: - Private Loading

    private func refreshNearbyRoutes(for mapRect: MKMapRect) {
        guard isActive, hasVisibleViewport, selectedRouteID == nil,
              let manager = mapRegionManager, !manager.stops.isEmpty else { return }
        IsraelViewportRouteRepository.shared.updateViewport(
            visibleRect: mapRect,
            stops: manager.stops,
            apiService: apiService,
            shapeCache: shapeCache
        )
        // Cached content can be applied immediately; the observation applies new
        // vehicles and shapes when the asynchronous fetch actually completes.
        applyRepositorySnapshot()
    }

    private func applyVehicleAnnotations(_ vehicles: [AmbientLiveVehicle]) {
        ambientVehicles = vehicles
        // In-place diff annotations
        let incomingIDs = Set(vehicles.map(\.id))
        let toRemove = vehicleAnnotations.filter { !incomingIDs.contains($0.id) }
        if !toRemove.isEmpty {
            mapView.removeAnnotations(toRemove)
            vehicleAnnotations.removeAll { toRemove.contains($0) }
        }

        let existing = Dictionary(uniqueKeysWithValues: vehicleAnnotations.map { ($0.id, $0) })
        for vehicle in vehicles {
            if let annotation = existing[vehicle.id] {
                annotation.update(from: vehicle)
                (mapView.view(for: annotation) as? PulsingVehicleAnnotationView)?.realTimeAnnotationColor = annotation.routeColor
            }
        }
        let existingIDs = Set(existing.keys)
        var toAdd: [IsraelNearbyVehicleAnnotation] = []
        for v in vehicles where !existingIDs.contains(v.id) {
            let convertible = v.tripConvertible ?? (v.arrivalDeparture.map { TripConvertible(arrivalDeparture: $0) })
            let ann = IsraelNearbyVehicleAnnotation(
                id: v.id,
                coordinate: v.coordinate,
                routeID: v.routeID,
                routeColor: UIColor(v.routeColor),
                tripStatus: v.arrivalDeparture?.tripStatus,
                routeShortName: v.routeShortName,
                headsign: v.headsign,
                agencyName: v.agencyName,
                nextStopName: v.nextStopName,
                etaDate: v.etaDate,
                lastUpdateTime: v.lastUpdateTime,
                tripID: v.tripID,
                arrivalDeparture: v.arrivalDeparture,
                tripConvertible: convertible
            )
            toAdd.append(ann)
            vehicleAnnotations.append(ann)
        }
        if !toAdd.isEmpty {
            mapView.addAnnotations(toAdd)
        }
    }

    private func applyRepositorySnapshot() {
        guard isActive, selectedRouteID == nil else { return }
        let repo = IsraelViewportRouteRepository.shared
        applyVehicleAnnotations(repo.activeVehicles)
        viewportRoutes = repo.currentSnapshot?.routes ?? []

        // In-place diff polylines
        let polylines = repo.activePolylines
        let retainedRouteIDs = Set(polylines.keys)
        let removedOverlays = overlays.filter { !retainedRouteIDs.contains($0.routeID) }
        let removedArrows = arrowAnnotations.filter { annotation in
            guard let routeID = annotation.routeID else { return true }
            return !retainedRouteIDs.contains(routeID)
        }
        if !removedOverlays.isEmpty {
            mapView.removeOverlays(removedOverlays)
            overlays.removeAll { !retainedRouteIDs.contains($0.routeID) }
        }
        if !removedArrows.isEmpty {
            mapView.removeAnnotations(removedArrows)
            arrowAnnotations.removeAll { annotation in
                guard let routeID = annotation.routeID else { return true }
                return !retainedRouteIDs.contains(routeID)
            }
        }
        ambientPolylines.removeAll { !retainedRouteIDs.contains($0.id) }
        let existingOverlayIDs = Set(overlays.map(\.routeID))
        var newOverlays: [IsraelNearbyRouteOverlay] = []
        var newArrows: [PolylineArrowAnnotation] = []
        var newAmbientPolylines: [AmbientRoutePolyline] = []

        for (routeID, coords) in polylines where !existingOverlayIDs.contains(routeID) {
            let casing = IsraelNearbyRouteOverlay.make(coordinates: coords, routeID: routeID, isCasing: true, color: .white)
            let core = IsraelNearbyRouteOverlay.make(coordinates: coords, routeID: routeID, isCasing: false, color: ThemeColors.shared.brand)
            newOverlays.append(contentsOf: [casing, core])
            overlays.append(contentsOf: [casing, core])

            let placements = Array(Self.arrowPlacements(along: coords).prefix(4))
            let arrows = placements.map {
                PolylineArrowAnnotation(placement: $0, tintColor: ThemeColors.shared.brand, routeID: routeID)
            }
            newArrows.append(contentsOf: arrows)
            arrowAnnotations.append(contentsOf: arrows)

            newAmbientPolylines.append(
                AmbientRoutePolyline(
                    id: routeID,
                    coordinates: coords,
                    color: Color(uiColor: ThemeColors.shared.brand),
                    arrows: placements
                )
            )
        }

        if !newOverlays.isEmpty {
            mapView.addOverlays(newOverlays, level: .aboveRoads)
            mapView.addAnnotations(newArrows)
            self.ambientPolylines.append(contentsOf: newAmbientPolylines)
        }

        self.onContentDidChange?()
    }

    private func removeAllContent(resetRepository: Bool = true) {
        if resetRepository { IsraelViewportRouteRepository.shared.reset() }
        mapView.removeOverlays(overlays)
        mapView.removeAnnotations(arrowAnnotations)
        mapView.removeAnnotations(vehicleAnnotations)
        overlays.removeAll()
        arrowAnnotations.removeAll()
        vehicleAnnotations.removeAll()
        ambientPolylines.removeAll()
        ambientVehicles.removeAll()
        viewportRoutes.removeAll()
        onContentDidChange?()
    }
}
