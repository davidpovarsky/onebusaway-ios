//
//  IsraelTransitRepairUITests.swift
//  OBAKitUITests
//
//  Simulator UI regressions for OneBusAway Israel; physical acceptance is separate:
//  - Route search end-to-end and selection
//  - Fixture route timeline opens the existing stop details
//  - Actual fixture TripPage preserves unknown stop times
//  - Switching fixture stops preserves the selected stop identity
//  - Ambient viewport active routes layer zoom safety
//

import XCTest
import CoreLocation

final class IsraelTransitRepairUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        if let app = app, app.state == .runningForeground {
            let finalAttachment = XCTAttachment(screenshot: app.screenshot())
            finalAttachment.name = "Final_Transit_Repair_State"
            finalAttachment.lifetime = .keepAlways
            add(finalAttachment)
            let accessibilityAttachment = XCTAttachment(string: app.debugDescription)
            accessibilityAttachment.name = "Final_Transit_Repair_AX"
            accessibilityAttachment.lifetime = .keepAlways
            add(accessibilityAttachment)
        }
        app = nil
    }

    // MARK: - Test Cases

    /// Test 1: Jerusalem route search end-to-end and selection
    /// Verifies that searching for '31' yields real Jerusalem results in classic UIKit,
    /// allows selecting the route, and loads its stops.
    func testJerusalemRouteSearchAndSelection() throws {
        let location = CLLocation(latitude: 31.790, longitude: 35.210) // Jerusalem center
        launchApp(useMapPanel: false, location: location)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists, "Map must be present on launch")

        // Look for search bar or search icon
        let candidates = [
            app.searchFields["oba.search_field"],
            app.textFields["oba.search_field"],
            app.searchFields["oba.search_bar"],
            app.otherElements["oba.search_bar"].searchFields.firstMatch,
            app.searchFields.firstMatch,
            app.buttons["oba.search_pill"],
            app.buttons["חפש קו או תחנה"],
            app.buttons["Search routes and stops"]
        ]
        var foundSearch: XCUIElement?
        for candidate in candidates {
            if candidate.waitForExistence(timeout: 5.0) {
                foundSearch = candidate
                break
            }
        }
        guard let search = foundSearch else {
            XCTFail("Search entry point must exist on the map")
            return
        }
        search.tap()
        Thread.sleep(forTimeInterval: 1.0)

        let activeFields = [
            app.searchFields["oba.search_field"],
            app.textFields["oba.search_field"],
            app.searchFields["oba.search_bar"],
            app.searchFields.firstMatch,
            app.textFields.firstMatch
        ]
        var foundField: XCUIElement?
        for field in activeFields {
            if field.waitForExistence(timeout: 5.0) {
                foundField = field
                break
            }
        }
        guard let targetField = foundField else {
            XCTFail("Active search field must exist after tapping search")
            return
        }
        targetField.tap()

        _ = app.keyboards.firstMatch.waitForExistence(timeout: 3.0)
        targetField.typeText("31\n")

        Thread.sleep(forTimeInterval: 1.5)

        // Capture search result evidence
        let searchScreenshot = XCTAttachment(screenshot: app.screenshot())
        searchScreenshot.name = "Jerusalem_Route_31_Search_Results"
        searchScreenshot.lifetime = .keepAlways
        add(searchScreenshot)

        let routeButton = app.buttons.containing(.staticText, identifier: "31").firstMatch
        let routeCell = app.cells.containing(.staticText, identifier: "31").firstMatch
        let route31Row = app.staticTexts["31"].firstMatch

        let targetElement: XCUIElement
        if routeButton.waitForExistence(timeout: 10.0) {
            targetElement = routeButton
        } else if routeCell.waitForExistence(timeout: 5.0) {
            targetElement = routeCell
        } else {
            XCTAssertTrue(route31Row.waitForExistence(timeout: 5.0), "Route 31 result must exist and appear in search results")
            targetElement = route31Row
        }

        if targetElement.isHittable {
            targetElement.tap()
        } else {
            targetElement.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        Thread.sleep(forTimeInterval: 1.0)

        let selectedScreenshot = XCTAttachment(screenshot: app.screenshot())
        selectedScreenshot.name = "Jerusalem_Route_31_Selected"
        selectedScreenshot.lifetime = .keepAlways
        add(selectedScreenshot)

        XCTAssertEqual(app.state, .runningForeground, "App must remain running after route search and selection")
    }

    /// Test 1b: Jerusalem route search in SwiftUI Map Panel experience
    func testJerusalemRouteSearchSwiftUIPanel() throws {
        let location = CLLocation(latitude: 31.790, longitude: 35.210) // Jerusalem center
        launchApp(useMapPanel: true, location: location)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists, "SwiftUI Map must be present on launch")

        let searchPill = [
            app.buttons["oba.search_pill"],
            app.buttons["oba.search_bar"],
            app.buttons["לאן תרצה לנסוע?"],
            app.buttons["חפש קו או תחנה"],
            app.buttons["Search routes and stops"],
            app.searchFields.firstMatch,
            app.otherElements["oba.search_bar"].searchFields.firstMatch
        ].first(where: { $0.waitForExistence(timeout: 5.0) })

        guard let search = searchPill else {
            XCTFail("Search entry point must exist in SwiftUI panel")
            return
        }

        search.tap()
        Thread.sleep(forTimeInterval: 0.8)

        let searchField = [
            app.textFields["oba.search_field"],
            app.searchFields["oba.search_field"],
            app.searchFields.firstMatch,
            app.textFields.firstMatch
        ].first(where: { $0.waitForExistence(timeout: 5.0) })

        guard let activeField = searchField else {
            XCTFail("Active search text field must exist after tapping search")
            return
        }

        activeField.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 3.0)
        activeField.typeText("31\n")
        Thread.sleep(forTimeInterval: 1.5)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "SwiftUI_Panel_Route_31_Search"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Positive assertion for Route 31 results
        let routeButton = app.buttons.containing(.staticText, identifier: "31").firstMatch
        let routeCell = app.cells.containing(.staticText, identifier: "31").firstMatch
        let route31Row = app.staticTexts["31"].firstMatch

        let targetElement: XCUIElement
        if routeButton.waitForExistence(timeout: 10.0) {
            targetElement = routeButton
        } else if routeCell.waitForExistence(timeout: 5.0) {
            targetElement = routeCell
        } else {
            XCTAssertTrue(route31Row.waitForExistence(timeout: 5.0), "Route 31 result must exist and appear in SwiftUI search results")
            targetElement = route31Row
        }

        if targetElement.isHittable {
            targetElement.tap()
        } else {
            targetElement.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        Thread.sleep(forTimeInterval: 1.0)

        let routeSelectedScreenshot = XCTAttachment(screenshot: app.screenshot())
        routeSelectedScreenshot.name = "SwiftUI_Panel_Route_31_Selected"
        routeSelectedScreenshot.lifetime = .keepAlways
        add(routeSelectedScreenshot)

        XCTAssertEqual(app.state, .runningForeground, "SwiftUI panel must remain running after selecting route")
    }

    /// Test 1c: Live bus on map callout displays human transit details and opens TripPage
    /// Verifies tapping a live vehicle on the map surfaces the human-readable card with operator, line,
    /// next stop, and allows direct navigation into the TripPage.
    func testLiveVehicleCalloutOpensHumanDetailCardAndNavigatesToTrip() throws {
        let location = CLLocation(latitude: 31.790, longitude: 35.210)
        launchApp(useMapPanel: true, location: location, useRouteFixture: true)
        XCTAssertTrue(try locateAndVerifyMap().exists)

        let search = try XCTUnwrap([
            app.buttons["oba.search_pill"], app.buttons["oba.search_bar"],
            app.buttons["לאן תרצה לנסוע?"], app.buttons["חפש קו או תחנה"],
            app.buttons["Search routes and stops"], app.searchFields.firstMatch
        ].first(where: { $0.waitForExistence(timeout: 5) }))
        search.tap()
        let field = try XCTUnwrap([
            app.textFields["oba.search_field"], app.searchFields["oba.search_field"],
            app.searchFields.firstMatch, app.textFields.firstMatch
        ].first(where: { $0.waitForExistence(timeout: 5) }))
        field.tap()
        field.typeText("71\n")

        let timelineStop = app.descendants(matching: .any)["oba.israel.timeline.stop.99171"]
        if !timelineStop.waitForExistence(timeout: 6) {
            let row = app.buttons.containing(.staticText, identifier: "71").firstMatch
            let label = app.staticTexts["71"].firstMatch
            let target = row.waitForExistence(timeout: 10) ? row : label
            XCTAssertTrue(target.waitForExistence(timeout: 8), "Fixture route 71 must be selectable")
            target.tap()
        }
        XCTAssertTrue(timelineStop.waitForExistence(timeout: 15), "Route selection must show its actual ordered fixture stops")
        let status = app.descendants(matching: .any)["oba.israel.selected_route.vehicles"]
        XCTAssertTrue(status.waitForExistence(timeout: 15), "Selected route vehicle status must be visible")
        let selected = NSPredicate(format: "identifier BEGINSWITH %@", "oba.map.ambient_vehicle.selected:mot:route:99007101:")
        let wrong = NSPredicate(format: "identifier BEGINSWITH %@", "oba.map.ambient_vehicle.selected:mot:route:99007102:")
        // MapKit may expose a container with the same accessibility identifier
        // as its button. Count actual interactive targets, not their wrappers.
        let markers = app.buttons.matching(selected)
        let vehicle = markers.firstMatch
        XCTAssertTrue(vehicle.waitForExistence(timeout: 20), "A deterministic live vehicle button must appear; absence is a failure")
        XCTAssertEqual(markers.count, 1, "Duplicate stop samples must not duplicate the selected vehicle button")
        XCTAssertEqual(Set(app.descendants(matching: .any).matching(selected)
            .allElementsBoundByIndex.map(\.identifier)).count, 1,
            "The map must expose exactly one distinct selected vehicle identity")
        XCTAssertFalse(app.descendants(matching: .any).matching(wrong).firstMatch.exists,
                       "Same-number different route must not appear on the selected route map")
        XCTAssertTrue(vehicle.isHittable, "The actual map vehicle must be tappable")
        vehicle.tap()
        let open = app.buttons["oba.ambient_vehicle.open_trip_button"]
        XCTAssertTrue(open.waitForExistence(timeout: 8), "Tapping the vehicle must show its detail card")
        let card = XCTAttachment(screenshot: app.screenshot())
        card.name = "Fixture_Selected_Route_Vehicle_Detail"
        card.lifetime = .keepAlways
        add(card)
        open.tap()
        let trip = app.descendants(matching: .any)["oba.trip_page.view"]
        XCTAssertTrue(trip.waitForExistence(timeout: 15), "Open trip must navigate to the actual TripPageView")
        XCTAssertFalse(app.staticTexts["1181 min"].exists)
        XCTAssertFalse(app.staticTexts["1181 דק׳"].exists)
        XCTAssertFalse(app.staticTexts["0:00"].exists, "Unknown fixture stop times must not turn into midnight")
        let details = XCTAttachment(screenshot: app.screenshot())
        details.name = "Fixture_Selected_Route_TripPage"
        details.lifetime = .keepAlways
        add(details)
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// A real route-timeline tap opens the existing StopDetails surface.
    /// This fixture is stop 99171, not live Ramot/5130; operator colors and map
    /// focus still require their own acceptance evidence.
    func testFixtureRouteStopOpensExistingStopDetails() throws {
        try launchFixtureRouteTimeline()
        try openFixtureStop(code: "99171", name: "מוצא בדיקה")
        recordTransitFixtureScreenshot("Fixture_Route_Stop_99171_Details")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Exercise the unknown-time regression on an actual TripPage. The existing
    /// local route-71 fixture supplies three stops with nil scheduled times; it
    /// does not claim to reproduce a live Trip86 response.
    func testFixtureTripUnknownStopTimesStayAbsent() throws {
        try launchFixtureRouteTimeline()
        let selected = NSPredicate(format: "identifier BEGINSWITH %@",
                                   "oba.map.ambient_vehicle.selected:mot:route:99007101:")
        let vehicles = app.buttons.matching(selected)
        let vehicle = vehicles.firstMatch
        XCTAssertTrue(vehicle.waitForExistence(timeout: 20), "The exact fixture vehicle must load")
        XCTAssertEqual(vehicles.count, 1)
        XCTAssertTrue(vehicle.isHittable)
        vehicle.tap()

        let openTrip = app.buttons["oba.ambient_vehicle.open_trip_button"]
        XCTAssertTrue(openTrip.waitForExistence(timeout: 8))
        XCTAssertTrue(openTrip.isHittable)
        openTrip.tap()
        let tripScrollViews = app.scrollViews.matching(identifier: "oba.trip_page.view")
        let trip = tripScrollViews.firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 15), "The real trip page must be presented")
        XCTAssertEqual(tripScrollViews.count, 1, "The trip page must expose one exact stop-list scroll view")

        for name in ["מוצא בדיקה", "תחנת בדיקה", "יעד בדיקה"] {
            let row = try revealFixtureTripStop(name: name, in: trip)
            XCTAssertTrue(row.label.hasPrefix(name), "Each required fixture stop must be rendered")
            // TripStopRow deliberately omits an unknown time from its combined
            // VoiceOver label. Assert that loaded rows contain no invented clock.
            XCTAssertNil(row.label.range(of: #"\b[0-9]{1,2}:[0-9]{2}\b"#, options: .regularExpression))
            XCTAssertFalse(row.label.contains("1181"))
        }
        XCTAssertFalse(app.staticTexts["1181 min"].exists)
        XCTAssertFalse(app.staticTexts["1181 דק׳"].exists)
        XCTAssertFalse(app.staticTexts["0:00"].exists)
        recordTransitFixtureScreenshot("Fixture_Trip_Unknown_Stop_Times")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Change real stop pages and verify each newly selected identity. The
    /// immediate fixture has no transport gate, so this does not claim to prove
    /// an in-flight cancellation race or the live progressive-loading budget.
    func testFixtureStopSwitchingKeepsCurrentStopIdentity() throws {
        try launchFixtureRouteTimeline()
        let stops = [("99171", "מוצא בדיקה"), ("99172", "תחנת בדיקה"),
                     ("99173", "יעד בדיקה"), ("99171", "מוצא בדיקה")]
        for (code, name) in stops {
            try openFixtureStop(code: code, name: name)
            let close = app.buttons["סגור"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            XCTAssertTrue(close.isHittable)
            close.tap()
            XCTAssertTrue(app.buttons["oba.israel.timeline.stop.99171"].firstMatch
                .waitForExistence(timeout: 8), "Closing details must return to the actual route timeline")
        }
        recordTransitFixtureScreenshot("Fixture_Stop_Switching_Identity")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Test 5: Ambient viewport active routes zoom safety
    /// Verifies that zooming in and out at pedestrian zoom renders ambient polylines safely without crashes.
    func testNewViewportRoutesZoomSafety() throws {
        let location = CLLocation(latitude: 31.815, longitude: 35.201) // Ramot
        launchApp(useMapPanel: false, location: location)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists)

        // Settle at street level
        Thread.sleep(forTimeInterval: 1.5)

        // Pinch in slightly
        map.pinch(withScale: 1.3, velocity: 1.0)
        Thread.sleep(forTimeInterval: 0.5)

        // Pinch out slightly
        map.pinch(withScale: 0.8, velocity: -1.0)
        Thread.sleep(forTimeInterval: 0.5)

        let zoomScreenshot = XCTAttachment(screenshot: app.screenshot())
        zoomScreenshot.name = "Ambient_Viewport_Routes_Zoom_Safety"
        zoomScreenshot.lifetime = .keepAlways
        add(zoomScreenshot)

        XCTAssertEqual(app.state, .runningForeground, "App must remain healthy after ambient routes zoom")
    }

    /// Provider options must be real UI controls, even when legacy OTP preferences exist.
    /// No destination is supplied and this test never presses Find Routes.
    func testIsraelPlannerOptionsReplaceGenericPreferencesInUIKit() throws {
        try launchFixturePlanner(useMapPanel: false)
        assertPlannerCannotSubmit()
        assertGenericPlannerSummariesAreHidden()
        XCTAssertTrue(app.buttons["נגיש לכיסא גלגלים"].waitForExistence(timeout: 5),
                      "The standard wheelchair summary must remain available")

        try openPlannerOptions()
        let leaveNow = timeOption("יציאה כעת")
        XCTAssertTrue(leaveNow.waitForExistence(timeout: 5))
        XCTAssertTrue(leaveNow.isHittable, "The standard departure option must remain reachable")
        XCTAssertTrue(app.descendants(matching: .any)["מסלולים נגישים לכיסאות גלגלים"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["אופטימיזציית מסלול"].exists)
        XCTAssertFalse(app.staticTexts["מרחק הליכה"].exists)

        for suffix in ["sort", "transfers", "walk_minutes", "travel_minutes"] {
            _ = try revealOption(option(suffix))
        }
        for transport in ["bus", "carmelit", "lightRail", "publicTaxi", "rahbalit", "train"] {
            _ = try revealOption(option("transport." + transport))
        }

        let arriveBy = timeOption("הגעה עד")
        try revealOption(arriveBy, towardTop: true).tap()
        XCTAssertTrue(arriveBy.isSelected, "Tapping the standard time row must select Arrive By")
        XCTAssertTrue(app.descendants(matching: .any)["בחר תאריך יציאה"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["בחר שעת יציאה"].firstMatch.exists)
        app.buttons["otp.advanced_options.save"].tap()

        XCTAssertTrue(app.buttons["otp.trip_planner.options"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "הגעה עד"))
            .firstMatch.exists, "Saving the standard time option must still update its summary")
        XCTAssertTrue(app.buttons["נגיש לכיסא גלגלים"].exists)
        assertGenericPlannerSummariesAreHidden()
        assertPlannerCannotSubmit()
        recordPlannerScreenshot("Israel_UIKit_Provider_Options_And_Time")
    }

    /// Exercise the rendered bindings, process recreation, and provider-only reset.
    /// The OBA route/stop data is local fixture data; Find Routes stays disabled.
    func testIsraelPlannerOptionsPersistAndResetInSwiftUIPanel() throws {
        try launchFixturePlanner(useMapPanel: true)
        try openPlannerOptions()
        try revealOption(option("reset")).tap()

        let sort = try revealOption(option("sort"), towardTop: true)
        sort.tap()
        let leastWalking = app.buttons["מינימום הליכה"].firstMatch
        XCTAssertTrue(leastWalking.waitForExistence(timeout: 5))
        leastWalking.tap()
        assertOptionText(option("sort"), contains: "מינימום הליכה")

        let transfers = try revealOption(option("transfers"))
        XCTAssertEqual(transfers.value as? String, "1")
        transfers.tap()
        XCTAssertEqual(transfers.value as? String, "0")

        try decreaseMaximumTime(option("walk_minutes"), from: 120, to: 119)
        try decreaseMaximumTime(option("travel_minutes"), from: 600, to: 599)
        app.buttons["otp.advanced_options.save"].tap()
        assertPlannerCannotSubmit()

        // Recreate the app process: reopening the same sheet alone would only test memory.
        app.terminate()
        try launchFixturePlanner(useMapPanel: true)
        try openPlannerOptions()
        assertOptionText(try revealOption(option("sort")), contains: "מינימום הליכה")
        XCTAssertEqual(try revealOption(option("transfers")).value as? String, "0")
        assertOptionText(try revealOption(option("walk_minutes")), contains: "119")
        assertOptionText(try revealOption(option("travel_minutes")), contains: "599")
        recordPlannerScreenshot("Israel_Provider_Options_Restored")

        try revealOption(option("reset")).tap()
        assertOptionText(try revealOption(option("sort"), towardTop: true), contains: "תדירות וזמן נסיעה")
        XCTAssertEqual(try revealOption(option("transfers")).value as? String, "1")
        assertOptionText(try revealOption(option("walk_minutes")), contains: "120")
        assertOptionText(try revealOption(option("travel_minutes")), contains: "600")
        for transport in ["bus", "carmelit", "lightRail", "publicTaxi", "rahbalit", "train"] {
            XCTAssertEqual(try revealOption(option("transport." + transport)).value as? String, "1")
        }
        app.buttons["otp.advanced_options.save"].tap()
        assertPlannerCannotSubmit()
        assertGenericPlannerSummariesAreHidden()
    }

    // MARK: - Deterministic Route/Stop Acceptance Helpers

    private func activateFixtureSearch(_ search: XCUIElement) throws -> XCUIElement {
        let isHittable = search.isHittable
        if !isHittable {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "Fixture_Search_Entry_NotHittable_AX"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(isHittable, "The fixture search entry must be tappable before opening search")
        search.tap()
        return try XCTUnwrap([
            app.textFields["oba.search_field"], app.searchFields["oba.search_field"]
        ].first(where: { $0.waitForExistence(timeout: 3) }))
    }

    private func launchFixtureRouteTimeline() throws {
        launchApp(useMapPanel: true, location: CLLocation(latitude: 31.790, longitude: 35.210),
                  useRouteFixture: true)
        XCTAssertTrue(try locateAndVerifyMap().exists)
        let search = try XCTUnwrap([
            app.buttons["oba.search_pill"], app.searchFields["oba.search_field"],
            app.searchFields["oba.search_bar"], app.buttons["oba.search_bar"]
        ].first(where: { $0.waitForExistence(timeout: 3) }))
        XCTAssertTrue(search.isEnabled)
        XCTAssertFalse(search.frame.isEmpty)
        XCTAssertTrue(app.frame.contains(search.frame))
        let field = try activateFixtureSearch(search)
        field.tap()
        field.typeText("71\n")
        let stop = app.buttons["oba.israel.timeline.stop.99171"].firstMatch
        if !stop.waitForExistence(timeout: 5) {
            let route = try XCTUnwrap([
                app.buttons.containing(.staticText, identifier: "71").firstMatch,
                app.cells.containing(.staticText, identifier: "71").firstMatch
            ].first(where: { $0.waitForExistence(timeout: 5) }))
            XCTAssertTrue(route.isHittable)
            route.tap()
        }
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "The exact fixture timeline must load")
    }

    private func openFixtureStop(code: String, name: String) throws {
        let stop = app.buttons["oba.israel.timeline.stop." + code].firstMatch
        for _ in 0..<4 {
            if stop.exists && stop.isHittable { break }
            let timeline = app.scrollViews.containing(.button,
                identifier: "oba.israel.timeline.stop.99171").firstMatch
            XCTAssertTrue(timeline.exists, "Scrolling must target the route timeline, not the map")
            if code == "99171" { timeline.swipeDown() } else { timeline.swipeUp() }
        }
        XCTAssertTrue(stop.exists && stop.isHittable, "The requested fixture stop must be tappable")
        stop.tap()
        // Only the real combined identity may satisfy this check. A map pin
        // can also start with the same name and contain the same stop code.
        let identity = NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", name, code)
        let headers = app.staticTexts.matching(identifier: "oba.stop_details.identity").matching(identity)
        let header = headers.firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10), "The selected stop's name AND code must load")
        let headerCount = headers.count
        let headerIsHittable = header.isHittable
        if headerCount != 1 || !headerIsHittable {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "Fixture_Stop_Identity_AX"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertEqual(headerCount, 1, "The selected stop must expose one exact name-and-code identity")
        XCTAssertTrue(headerIsHittable, "The stop identity must be visible in the active details page")
        XCTAssertFalse(stop.isHittable, "The old timeline must no longer be the active interaction surface")
    }

    private func revealFixtureTripStop(name: String, in trip: XCUIElement) throws -> XCUIElement {
        let row = trip.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        // The identifier is also inherited by sibling actions. The caller
        // selects the ScrollView itself, not an arbitrary first matching sibling.
        let list = trip
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            if row.exists && row.isHittable { return row }
            list.swipeUp()
        }
        XCTAssertTrue(row.exists && row.isHittable,
                      "The real TripPage must render the required fixture stop: \(name)")
        return row
    }

    private func recordTransitFixtureScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Provider Options Acceptance Helpers

    private func launchFixturePlanner(useMapPanel: Bool) throws {
        launchApp(
            useMapPanel: useMapPanel,
            location: CLLocation(latitude: 31.790, longitude: 35.210),
            useRouteFixture: true,
            additionalArguments: [
                "-OTPKit.TripOptions.maxWalkingDistance", "402",
                "-OTPKit.TripOptions.routePreference", "transfers",
                "-OTPKit.TripOptions.wheelchairAccessible", "YES"
            ] + (useMapPanel ? ["--israel-ui-planner-options"] : [])
        )
        XCTAssertTrue(try locateAndVerifyMap().exists)
        if useMapPanel {
            // This scenario accepts rendered options and persistence, not Stop -> planner navigation.
            // The app opens its real planner sheet from the same opted-in fixture origin.
            XCTAssertTrue(app.buttons["otp.trip_planner.options"].waitForExistence(timeout: 10))
            let origins = app.buttons
                .containing(.staticText, identifier: "מ-")
                .containing(.staticText, identifier: "מוצא בדיקה")
            let origin = origins.firstMatch
            XCTAssertTrue(origin.exists, "The real origin control must show the fixture stop name")
            XCTAssertEqual(origins.count, 1, "Exactly one From control must identify the fixture origin")
            XCTAssertTrue(origin.isHittable, "The fixture origin must be visible in the active planner")
            assertPlannerCannotSubmit()
            return
        }
        let search = try XCTUnwrap([
            app.buttons["oba.search_pill"], app.searchFields["oba.search_field"],
            app.searchFields["oba.search_bar"], app.buttons["oba.search_bar"]
        ].first(where: { $0.waitForExistence(timeout: 3) }))
        if useMapPanel {
            XCTAssertTrue(search.isEnabled, "The fixture search entry must be enabled")
            XCTAssertFalse(search.frame.isEmpty)
            XCTAssertTrue(app.frame.contains(search.frame), "The search pill must be fully on screen")
        }
        let field = try activateFixtureSearch(search)
        field.tap()
        field.typeText("71\n")

        let stop = app.buttons["oba.israel.timeline.stop.99171"].firstMatch
        let routeStops = app.collectionViews["oba.route_stops_list"]
        let routeDestination = useMapPanel ? stop : routeStops
        if !routeDestination.waitForExistence(timeout: 5) {
            let route = try XCTUnwrap([
                app.buttons.containing(.staticText, identifier: "71").firstMatch,
                app.cells.containing(.staticText, identifier: "71").firstMatch
            ].first(where: { $0.waitForExistence(timeout: 5) }))
            XCTAssertTrue(route.isHittable, "The fixture route result must be tappable")
            route.tap()
        }
        // Each interface must expose its own active route surface before choosing
        // fixture stop 99171. Never retap a map label when the route is already open.
        let stopTarget: XCUIElement
        if useMapPanel {
            stopTarget = stop
        } else {
            XCTAssertTrue(routeStops.waitForExistence(timeout: 10), "The fixture route stop list must load")
            // Scope the tap to the unique list, then verify the actionable cell below.
            XCTAssertEqual(app.collectionViews.matching(identifier: "oba.route_stops_list").count, 1,
                           "Exactly one fixture route stop list must be present")
            stopTarget = routeStops.cells.containing(.staticText, identifier: "מוצא בדיקה").firstMatch
        }
        XCTAssertTrue(stopTarget.waitForExistence(timeout: 10))
        if !useMapPanel {
            XCTAssertEqual(routeStops.cells.containing(.staticText, identifier: "מוצא בדיקה").count, 1,
                           "The fixture origin must identify exactly one cell in the route stop list")
        }
        let stopIsHittable = stopTarget.isHittable
        if !stopIsHittable {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "Fixture_Stop_Target_NotHittable_AX"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(stopIsHittable, "The exact fixture stop must be tappable in the active route surface")
        stopTarget.tap()

        let stopMoreButtons = app.buttons.matching(identifier: "oba.stop_details.more")
            .matching(NSPredicate(format: "label == %@", "עוד"))
        let more: XCUIElement
        if useMapPanel {
            more = stopMoreButtons.firstMatch
        } else {
            let navigationMore = app.navigationBars.buttons["עוד"].firstMatch
            more = navigationMore.waitForExistence(timeout: 3) ? navigationMore : app.buttons["עוד"].firstMatch
        }
        XCTAssertTrue(more.waitForExistence(timeout: 8))
        if useMapPanel {
            XCTAssertEqual(stopMoreButtons.count, 1, "The active stop page must expose one exact More menu")
        }
        let moreIsHittable = more.isHittable
        if !moreIsHittable {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "Fixture_Stop_More_NotHittable_AX"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(moreIsHittable, "The stop page More menu must be tappable before opening its actions")
        more.tap()
        // These stop actions currently retain their English strings in the Hebrew table.
        let fromHere = app.buttons["Directions from Here"].firstMatch
        XCTAssertTrue(fromHere.waitForExistence(timeout: 8))
        fromHere.tap()
        XCTAssertTrue(app.buttons["otp.trip_planner.options"].waitForExistence(timeout: 10))
        assertPlannerCannotSubmit()
    }

    private func openPlannerOptions() throws {
        app.buttons["otp.trip_planner.options"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["otp.advanced_options"].firstMatch
            .waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["otp.advanced_options.save"].exists)
        XCTAssertTrue(app.buttons["otp.advanced_options.cancel"].exists)
    }

    private func timeOption(_ title: String) -> XCUIElement {
        let sheet = app.descendants(matching: .any)["otp.advanced_options"].firstMatch
        // OTPKit's existing OptionRowView is an accessible HStack with a tap
        // gesture, reported as Other with "title: description", not as a Button.
        return sheet.otherElements.matching(
            NSPredicate(format: "label BEGINSWITH %@", title + ":")
        ).firstMatch
    }

    private func option(_ suffix: String) -> XCUIElement {
        let row = app.descendants(matching: .any)["israel.planner.options." + suffix].firstMatch
        if suffix == "transfers" || suffix.hasPrefix("transport.") {
            // SwiftUI exposes the labelled row as a Switch and the actual control
            // as its Switch child. Target the control in either layout direction;
            // the row's midpoint can be empty space outside the switch.
            return row.switches.firstMatch
        }
        return row
    }

    private func revealOption(_ element: XCUIElement, towardTop: Bool = false) throws -> XCUIElement {
        let sheet = app.descendants(matching: .any)["otp.advanced_options"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        for _ in 0..<8 {
            if element.exists && element.isHittable {
                return element
            }
            if towardTop {
                sheet.swipeDown()
            } else {
                sheet.swipeUp()
            }
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "The requested option must be reachable in the actual form")
        return element
    }

    private func decreaseMaximumTime(_ element: XCUIElement, from maximum: Int, to expected: Int) throws {
        let stepper = try revealOption(element)
        assertOptionText(stepper, contains: String(maximum))
        // At the documented maximum only decrement is enabled. This avoids
        // depending on system-language button labels or RTL button positions.
        let enabledButtons = stepper.buttons.allElementsBoundByIndex.filter(\.isEnabled)
        XCTAssertEqual(enabledButtons.count, 1)
        try XCTUnwrap(enabledButtons.first).tap()
        assertOptionText(stepper, contains: String(expected))
    }

    private func assertOptionText(_ element: XCUIElement, contains expected: String) {
        let text = ([element.label, element.value as? String ?? ""]
                    + element.staticTexts.allElementsBoundByIndex.map(\.label)).joined(separator: " ")
        XCTAssertTrue(text.contains(expected), "Expected \(expected) in option accessibility text: \(text)")
    }

    private func assertPlannerCannotSubmit() {
        let findRoutes = app.buttons["otp.trip_planner.find_routes"]
        XCTAssertTrue(findRoutes.waitForExistence(timeout: 5))
        XCTAssertFalse(findRoutes.isEnabled, "The fixture origin must leave destination empty")
    }

    private func assertGenericPlannerSummariesAreHidden() {
        XCTAssertFalse(app.buttons["מינימום החלפות"].exists,
                       "A legacy generic route preference must not masquerade as a MOT option")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "0.25 מיל"))
            .firstMatch.exists, "A legacy meter-distance preference must not appear as a MOT limit")
    }

    private func recordPlannerScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Helpers

    private func launchApp(useMapPanel: Bool, location: CLLocation, useRouteFixture: Bool = false, additionalArguments: [String] = []) {
        XCUIDevice.shared.location = XCUILocation(location: location)

        app.launchArguments = [
            "-AppleLanguages", "(he)",
            "-AppleLocale", "he_IL",
            "-OBACurrentRegionIdentifierUserDefaultsKey", "<integer>972</integer>",
            "-OBAAutomaticallySelectRegionUserDefaultsKey", "<false/>",
            "-OBAUseMapPanelExperience", useMapPanel ? "<true/>" : "<false/>"
        ]
        app.launchArguments += additionalArguments
        app.launchEnvironment["TEST_SUPPRESS_ALERT_BULLETINS"] = "1"
        app.launchEnvironment["ISRAEL_MAP_STRESS_TEST"] = "1"
        app.launchEnvironment["ISRAEL_MAP_TEST_LAT"] = "\(location.coordinate.latitude)"
        app.launchEnvironment["ISRAEL_MAP_TEST_LON"] = "\(location.coordinate.longitude)"
        if useRouteFixture {
            app.launchEnvironment["ISRAEL_UI_ROUTE_FIXTURE"] = "1"
            // These fixtures exercise transit flows, not TipKit onboarding.
            // Pass Apple's documented override to the app as two argv tokens.
            app.launchArguments += ["-com.apple.TipKit.HideAllTips", "1"]
        }

        addUIInterruptionMonitor(withDescription: "Location Permission") { alert in
            for label in ["Allow Once", "Allow While Using App", "Allow While Using the App", "Allow", "OK", "אישור", "אפשר בעת שימוש ביישום", "אפשר פעם אחת"] {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    return true
                }
            }
            return false
        }

        app.launch()
        dismissSystemAlertsIfPresent()
    }

    private func dismissSystemAlertsIfPresent() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 2.0) {
            for label in ["Allow While Using App", "Allow Once", "Allow While Using the App", "Allow", "OK", "אישור", "אפשר בעת שימוש ביישום", "אפשר פעם אחת"] {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    break
                }
            }
        }
    }

    private func locateAndVerifyMap() throws -> XCUIElement {
        if app.state != .runningForeground {
            app.activate()
        }
        dismissSystemAlertsIfPresent()

        let map = app.maps.firstMatch
        if map.waitForExistence(timeout: 15) {
            return map
        }
        let mapById = app.descendants(matching: .any)["oba.map.view"]
        if mapById.waitForExistence(timeout: 10) {
            return mapById
        }
        return map
    }
}
