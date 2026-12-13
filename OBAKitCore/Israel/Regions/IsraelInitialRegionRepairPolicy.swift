//
//  IsraelInitialRegionRepairPolicy.swift
//  OBAKitCore
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

/// Regional values only. RegionsService retains preference reads, writes and initialization order.
nonisolated enum IsraelInitialRegionRepairPolicy {
    static let completionDefaultsKey = "OBAIsraelInitialRegionRepairV1"

    static func applies(
        fixedName: String,
        matchedRegionIdentifier: RegionIdentifier,
        pinnedBundledRegionIdentifiers: Set<RegionIdentifier>
    ) -> Bool {
        fixedName == "Israel" && pinnedBundledRegionIdentifiers.contains(matchedRegionIdentifier)
    }
}
