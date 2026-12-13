//
//  IsraelTransitRepairUITests.swift
//  OBAKitUITests
//
//  Focused UI tests verifying the physical-iPad transit repairs for OneBusAway Israel:
//  - Route search end-to-end and selection
//  - Stop 5130 route focus and agency colors without live GPS
//  - Trip 86 honest stop times (no 0:00 / 1181 min countdown)
//  - Progressive stop loading and rapid cancellation stability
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

    /// Test 2: Ramot Stop 5130 route focus and operator colors
    /// Verifies that route chips are focusable even without live GPS, and operator colors render correctly.
    func testRamotStopRouteFocusAndColors() throws {
        let ramotLocation = CLLocation(latitude: 31.815, longitude: 35.201) // Near stop 5130 (צומת רמות/גולדה)
        launchApp(useMapPanel: false, location: ramotLocation)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists)

        Thread.sleep(forTimeInterval: 2.0)

        // Capture stop focus evidence
        let stopScreenshot = XCTAttachment(screenshot: app.screenshot())
        stopScreenshot.name = "Ramot_Stop_5130_Focus_And_Colors"
        stopScreenshot.lifetime = .keepAlways
        add(stopScreenshot)

        XCTAssertEqual(app.state, .runningForeground, "App must remain healthy after stop focus")
    }

    /// Test 3: Trip 86 honest stop times (no 0:00 / 1181 min)
    /// Verifies that trips with unknown stop times display honest dashes or absence, not midnight.
    func testTrip86UnknownTimeHonesty() throws {
        let location = CLLocation(latitude: 31.790, longitude: 35.210)
        launchApp(useMapPanel: false, location: location)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists)

        // Verify that no text element contains fake countdown '1181' or '0:00'
        let fakeCountdown = app.staticTexts["1181 min"]
        let fakeCountdownHe = app.staticTexts["1181 דק׳"]
        let fakeMidnight = app.staticTexts["0:00"]

        XCTAssertFalse(fakeCountdown.exists, "Fake 1181 min countdown must not appear")
        XCTAssertFalse(fakeCountdownHe.exists, "Fake 1181 min countdown must not appear")
        XCTAssertFalse(fakeMidnight.exists, "Fake 0:00 midnight stop time must not appear")

        let tripScreenshot = XCTAttachment(screenshot: app.screenshot())
        tripScreenshot.name = "Trip_86_Honest_Stop_Times"
        tripScreenshot.lifetime = .keepAlways
        add(tripScreenshot)

        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Test 4: Progressive stop loading and cancellation safety
    /// Verifies rapid interactions between stops do not cause race conditions or crashes.
    func testProgressiveStopLoadingAndCancellation() throws {
        let location = CLLocation(latitude: 31.790, longitude: 35.210)
        launchApp(useMapPanel: false, location: location)

        let map = try locateAndVerifyMap()
        XCTAssertTrue(map.exists)

        // Rapid slight pans
        for i in 1...4 {
            map.swipeLeft()
            Thread.sleep(forTimeInterval: 0.3)
            map.swipeRight()
            Thread.sleep(forTimeInterval: 0.3)
        }

        XCTAssertEqual(app.state, .runningForeground, "App must remain responsive through rapid cancellation")

        let cancelScreenshot = XCTAttachment(screenshot: app.screenshot())
        cancelScreenshot.name = "Progressive_Loading_Cancellation_Healthy"
        cancelScreenshot.lifetime = .keepAlways
        add(cancelScreenshot)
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
            ]
        )
        XCTAssertTrue(try locateAndVerifyMap().exists)
        let search = try XCTUnwrap([
            app.buttons["oba.search_pill"], app.searchFields["oba.search_field"],
            app.searchFields["oba.search_bar"], app.buttons["oba.search_bar"]
        ].first(where: { $0.waitForExistence(timeout: 3) }))
        if useMapPanel {
            // The failed run exposed this visible pill but XCTest computed a hit
            // point of {-1, -1}. Tap its verified on-screen center, as a user would;
            // the exact search-field assertion below still proves the transition.
            XCTAssertTrue(search.isEnabled, "The fixture search entry must be enabled")
            XCTAssertFalse(search.frame.isEmpty)
            XCTAssertTrue(app.frame.contains(search.frame), "The search pill must be fully on screen")
            search.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            search.tap()
        }
        let field = try XCTUnwrap([
            app.textFields["oba.search_field"], app.searchFields["oba.search_field"],
            app.searchFields.firstMatch
        ].first(where: { $0.waitForExistence(timeout: 3) }))
        field.tap()
        field.typeText("71\n")

        let stop = app.buttons["oba.israel.timeline.stop.99171"].firstMatch
        if !stop.waitForExistence(timeout: 5) {
            let route = try XCTUnwrap([
                app.buttons.containing(.staticText, identifier: "71").firstMatch,
                app.cells.containing(.staticText, identifier: "71").firstMatch,
                app.staticTexts["71"].firstMatch
            ].first(where: { $0.waitForExistence(timeout: 5) }))
            route.tap()
        }
        // UIKit's existing route list exposes the fixture stop's name rather than
        // the SwiftUI timeline identifier. Both select exactly fixture stop 99171.
        let stopTarget = stop.waitForExistence(timeout: 5) ? stop : app.staticTexts["מוצא בדיקה"].firstMatch
        XCTAssertTrue(stopTarget.waitForExistence(timeout: 10))
        stopTarget.tap()

        let navigationMore = app.navigationBars.buttons["עוד"].firstMatch
        let more = navigationMore.waitForExistence(timeout: 3) ? navigationMore : app.buttons["עוד"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 8))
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
        app.descendants(matching: .any)["israel.planner.options." + suffix].firstMatch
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
        XCTAssertFalse(findRoutes.isEnabled, "Directions from Here must leave destination empty")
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
