//
//  IsraelSelectedRouteUIKitTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import MapKit
import SwiftUI
import Testing
@testable import OBAKit
@testable import OBAKitCore

/// Region 972 normally installs the real MOT adapter. These integration tests
/// keep the real Application/MapRegionManager but inject only fixture transport.
@MainActor
private final class UIKitRouteTestApplication: Application {
    private let routeTransport: URLDataLoader

    init(config: AppConfig, routeTransport: URLDataLoader) {
        self.routeTransport = routeTransport
        super.init(config: config)
    }

    override func dataLoader(for region: Region) -> URLDataLoader {
        routeTransport
    }
}

@MainActor
@Suite(.serialized)
final class IsraelSelectedRouteUIKitTests: OBATestCase {
    private let queue = OperationQueue()

    isolated deinit {
        queue.cancelAllOperations()
    }

    private func application(loader: MockDataLoader, transport: URLDataLoader? = nil) -> Application {
        stubRegions(dataLoader: loader)
        Fixtures.stubAllAgencyAlerts(dataLoader: loader)
        loader.mock(data: Fixtures.loadData(file: "agencies_with_coverage.json")) { request in
            request.url?.path.contains("agencies-with-coverage") == true
        }
        let location = LocationService(userDefaults: userDefaults, locationManager: LocationManagerMock())
        let config = AppConfig(
            regionsBaseURL: regionsURL,
            apiKey: apiKey,
            appVersion: appVersion,
            userDefaults: userDefaults,
            analytics: AnalyticsMock(),
            queue: queue,
            locationService: location,
            bundledRegionsFilePath: bundledRegionsPath,
            regionsAPIPath: regionsAPIPath,
            dataLoader: loader,
            fixedRegionName: "Israel"
        )
        return UIKitRouteTestApplication(config: config, routeTransport: transport ?? loader)
    }

    private func layer(application: Application, mapView: MKMapView) throws -> IsraelNearbyRoutesMapLayer {
        IsraelNearbyRoutesMapLayer(
            mapView: mapView,
            shapeCache: ShapeCache { _ in "" },
            apiService: try #require(application.apiService),
            application: application,
            mapRegionManager: application.mapRegionManager
        )
    }

    private func vehicle(id: String, routeID: String, updated: Date = Date()) -> AmbientLiveVehicle {
        AmbientLiveVehicle(
            id: id,
            coordinate: CLLocationCoordinate2D(latitude: 31.79, longitude: 35.21),
            routeColor: .green,
            orientation: nil,
            routeType: .bus,
            routeShortName: "71",
            lastUpdateTime: updated,
            routeID: routeID
        )
    }

    private func vehicleIDs(on map: MKMapView) -> [String] {
        map.annotations.compactMap { ($0 as? IsraelNearbyVehicleAnnotation)?.id }.sorted()
    }

    private func response(_ payload: StopsForRoute) -> SearchResponse {
        SearchResponse(request: SearchRequest(query: "71", type: .route),
                       results: [payload], boundingRegion: nil, error: nil)
    }

    @Test func selectedLayerRejectsForeignAndExpiredVehicles() async throws {
        let app = application(loader: MockDataLoader(testName: name))
        let map = MKMapView()
        let layer = try layer(application: app, mapView: map)
        let route = try Fixtures.createRoute(id: "mot:route:101")
        let vehicles = [vehicle(id: "selected", routeID: route.id),
                        vehicle(id: "foreign", routeID: "mot:route:102"),
                        vehicle(id: "expired", routeID: route.id, updated: Date().addingTimeInterval(-600))]
        let session = IsraelSelectedRouteSession(route: route, loadVehicles: { vehicles })
        await session.refreshVehicles()
        layer.activate()
        defer { layer.deactivate() }

        layer.setSelectedRouteSession(session)

        #expect(vehicleIDs(on: map) == ["selected"])
        #expect(layer.ambientVehicles.map(\.routeID) == [route.id])
        #expect(layer.ambientPolylines.isEmpty)
        map.removeAnnotations(map.annotations)
        layer.mapAnnotationsWereCleared()
        #expect(vehicleIDs(on: map) == ["selected"])
    }

