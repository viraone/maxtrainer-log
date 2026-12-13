import XCTest

final class HomeUITests: XCTestCase {
    func testHomeShowsTheAbFocusAndEveryControl() {
        let app = launchApp(["-debugPins", ""])
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]), "home did not load")
        XCTAssertTrue(app.staticTexts["MaxTrainer"].exists)
        XCTAssertTrue(app.staticTexts["SIX-PACK FOCUS"].exists)
        XCTAssertTrue(app.buttons["Planks · 30s"].exists)
        XCTAssertTrue(app.buttons["Crunches · 20"].exists)
        XCTAssertTrue(app.buttons["Browse all exercises"].exists)
        XCTAssertTrue(app.buttons["Check camera framing"].exists)
        XCTAssertTrue(app.buttons["Keyboard"].exists)
        XCTAssertTrue(app.buttons["gearshape.fill"].exists)
        XCTAssertTrue(app.buttons["list.bullet.rectangle"].exists)
        XCTAssertTrue(app.staticTexts["Sets stay on this phone"].exists)
        attachScreenshot(app, named: "Home")
    }

    func testQuickPickOpensTheGuide() {
        let app = launchApp(["-debugPins", ""])
        XCTAssertTrue(waitFor(app.buttons["Planks · 30s"]))
        app.buttons["Planks · 30s"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["How to"]))
        XCTAssertTrue(app.staticTexts["Planks"].exists)
        XCTAssertTrue(app.buttons["Hear it from Max"].exists)
        attachScreenshot(app, named: "GuideFromHome")
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }

    func testStarredMovesReplaceTheDefaultFocus() {
        let app = launchApp(["-debugPins", "Planks"])
        XCTAssertTrue(waitFor(app.staticTexts["YOUR MOVES"]))
        XCTAssertTrue(app.buttons["START MY WORKOUT"].exists)
        XCTAssertTrue(app.buttons["Planks · 30s"].exists)

        app.buttons["START MY WORKOUT"].tap()

        XCTAssertTrue(waitFor(app.buttons["LET'S GO BABY"]))
        XCTAssertTrue(app.staticTexts["Planks"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Set 1 of 3'")).firstMatch.exists)
    }

    func testSettingsAndLogOpenFromTheTopBar() {
        let app = launchApp(["-debugPins", ""])

        app.buttons["gearshape.fill"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["Settings"]))
        XCTAssertTrue(app.staticTexts["Claude"].exists)
        XCTAssertTrue(app.staticTexts["Dashboard (GitHub)"].exists)
        attachScreenshot(app, named: "Settings")
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))

        app.buttons["list.bullet.rectangle"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["Workout log"]))
        XCTAssertTrue(app.buttons["Done"].exists)
        attachScreenshot(app, named: "WorkoutLog")
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }

    func testCameraButtonOnTheSimulatorSettlesSafely() {
        let app = launchApp(["-debugPins", ""])
        XCTAssertTrue(waitFor(app.buttons["Check camera framing"]))
        app.buttons["Check camera framing"].tap()
        app.tap()   // lets the system-permission monitor run if a prompt appears

        let unavailable = app.staticTexts["Camera unavailable"]
        let off = app.staticTexts["Camera is off"]
        let settled = waitFor(unavailable, timeout: 10) || waitFor(off, timeout: 10)
        XCTAssertTrue(settled, "the camera button left no camera state on screen")
    }

    func testTokenBannerOpensSettings() {
        let app = launchApp(["-debugPins", ""])
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sets stay on this phone'")).firstMatch
        XCTAssertTrue(waitFor(banner))
        banner.tap()
        XCTAssertTrue(waitFor(app.navigationBars["Settings"]))
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }
}
