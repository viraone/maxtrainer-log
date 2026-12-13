import XCTest
@testable import MaxTrainer

final class ExerciseLibraryTests: XCTestCase {
    private let library = ExerciseLibrary.shared

    func testBundledLibraryLoads() {
        XCTAssertEqual(library.all.count, 277, "exercises.json should carry 277 moves")
    }

    func testEveryMoveHasCompleteGuideText() {
        for guide in library.all {
            XCTAssertFalse(guide.name.isEmpty, "empty name")
            XCTAssertFalse(guide.group.isEmpty, "\(guide.name): empty group")
            XCTAssertTrue(Muscles.real.contains { $0.id == guide.group },
                          "\(guide.name): unknown group \(guide.group)")
            XCTAssertFalse(guide.muscles.isEmpty, "\(guide.name): empty muscles")
            XCTAssertFalse(guide.setup.isEmpty, "\(guide.name): empty setup")
            XCTAssertFalse(guide.steps.isEmpty, "\(guide.name): empty steps")
            XCTAssertFalse(guide.cues.isEmpty, "\(guide.name): empty cues")
            XCTAssertFalse(guide.mistakes.isEmpty, "\(guide.name): empty mistakes")
            XCTAssertEqual(guide.cues.count, 3, "\(guide.name): expected 3 cues")
            XCTAssertEqual(guide.mistakes.count, 3, "\(guide.name): expected 3 mistakes")
            XCTAssertTrue((3...4).contains(guide.steps.count), "\(guide.name): \(guide.steps.count) steps")
            XCTAssertFalse(guide.equipment.isEmpty, "\(guide.name): empty equipment")
            switch guide.defaultMode {
            case .timed(let s): XCTAssertGreaterThan(s, 0, "\(guide.name): bad timed amount")
            case .reps(let r): XCTAssertGreaterThan(r ?? 0, 0, "\(guide.name): bad reps amount")
            case .open: XCTFail("\(guide.name): library guides should not be open-ended")
            }
        }
    }

    func testNamesAndNicknamesAreUnique() {
        var seen: [String: String] = [:]
        var collisions: [String] = []
        for guide in library.all {
            for text in [guide.name] + guide.aliases {
                let key = ExerciseLibrary.key(text)
                XCTAssertFalse(key.isEmpty, "\(guide.name): a name/alias normalises to nothing")
                if let other = seen[key], other != guide.name {
                    collisions.append("\(key): \(other) / \(guide.name)")
                } else {
                    seen[key] = guide.name
                }
            }
        }
        XCTAssertTrue(collisions.isEmpty, "duplicate names or nicknames: \(collisions)")
    }

    func testEveryGroupHasTopPicks() {
        for group in Muscles.real {
            XCTAssertFalse(library.featured(in: group.id).isEmpty,
                           "\(group.id) has no featured moves")
            XCTAssertEqual(library.count(in: group.id),
                           library.all.filter { $0.group == group.id }.count,
                           "\(group.id) count mismatch")
        }
        XCTAssertEqual(library.featured(in: "legs", limit: 5).count, 5)
        XCTAssertEqual(library.featured(in: "arms", limit: 5).count, 5)
    }

    func testGroupOrderingPutsFeaturedFirstThenAlphabetical() {
        let chest = library.exercises(in: "chest")
        XCTAssertEqual(chest.count, 30)
        guard let firstOther = chest.firstIndex(where: { !$0.featured }) else { return XCTFail("all featured?") }
        XCTAssertTrue(chest[..<firstOther].allSatisfy(\.featured))
        XCTAssertTrue(chest[firstOther...].allSatisfy { !$0.featured })
        XCTAssertEqual(chest[firstOther...].map(\.name), chest[firstOther...].map(\.name).sorted())
    }

    func testVirtualGroupWorkoutMixesMembers() {
        let picks = library.featured(in: "legs", limit: 5)
        let groups = picks.map(\.group)
        XCTAssertTrue(groups.contains("quads"))
        XCTAssertTrue(groups.contains("hamstrings"))
        XCTAssertTrue(groups.contains("glutes"))
        XCTAssertTrue(groups.contains("calves"))
    }

    func testWorkoutIsFiveMovesOfThreeSets() {
        for group in ["chest", "back", "abs", "legs", "arms"] {
            let plans = library.workout(for: group)
            XCTAssertEqual(plans.count, 5, "\(group): expected five moves")
            XCTAssertTrue(plans.allSatisfy { $0.setsRemaining == 3 }, "\(group): expected three sets each")
        }
    }

