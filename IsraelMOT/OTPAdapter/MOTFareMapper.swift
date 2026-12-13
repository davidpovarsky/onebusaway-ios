//
//  MOTFareMapper.swift
//  IsraelMOT
//

import Foundation

#if canImport(OTPKit)
import OTPKit

/// Maps only the route-level prices supplied by MOT. Currency and product
/// meanings follow the official frontend contract (chunk-PCGESSUS.js,
/// SHA-256 fd43352d2fb5e65e09067977f603a2996e38efbc215d6fa4434eef23fadcb35e).
/// A quote does not establish eligibility, transfer validity or a final charge.
nonisolated public enum MOTFareMapper {
    private nonisolated enum Product: String, CaseIterable, Sendable {
        case single
        case daily
        case monthly

        var displayName: String {
            switch self {
            case .single:
                return OBALoc("mot_fare.product.single", value: "Single ride",
                              comment: "MOT fare product: one ride, as supplied by the provider.")
            case .daily:
                return OBALoc("mot_fare.product.daily", value: "Daily pass",
                              comment: "MOT fare product: daily pass, as supplied by the provider.")
            case .monthly:
                return OBALoc("mot_fare.product.monthly", value: "Monthly pass",
                              comment: "MOT fare product: monthly pass, as supplied by the provider.")
            }
        }

        func amount(in price: PriceDTO) -> Double? {
            switch self {
            case .single: return price.singleRidePrice
            case .daily: return price.dailyPrice
            case .monthly: return price.monthlyPrice
            }
        }

        func quoteID(profileID: Int) -> String {
            "mot:fare:\(profileID):\(rawValue)"
        }
    }

    private nonisolated struct Profile {
        let name: String
        var nameConflicts = false
        var amounts: [Product: Decimal] = [:]
        var conflictingProducts: Set<Product> = []
    }

    public static func quotes(
        from prices: [PriceDTO]?,
        languageCode: String = Locale.current.language.languageCode?.identifier ?? "he"
    ) -> [FareQuote]? {
        guard let prices else { return nil }
        let language = Locale(identifier: languageCode).language.languageCode?.identifier ?? languageCode
        let decimalLocale = Locale(identifier: "en_US_POSIX")
        var profileOrder: [Int] = []
        var profiles: [Int: Profile] = [:]

        for price in prices {
            guard let profileID = price.profileId,
                  let name = profileName(price.profileName, languageCode: language) else {
                continue
            }

            var amounts: [Product: Decimal] = [:]
            for product in Product.allCases {
                guard let value = product.amount(in: price), value.isFinite, value >= 0,
                      let amount = Decimal(string: String(value), locale: decimalLocale),
                      !amount.isNaN, value == 0 || amount > .zero else {
                    continue
                }
                amounts[product] = amount
            }
            // Preserve the first valid profile identity even if this row omits prices.
            if profiles[profileID] == nil {
                profileOrder.append(profileID)
            }
            var profile = profiles[profileID] ?? Profile(name: name)
            if profile.name != name {
                profile.nameConflicts = true
            }
            for (product, amount) in amounts {
                if let previous = profile.amounts[product], previous != amount {
                    // Never choose first/last among conflicting supplied prices.
                    profile.conflictingProducts.insert(product)
                } else {
                    profile.amounts[product] = amount
                }
            }
            profiles[profileID] = profile
        }

        // The official selector prefers profile 1 when present. No demographic
        // meaning is inferred from that ID; all other profiles keep source order.
        let orderedProfiles = (profileOrder.contains(1) ? [1] : []) + profileOrder.filter { $0 != 1 }
        var result: [FareQuote] = []
        for profileID in orderedProfiles {
            guard let profile = profiles[profileID], !profile.nameConflicts else { continue }
            for product in Product.allCases {
                guard !profile.conflictingProducts.contains(product),
                      let amount = profile.amounts[product] else {
                    continue
                }
                result.append(FareQuote(
                    id: product.quoteID(profileID: profileID),
                    amount: amount,
                    currencyCode: "ILS",
                    productName: product.displayName,
                    riderCategoryID: String(profileID),
                    riderCategoryName: profile.name
                ))
            }
        }
        return result.isEmpty ? nil : result
    }

    private static func profileName(_ names: MultiLanguageDTO?, languageCode: String) -> String? {
        guard let names else { return nil }
        let preferred: String?
        switch languageCode {
        case "he": preferred = names.he
        case "en": preferred = names.en
        case "ar": preferred = names.ar
        default: preferred = nil
        }
        return nonBlank(preferred) ?? nonBlank(names.he)
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }
}
#endif