    @Test func switchingRoutesDetachesThePreviousPublisher() async throws {
        let app = application(loader: MockDataLoader(testName: name))
        let map = MKMapView()
        let layer = try layer(application: app, mapView: map)
        let routeA = try Fixtures.createRoute(id: "mot:route:101")
        let routeB = try Fixtures.createRoute(id: "mot:route:102")
        let a = vehicle(id: "A", routeID: routeA.id)
        let b = vehicle(id: "B", routeID: routeB.id)
        let sessionA = IsraelSelectedRouteSession(route: routeA, loadVehicles: { [a] })
        let sessionB = IsraelSelectedRouteSession(route: routeB, loadVehicles: { [b] })
        await sessionA.refreshVehicles()
        await sessionB.refreshVehicles()
        layer.activate()
        defer { layer.deactivate() }
        layer.setSelectedRouteSession(sessionA)
        #expect(vehicleIDs(on: map) == ["A"])

        layer.setSelectedRouteSession(sessionB)
        // Publish from the old session after it has lost ownership. This tests
        // the UIKit subscription boundary, not the session's own cancellation.
        await sessionA.refreshVehicles()

        #expect(vehicleIDs(on: map) == ["B"])
        #expect(layer.selectedRouteSession === sessionB)
        #expect(layer.selectedRouteID == routeB.id)
    }

    @Test func anEmptyOrUnresolvedSelectedRouteNeverFallsBackToThePreviousVehicles() async throws {
        let app = application(loader: MockDataLoader(testName: name))
        let map = MKMapView()
        let layer = try layer(application: app, mapView: map)
        let route = try Fixtures.createRoute(id: "mot:route:101")
        let existing = vehicle(id: "previous", routeID: route.id)
        let previous = IsraelSelectedRouteSession(route: route, loadVehicles: { [existing] })
        await previous.refreshVehicles()
        layer.activate()
        defer { layer.deactivate() }
        layer.setSelectedRouteSession(previous)
        #expect(vehicleIDs(on: map) == ["previous"])

        let empty = IsraelSelectedRouteSession(route: route, loadVehicles: nil)
        layer.setSelectedRouteSession(empty)
        layer.viewportDidChange(nil) // Selected routes outlive the ambient zoom window.
        #expect(layer.selectedRouteSession === empty)
        #expect(vehicleIDs(on: map).isEmpty)

        layer.setSelectedRouteSession(nil, routeID: "mot:route:102")
        layer.mapAnnotationsWereCleared()
        #expect(layer.selectedRouteID == "mot:route:102")
        #expect(layer.selectedRouteSession == nil)
        #expect(vehicleIDs(on: map).isEmpty)
        #expect(layer.ambientVehicles.isEmpty)
    }

    @Test func layerDeactivationHidesSelectedVehiclesAndReactivationRestoresOnlyTheSameRoute() async throws {
        let app = application(loader: MockDataLoader(testName: name))
        let map = MKMapView()
        let layer = try layer(application: app, mapView: map)
        let route = try Fixtures.createRoute(id: "mot:route:101")
        let selected = vehicle(id: "selected", routeID: route.id)
        let session = IsraelSelectedRouteSession(route: route, loadVehicles: { [selected] })
        await session.refreshVehicles()
        layer.activate()
        layer.setSelectedRouteSession(session)
        layer.deactivate()
        #expect(vehicleIDs(on: map).isEmpty)

        layer.activate()
        defer { layer.deactivate() }
        #expect(vehicleIDs(on: map) == ["selected"])
        #expect(layer.selectedRouteSession === session)
        layer.setSelectedRouteSession(nil)
        #expect(layer.selectedRouteID == nil)
        #expect(vehicleIDs(on: map).isEmpty)
    }

