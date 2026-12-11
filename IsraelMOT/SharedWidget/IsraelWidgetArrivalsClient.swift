//
//  IsraelWidgetArrivalsClient.swift
//  IsraelMOT
//
//  Widget-safe arrivals loader for Israel MOT bookmarks.
//  Operates without dependencies on UIKit or Application singleton.
//

import Foundation
import CoreLocation
import OBAKitCore

public final class IsraelWidgetArrivalsClient: Sendable {
    public static let shared = IsraelWidgetArrivalsClient()

    public init() {}

    /// Loads arrivals for the provided Israeli bookmarks using the MOT compatibility pipeline.
    public func loadDepartures(
        for bookmarks: [Bookmark],
        in region: Region,
        apiKey: String,
        appVersion: String,
        uuid: String,
        minutesAfter: Int = 90,
        dataLoader: URLDataLoader = MOTCompatibilityDataLoader()
    ) async -> [UUID: [ArrivalDeparture]] {
        guard region.regionIdentifier == IsraelProviderBootstrap.israelRegionIdentifier else {
            return [:]
        }

        let scoped = bookmarks.filter { bookmark in
            guard bookmark.regionIdentifier == region.regionIdentifier else { return false }
            // Accept canonical MOT IDs and the old numeric stop-code form,
            // not an upstream OBA agency-prefixed stop from another provider.
            let stopID = bookmark.stopID
            guard stopID.hasPrefix("mot:stop:") || Int(stopID) != nil,
                  MOTIdentityFormatter.parseStopCode(fromScopedID: stopID) != nil else { return false }
            if let routeID = bookmark.routeID {
                guard routeID.hasPrefix("mot:route:") || Int(routeID) != nil,
                      MOTIdentityFormatter.parseRouteID(fromScopedID: routeID) != nil else { return false }
            }
            return true
        }
        guard !scoped.isEmpty else { return [:] }
        let service = RESTAPIService.standalone(
            region: region,
            apiKey: apiKey,
            appVersion: appVersion,
            uuid: uuid,
            dataLoader: dataLoader
        )

        let departuresLoader = BookmarkArrivalsLoader(minutesAfter: UInt(max(0, minutesAfter)))
        return await departuresLoader.departuresByBookmark(for: scoped, using: service)
    }
}
