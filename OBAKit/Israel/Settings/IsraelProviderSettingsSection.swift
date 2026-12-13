//
//  IsraelProviderSettingsSection.swift
//  OBAKit
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Foundation
import SwiftUI
import OBAKitCore

/// Keeps the regional provider choice out of the generic Settings form.
@MainActor
enum IsraelSettingsSectionFactory {
    static func makeProviderSection(for application: Application) -> AnyView? {
        guard application.currentRegion?.regionIdentifier == 972
            || Bundle.main.fixedRegionName == "Israel" else {
            return nil
        }

        return AnyView(IsraelProviderSettingsSection())
    }
}

@MainActor
private struct IsraelProviderSettingsSection: View {
    @ObservedObject private var providerStore = TransitProviderSelectionStore.shared

    var body: some View {
        Section(OBALoc("settings_controller.provider_section.title", value: "ספק נתוני תחבורה", comment: "Settings > Transit Data Provider section title")) {
            NavigationLink(destination: MOTProviderSettingsView()) {
                HStack {
                    Text(OBALoc("settings_controller.provider_section.select_provider", value: "בחירת ספק נתונים", comment: "Settings > Data Provider selection row"))
                    Spacer()
                    Text(providerStore.activeDescriptor.displayName)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}
