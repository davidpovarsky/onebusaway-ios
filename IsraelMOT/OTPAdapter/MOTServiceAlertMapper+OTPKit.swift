//
//  MOTServiceAlertMapper+OTPKit.swift
//  IsraelMOT
//

import Foundation

#if canImport(OTPKit)
import OTPKit

// Planner SDK mapping stays in OTPAdapter, outside the widget target.
extension MOTServiceAlertMapper {
    nonisolated public static func plannerAlerts(
        from dto: RouteResponseDTO,
        languageCode: String = Locale.current.language.languageCode?.identifier ?? "he"
    ) -> ItineraryServiceAlerts {
        let payload = map(.planner(dto), languageCode: languageCode)
        return ItineraryServiceAlerts(
            alerts: payload.alerts.map {
                ItineraryServiceAlert(
                    id: $0.id,
                    title: $0.title?.value,
                    message: $0.message?.value,
                    validFrom: $0.validFrom,
                    validUntil: $0.validUntil
                )
            },
            isComplete: payload.isComplete
        )
    }
}
#endif
