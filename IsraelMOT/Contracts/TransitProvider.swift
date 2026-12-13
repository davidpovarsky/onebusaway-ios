//
//  TransitProvider.swift
//  IsraelMOT
//
//  Created for OneBusAway Israel (Multi-Provider Architecture)
//

import Foundation
import Combine

/// Strongly-typed provider identifiers.
nonisolated public struct TransitProviderID: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    public static let israelMOT = TransitProviderID("israel-mot")
    public static let oneBusAwayNative = TransitProviderID("onebusaway-native")
    public static let busNearby = TransitProviderID("bus-nearby")
}

/// Implemented feature support. This is separate from observed runtime health.
nonisolated public enum CapabilityStatus: Hashable, Codable, Sendable {
    case supported
    case unsupported
    case degraded(reason: String)
    case temporarilyUnavailable(reason: String)
    case futurePlaceholder(description: String)

    public var isSupported: Bool {
        switch self {
        case .supported, .degraded:
            return true
        default:
            return false
        }
    }
}

/// Granular capabilities descriptor for transit data providers.
nonisolated public struct TransitProviderCapabilities: Hashable, Codable, Sendable {
    public var nearbyStops: CapabilityStatus
    public var mapViewportStops: CapabilityStatus
    public var searchLines: CapabilityStatus
    public var routeDetails: CapabilityStatus
    public var routeStops: CapabilityStatus
    public var scheduleByRoute: CapabilityStatus
    public var planJourney: CapabilityStatus
    public var arriveBy: CapabilityStatus
    public var routePreferences: CapabilityStatus
    public var predictions: CapabilityStatus
    public var vehicleLocations: CapabilityStatus
    public var serviceAlerts: CapabilityStatus
    public var fares: CapabilityStatus
    public var accessibility: CapabilityStatus

    public init(
        nearbyStops: CapabilityStatus = .unsupported,
        mapViewportStops: CapabilityStatus = .unsupported,
        searchLines: CapabilityStatus = .unsupported,
        routeDetails: CapabilityStatus = .unsupported,
        routeStops: CapabilityStatus = .unsupported,
        scheduleByRoute: CapabilityStatus = .unsupported,
        planJourney: CapabilityStatus = .unsupported,
        arriveBy: CapabilityStatus = .unsupported,
        routePreferences: CapabilityStatus = .unsupported,
        predictions: CapabilityStatus = .unsupported,
        vehicleLocations: CapabilityStatus = .unsupported,
        serviceAlerts: CapabilityStatus = .unsupported,
        fares: CapabilityStatus = .unsupported,
        accessibility: CapabilityStatus = .unsupported
    ) {
        self.nearbyStops = nearbyStops
        self.mapViewportStops = mapViewportStops
        self.searchLines = searchLines
        self.routeDetails = routeDetails
        self.routeStops = routeStops
        self.scheduleByRoute = scheduleByRoute
        self.planJourney = planJourney
        self.arriveBy = arriveBy
        self.routePreferences = routePreferences
        self.predictions = predictions
        self.vehicleLocations = vehicleLocations
        self.serviceAlerts = serviceAlerts
        self.fares = fares
        self.accessibility = accessibility
    }

    /// Capabilities of the Israel Ministry of Transport (MOT) provider.
    /// Note: mapViewportStops is served locally via IsraelStopCatalogRepository.
    public static let israelMOT = TransitProviderCapabilities(
        nearbyStops: .supported,
        mapViewportStops: .supported, // Provided locally by IsraelStopCatalogRepository
        searchLines: .supported,
        routeDetails: .supported,
        routeStops: .supported,
        scheduleByRoute: .supported,
        planJourney: .supported,
        arriveBy: .supported,
        routePreferences: .supported,
        predictions: .supported,
        vehicleLocations: .degraded(reason: "Single-bus real-time route location when reported"),
        serviceAlerts: .unsupported,
        fares: .supported,
        accessibility: .supported
    )

    /// Native OneBusAway REST API capabilities.
    public static let oneBusAwayNative = TransitProviderCapabilities(
        nearbyStops: .supported,
        mapViewportStops: .supported,
        searchLines: .supported,
        routeDetails: .supported,
        routeStops: .supported,
        scheduleByRoute: .supported,
        planJourney: .supported,
        arriveBy: .supported,
        routePreferences: .supported,
        predictions: .supported,
        vehicleLocations: .supported,
        serviceAlerts: .supported,
        fares: .unsupported,
        accessibility: .supported
    )

    /// Placeholder capabilities for future Bus Nearby provider.
    public static let busNearbyPlaceholder = TransitProviderCapabilities(
        nearbyStops: .futurePlaceholder(description: "Awaiting API specification and contract testing"),
        mapViewportStops: .supported, // Shared local catalog
        searchLines: .futurePlaceholder(description: "Not yet implemented"),
        routeDetails: .futurePlaceholder(description: "Not yet implemented"),
        routeStops: .futurePlaceholder(description: "Not yet implemented"),
        scheduleByRoute: .futurePlaceholder(description: "Not yet implemented"),
        planJourney: .futurePlaceholder(description: "Not yet implemented"),
        arriveBy: .futurePlaceholder(description: "Not yet implemented"),
        routePreferences: .futurePlaceholder(description: "Not yet implemented"),
        predictions: .futurePlaceholder(description: "Not yet implemented"),
        vehicleLocations: .futurePlaceholder(description: "Not yet implemented"),
        serviceAlerts: .futurePlaceholder(description: "Not yet implemented"),
        fares: .futurePlaceholder(description: "Not yet implemented"),
        accessibility: .futurePlaceholder(description: "Not yet implemented")
    )
}

