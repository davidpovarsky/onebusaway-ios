//
//  MOTFeatureCapabilities.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (MOT Integration)
//

import Foundation

/// Describes implemented MOT integration features, not the health of the latest request.
nonisolated public struct MOTFeatureCapabilities: Sendable {
    /// True if stop arrival predictions support real-time indicators per record.
    public let supportsPerRecordRealTime: Bool

    /// True if route full data provides exact map polyline geometry.
    public let supportsRouteGeometry: Bool

    /// The app includes a direct native GetRoutes adapter.
    /// Request success or WAF rejection is observed separately in provider runtime health.
    public let supportsNativeTripPlanning: Bool

    /// True if bike share is supported. (MOT route site does not provide national bikeshare).
    public let supportsBikeshare: Bool

    /// True if real-time national vehicle fleet coordinates are available.
    public let supportsFleetTracking: Bool

    public static let current = MOTFeatureCapabilities(
        supportsPerRecordRealTime: true,
        supportsRouteGeometry: true,
        supportsNativeTripPlanning: true,
        supportsBikeshare: false,
        supportsFleetTracking: false
    )
}
