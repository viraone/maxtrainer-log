import XCTest
@testable import MaxTrainer

@MainActor
final class TrainerEngineTests: XCTestCase {
    private var snapshot: SettingsSnapshot!
    private var clips: URL!
    private var starsBefore: [String]!

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
        clips = TestSupport.temporaryDirectory()
        ClipStorage.directoryOverride = clips
        let s = AppSettings.shared
        s.voiceEnabled = false       // no speech in tests; Max's printed line still updates
        s.recordSets = false         // no camera path
        s.formFeedback = false
        s.uploadClips = false
        s.anthropicKey = ""          // never call Claude in tests
        s.githubToken = ""           // never call GitHub in tests
        starsBefore = MyMoves.shared.names
        MyMoves.shared.clear()
    }

    override func tearDown() {
        MyMoves.shared.clear()
        MyMoves.shared.add(starsBefore)
        ClipStorage.directoryOverride = nil
        snapshot.restore()
        TestSupport.remove(clips)
        super.tearDown()
    }

    private func makeEngine() -> TrainerEngine {
        let engine = TrainerEngine()
        engine.store.clearLocal()
        return engine
    }

    private func done(_ engine: TrainerEngine) {
        engine.store.clearLocal()
    }

    func testPlanFromSpeechSetsUpATimedSet() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")

        XCTAssertEqual(engine.plan?.name, "Planks")
        XCTAssertEqual(engine.plan?.mode, .timed(seconds: 30))
        XCTAssertEqual(engine.plan?.setsRemaining, 1)
        XCTAssertEqual(engine.phase, .ready)
        XCTAssertTrue(engine.maxLine.contains("30 seconds"))
        done(engine)
    }

    func testRepSetLogsTheReportedCount() async {
        let engine = makeEngine()
        await engine.handle("two sets of five push-ups")
        XCTAssertEqual(engine.plan?.name, "Push-Ups")
        XCTAssertEqual(engine.plan?.mode, .reps(target: 5))
        XCTAssertEqual(engine.plan?.setsRemaining, 2)

        await engine.handle("go")
        XCTAssertEqual(engine.phase, .active)

        await engine.handle("I did 7")

        XCTAssertEqual(engine.store.sets.count, 1)
        let set = engine.store.sets[0]
        XCTAssertEqual(set.exercise, "Push-Ups")
        XCTAssertEqual(set.reps, 7)
        XCTAssertEqual(set.setNumber, 1)
        XCTAssertEqual(engine.plan?.setsRemaining, 1)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testDoneWithoutACountAsksThenANumberLogs() async {
        let engine = makeEngine()
        await engine.handle("do banana")      // a move with no target reps, so Max has to ask
        await engine.handle("go")

        await engine.handle("done")
        XCTAssertEqual(engine.store.sets.count, 1, "the set is logged before the count arrives")
        XCTAssertNil(engine.store.sets[0].reps)
        XCTAssertTrue(engine.maxLine.contains("How many reps?"))
        XCTAssertEqual(engine.phase, .ready)

        await engine.handle("12")
        XCTAssertEqual(engine.store.sets.count, 1)
        XCTAssertEqual(engine.store.sets[0].reps, 12)
        done(engine)
    }

    func testTimedSetRunsToTheEndAndLogs() async {
        let engine = makeEngine()
        await engine.handle("planks one second")
        await engine.handle("go")
        XCTAssertEqual(engine.phase, .active)

        let logged = await waitUntil(timeout: 5) { engine.store.sets.count == 1 }

        XCTAssertTrue(logged, "a one-second set should finish on its own")
        XCTAssertEqual(engine.store.sets.first?.exercise, "Planks")
        XCTAssertEqual(engine.store.sets.first?.durationSeconds, 1)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testStopDuringATimedSetLogsNothing() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("go")
        XCTAssertEqual(engine.phase, .active)

        await engine.handle("stop")

        XCTAssertTrue(engine.store.sets.isEmpty)
        XCTAssertEqual(engine.phase, .ready)
        XCTAssertTrue(engine.maxLine.contains("threw that one away"))
        done(engine)
    }

    func testCancelAlsoThrowsTheSetAway() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("go")
        await engine.handle("cancel")

        XCTAssertTrue(engine.store.sets.isEmpty)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testDoneOnATimedSetKeepsEvenAShortSet() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("go")
        await engine.handle("done")

        XCTAssertEqual(engine.store.sets.count, 1)
        XCTAssertGreaterThanOrEqual(engine.store.sets.first?.durationSeconds ?? 0, 1)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testStopRecordingLogsATimedSetInsteadOfThrowingItAway() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("go")
        XCTAssertEqual(engine.phase, .active)

        await engine.handle("stop recording")

        XCTAssertEqual(engine.store.sets.count, 1)
        XCTAssertEqual(engine.store.sets.first?.exercise, "Planks")
        XCTAssertGreaterThanOrEqual(engine.store.sets.first?.durationSeconds ?? 0, 1)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testStopRecordingLogsTargetReps() async {
        let engine = makeEngine()
        await engine.handle("one set of five push-ups")
        await engine.handle("go")
        await engine.handle("stop recording")

        XCTAssertEqual(engine.store.sets.count, 1)
        XCTAssertEqual(engine.store.sets.first?.reps, 5)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testStopRecordingWithoutATargetAsksForRepsAndKeepsTheSet() async {
        let engine = makeEngine()
        await engine.handle("do banana")
        await engine.handle("go")
        await engine.handle("stop recording")

        XCTAssertEqual(engine.store.sets.count, 1, "the set is logged when recording stops")
        XCTAssertNil(engine.store.sets.first?.reps)
        XCTAssertTrue(engine.maxLine.contains("How many reps?"))
        XCTAssertEqual(engine.phase, .ready)

        await engine.handle("12")
        XCTAssertEqual(engine.store.sets.first?.reps, 12)
        XCTAssertEqual(engine.store.sets.first?.summary, "Banana: 12 reps.")
        done(engine)
    }

    func testStartRecordingWithNoMoveStillNeedsAMove() async {
        let engine = makeEngine()
        await engine.handle("ok start recording")

        XCTAssertNil(engine.plan)
        XCTAssertEqual(engine.phase, .idle)
        XCTAssertTrue(engine.store.sets.isEmpty)
        XCTAssertTrue(engine.maxLine.contains("Tell me the move first"))
        done(engine)
    }

    func testStartRecordingWithAPlanStartsTheSet() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("ok start recording")

        XCTAssertEqual(engine.plan?.name, "Planks")
        XCTAssertEqual(engine.phase, .active)

        await engine.handle("cancel")
        done(engine)
    }

    func testRestTimerMovesBackToReady() async {
        let engine = makeEngine()
        await engine.handle("rest one second")
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 1)

        let ready = await waitUntil(timeout: 5) { engine.phase == .ready }
        XCTAssertTrue(ready)
        done(engine)
    }

    func testCircuitNavigation() async {
        let engine = makeEngine()
        await engine.handle("start the ab workout")

        XCTAssertEqual(engine.plan?.name, "Planks")
        XCTAssertEqual(engine.routineIndex, 0)
        XCTAssertEqual(engine.routineSteps.count, 6)

        await engine.handle("next")
        XCTAssertEqual(engine.plan?.name, "Crunches")
        XCTAssertEqual(engine.routineIndex, 1)
        done(engine)
    }

    func testMuscleWorkoutUsesTheLibraryPicks() async {
        let engine = makeEngine()
        await engine.handle("start the chest workout")

        XCTAssertEqual(engine.routineSteps.count, 5)
        XCTAssertEqual(engine.plan?.name, "Barbell Bench Press")
        XCTAssertEqual(engine.plan?.setsRemaining, 3)
        done(engine)
    }

    func testLibraryAndGuideRequests() async {
        let engine = makeEngine()
        await engine.handle("show me chest exercises")
        XCTAssertEqual(engine.showLibrary?.group, "chest")

        await engine.handle("how do i do bicycle crunches")
        XCTAssertEqual(engine.showGuide?.name, "Bicycle Crunches")
        done(engine)
    }

    func testStartMyWorkoutWithNoStarsOpensTheLibrary() async {
        let engine = makeEngine()
        await engine.handle("start my workout")

        XCTAssertNotNil(engine.showLibrary)
        XCTAssertTrue(engine.maxLine.contains("haven't picked any moves"))
        done(engine)
    }

    func testStartMyWorkoutRunsStarredMovesInOrder() async {
        MyMoves.shared.add(["Crunches", "Planks"])
        let engine = makeEngine()
        await engine.handle("start my workout")

        XCTAssertEqual(engine.routineSteps.map(\.name), ["Crunches", "Planks"])
        XCTAssertEqual(engine.plan?.name, "Crunches")
        done(engine)
    }

    func testQuickPickChoosesThreeSets() async {
        let engine = makeEngine()
        await engine.choose("Planks", mode: .timed(seconds: 30))

        XCTAssertEqual(engine.plan?.name, "Planks")
        XCTAssertEqual(engine.plan?.setsRemaining, 3)
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testQuestionWithoutClaudeKeyExplainsItself() async {
        let engine = makeEngine()
        await engine.handle("how much protein do i need")

        XCTAssertTrue(engine.maxLine.contains("without my Claude key"))
        done(engine)
    }

    func testEndSessionWithNothingLogged() async {
        let engine = makeEngine()
        await engine.handle("that's it for today")

        XCTAssertEqual(engine.phase, .idle)
        XCTAssertNil(engine.plan)
        XCTAssertTrue(engine.maxLine.contains("Nothing logged yet"))
        done(engine)
    }

    func testEndSessionSummarisesARealSession() async {
        let engine = makeEngine()
        await engine.handle("one set of push-ups")
        await engine.handle("go")
        await engine.handle("I did 10")
        XCTAssertEqual(engine.store.sets.count, 1)

        await engine.handle("that's it for today")

        XCTAssertEqual(engine.phase, .idle)
        XCTAssertNil(engine.plan)
        XCTAssertTrue(engine.sessionSets.isEmpty)
        XCTAssertTrue(engine.maxLine.contains("Saved on the phone"))
        XCTAssertEqual(engine.store.sets.count, 1)
        done(engine)
    }

    func testAddingSets() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("three more sets")
        XCTAssertEqual(engine.plan?.setsRemaining, 4)
        done(engine)
    }

    func testChangingTheAmountBeforeAGo() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("make it 45 seconds")
        XCTAssertEqual(engine.plan?.mode, .timed(seconds: 45))
        XCTAssertEqual(engine.phase, .ready)
        done(engine)
    }

    func testNumbersAdjustTheReadyPlan() async {
        let engine = makeEngine()
        await engine.handle("planks thirty seconds")
        await engine.handle("45")
        XCTAssertEqual(engine.plan?.mode, .timed(seconds: 45))
        done(engine)
    }
}