/// Independent services whose last meaningful observations describe runtime health.
/// This value never changes whether a provider can be selected.
nonisolated public enum TransitProviderService: CaseIterable, Hashable, Sendable {
    case planner
    case scheduler
    case catalog
}

/// Bounded diagnostic categories. No request, coordinates, response text or support IDs are retained.
nonisolated public enum TransitServiceFailure: Hashable, Sendable {
    case transport
    case httpResponse
    case invalidPayload
    case providerFailure
    case catalogRead
}

nonisolated public enum TransitServiceHealth: Hashable, Sendable {
    case unknown
    case available
    case unavailable(TransitServiceFailure)
}

nonisolated public enum TransitServiceResult: Sendable {
    case success
    case failure(TransitServiceFailure)

    fileprivate var health: TransitServiceHealth {
        switch self {
        case .success: return .available
        case .failure(let reason): return .unavailable(reason)
        }
    }
}

nonisolated public struct TransitProviderRuntimeHealth: Hashable, Sendable {
    public var planner: TransitServiceHealth = .unknown
    public var scheduler: TransitServiceHealth = .unknown
    public var catalog: TransitServiceHealth = .unknown

    public init() {}

    public subscript(service: TransitProviderService) -> TransitServiceHealth {
        get {
            switch service {
            case .planner: return planner
            case .scheduler: return scheduler
            case .catalog: return catalog
            }
        }
        set {
            switch service {
            case .planner: planner = newValue
            case .scheduler: scheduler = newValue
            case .catalog: catalog = newValue
            }
        }
    }
}

/// Issued at request start; only a completed meaningful result advances the applied sequence.
nonisolated public struct TransitServiceObservation: Sendable {
    fileprivate let providerID: TransitProviderID
    fileprivate let service: TransitProviderService
    fileprivate let sequence: UInt64
}

/// Metadata and descriptor for a transit provider.
nonisolated public struct TransitProviderDescriptor: Identifiable, Hashable, Sendable {
    public var id: TransitProviderID
    public var displayName: String
    public var localizedDescription: String
    public var dataSourceAttribution: String
    /// Configuration gate for selecting this provider, not a network health check.
    public var isAvailable: Bool
    public var isExperimental: Bool
    public var capabilities: TransitProviderCapabilities
    public var statusMessage: String?
    public var runtimeHealth: TransitProviderRuntimeHealth

    public init(
        id: TransitProviderID,
        displayName: String,
        localizedDescription: String,
        dataSourceAttribution: String,
        isAvailable: Bool,
        isExperimental: Bool,
        capabilities: TransitProviderCapabilities,
        statusMessage: String? = nil,
        runtimeHealth: TransitProviderRuntimeHealth = TransitProviderRuntimeHealth()
    ) {
        self.id = id
        self.displayName = displayName
        self.localizedDescription = localizedDescription
        self.dataSourceAttribution = dataSourceAttribution
        self.isAvailable = isAvailable
        self.isExperimental = isExperimental
        self.capabilities = capabilities
        self.statusMessage = statusMessage
        self.runtimeHealth = runtimeHealth
    }
}

