//
//  RouteStopsPresentationTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import Testing
@testable import OBAKit
@testable import OBAKitCore

@MainActor
enum RouteStopsUIKitFixtures {
    static func responseData(
        routeID: String = "1_44",
        empty: Bool = false,
        remainingStopReferences: Int? = nil,
        missingRouteReference: Bool = false
    ) throws -> Data {
        var root = try #require(JSONSerialization.jsonObject(
            with: Fixtures.loadData(file: "stops_for_route_1_44.json")
        ) as? [String: Any])
        var data = try #require(root["data"] as? [String: Any])
        var entry = try #require(data["entry"] as? [String: Any])
        var references = try #require(data["references"] as? [String: Any])
        let originalRouteID = try #require(entry["routeId"] as? String)
        entry["routeId"] = routeID
        if empty {
            entry["stopIds"] = [String]()
            entry["stopGroupings"] = [Any]()
            entry["polylines"] = [Any]()
        }
        let routes = try #require(references["routes"] as? [[String: Any]])
        references["routes"] = missingRouteReference ? [] : routes.map { route in
            var route = route
            if route["id"] as? String == originalRouteID { route["id"] = routeID }
            return route
        }
        if let count = remainingStopReferences {
            let stops = try #require(references["stops"] as? [[String: Any]])
            references["stops"] = Array(stops.prefix(count))
        }
        data["entry"] = entry
        data["references"] = references
        root["data"] = data
        return try JSONSerialization.data(withJSONObject: root)
    }

    static func decode(_ data: Data) throws -> StopsForRoute {
        try JSONDecoder.RESTDecoder(regionIdentifier: 972)
            .decode(RESTAPIResponse<StopsForRoute>.self, from: data).entry
    }
}

@MainActor
@Suite(.serialized)
final class RouteStopsPresentationTests: OBATestCase {
    private let queue = OperationQueue()

    isolated deinit {
        queue.cancelAllOperations()
    }

    private func controller(for payload: StopsForRoute) -> RouteStopsViewController {
        let loader = MockDataLoader(testName: name)
        Fixtures.stubAllAgencyAlerts(dataLoader: loader)
        let application = buildApplication(queue: queue, dataLoader: loader)
        let controller = RouteStopsViewController(application: application, stopsForRoute: payload, delegate: nil)
        controller.loadViewIfNeeded()
        return controller
    }

    private func emptyTitle(in controller: RouteStopsViewController) throws -> String {
        let emptyData = try #require(controller.emptyData(for: OBAListView()))
        guard case .standard(let model) = emptyData else {
            Issue.record("Expected a standard route-stops state")
            return ""
        }
        return try #require(model.title)
    }

    @Test(arguments: ["unresolved", "partial", "no_stop_references", "no_route_reference"])
    func incompleteReferencesShowUnavailableOnBothSurfaces(kind: String) throws {
        let payload: StopsForRoute
        switch kind {
        case "unresolved":
            payload = try Fixtures.dictionaryToModel(type: StopsForRoute.self, dictionary: [
                "routeId": "1_44", "polylines": [], "stopIds": [], "stopGroupings": []
            ])
        case "partial":
            payload = try RouteStopsUIKitFixtures.decode(
                RouteStopsUIKitFixtures.responseData(remainingStopReferences: 1)
            )
            #expect(payload.stops?.count == 1)
        case "no_stop_references":
            payload = try RouteStopsUIKitFixtures.decode(
                RouteStopsUIKitFixtures.responseData(remainingStopReferences: 0)
            )
            #expect(payload.stops?.isEmpty == true)
        default:
            payload = try RouteStopsUIKitFixtures.decode(
                RouteStopsUIKitFixtures.responseData(missingRouteReference: true)
            )
            #expect(payload.route == nil)
        }

        #expect(!payload.hasCompleteStopReferences)
        let sheet = RouteStopsSheetView(stopsForRoute: payload, displayModel: MapSearchDisplayModel())
        #expect(sheet.presentation == .unavailable)
        let controller = controller(for: payload)
        #expect(controller.items(for: OBAListView()).isEmpty)
        #expect(try emptyTitle(in: controller) == RouteStopsPresentation.unavailable.emptyTitle)
        #expect(try emptyTitle(in: controller) != RouteStopsPresentation.empty.emptyTitle)
    }

    @Test func aResolvedEmptyStopIDListIsARealEmptyResult() throws {
        let payload = try RouteStopsUIKitFixtures.decode(RouteStopsUIKitFixtures.responseData(empty: true))
        #expect(payload.hasCompleteStopReferences)
        #expect(payload.stops?.isEmpty == true)
        let sheet = RouteStopsSheetView(stopsForRoute: payload, displayModel: MapSearchDisplayModel())
        #expect(sheet.presentation == .empty)
        let controller = controller(for: payload)
        #expect(controller.items(for: OBAListView()).isEmpty)
        #expect(try emptyTitle(in: controller) == RouteStopsPresentation.empty.emptyTitle)
    }

    @Test func fullyResolvedStopsKeepTheirOriginalOrderAndRows() throws {
        let payload = try RouteStopsUIKitFixtures.decode(RouteStopsUIKitFixtures.responseData())
        let stops = try #require(payload.stops)
        #expect(payload.hasCompleteStopReferences)
        #expect(stops.count > 1)
        let sheet = RouteStopsSheetView(stopsForRoute: payload, displayModel: MapSearchDisplayModel())
        #expect(sheet.presentation == .loaded)
        #expect(RouteStopsRow.rows(from: payload).map(\.stopID) == stops.map(\.id))
        let controller = controller(for: payload)
        let section = try #require(controller.items(for: OBAListView()).first)
        #expect(section.contents.count == stops.count)
        #expect(controller.emptyData(for: OBAListView()) == nil)
    }
}
