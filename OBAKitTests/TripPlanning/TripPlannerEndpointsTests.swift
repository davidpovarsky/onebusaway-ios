//
//  TripPlannerEndpointsTests.swift
//  OBAKitTests
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Contacts
import CoreLocation
import MapKit
import Testing
import OTPKit
@testable import OBAKit
@testable import OBAKitCore

/// Pins the stop ↔ map-item ↔ OTPKit `Location` mapping used to prefill the
/// trip planner from a stop page — without loading `MapViewController.view`.
@MainActor
@Suite(.serialized)
final class TripPlannerEndpointsTests: OBATestCase {

    nonisolated private final class PlacemarkWithoutPostalAddress: CLPlacemark, @unchecked Sendable {
        override var postalAddress: CNPostalAddress? { nil }
        override var name: String? { nil }
        override var thoroughfare: String? { nil }
        override var locality: String? { nil }
    }

    nonisolated private final class NamedPlacemark: CLPlacemark, @unchecked Sendable {
        override var name: String? { "כתובת בדיקה" }
    }

    @Test func `Stop maps to MKMapItem with stop title and coordinate`() throws {
        let stop = try #require(Fixtures.loadSomeStops().first)
        let mapItem = TripPlannerEndpoints.mapItem(from: stop)

        #expect(mapItem.name == stop.title)
        #expect(mapItem.placemark.coordinate.latitude == stop.coordinate.latitude)
        #expect(mapItem.placemark.coordinate.longitude == stop.coordinate.longitude)
    }

    @Test func `MKMapItem maps to OTPKit Location with name and coordinates`() {
        let coordinate = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        mapItem.name = "Pike Place Market"

        let location = TripPlannerEndpoints.location(from: mapItem)

        #expect(location.title == "Pike Place Market")
        #expect(location.latitude == coordinate.latitude)
        #expect(location.longitude == coordinate.longitude)
    }

    /// OTPKit's own entry, whose title and subtitle are localized — these were
    /// English literals that VoiceOver read in every language.
    @Test func `Current CLLocation maps to OTPKit's localized current location entry`() {
        let current = CLLocation(latitude: 47.61, longitude: -122.33)
        let location = TripPlannerEndpoints.location(fromCurrentLocation: current)
        let expected = Location.currentLocation(from: current.coordinate)

        #expect(!location.title.isEmpty)
        #expect(location.title == expected.title)
        #expect(location.subTitle == expected.subTitle)
        #expect(location.latitude == 47.61)
        #expect(location.longitude == -122.33)
    }

