//
//  PolylineArrowAnnotation.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import CoreLocation
import MapKit
import OBAKitCore
import UIKit

// The classic map draws its own arrows in an overlay renderer now
// (`RouteArrowRenderer`). `IsraelNearbyRoutesMapLayer` still places them as
// annotations, so these two types moved here from `PolylineDirectionArrows.swift`.

final class PolylineArrowAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let headingDegrees: CLLocationDirection
    let tintColor: UIColor
    let routeID: RouteID?
    var alpha: CGFloat

    init(
        placement: PolylineArrowPlacement,
        tintColor: UIColor,
        routeID: RouteID? = nil,
        alpha: CGFloat = 1
    ) {
        coordinate = placement.coordinate
        headingDegrees = placement.headingDegrees
        self.tintColor = tintColor
        self.routeID = routeID
        self.alpha = alpha
        super.init()
    }
}

final class PolylineArrowAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "PolylineArrowAnnotationView"

    override var annotation: MKAnnotation? {
        didSet { applyAnnotation() }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        isEnabled = false
        // Decorative only — no title/subtitle. Same opt-out as
        // BackgroundDotAnnotationView: unlabeled chevrons would flood the
        // VoiceOver rotor (up to ~144 on a busy stop).
        isAccessibilityElement = false
        displayPriority = .defaultLow
        collisionMode = .none
        applyAnnotation()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func applyAnnotation() {
        guard let arrow = annotation as? PolylineArrowAnnotation else { return }

        let configuration = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        image = UIImage(systemName: "chevron.up", withConfiguration: configuration)?
            .withTintColor(arrow.tintColor, renderingMode: .alwaysOriginal)
        transform = PolylineDirectionArrows.viewTransform(headingDegrees: arrow.headingDegrees)
        alpha = arrow.alpha
        centerOffset = .zero
    }
}
