//
//  IsraelWeatherController.swift
//  OBAKit
//
//  Location-based weather policy owned by each map view model.
//

import Foundation
import CoreLocation
import OBAKitCore

@MainActor
final class IsraelWeatherController {
    private let coordinateWeatherService = MOTLocationWeatherService()
    private var lastWeatherLocation: CLLocation?
    private var lastWeatherRetrievedAt: Date?

    func refresh(
        locationService: LocationService,
        locale: @MainActor () -> Locale,
        hasDisplay: @MainActor () -> Bool,
        publish: @MainActor (WeatherDisplay?) -> Void
    ) async {
        // Never display New York weather just because the current OBA region is stale.
        // Without a usable location fix, there is no truthful location-specific forecast.
        guard let gps = locationService.currentLocation,
              locationService.isLocationUseAuthorized,
              gps.timestamp.timeIntervalSinceNow > -1800 else {
            publish(nil)
            return
        }

        let hasRecentLocalForecast = lastWeatherLocation.map { $0.distance(from: gps) < 1500 } == true
            && lastWeatherRetrievedAt.map { Date().timeIntervalSince($0) < 900 } == true
            && hasDisplay()
        if hasRecentLocalForecast { return }

        do {
            let snapshot = try await coordinateWeatherService.forecast(
                latitude: gps.coordinate.latitude,
                longitude: gps.coordinate.longitude
            )

            // The user can move while the network request is pending.
            if let newest = locationService.currentLocation,
               newest.distance(from: gps) > 5000 {
                return
            }

            // Reverse-geocode only after a successful data fetch. Failure is fine:
            // show "my location" rather than an unrelated agency's city.
            let resolved = try? await CLGeocoder().reverseGeocodeLocation(
                gps, preferredLocale: Locale(identifier: "he_IL")
            )
            let name = resolved?.first?.locality
                ?? resolved?.first?.subAdministrativeArea
                ?? OBALoc("weather.my_location", value: "המיקום שלי", comment: "GPS-based weather forecast location")
            publish(WeatherDisplay(
                locationForecast: snapshot,
                locationName: name,
                locale: locale()
            ))
            lastWeatherLocation = gps
            lastWeatherRetrievedAt = snapshot.retrievedAt
        } catch is CancellationError {
            return
        } catch {
            Logger.error("GPS weather lookup failed: \(error)")
            // Keep cached weather only while still nearby and less than 1 hour old.
            let nearby = lastWeatherLocation.map { $0.distance(from: gps) < 2000 } == true
            let recent = lastWeatherRetrievedAt.map { Date().timeIntervalSince($0) < 3600 } == true
            if !nearby || !recent { publish(nil) }
        }
    }

    func shouldRefresh(for location: CLLocation) -> Bool {
        if let previous = lastWeatherLocation,
           previous.distance(from: location) < 1500,
           let retrieved = lastWeatherRetrievedAt,
           Date().timeIntervalSince(retrieved) < 900 {
            return false
        }
        return true
    }
}
