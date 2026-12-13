import XCTest

final class LibraryUITests: XCTestCase {
    func testGroupScreenFiltersStarsAndOpensAGuide() {
        let app = launchApp(["-debugPins", "", "-debugScreen", "library:chest"])
        XCTAssertTrue(waitFor(app.navigationBars["Chest"]))
        XCTAssertTrue(app.buttons["Start the chest workout · 5 moves"].exists)
        XCTAssertTrue(app.navigationBars["Chest"].buttons["Done"].exists, "the group screen needs its own close button")
        XCTAssertTrue(app.buttons["All"].exists)
        attachScreenshot(app, named: "LibraryChest")

        // Equipment filter
        app.buttons["Dumbbell"].tap()
        XCTAssertTrue(waitFor(app.staticTexts["Incline Dumbbell Press"]))
        XCTAssertFalse(app.staticTexts["Barbell Bench Press"].exists)
        app.buttons["All"].tap()
        XCTAssertTrue(waitFor(app.staticTexts["Barbell Bench Press"]))

        // Star, then unstar, to prove the row button works both ways.
        let star = app.buttons["Add Barbell Bench Press to your moves"]
        XCTAssertTrue(waitFor(star))
        star.tap()
        let unstar = app.buttons["Remove Barbell Bench Press from your moves"]
        XCTAssertTrue(waitFor(unstar))
        unstar.tap()
        XCTAssertTrue(waitFor(star))

        // Open the how-to
        app.staticTexts["Barbell Bench Press"].firstMatch.tap()
        XCTAssertTrue(waitFor(app.navigationBars["How to"]))
        XCTAssertTrue(app.staticTexts["SET UP"].exists)
        XCTAssertTrue(app.staticTexts["HOW TO DO IT"].exists)
        XCTAssertTrue(app.staticTexts["MAX'S CUES"].exists)
        XCTAssertTrue(app.staticTexts["COMMON MISTAKES"].exists)
        XCTAssertTrue(app.buttons["Hear it from Max"].exists)
        XCTAssertTrue(app.buttons["Watch a demo"].exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Start · 3 sets'")).firstMatch.exists)
        attachScreenshot(app, named: "ExerciseGuide")
        app.navigationBars["How to"].buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.navigationBars["Chest"]))
        let groupDone = app.navigationBars["Chest"].buttons["Done"]
        XCTAssertTrue(waitFor(groupDone))
        groupDone.tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }

    func testLibraryRootSearchAndBrowseAll() {
        let app = launchApp(["-debugPins", ""])
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
        app.buttons["Browse all exercises"].tap()

        XCTAssertTrue(waitFor(app.navigationBars["Exercises"]))
        XCTAssertTrue(app.staticTexts["Chest"].exists)
        XCTAssertTrue(app.staticTexts["Back"].exists)
        XCTAssertTrue(app.staticTexts["Abs & Core"].exists)
        XCTAssertTrue(app.buttons["Done"].exists)

        let search = app.searchFields.firstMatch
        XCTAssertTrue(waitFor(search))
        search.tap()
        search.typeText("plank")
        XCTAssertTrue(waitFor(app.staticTexts["Planks"]))
        XCTAssertTrue(app.staticTexts["Side Plank"].exists)

        if app.buttons["Close"].waitForExistence(timeout: 2) {
            app.buttons["Close"].tap()
        } else if app.buttons["Cancel"].exists {
            app.buttons["Cancel"].tap()
        }
        XCTAssertTrue(waitFor(app.buttons["Done"]))
        app.buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.buttons["START AB WORKOUT"]))
    }

    func testStartWorkoutButtonStartsTheGroupCircuit() {
        let app = launchApp(["-debugPins", "", "-debugScreen", "library:chest"])
        XCTAssertTrue(waitFor(app.buttons["Start the chest workout · 5 moves"]))
        app.buttons["Start the chest workout · 5 moves"].tap()

        XCTAssertTrue(waitFor(app.buttons["LET'S GO BABY"]))
        XCTAssertTrue(app.staticTexts["Barbell Bench Press"].exists)
        XCTAssertTrue(app.staticTexts["Move 1/5 · Set 1 of 3"].exists)
    }

    func testGroupMenuStarsTheTopPicks() {
        let app = launchApp(["-debugPins", "", "-debugScreen", "library:chest"])
        XCTAssertTrue(waitFor(app.navigationBars["Chest"]))

        app.buttons["More"].tap()
        let starAll = app.buttons["Star the top picks"]
        XCTAssertTrue(waitFor(starAll))
        starAll.tap()

        XCTAssertTrue(waitFor(app.buttons["Remove Barbell Bench Press from your moves"]))

        XCTAssertTrue(app.navigationBars["Chest"].buttons["Done"].exists)
        app.navigationBars["Chest"].buttons["Done"].tap()
        XCTAssertTrue(waitFor(app.staticTexts["YOUR MOVES"]))
        XCTAssertTrue(app.buttons["START MY WORKOUT"].exists)
    }
}