extension Notification.Name {
    public static let transitProviderDidChange = Notification.Name("org.onebusaway.israel.transitProviderDidChange")
}

/// Registry of known transit providers and capability provider for the app.
nonisolated public final class TransitProviderRegistry: @unchecked Sendable {
    nonisolated public static let shared = TransitProviderRegistry()

    private let lock = NSLock()
    private var providers: [TransitProviderID: TransitProviderDescriptor] = [:]
    private var nextSequence: UInt64 = 0
    private var appliedSequences: [TransitProviderID: [TransitProviderService: UInt64]] = [:]
    private let updatesSubject = PassthroughSubject<Void, Never>()

    /// Emits invalidations, not stale descriptor snapshots. Consumers reread the current registry.
    public var updates: AnyPublisher<Void, Never> {
        updatesSubject.eraseToAnyPublisher()
    }

    public init() {
        registerDefaultProviders()
    }

    private func registerDefaultProviders() {
        // 1. Israel Ministry of Transport (Active primary provider)
        let mot = TransitProviderDescriptor(
            id: .israelMOT,
            displayName: "משרד התחבורה (ישראל)",
            localizedDescription: "נתוני לוחות זמנים, תכנון מסלול, זמני הגעה וחיפוש קווים משרתי משרד התחבורה הרשמיים ומאגר תחנות ארצי מקומי.",
            dataSourceAttribution: "משרד התחבורה / הרשות הארצית לתחבורה ציבורית",
            isAvailable: true,
            isExperimental: false,
            capabilities: .israelMOT,
            statusMessage: nil
        )
        providers[.israelMOT] = mot

        // 2. Bus Nearby (Future integration placeholder)
        let busNearby = TransitProviderDescriptor(
            id: .busNearby,
            displayName: "Bus Nearby (ספק עתידי)",
            localizedDescription: "שילוב עתידי של שירות Bus Nearby. הספק אינו פעיל עד להשלמת מחקר החוזים והאימות הטכני.",
            dataSourceAttribution: "Bus Nearby (ממתין לאינטגרציה)",
            isAvailable: false,
            isExperimental: true,
            capabilities: .busNearbyPlaceholder,
            statusMessage: "ממתין למימוש חוזה ואימות טכני"
        )
        providers[.busNearby] = busNearby

        // 3. OneBusAway Native (Stock fallback for OBA servers)
        let oba = TransitProviderDescriptor(
            id: .oneBusAwayNative,
            displayName: "OneBusAway Native REST API",
            localizedDescription: "שרת OneBusAway קלאסי מבוסס פרוטוקול REST של OBAKit.",
            dataSourceAttribution: "OneBusAway Community",
            isAvailable: true,
            isExperimental: false,
            capabilities: .oneBusAwayNative,
            statusMessage: "זמין לאזורי חו\"ל"
        )
        providers[.oneBusAwayNative] = oba
    }

    public var allProviders: [TransitProviderDescriptor] {
        lock.lock()
        defer { lock.unlock() }
        return Array(providers.values).sorted { $0.displayName < $1.displayName }
    }

    public func provider(for id: TransitProviderID) -> TransitProviderDescriptor? {
        lock.lock()
        defer { lock.unlock() }
        return providers[id]
    }

    public func register(descriptor: TransitProviderDescriptor) {
        lock.lock()
        providers[descriptor.id] = descriptor
        lock.unlock()
        updatesSubject.send(())
    }

    public func beginObservation(
        for service: TransitProviderService,
        providerID: TransitProviderID = .israelMOT
    ) -> TransitServiceObservation {
        lock.lock()
        defer { lock.unlock() }
        nextSequence += 1
        return TransitServiceObservation(providerID: providerID, service: service, sequence: nextSequence)
    }

    public func record(_ result: TransitServiceResult, for observation: TransitServiceObservation) {
        lock.lock()
        guard var descriptor = providers[observation.providerID],
              observation.sequence > (appliedSequences[observation.providerID]?[observation.service] ?? 0) else {
            lock.unlock()
            return
        }
        // A newer cancelled request never reaches this method and therefore does
        // not suppress an older useful result. A newer completed result always wins.
        appliedSequences[observation.providerID, default: [:]][observation.service] = observation.sequence
        descriptor.runtimeHealth[observation.service] = result.health
        providers[observation.providerID] = descriptor
        lock.unlock()
        updatesSubject.send(())
    }
}

