//
//  IsraelStopCatalogTests.swift
//  IsraelMOTTests
//
//  Created for OneBusAway Israel (Local Spatial Stop Catalog)
//

import Foundation
import Testing
import CoreLocation
import SQLite3
@testable import OBAKit
@testable import OBAKitCore

@Suite(.serialized)
struct IsraelStopCatalogTests {

    @Test
    func testCatalogAvailabilityAndMetadata() throws {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else {
            Issue.record("IsraelStopCatalogRepository is unavailable")
            return
        }

        let count = try #require(repo.totalStopCount())
        #expect(count > 30000, "Expected >30,000 stops nationwide, got \(count)")

        let meta = repo.metadata()
        #expect(meta["source"] == "GTFS-MOT")
        #expect(meta["schema_version"] != nil)
        #expect(meta["record_count"] != nil)
    }

    @Test
    func testKnownStop5997LookupWithMultilingualNames() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        let stop = repo.stop(forCode: MOTStopCode(5997))
        #expect(stop != nil)
        #expect(stop?.code.rawValue == 5997)
        #expect(stop?.internalID?.rawValue == 11622)
        #expect(stop?.name.he?.contains("סילבר") == true)
        #expect(stop?.name.en?.contains("Silver") == true)
        #expect(stop?.name.ar != nil && !stop!.name.ar!.isEmpty)
        #expect(abs((stop?.location.latitude ?? 0) - 31.815188) < 0.001)
        #expect(abs((stop?.location.longitude ?? 0) - 35.203022) < 0.001)
    }

    @Test
    func testKnownStop2899LookupWithMultilingualNames() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        let stop = repo.stop(forCode: MOTStopCode(2899))
        #expect(stop != nil)
        #expect(stop?.code.rawValue == 2899)
        #expect(stop?.internalID?.rawValue == 10168)
        #expect(stop?.name.he?.contains("בר לב") == true)
        #expect(stop?.name.en?.contains("Bar Lev") == true)
        #expect(stop?.name.ar != nil && !stop!.name.ar!.isEmpty)
    }

    @Test
    func testSpatialBoundingBoxQueryJerusalemCenter() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Bounding box for central Jerusalem
        let stops = repo.stops(
            minLat: 31.78,
            maxLat: 31.82,
            minLon: 35.20,
            maxLon: 35.23,
            limit: 200
        )

        #expect(!stops.isEmpty)
        #expect(stops.count <= 200)

        // Verify all returned stops are strictly within the bounding box
        for stop in stops {
            #expect(stop.location.latitude >= 31.78 && stop.location.latitude <= 31.82)
            #expect(stop.location.longitude >= 35.20 && stop.location.longitude <= 35.23)
        }
    }

    @Test
    func testStreetLevelViewportReturnsAllStopsWithoutArbitraryCutoff() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Query dense street viewport in Jerusalem
        let stops = repo.viewportStops(
            centerLat: 31.79,
            centerLon: 35.21,
            latSpan: 0.02,
            lonSpan: 0.02
        )

        #expect(!stops.isEmpty)
        // Ensure no arbitrary 350 cutoff: all matching stops in the street viewport are included
        let directCount = repo.stops(
            minLat: 31.79 - 0.013,
            maxLat: 31.79 + 0.013,
            minLon: 35.21 - 0.013,
            maxLon: 35.21 + 0.013,
            limit: nil
        ).count

        #expect(stops.count == directCount)
    }

    @Test
    func testScheduleForRouteTimetableDecodesWithStopTimes() throws {
        let stop1 = TransitStop(
            code: MOTStopCode(5997),
            internalID: MOTStopInternalID(11622),
            name: TransitMultiLanguageName(he: "סילבר", en: "Silver", ar: "سيلڤر"),
            location: CLLocationCoordinate2D(latitude: 31.815, longitude: 35.203)
        )
        let stop2 = TransitStop(
            code: MOTStopCode(2899),
            internalID: MOTStopInternalID(10168),
            name: TransitMultiLanguageName(he: "בר לב", en: "Bar Lev", ar: "بار ليڤ"),
            location: CLLocationCoordinate2D(latitude: 31.790, longitude: 35.228)
        )

        let route = TransitRoute(
            routeID: MOTRouteID(33287),
            lineName: "31",
            longName: "ירושלים",
            routeDesc: MOTRouteDesc("15031-1-0"),
            agencyID: MOTAgencyID(16),
            agencyName: "Superbus",
            cityName: "ירושלים",
            polyline: nil,
            stops: [stop1, stop2]
        )

        let departure = DailyCalendarDepartureDTO(
            tripId: "mot:trip:33287_1",
            stopid: 11622,
            stopcode: 5997,
            departureTime: "08:00:00",
            departureTimeString: "08:00"
        )
        let envelope = OBACompatibilityBridge.scheduleForRouteResponse(route: route, departures: [departure])
        let data = try JSONSerialization.data(withJSONObject: envelope, options: [])

        let decoder = JSONDecoder()
        let response = try decoder.decode(RESTAPIResponse<ScheduleForRoute>.self, from: data)

        let schedule = response.entry
        #expect(schedule.routeID == "mot:route:33287")
        #expect(!schedule.stopTripGroupings.isEmpty)

        let grouping = schedule.stopTripGroupings[0]
        #expect(grouping.directionID == "0")
        #expect(grouping.stopIDs.count == 2)

        // Verify tripsWithStopTimes is non-empty and contains valid stop times
        #expect(!grouping.tripsWithStopTimes.isEmpty)
        let firstTrip = grouping.tripsWithStopTimes[0]
        #expect(!firstTrip.tripID.isEmpty)
        #expect(firstTrip.stopTimes.count == 2)
        #expect(firstTrip.stopTimes[0].stopID == "mot:stop:5997_11622")
        #expect(firstTrip.stopTimes[1].stopID == "mot:stop:2899_10168")
        #expect(firstTrip.stopTimes[0].departureTime > 0)
        #expect(firstTrip.stopTimes[1].arrivalTime == -1) // Truth-first: intermediate stop time without timetable is -1
    }

    @Test
    func testOutOfBoundsReturnsEmpty() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Far outside Israel (somewhere in the Atlantic Ocean)
        let stops = repo.stops(
            minLat: 0.0,
            maxLat: 1.0,
            minLon: 0.0,
            maxLon: 1.0,
            limit: 100
        )
        #expect(stops.isEmpty)
    }

    @Test
    func testAutocompleteSearchStops() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Numeric search
        let numericResults = repo.searchStops(query: "5997", limit: 5)
        #expect(!numericResults.isEmpty)
        #expect(numericResults.first?.code.rawValue == 5997)

        // Name search
        let textResults = repo.searchStops(query: "סילבר", limit: 10)
        #expect(!textResults.isEmpty)
        for s in textResults {
            #expect(s.name.he?.contains("סילבר") == true)
        }
    }

    @Test
    func testStop4170DeterministicParentStationLookup() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Jerusalem Central Station has 40 rows in GTFS.
        // stop(forCode:) must deterministically return the parent station (stop_id 10758)
        let stop = repo.stop(forCode: MOTStopCode(4170))
        #expect(stop != nil)
        #expect(stop?.code.rawValue == 4170)
        #expect(stop?.internalID?.rawValue == 10758)
        #expect(stop?.name.he?.contains("מרכזית ירושלים") == true)
    }

    @Test
    func testStop4170MultiplePlatformsQuery() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        let allPlatforms = repo.stops(forCode: MOTStopCode(4170))
        #expect(allPlatforms.count == 40)
        // First entry must be the parent station
        #expect(allPlatforms.first?.internalID?.rawValue == 10758)

        // Subsequent entries include platforms with platform codes
        let platform15 = allPlatforms.first { $0.platformNumber == "15" }
        #expect(platform15 != nil)
        #expect(platform15?.internalID?.rawValue == 36144)
    }

    @Test
    func testResolveStopWithVariousIDFormats() {
        let repo = IsraelStopCatalogRepository.shared
        guard repo.isAvailable else { return }

        // Format 1: Scoped composite ID
        let resolvedPlatform = repo.resolveStop(stopID: "mot:stop:4170_36144")
        #expect(resolvedPlatform != nil)
        #expect(resolvedPlatform?.code.rawValue == 4170)
        #expect(resolvedPlatform?.internalID?.rawValue == 36144)
        #expect(resolvedPlatform?.platformNumber == "15")

        // Format 2: Scoped legacy stop code (ambiguous 4170 resolves to parent station)
        let resolvedParent = repo.resolveStop(stopID: "mot:stop:4170")
        #expect(resolvedParent != nil)
        #expect(resolvedParent?.code.rawValue == 4170)
        #expect(resolvedParent?.internalID?.rawValue == 10758)

        // Format 3: Legacy stop code for unambiguous station 5997
        let resolvedSingle = repo.resolveStop(stopID: "mot:stop:5997")
        #expect(resolvedSingle != nil)
        #expect(resolvedSingle?.code.rawValue == 5997)
        #expect(resolvedSingle?.internalID?.rawValue == 11622)

        // Format 4: Unscoped numeric stop code
        let resolvedNumeric = repo.resolveStop(stopID: "5997")
        #expect(resolvedNumeric != nil)
        #expect(resolvedNumeric?.code.rawValue == 5997)
    }

    @Test
    func testMOTIdentityFormatterCompositeAndLegacyScoping() {
        // Scoped formatting
        let scopedWithInternal = MOTIdentityFormatter.scopedStopID(code: MOTStopCode(4170), internalID: MOTStopInternalID(36144))
        #expect(scopedWithInternal == "mot:stop:4170_36144")

        let scopedLegacy = MOTIdentityFormatter.scopedStopID(code: MOTStopCode(4170))
        #expect(scopedLegacy == "mot:stop:4170")

        // Parsing stop code
        #expect(MOTIdentityFormatter.parseStopCode(fromScopedID: "mot:stop:4170_36144")?.rawValue == 4170)
        #expect(MOTIdentityFormatter.parseStopCode(fromScopedID: "mot:stop:4170")?.rawValue == 4170)
        #expect(MOTIdentityFormatter.parseStopCode(fromScopedID: "4170_36144")?.rawValue == 4170)
        #expect(MOTIdentityFormatter.parseStopCode(fromScopedID: "4170")?.rawValue == 4170)

        // Parsing stop internal ID
        #expect(MOTIdentityFormatter.parseStopInternalID(fromScopedID: "mot:stop:4170_36144")?.rawValue == 36144)
        #expect(MOTIdentityFormatter.parseStopInternalID(fromScopedID: "4170_36144")?.rawValue == 36144)
        #expect(MOTIdentityFormatter.parseStopInternalID(fromScopedID: "mot:stop:4170") == nil)
        #expect(MOTIdentityFormatter.parseStopInternalID(fromScopedID: "4170") == nil)
    }
    @Test
    func testExplicitMissingCatalogDoesNotFallBackToBundledData() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-catalog-\(UUID().uuidString).sqlite")
        let registry = TransitProviderRegistry()
        let repo = IsraelStopCatalogRepository(databaseURL: url, runtimeRegistry: registry)
        #expect(!repo.isAvailable)
        #expect(repo.countReadState == .unknown)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .unknown)
        #expect(repo.totalStopCount() == nil)
        #expect(repo.countReadState == .unavailable)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .unavailable(.catalogRead))
        #expect(registry.provider(for: .israelMOT)?.isAvailable == true)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test
    func testCorruptCatalogIsUnavailableWithoutZeroCount() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("corrupt-catalog-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("This is not a SQLite database.".utf8).write(to: url)
        let repo = IsraelStopCatalogRepository(databaseURL: url)
        #expect(!repo.isAvailable)
        #expect(repo.totalStopCount() == nil)
    }

    @Test
    func testCatalogWithMissingSpatialSchemaIsUnavailable() throws {
        try withCatalog(sql: "CREATE TABLE stops (stop_id INTEGER);") { repo in
            #expect(!repo.isAvailable)
            #expect(repo.totalStopCount() == nil)
        }
    }

    @Test(arguments: [0, 2])
    func testValidCatalogCountIsReadFromTheInstalledDatabase(count: Int) throws {
        let registry = TransitProviderRegistry()
        let rows = (0..<count).map { index in
            "INSERT INTO stops (stop_id, stop_code, name_he, lat, lon) VALUES (\(index), \(index), 'fixture', 31.78, 35.21);"
        }.joined(separator: "\n")
        try withCatalog(sql: """
            CREATE TABLE stops (
                stop_id INTEGER PRIMARY KEY, stop_code INTEGER,
                name_he TEXT, name_en TEXT, name_ar TEXT, street TEXT,
                city TEXT, platform_code TEXT, lat REAL, lon REAL,
                location_type INTEGER, parent_station INTEGER
            );
            CREATE VIRTUAL TABLE stops_rtree USING rtree(id, min_lat, max_lat, min_lon, max_lon);
            \(rows)
            """, runtimeRegistry: registry) { repo in
            #expect(repo.isAvailable)
            #expect(repo.countReadState == .unknown)
            #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .unknown)
            #expect(repo.totalStopCount() == count)
            #expect(repo.countReadState == .available(count))
            #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .available)
            #expect(registry.provider(for: .israelMOT)?.runtimeHealth.planner == .unknown)
        }
    }

    @Test
    func testCancelledCatalogReadDoesNotReportMissingDataAsFailureOrZero() async {
        let registry = TransitProviderRegistry()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cancelled-catalog-\(UUID().uuidString).sqlite")
        let repo = IsraelStopCatalogRepository(databaseURL: url, runtimeRegistry: registry)
        let read = Task {
            withUnsafeCurrentTask { task in
                if let task { task.cancel() }
            }
            return repo.totalStopCount()
        }
        #expect(await read.value == nil)
        #expect(repo.countReadState == .unknown)
        #expect(registry.provider(for: .israelMOT)?.runtimeHealth.catalog == .unknown)
    }

    private func withCatalog(
        sql: String,
        runtimeRegistry: TransitProviderRegistry? = nil,
        _ body: (IsraelStopCatalogRepository) throws -> Void
    ) throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("catalog-fixture-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        var database: OpaquePointer?
        let openResult = sqlite3_open(url.path, &database)
        do {
            defer { sqlite3_close_v2(database) }
            try #require(openResult == SQLITE_OK)
            try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
        }
        try body(IsraelStopCatalogRepository(databaseURL: url, runtimeRegistry: runtimeRegistry))
    }

}
