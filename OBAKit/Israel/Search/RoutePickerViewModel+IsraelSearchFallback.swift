//
//  RoutePickerViewModel+IsraelSearchFallback.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import CoreLocation

extension RoutePickerViewModel {
    /// Preserves the existing final fallback; the shared caller keeps its original reachability.
    static func israelFallbackSearchRegion() -> CLCircularRegion {
        return CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: 31.78, longitude: 35.21),
            radius: 50000.0,
            identifier: "FallbackIsraelRadius"
        )
    }
}
