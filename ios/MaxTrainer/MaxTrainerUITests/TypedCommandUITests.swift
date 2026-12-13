import XCTest

final class TypedCommandUITests: XCTestCase {
    private func type(_ text: String, in app: XCUIApplication) {
        let field = app.textFields["Type a command…"]
        XCTAssertTrue(waitFor(field), "typing field is not visible")
        field.tap()
        field.typeText(text + "\n")
    }

    func testTypedCommandsDriveTheWholeTrainer() {
        let app = launchApp(["-debugPins", ""])
        app.buttons["Keyboard"].tap()

        // Circuit
        type("start the ab workout", in: app)
        XCTAssertTrue(waitFor(app.staticTexts["Planks"]))
        XCTAssertTrue(waitFor(app.staticTexts["Move 1/6 · Set 1 of 3"]))
        XCTAssertTrue(app.buttons["LET'S GO BABY"].exists)
        attachScreenshot(app, named: "CircuitPlan")

        type("next", in: app)
        XCTAssertTrue(waitFor(app.staticTexts["Move 2/6 · Set 1 of 3"]))
        XCTAssertTrue(app.staticTexts["Crunches"].exists)

        // How-to through the typed command
        type("how do i do bicycle crunches", in: app)
        XCTAssertTrue(waitFor(app.navigationBars["How to"]))
        XCTAssertTrue(app.staticTexts["Bicycle Crunches"].exists)
        app.buttons["Done"].tap()

        // Library through the typed command
        type("show me chest exercises", in: app)
        XCTAssertTrue(waitFor(app.navigationBars["Chest"]))
        XCTAssertTrue(waitFor(app.navigationBars["Chest"].buttons["Done"]))
        app.navigationBars["Chest"].buttons["Done"].tap()

        // Plan, go, and a negated sentence must not stop the set; a real stop phrase must.
        type("planks thirty seconds", in: app)
        XCTAssertTrue(waitFor(app.staticTexts["30s"]))
        type("I need to go", in: app)
        XCTAssertTrue(app.buttons["LET'S GO BABY"].exists, "“I need to go” must not start the set")
        type("let's go", in: app)
        XCTAssertTrue(waitFor(app.buttons["STOP"]))
        type("I'm almost done", in: app)
        XCTAssertTrue(app.buttons["STOP"].exists, "“I'm almost done” must not stop the set")
        type("stop recording", in: app)
        XCTAssertTrue(waitFor(app.buttons["LET'S GO BABY"]))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Logged'")).firstMatch.exists)
    }

    func testStartRecordingWithNoMoveLogsFreestyle() {
        let app = launchApp(["-debugPins", ""])
        app.buttons["Keyboard"].tap()

        type("ok start recording", in: app)
        XCTAssertTrue(waitFor(app.staticTexts["Freestyle"]))
        XCTAssertTrue(app.staticTexts["recording"].exists)
        XCTAssertTrue(waitFor(app.buttons["STOP RECORDING"]))

        type("stop recording", in: app)
        XCTAssertTrue(waitFor(app.buttons["LET'S GO BABY"]))

        app.buttons["list.bullet.rectangle"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["Workout log"]))
        XCTAssertTrue(waitFor(app.staticTexts["Freestyle"]))
        app.buttons["Done"].tap()
    }

    func testATypedSetLandsInTheLog() {
        let app = launchApp(["-debugPins", ""])
        app.buttons["Keyboard"].tap()

        type("do banana", in: app)
        type("go", in: app)
        XCTAssertTrue(waitFor(app.buttons["DONE"]))
        type("I did 6", in: app)
        XCTAssertTrue(waitFor(app.buttons["LET'S GO BABY"]))

        app.buttons["list.bullet.rectangle"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["Workout log"]))
        XCTAssertTrue(waitFor(app.staticTexts["Banana"]))
        XCTAssertTrue(app.staticTexts["6 reps"].exists)
        attachScreenshot(app, named: "LogWithSet")
        app.buttons["Done"].tap()
    }
}