    @Test func mapManagerBindsAndClearsRouteScopeWithoutChangingTheLayerPreference() throws {
        let app = application(loader: MockDataLoader(testName: name))
        #expect(app.currentRegion?.regionIdentifier == 972)
        let manager = app.mapRegionManager
        let layer = try layer(application: app, mapView: manager.mapView)
        manager.registerMapLayer(layer)
        defer { manager.removeMapLayer(id: layer.id) }
        manager.setMapLayerEnabled(false, id: layer.id)
        let payload = try RouteStopsUIKitFixtures.decode(
            RouteStopsUIKitFixtures.responseData(routeID: "mot:route:101", empty: true)
        )
        let rect = manager.mapView.visibleMapRect

        manager.searchResponse = response(payload)

        #expect(manager.selectedIsraelRouteSession?.route.id == "mot:route:101")
        #expect(layer.selectedRouteID == "mot:route:101")
        #expect(!manager.isMapLayerEnabled(id: layer.id))
        let actualRect = manager.mapView.visibleMapRect
        #expect(actualRect.origin.x == rect.origin.x && actualRect.origin.y == rect.origin.y,
                "An empty route must not move the map origin")
        #expect(actualRect.size.width == rect.size.width && actualRect.size.height == rect.size.height,
                "An empty route must not change the map span")
        manager.cancelSearch()
        #expect(manager.selectedIsraelRouteSession == nil)
        #expect(layer.selectedRouteID == nil)
        #expect(!manager.isMapLayerEnabled(id: layer.id))
    }

    @Test func incompleteStopsSuppressAmbientVehiclesWithoutStartingASelectedFeed() throws {
        let app = application(loader: MockDataLoader(testName: name))
        let manager = app.mapRegionManager
        let layer = try layer(application: app, mapView: manager.mapView)
        manager.registerMapLayer(layer)
        defer { manager.removeMapLayer(id: layer.id) }
        let payload = try RouteStopsUIKitFixtures.decode(
            RouteStopsUIKitFixtures.responseData(routeID: "mot:route:101", remainingStopReferences: 0)
        )

        manager.searchResponse = response(payload)

        #expect(!payload.hasCompleteStopReferences)
        #expect(manager.selectedIsraelRouteSession == nil)
        #expect(layer.selectedRouteID == "mot:route:101")
        #expect(vehicleIDs(on: manager.mapView).isEmpty)
        #expect(manager.mapView.overlays.isEmpty)
    }

#if DEBUG && targetEnvironment(simulator)
    @Test func mapManagerUsesTheRealSelectedFeedAndRendersOnlyItsExactRoute() async throws {
        let app = application(loader: MockDataLoader(testName: name), transport: IsraelRouteAcceptanceFixtureLoader())
        let manager = app.mapRegionManager
        let layer = try layer(application: app, mapView: manager.mapView)
        app.userDefaults.set(false, forKey: MapRegionManager.mapLayerDefaultsKey(id: layer.id))
        manager.registerMapLayer(layer)
        defer {
            manager.cancelSearch()
            manager.removeMapLayer(id: layer.id)
        }
        let service = try #require(app.apiService)
        let payload = try await service.getStopsForRoute(routeID: "mot:route:99007101").entry

        manager.searchResponse = response(payload)
        let session = try #require(manager.selectedIsraelRouteSession)
        // Refresh while disabled so the periodic owner cannot race this awaited
        // fixture request. Enabling then consumes the real feed's cached result.
        await session.refreshVehicles()
        manager.setMapLayerEnabled(true, id: layer.id)

        let annotations = manager.mapView.annotations.compactMap { $0 as? IsraelNearbyVehicleAnnotation }
        #expect(annotations.count == 1)
        #expect(annotations.first?.routeID == "mot:route:99007101")
        #expect(annotations.first?.tripID.contains("qa-trip") == true)
        #expect(session.lastError == nil)
        #expect(!manager.mapView.overlays.isEmpty)
    }
#endif

    @Test(arguments: [false, true])
    func lateRouteResolutionCannotReplaceANewerSelectionOrCancelledSearch(cancel: Bool) async throws {
        let loader = MockDataLoader(testName: name)
        let oldData = try RouteStopsUIKitFixtures.responseData(routeID: "mot:route:101", empty: true)
        loader.mock(data: oldData) { $0.url?.path.contains("stops-for-route") == true }
        let gate = GatedDataLoader(loader, gating: {
            $0.url?.path.contains("stops-for-route") == true
        }, holdsAfterResponse: true)
        defer { gate.releaseRequest() }
        let app = application(loader: loader, transport: gate)
        let manager = app.mapRegionManager
        let oldPayload = try RouteStopsUIKitFixtures.decode(oldData)
        let oldRoute = try #require(oldPayload.route)
        let oldResponse = response(oldPayload)
        let pending = Task { await manager._loadSearchResponse(oldResponse, route: oldRoute) }
        await gate.waitForRequest()

        if cancel {
            manager.cancelSearch()
        } else {
            let newer = try RouteStopsUIKitFixtures.decode(
                RouteStopsUIKitFixtures.responseData(routeID: "mot:route:102", empty: true)
            )
            manager.searchResponse = response(newer)
        }
        gate.releaseRequest()
        await pending.value

        if cancel {
            #expect(manager.searchResponse == nil)
            #expect(manager.selectedIsraelRouteSession == nil)
        } else {
            #expect((manager.searchResponse?.results.first as? StopsForRoute)?.id == "mot:route:102")
            #expect(manager.selectedIsraelRouteSession?.route.id == "mot:route:102")
        }
    }
}
