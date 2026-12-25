//
//  AppDelegate.swift
//  App
//
//  Copyright © Open Transit Software Foundation
//  This source code is licensed under the Apache 2.0 license found in the
//  LICENSE file in the root directory of this source tree.
//

import Security
import UIKit
import OBAKit
import OBAKitCore

final class AppDelegate: BaseAppDelegate {

    private let analyticsClient: AnalyticsOrchestrator
    /// Nil in an Israel build that isn't entitled to use APNs.
    private let pushService: OBACloudPushService?

    @objc init() {
        let userDefaults = BaseAppDelegate.prepareForLaunch()
        let analyticsClient = AnalyticsOrchestrator(userDefaults: userDefaults)
        let pushService: OBACloudPushService?
        if Bundle.main.fixedRegionName != "Israel" || APNsEntitlement.isPresent {
            pushService = OBACloudPushService()
        } else {
            // No invalid aps-environment registration attempt, no misleading
            // runtime error. Local notification features remain independent.
            Logger.info("Israel MOT: APNs unavailable in unsigned build; remote push disabled.")
            pushService = nil
        }
        self.analyticsClient = analyticsClient
        self.pushService = pushService

        super.init(userDefaults: userDefaults, analytics: analyticsClient) { appConfig in
            if let pushService {
                appConfig.pushServiceProvider = pushService
            }
        }
    }

    override func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        AppOpening.shared.install(.oneBusAway)
        let didFinish = super.application(application, didFinishLaunchingWithOptions: launchOptions)

        analyticsClient.configure(userID: app.userUUID)

        return didFinish
    }

    override func sceneConnects(_ options: UIScene.ConnectionOptions) {
        AppOpening.shared.sceneConnects(options)
    }

    func application(_ application: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        app.application(application, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        app.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

    // MARK: - ApplicationDelegate

    func performTestCrash() {
        fatalError("Test crash requested from Settings")
    }

    var credits: [String: String] {
        ["Firebase": "https://raw.githubusercontent.com/firebase/firebase-ios-sdk/master/LICENSE"]
    }

    // MARK: - Push Notifications

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        pushService?.didRegisterForRemoteNotifications(withDeviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        pushService?.didFailToRegisterForRemoteNotifications(withError: error)
    }
}

/// Whether the installed binary carries a real `aps-environment` entitlement.
///
/// Unsigned IPAs installed via SideStore cannot register for APNs without one, so
/// the Israel edition does not attempt remote registration when it is missing. A
/// properly signed IPA keeps the push integration.
private enum APNsEntitlement {
    static var isPresent: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        typealias CreateFromSelf = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        typealias CopyValue = @convention(c) (CFTypeRef, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFTypeRef>?

        // SecTask is not in the iOS SDK's headers, so it is looked up at run time.
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let createSymbol = dlsym(defaultHandle, "SecTaskCreateFromSelf"),
              let copySymbol = dlsym(defaultHandle, "SecTaskCopyValueForEntitlement") else { return false }

        let create = unsafeBitCast(createSymbol, to: CreateFromSelf.self)
        let copy = unsafeBitCast(copySymbol, to: CopyValue.self)
        guard let task = create(kCFAllocatorDefault)?.takeRetainedValue(),
              let value = copy(task, "aps-environment" as CFString, nil)?.takeRetainedValue() as? String else { return false }
        return !value.isEmpty
        #endif
    }
}