    @Test func `Explicit origin wins over current location`() {
        let stopItem = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3)))
        stopItem.name = "Stop Origin"
        let current = CLLocation(latitude: 47.61, longitude: -122.33)

        let origin = TripPlannerEndpoints.origin(explicit: stopItem, currentLocation: current)

        #expect(origin?.title == "Stop Origin")
        #expect(origin?.latitude == 47.6)
        #expect(origin?.longitude == -122.3)
    }

    @Test func `Nil explicit origin falls back to current location`() {
        let current = CLLocation(latitude: 47.61, longitude: -122.33)

        let origin = TripPlannerEndpoints.origin(explicit: nil, currentLocation: current)

        #expect(origin?.title == Location.currentLocation(from: current.coordinate).title)
        #expect(origin?.latitude == 47.61)
        #expect(origin?.longitude == -122.33)
    }

    @Test func `Destination maps from map item when present`() {
        let destinationItem = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 47.62, longitude: -122.35)))
        destinationItem.name = "Stop Destination"

        let destination = TripPlannerEndpoints.destination(from: destinationItem)

        #expect(destination?.title == "Stop Destination")
        #expect(destination?.latitude == 47.62)
        #expect(destination?.longitude == -122.35)
        #expect(TripPlannerEndpoints.destination(from: nil) == nil)
    }

    @Test(arguments: [true, false])
    func droppedPinKeepsSelectedCoordinateWhenAddressIsNearby(hasPostalAddress: Bool) {
        let pin = UserDroppedPin()
        pin.coordinate = CLLocationCoordinate2D(latitude: 31.814820123, longitude: 35.199710987)
        pin.title = "מוצא בדיקה"
        let nearbyCoordinate = CLLocationCoordinate2D(latitude: 31.8155, longitude: 35.2004)
        let placemark: CLPlacemark
        if hasPostalAddress {
            let address = CNMutablePostalAddress()
            address.street = "רחוב בדיקה 7"
            address.city = "ירושלים"
            address.country = "ישראל"
            address.isoCountryCode = "IL"
            placemark = MKPlacemark(coordinate: nearbyCoordinate, postalAddress: address)
        } else {
            placemark = PlacemarkWithoutPostalAddress(placemark: MKPlacemark(coordinate: nearbyCoordinate))
            #expect(placemark.postalAddress == nil)
        }

        let mapItem = pin.mapItem(addressFrom: placemark)
        let origin = TripPlannerEndpoints.origin(explicit: mapItem, currentLocation: nil)
        let destination = TripPlannerEndpoints.destination(from: mapItem)

        #expect(mapItem.placemark.coordinate.latitude == 31.814820123)
        #expect(mapItem.placemark.coordinate.longitude == 35.199710987)
        #expect(origin?.latitude == 31.814820123)
        #expect(origin?.longitude == 35.199710987)
        #expect(destination?.latitude == 31.814820123)
        #expect(destination?.longitude == 35.199710987)
        #expect(mapItem.name == "מוצא בדיקה")
        #expect(origin?.title == "מוצא בדיקה")
        #expect(destination?.title == "מוצא בדיקה")
        if hasPostalAddress {
            #expect(mapItem.placemark.postalAddress?.street == "רחוב בדיקה 7")
            #expect(mapItem.placemark.postalAddress?.city == "ירושלים")
            #expect(mapItem.placemark.postalAddress?.isoCountryCode == "IL")
        } else {
            // MapKit may expose an empty postal-address object for a coordinate.
            // Missing address data must stay empty rather than gain a guessed label.
            #expect(mapItem.placemark.postalAddress?.street.isEmpty != false)
            #expect(mapItem.placemark.postalAddress?.city.isEmpty != false)
            #expect(mapItem.placemark.postalAddress?.country.isEmpty != false)
            #expect(mapItem.placemark.postalAddress?.isoCountryCode.isEmpty != false)
        }
    }


    @Test(arguments: ["missing", "empty", "unavailable", "unrelated-cancel-code", "addressless"])
    func droppedPinRemainsUsableWithoutAnAddress(scenario: String) throws {
        let pin = UserDroppedPin()
        pin.coordinate = CLLocationCoordinate2D(latitude: 31.814820123, longitude: 35.199710987)
        pin.title = "Old result"
        pin.subtitle = "Old address"
        let address = CNMutablePostalAddress()
        address.street = "רחוב קודם 4"
        address.city = "ירושלים"
        let partialPlacemark = NamedPlacemark(placemark: MKPlacemark(
            coordinate: CLLocationCoordinate2D(latitude: 31.8155, longitude: 35.2004),
            postalAddress: address
        ))
        let placemarks: [CLPlacemark]?
        let error: Error?
        switch scenario {
        case "missing":
            placemarks = nil
            error = nil
        case "empty":
            placemarks = []
            error = nil
        case "unavailable":
            placemarks = [partialPlacemark]
            error = NSError(domain: kCLErrorDomain, code: CLError.network.rawValue)
        case "unrelated-cancel-code":
            placemarks = nil
            error = NSError(domain: "Fixture.Provider", code: CLError.geocodeCanceled.rawValue)
        case "addressless":
            placemarks = [PlacemarkWithoutPostalAddress(placemark: partialPlacemark)]
            error = nil
        default:
            Issue.record("Unexpected fixture")
            return
        }

        let mapItem = try #require(pin.resolveGeocodeResult(placemarks: placemarks, error: error))
        let origin = try #require(TripPlannerEndpoints.origin(explicit: mapItem, currentLocation: nil))
        let destination = try #require(TripPlannerEndpoints.destination(from: mapItem))

        #expect(pin.title == UserDroppedPin.defaultTitle)
        #expect(pin.subtitle == "31.814820123, 35.199710987")
        #expect(mapItem.name == UserDroppedPin.defaultTitle)
        #expect(mapItem.placemark.coordinate.latitude == 31.814820123)
        #expect(mapItem.placemark.coordinate.longitude == 35.199710987)
        #expect(origin.latitude == 31.814820123)
        #expect(origin.longitude == 35.199710987)
        #expect(destination.latitude == 31.814820123)
        #expect(destination.longitude == 35.199710987)
        #expect(mapItem.placemark.postalAddress?.street.isEmpty != false)
        #expect(mapItem.placemark.postalAddress?.city.isEmpty != false)
        #expect(mapItem.placemark.postalAddress?.country.isEmpty != false)
        #expect(mapItem.placemark.postalAddress?.isoCountryCode.isEmpty != false)
    }

    @Test func cancelledPinGeocodeDoesNotPublishOrReplaceItsLabels() {
        let pin = UserDroppedPin()
        pin.coordinate = CLLocationCoordinate2D(latitude: 31.814820123, longitude: 35.199710987)
        pin.title = "Selected point"
        pin.subtitle = "Existing details"
        let error = NSError(domain: kCLErrorDomain, code: CLError.geocodeCanceled.rawValue)

        #expect(pin.resolveGeocodeResult(placemarks: nil, error: error) == nil)
        #expect(pin.title == "Selected point")
        #expect(pin.subtitle == "Existing details")
        #expect(pin.coordinate.latitude == 31.814820123)
        #expect(pin.coordinate.longitude == 35.199710987)
    }

    @Test func resolvedPinKeepsRealAddressAndLocalizedName() throws {
        let pin = UserDroppedPin()
        pin.coordinate = CLLocationCoordinate2D(latitude: 31.814820123, longitude: 35.199710987)
        let address = CNMutablePostalAddress()
        address.street = "רחוב בדיקה 7"
        address.city = "ירושלים"
        address.country = "ישראל"
        address.isoCountryCode = "IL"
        let placemark = NamedPlacemark(placemark: MKPlacemark(
            coordinate: CLLocationCoordinate2D(latitude: 31.8155, longitude: 35.2004),
            postalAddress: address
        ))

        let mapItem = try #require(pin.resolveGeocodeResult(placemarks: [placemark], error: nil))

        #expect(pin.title == "כתובת בדיקה")
        #expect(mapItem.name == "כתובת בדיקה")
        #expect(mapItem.placemark.postalAddress?.street == "רחוב בדיקה 7")
        #expect(mapItem.placemark.postalAddress?.city == "ירושלים")
        #expect(mapItem.placemark.coordinate.latitude == 31.814820123)
        #expect(mapItem.placemark.coordinate.longitude == 35.199710987)
    }

}
