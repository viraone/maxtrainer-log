import XCTest

final class SettingsUITests: XCTestCase {
    func testEverySettingsControlAndTheVoicePicker() {
        let app = launchApp(["-debugPins", "", "-debugScreen", "settings"])
        XCTAssertTrue(waitFor(app.navigationBars["Settings"]))
        XCTAssertTrue(waitFor(app.buttons["Done"]))

        XCTAssertTrue(app.textFields["Model"].exists)
        XCTAssertTrue(app.secureTextFields["sk-ant-…"].exists)
        XCTAssertTrue(app.secureTextFields["github_pat_…"].exists)
        XCTAssertTrue(app.textFields["Owner"].exists)
        XCTAssertTrue(app.textFields["Repository"].exists)
        XCTAssertTrue(app.textFields["File path"].exists)
        XCTAssertTrue(app.textFields["Branch"].exists)
        XCTAssertTrue(app.textFields["Private video repository"].exists)

        XCTAssertTrue(waitFor(app.switches["Form feedback from the camera"]))

        // The lower controls need a scroll on this screen size.
        app.swipeUp()
        XCTAssertTrue(waitFor(app.switches["Front camera"]))
        XCTAssertTrue(app.switches["Max talks"].exists)
        XCTAssertTrue(app.switches["Record each set to Photos"].exists)
        XCTAssertTrue(app.switches["Upload each set's video to GitHub"].exists)
        XCTAssertTrue(app.staticTexts["Voice & camera"].exists)
        attachScreenshot(app, named: "SettingsLower")

        let voiceLink = app.buttons.matching(NSPredicate(format: "label CONTAINS \"Max's voice\"")).firstMatch
        XCTAssertTrue(waitFor(voiceLink))
        voiceLink.tap()
        XCTAssertTrue(waitFor(app.navigationBars["Max's voice"]))
        XCTAssertTrue(waitFor(app.staticTexts["Automatic"]))
        attachScreenshot(app, named: "VoicePicker")

        app.navigationBars["Max's voice"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitFor(app.navigationBars["Settings"]))

        // Exercise a toggle and put it back (front camera has no side effects without a camera).
        let front = app.switches["Front camera"]
        XCTAssertTrue(waitFor(front))
        XCTAssertTrue(front.isHittable)
        let before = front.value as? String
        let expectedAfterTap = before == "1" ? "0" : "1"

        // The switch control sits at the trailing edge of the row; tap it directly.
        let control = front.switches.firstMatch
        (control.exists ? control : front).tap()
        let toggled = expectation(for: NSPredicate(format: "value == %@", expectedAfterTap), evaluatedWith: front)
        wait(for: [toggled], timeout: 5)

        (control.exists ? control : front).tap()
        let restored = expectation(for: NSPredicate(format: "value == %@", before ?? ""), evaluatedWith: front)
        wait(for: [restored], timeout: 5)

        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }
}
