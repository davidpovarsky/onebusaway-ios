//
//  WeatherDisplay+Israel.swift
//  OBAKit
//
//  MOT-specific weather presentation for the shared map display model.
//

import Foundation
import OBAKitCore

extension WeatherDisplay {
    init?(locationForecast: MOTLocationWeatherSnapshot, locationName: String, locale: Locale, now: Date = .now) {
        guard let current = locationForecast.hours.last(where: { $0.time <= now })
            ?? locationForecast.hours.first else { return nil }

        let upcoming = Array(locationForecast.hours.filter {
            $0.time >= now.addingTimeInterval(-3600) && $0.time <= now.addingTimeInterval(24 * 3600)
        }.prefix(25))
        let shown = upcoming.isEmpty ? [current] : upcoming

        func temperature(_ value: Double) -> String {
            WeatherFormatter.formatTemp(value * 9.0 / 5.0 + 32.0, locale: locale)
        }

        let chance = current.precipitationChancePercent.map { Int($0.rounded()) }
        let currentTemperature = temperature(current.temperatureCelsius)
        let low = shown.map(\.temperatureCelsius).min() ?? current.temperatureCelsius
        let high = shown.map(\.temperatureCelsius).max() ?? current.temperatureCelsius

        buttonTitle = currentTemperature
        header = Header(
            iconName: current.iconKey,
            regionName: locationName,
            conditionSummary: WeatherFormatter.conditionText(for: current.iconKey),
            chanceOfRainText: chance.map {
                String(format: OBALoc("weather.chance_of_rain_format", value: "Chance of Rain: %d%%", comment: "Current chance of rain"), $0)
            } ?? "—",
            currentTemp: currentTemperature,
            highLowText: String(
                format: OBALoc("weather.high_low_format", value: "H:%@  L:%@", comment: "High and low temperatures"),
                temperature(high), temperature(low)
            )
        )
        stats = Stats(
            windText: current.windMetersPerSecond.map {
                WeatherFormatter.formatWindSpeed($0 * 3.6, locale: locale)
            } ?? "—",
            precipText: chance.map { "\($0)%" } ?? "—",
            feelsLikeText: "—" // Not provided by this MET Norway endpoint; do not fabricate.
        )
        hourly = shown.enumerated().map { index, hour in
            HourlyEntry(
                id: hour.time,
                timeLabel: index == 0
                    ? OBALoc("weather.now", value: "Now", comment: "Current hourly forecast")
                    : WeatherFormatter.formatTime(hour.time, locale: locale),
                iconName: hour.iconKey,
                temp: temperature(hour.temperatureCelsius),
                isNow: index == 0
            )
        }
        sourceAttribution = MOTLocationWeatherSnapshot.attribution
    }
}
