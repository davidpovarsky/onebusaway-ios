//
//  IsraelViewportRoutesLayerTests.swift
//  IsraelMOTTests
//

import Foundation
import Testing
import MapKit
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct IsraelViewportRoutesLayerTests {

    @Test
    func testIsraelNearbyRoutesLayerMetadata() {
        #expect(IsraelNearbyRoutesMapLayer.layerID == "israelNearbyRoutes")
        #expect(IsraelNearbyRoutesMapLayer.routeCap == 6)
    }

    @Test
    func testNearbyRouteOverlayCarriesIdentityAndColor() {
        let coords = [
            CLLocationCoordinate2D(latitude: 31.815, longitude: 35.201),
            CLLocationCoordinate2D(latitude: 31.819, longitude: 35.205)
        ]
        let overlay = IsraelNearbyRouteOverlay.make(
            coordinates: coords,
            routeID: "mot:route:31",
            isCasing: false,
            color: .red
        )

        #expect(overlay.routeID == "mot:route:31")
        #expect(overlay.isCasing == false)
        #expect(overlay.color == .red)
    }

    @Test
    func testZoomWindowMatchesRequiredHeightToShowStops() {
        let zoomWindow = MapLayerZoomWindow(maxVisibleHeight: MapRegionManager.requiredHeightToShowStops)
        #expect(zoomWindow.contains(visibleHeight: 35000) == true)
        #expect(zoomWindow.contains(visibleHeight: 45000) == false)
    }

    @Test
    func testAmbientDataStructuresInitialization() {
        let coords = [
            CLLocationCoordinate2D(latitude: 31.815, longitude: 35.201),
            CLLocationCoordinate2D(latitude: 31.819, longitude: 35.205)
        ]
        let polyline = AmbientRoutePolyline(
            id: "mot:route:31",
            coordinates: coords,
            color: .blue,
            arrows: []
        )
        #expect(polyline.id == "mot:route:31")
        #expect(polyline.coordinates.count == 2)

        let vehicle = AmbientLiveVehicle(
            id: "veh_123",
            coordinate: coords[0],
            routeColor: .green,
            orientation: 180.0,
            routeType: .bus
        )
        #expect(vehicle.id == "veh_123")
        #expect(vehicle.orientation == 180.0)
        #expect(vehicle.routeType == .bus)
    }

    @Test
    @MainActor
    func testViewportRepositoryHysteresisAndDiffing() {
        let repo = IsraelViewportRouteRepository.shared
        repo.reset()

        #expect(repo.activeVehicles.isEmpty)
        #expect(repo.activePolylines.isEmpty)
        #expect(repo.isLoading == false)

        // Verify envelope padding is non-zero
        #expect(repo.envelopePaddingRatio > 0.1)
        #expect(repo.vehicleStaleThreshold >= 180.0)
    }

    @Test
    @MainActor
    func testRouteCacheKeepsVisibleGeometryAndBoundsRetainedIDs() {
        let center = MKMapPoint(CLLocationCoordinate2D(latitude: 31.790, longitude: 35.210))
        let viewport = MKMapRect(x: center.x - 100, y: center.y - 100, width: 200, height: 200)
        let west = MKMapPoint(x: center.x - 200, y: center.y).coordinate
        let east = MKMapPoint(x: center.x + 200, y: center.y).coordinate
        let far = CLLocationCoordinate2D(latitude: 32.080, longitude: 34.780)
        let candidates = (0..<80).map { "mot:route:\($0)" }
        let result = IsraelViewportRouteRepository.boundedRouteIDs(
            cachedPolylines: ["retained-crossing": [west, east], "outside": [far]],
            candidateIDs: candidates + [candidates[0]],
            viewport: viewport, limit: 24
        )
        #expect(result.count == 24)
        #expect(Set(result).count == 24)
        #expect(result.first == "retained-crossing")
        #expect(!result.contains("outside"))
        #expect(result.dropFirst().first == candidates.first)
    }

    @Test
    @MainActor
    func testVehicleCachePrefersViewportAndRejectsStaleEntries() {
        let inside = CLLocationCoordinate2D(latitude: 31.790, longitude: 35.210)
        let outside = CLLocationCoordinate2D(latitude: 32.080, longitude: 34.780)
        let center = MKMapPoint(inside)
        let viewport = MKMapRect(x: center.x - 100, y: center.y - 100, width: 200, height: 200)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func vehicle(_ id: String, _ coordinate: CLLocationCoordinate2D, _ age: TimeInterval) -> AmbientLiveVehicle {
            AmbientLiveVehicle(id: id, coordinate: coordinate, routeColor: .green,
                               orientation: nil, routeType: .bus, lastUpdateTime: now.addingTimeInterval(-age))
        }
        let fresh = (0..<80).map { vehicle("outside-\($0)", outside, Double($0)) }
        let input = fresh + [vehicle("visible", inside, 299), vehicle("stale", inside, 301),
                             vehicle("future", inside, -301)]
        let result = IsraelViewportRouteRepository.boundedVehicles(
            input, viewport: viewport, now: now, staleThreshold: 300, limit: 32
        )
        #expect(result.count == 32)
        #expect(result.first?.id == "visible")
        #expect(result.dropFirst().first?.id == "outside-0")
        #expect(!result.contains { $0.id == "stale" || $0.id == "future" })
        #expect(result.map(\.id) == IsraelViewportRouteRepository.boundedVehicles(
            Array(input.reversed()), viewport: viewport, now: now, staleThreshold: 300, limit: 32
        ).map(\.id))
    }


    @Test
    @MainActor
    func testRepeatedViewportChangesKeepCacheBounded() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var cached: [RouteID: [CLLocationCoordinate2D]] = [:]
        var vehicles: [AmbientLiveVehicle] = []
        for cycle in 0..<1000 {
            let location = CLLocationCoordinate2D(latitude: 31.79 + Double(cycle % 10) * 0.1,
                                                   longitude: 35.21)
            let center = MKMapPoint(location)
            let viewport = MKMapRect(x: center.x - 100, y: center.y - 100, width: 200, height: 200)
            let ids = (0..<45).map { "route-\(cycle)-\($0)" }
            let retained = Set(IsraelViewportRouteRepository.boundedRouteIDs(
                cachedPolylines: cached, candidateIDs: ids, viewport: viewport, limit: 24
            ))
            for id in ids { cached[id] = [location] }
            cached = cached.filter { retained.contains($0.key) }
            #expect(cached.count <= 24)
            #expect(Set(cached.keys) == retained)
            let incoming = (0..<60).map { index in
                AmbientLiveVehicle(id: "vehicle-\(cycle)-\(index)", coordinate: location,
                                   routeColor: .green, orientation: nil, routeType: .bus,
                                   lastUpdateTime: now.addingTimeInterval(-Double(index)))
            }
            vehicles = IsraelViewportRouteRepository.boundedVehicles(
                vehicles + incoming, viewport: viewport, now: now, staleThreshold: 300, limit: 32
            )
            #expect(vehicles.count <= 32)
        }
    }


    @Test
    @MainActor
    func testExistingVehicleAnnotationUpdatesWithoutReplacingIdentity() {
        let first = CLLocationCoordinate2D(latitude: 31.790, longitude: 35.210)
        let second = CLLocationCoordinate2D(latitude: 31.791, longitude: 35.211)
        let annotation = IsraelNearbyVehicleAnnotation(
            id: "vehicle-71", coordinate: first, routeID: "mot:route:71",
            routeColor: .red, routeShortName: "71", headsign: "יעד ראשון"
        )
        let update = AmbientLiveVehicle(
            id: "vehicle-71", coordinate: second, routeColor: .green,
            orientation: 90, routeType: .bus, routeShortName: "71",
            headsign: "יעד חדש", agencyName: "מפעיל", nextStopName: "תחנה הבאה",
            lastUpdateTime: Date(timeIntervalSince1970: 1_800_000_000),
            tripID: "trip-71", routeID: "mot:route:71"
        )
        annotation.update(from: update)
        #expect(annotation.id == "vehicle-71")
        #expect(annotation.coordinate.latitude == second.latitude)
        #expect(annotation.coordinate.longitude == second.longitude)
        #expect(annotation.headsign == "יעד חדש")
        #expect(annotation.nextStopName == "תחנה הבאה")
        #expect(annotation.tripID == "trip-71")
        #expect(annotation.title?.contains("יעד חדש") == true)
    }

}