    // MARK: - Finding by name

    func testStem() {
        XCTAssertEqual(ExerciseLibrary.stem("planks"), "plank")
        XCTAssertEqual(ExerciseLibrary.stem("presses"), "press")
        XCTAssertEqual(ExerciseLibrary.stem("raises"), "rais")
        XCTAssertEqual(ExerciseLibrary.stem("calves"), "calf")
        XCTAssertEqual(ExerciseLibrary.stem("abs"), "ab")
        XCTAssertEqual(ExerciseLibrary.stem("body"), "body")
    }

    func testExactNameAndNickname() {
        XCTAssertEqual(library.exact("Planks")?.name, "Planks")
        XCTAssertEqual(library.exact("plank")?.name, "Planks")
        XCTAssertEqual(library.exact("bench press")?.name, "Barbell Bench Press")
        XCTAssertEqual(library.exact("bb bench")?.name, "Barbell Bench Press")
        XCTAssertEqual(library.exact("incline db press")?.name, "Incline Dumbbell Press")
        XCTAssertNil(library.exact("not a move"))
    }

    func testFindForgivesExtraWords() {
        XCTAssertEqual(library.find("how do i do the incline dumbbell press")?.name, "Incline Dumbbell Press")
        XCTAssertEqual(library.find("a side plank")?.name, "Side Plank")
        XCTAssertNil(library.find("not a move"))
    }

    // MARK: - Search

    func testSearch() {
        XCTAssertTrue(library.search("incl db").contains { $0.name == "Incline Dumbbell Press" })
        XCTAssertTrue(library.search("chest cable").allSatisfy { $0.group == "chest" })
        XCTAssertFalse(library.search("calf").isEmpty)
        XCTAssertTrue(library.search("zzzzzz").isEmpty)
        XCTAssertTrue(library.search("").isEmpty)
        XCTAssertLessThanOrEqual(library.search("a", limit: 5).count, 5)
    }

    func testSearchPrefersNameOverNicknameOverOtherText() {
        let results = library.search("bench press")
        XCTAssertEqual(results.first?.name, "Barbell Bench Press")
        XCTAssertTrue(results.allSatisfy { $0.name.lowercased().contains("bench") || $0.aliases.contains { a in a.contains("bench") } })
    }

    // MARK: - Muscles

    func testMuscleLookup() {
        XCTAssertEqual(Muscles.named(in: ["chest"] )?.id, "chest")
        XCTAssertEqual(Muscles.named(in: ["pecs"])?.id, "chest")
        XCTAssertEqual(Muscles.named(in: ["calves"])?.id, "calves")
        XCTAssertEqual(Muscles.named(in: ["legs"])?.id, "legs")
        XCTAssertEqual(Muscles.named(in: ["arms"])?.id, "arms")
        XCTAssertNil(Muscles.named(in: ["banana"]))
        XCTAssertEqual(Muscles.members(of: "legs"), ["quads", "hamstrings", "glutes", "calves"])
        XCTAssertEqual(Muscles.members(of: "chest"), ["chest"])
        XCTAssertEqual(Muscles.title("legs"), "Legs")
    }

    func testGuidePresentationHelpers() {
        let planks = library.exact("Planks")!
        XCTAssertTrue(planks.spoken.hasPrefix("Planks."))
        XCTAssertTrue(planks.spoken.contains("Key cue:"))
        XCTAssertEqual(planks.demoURL.host, "www.youtube.com")
        XCTAssertTrue(planks.demoURL.query?.contains("Planks") == true)
        XCTAssertEqual(planks.equipmentTitle, "Bodyweight")
        XCTAssertEqual(planks.plan().setsRemaining, 3)
        XCTAssertEqual(planks.defaultLabel, "30 seconds")
        XCTAssertEqual(planks.pillLabel, "Planks · 30s")
    }

    func testEquipmentTitlesAndOrder() {
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("bodyweight"), "Bodyweight")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("dumbbell"), "Dumbbell")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("barbell"), "Barbell")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("cable"), "Cable")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("machine"), "Machine")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("kettlebell"), "Kettlebell")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("band"), "Band")
        XCTAssertEqual(ExerciseLibrary.equipmentTitle("weird"), "Other")
        XCTAssertEqual(ExerciseLibrary.equipmentOrder.first, "bodyweight")
    }
}
