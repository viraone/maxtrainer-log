import XCTest
@testable import MaxTrainer

@MainActor
final class MyMovesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "MaxTrainerTests.MyMoves.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testToggleStarsAndUnstars() {
        let moves = MyMoves(defaults: defaults)
        XCTAssertTrue(moves.names.isEmpty)
        moves.toggle("Planks")
        moves.toggle("Crunches")
        XCTAssertEqual(moves.names, ["Planks", "Crunches"])
        XCTAssertTrue(moves.contains("Planks"))
        moves.toggle("Planks")
        XCTAssertEqual(moves.names, ["Crunches"])
        XCTAssertFalse(moves.contains("Planks"))
    }

    func testLimitIsTwelveAndRaisesANotice() {
        let moves = MyMoves(defaults: defaults)
        for i in 1...MyMoves.limit { moves.toggle("Move \(i)") }
        XCTAssertTrue(moves.isFull)
        XCTAssertEqual(moves.names.count, 12)
        moves.toggle("One too many")
        XCTAssertEqual(moves.names.count, 12)
        XCTAssertTrue(moves.fullNotice)
        XCTAssertFalse(moves.contains("One too many"))
    }

    func testAddSkipsDuplicatesAndRespectsTheLimit() {
        let moves = MyMoves(defaults: defaults)
        XCTAssertEqual(moves.add(["Planks", "Crunches", "Planks"]), 2)
        XCTAssertEqual(moves.names, ["Planks", "Crunches"])
        XCTAssertFalse(moves.fullNotice)

        for i in 1...MyMoves.limit { moves.toggle("Extra \(i)") }
        let added = moves.add(["Overflow"])
        XCTAssertEqual(added, 0)
        XCTAssertTrue(moves.fullNotice)
    }

    func testPersistence() {
        let moves = MyMoves(defaults: defaults)
        moves.add(["Planks", "Side Plank"])
        let reloaded = MyMoves(defaults: defaults)
        XCTAssertEqual(reloaded.names, ["Planks", "Side Plank"])
    }

    func testClear() {
        let moves = MyMoves(defaults: defaults)
        moves.add(["Planks", "Crunches"])
        moves.clear()
        XCTAssertTrue(moves.names.isEmpty)
        XCTAssertEqual(MyMoves(defaults: defaults).names, [])
    }

    func testGuidesFollowTheStarredOrderAndSkipUnknownNames() {
        let moves = MyMoves(defaults: defaults)
        moves.add(["Crunches", "Not A Real Move", "Planks"])
        XCTAssertEqual(moves.guides.map(\.name), ["Crunches", "Planks"])
    }
}