/// Observable store managing provider selection and persistence.
@MainActor
public final class TransitProviderSelectionStore: ObservableObject {
    public static let shared = TransitProviderSelectionStore(
        widgetDefaults: TransitProviderSelectionStore.configuredWidgetDefaults()
    )

    nonisolated public static let userDefaultsKey = "org.onebusaway.israel.selected_provider"

    nonisolated public static func currentProviderID(
        in defaults: UserDefaults = .standard,
        registry: TransitProviderRegistry = .shared
    ) -> TransitProviderID {
        guard let savedRaw = defaults.string(forKey: userDefaultsKey),
              let descriptor = registry.provider(for: TransitProviderID(savedRaw)),
              descriptor.isAvailable else {
            // Old or unavailable preferences must resolve exactly as the settings
            // store does. Leave the stored value intact; this is a read policy.
            return .israelMOT
        }
        return descriptor.id
    }

    private let selectionDefaults: UserDefaults
    private let widgetDefaults: UserDefaults?
    private let registry: TransitProviderRegistry
    private let notificationCenter: NotificationCenter
    private var registrySubscription: AnyCancellable?

    @Published public private(set) var activeProviderID: TransitProviderID {
        didSet {
            selectionDefaults.set(activeProviderID.rawValue, forKey: Self.userDefaultsKey)
            widgetDefaults?.set(activeProviderID.rawValue, forKey: Self.userDefaultsKey)
            notificationCenter.post(name: .transitProviderDidChange, object: activeProviderID)
        }
    }

    @Published public private(set) var activeDescriptor: TransitProviderDescriptor
    @Published public private(set) var providers: [TransitProviderDescriptor]

    init(
        userDefaults: UserDefaults = .standard,
        registry: TransitProviderRegistry = .shared,
        widgetDefaults: UserDefaults? = nil,
        notificationCenter: NotificationCenter = .default
    ) {
        selectionDefaults = userDefaults
        self.widgetDefaults = widgetDefaults
        self.registry = registry
        self.notificationCenter = notificationCenter
        let resolvedID = Self.currentProviderID(in: userDefaults, registry: registry)
        activeProviderID = resolvedID
        activeDescriptor = registry.provider(for: resolvedID)!
        providers = registry.allProviders
        registrySubscription = registry.updates
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshDescriptors()
                }
            }
        // Close the small snapshot/subscription interval without changing selection.
        refreshDescriptors()
    }

    private static func configuredWidgetDefaults() -> UserDefaults? {
        guard let config = Bundle.main.object(forInfoDictionaryKey: "OBAKitConfig") as? [String: Any],
              let group = config["AppGroup"] as? String else { return nil }
        return UserDefaults(suiteName: group)
    }

    private func refreshDescriptors() {
        providers = registry.allProviders
        if let descriptor = registry.provider(for: activeProviderID) {
            activeDescriptor = descriptor
        }
    }

    /// Publish the effective, validated selection to the widget on app launch,
    /// including a migration of the old standard-defaults preference.
    public func publishWidgetSelection(to defaults: UserDefaults) {
        defaults.set(activeProviderID.rawValue, forKey: Self.userDefaultsKey)
    }

    public func selectProvider(_ id: TransitProviderID) -> Bool {
        guard let descriptor = registry.provider(for: id) else {
            return false
        }
        guard descriptor.isAvailable else {
            // Cannot activate disabled future provider
            return false
        }

        self.activeProviderID = id
        self.activeDescriptor = descriptor
        return true
    }

    public func isFeatureSupported(_ keyPath: KeyPath<TransitProviderCapabilities, CapabilityStatus>) -> Bool {
        let status = activeDescriptor.capabilities[keyPath: keyPath]
        return status.isSupported
    }
}
