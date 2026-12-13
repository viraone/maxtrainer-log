import XCTest
@testable import MaxTrainer

final class IntentParserTests: XCTestCase {

    // MARK: - Normalisation

    func testNormalizeLowercasesAndStripsPunctuation() {
        XCTAssertEqual(IntentParser.normalize("Let's do Planks!"), "lets do planks")
        XCTAssertEqual(IntentParser.normalize("I’m ready"), "im ready")
        XCTAssertEqual(IntentParser.normalize("push-ups"), "push ups")
        XCTAssertEqual(IntentParser.normalize("  three   sets  "), "three sets")
        XCTAssertEqual(IntentParser.normalize(""), "")
    }

    func testNumberWordsAndPairs() {
        XCTAssertEqual(IntentParser.number("twenty"), 20)
        XCTAssertEqual(IntentParser.number("12"), 12)
        XCTAssertEqual(IntentParser.number("hundred"), 100)
        XCTAssertNil(IntentParser.number("banana"))
        XCTAssertEqual(IntentParser.numberAt(["forty", "five", "seconds"], 0)?.0, 45)
        XCTAssertEqual(IntentParser.numberAt(["one", "hundred"], 0)?.0, 100)
    }

    func testAmounts() {
        XCTAssertEqual(IntentParser.seconds(in: ["thirty", "seconds"]), 30)
        XCTAssertEqual(IntentParser.seconds(in: ["two", "minutes"]), 120)
        XCTAssertEqual(IntentParser.seconds(in: ["a", "minute"]), 60)
        XCTAssertEqual(IntentParser.seconds(in: ["a", "minute", "and", "a", "half"]), 90)
        XCTAssertEqual(IntentParser.seconds(in: ["half", "a", "minute"]), 30)
        XCTAssertEqual(IntentParser.seconds(in: ["ninety", "seconds"]), 90)
        XCTAssertNil(IntentParser.seconds(in: ["planks"]))

        XCTAssertEqual(IntentParser.reps(in: ["ten", "reps"]), 10)
        XCTAssertEqual(IntentParser.reps(in: ["twelve", "push", "ups"]), 12)
        XCTAssertEqual(IntentParser.reps(in: ["three", "sets", "of", "ten", "push", "ups"]), 10)
        XCTAssertNil(IntentParser.reps(in: ["planks"]))

        XCTAssertEqual(IntentParser.sets(in: ["three", "sets"]), 3)
        XCTAssertEqual(IntentParser.sets(in: ["four", "rounds"]), 4)
        XCTAssertNil(IntentParser.sets(in: ["three", "reps"]))
    }

    func testExerciseName() {
        XCTAssertEqual(IntentParser.exerciseName(["three", "sets", "of", "ten", "push", "ups"]), "Push-Ups")
        XCTAssertEqual(IntentParser.exerciseName(["plank"]), "Planks")
        XCTAssertEqual(IntentParser.exerciseName(["squat"]), "Squats")
        XCTAssertNil(IntentParser.exerciseName(["three", "sets", "of", "ten"]))
    }

    // MARK: - Fast path

    func testFastPathGo() {
        for phrase in ["let's go baby", "let’s go baby", "go", "ready", "I'm ready",
                       "start recording", "ok start recording", "start recording me", "record me",
                       "here we go", "let's do this"] {
            XCTAssertEqual(IntentParser.fastPath(phrase), .go, phrase)
        }
    }

    func testFastPathStop() {
        for phrase in ["stop", "cancel", "stop stop", "cancel recording"] {
            XCTAssertEqual(IntentParser.fastPath(phrase), .stop, phrase)
        }
    }

    func testFastPathDone() {
        for phrase in ["done", "I'm done", "finished", "all done", "that's it", "complete"] {
            XCTAssertEqual(IntentParser.fastPath(phrase), .done(reps: nil), phrase)
        }
    }

    func testFastPathIgnoresNormalCommands() {
        XCTAssertNil(IntentParser.fastPath("let's do planks"))
        XCTAssertNil(IntentParser.fastPath("how do i do planks"))
        XCTAssertNil(IntentParser.fastPath("show me chest exercises"))
    }

    // MARK: - Plans

    func testPlans() {
        XCTAssertEqual(IntentParser.parse("let's do planks"),
                       .plan(exercise: "Planks", reps: nil, seconds: nil, sets: nil))
        XCTAssertEqual(IntentParser.parse("planks, thirty seconds"),
                       .plan(exercise: "Planks", reps: nil, seconds: 30, sets: nil))
        XCTAssertEqual(IntentParser.parse("three sets of ten push-ups"),
                       .plan(exercise: "Push-Ups", reps: 10, seconds: nil, sets: 3))
        XCTAssertEqual(IntentParser.parse("do 3 sets of 10 squats"),
                       .plan(exercise: "Squats", reps: 10, seconds: nil, sets: 3))
        XCTAssertEqual(IntentParser.parse("two minutes"),
                       .plan(exercise: nil, reps: nil, seconds: 120, sets: nil))
        XCTAssertEqual(IntentParser.parse("a minute and a half"),
                       .plan(exercise: nil, reps: nil, seconds: 90, sets: nil))
        XCTAssertEqual(IntentParser.parse("five sets of squats"),
                       .plan(exercise: "Squats", reps: nil, seconds: nil, sets: 5))
        XCTAssertEqual(IntentParser.parse("let's do incline dumbbell press"),
                       .plan(exercise: "Incline Dumbbell Press", reps: nil, seconds: nil, sets: nil))
    }

    func testStrictIdleNeedsARealMoveName() {
        XCTAssertEqual(IntentParser.parse("planks", strictIdle: true),
                       .plan(exercise: "Planks", reps: nil, seconds: nil, sets: nil))
        XCTAssertEqual(IntentParser.parse("uh", strictIdle: true), .unknown)
        XCTAssertEqual(IntentParser.parse("banana", strictIdle: true), .unknown)
        XCTAssertEqual(IntentParser.parse("banana"), .plan(exercise: "Banana", reps: nil, seconds: nil, sets: nil))
    }

    // MARK: - Session control

    func testSessionControl() {
        XCTAssertEqual(IntentParser.parse("ready"), .go)
        XCTAssertEqual(IntentParser.parse("stop"), .stop)
        XCTAssertEqual(IntentParser.parse("three more sets"), .moreSets(3))
        XCTAssertEqual(IntentParser.parse("one more"), .moreSets(1))
        XCTAssertEqual(IntentParser.parse("I did 8"), .done(reps: 8))
        XCTAssertEqual(IntentParser.parse("I got 12"), .done(reps: 12))
        XCTAssertEqual(IntentParser.parse("rest a minute"), .rest(seconds: 60))
        XCTAssertEqual(IntentParser.parse("make it 45 seconds"), .setTime(seconds: 45))
        XCTAssertEqual(IntentParser.parse("that's it for today"), .endSession)
        XCTAssertEqual(IntentParser.parse("next"), .next)
        XCTAssertEqual(IntentParser.parse("skip this one"), .next)
        XCTAssertEqual(IntentParser.parse("20"), .number(20))
    }

    // MARK: - Library and workouts

    func testBrowse() {
        XCTAssertEqual(IntentParser.parse("show me chest exercises"), .browse("chest"))
        XCTAssertEqual(IntentParser.parse("chest"), .browse("chest"))
        XCTAssertEqual(IntentParser.parse("pecs"), .browse("chest"))
        XCTAssertEqual(IntentParser.parse("biceps"), .browse("biceps"))
        XCTAssertEqual(IntentParser.parse("legs"), .browse("legs"))
        XCTAssertEqual(IntentParser.parse("browse"), .browse(nil))
        XCTAssertEqual(IntentParser.parse("exercise library"), .browse(nil))
        XCTAssertEqual(IntentParser.parse("chest exercises"), .browse("chest"))
    }

    func testWorkouts() {
        XCTAssertEqual(IntentParser.parse("start the ab workout"), .startRoutine)
        XCTAssertEqual(IntentParser.parse("abs"), .startRoutine)
        XCTAssertEqual(IntentParser.parse("six pack"), .startRoutine)
        XCTAssertEqual(IntentParser.parse("start the chest workout"), .startGroup("chest"))
        XCTAssertEqual(IntentParser.parse("back day"), .startGroup("back"))
        XCTAssertEqual(IntentParser.parse("let's do legs"), .startGroup("legs"))
        XCTAssertEqual(IntentParser.parse("train arms"), .startGroup("arms"))
        XCTAssertEqual(IntentParser.parse("start my workout"), .startMine)
    }

    func testExplain() {
        XCTAssertEqual(IntentParser.parse("how do i do bicycle crunches"), .explain("bicycle crunches"))
        XCTAssertEqual(IntentParser.parse("what's a dead bug"), .explain("dead bug"))
        XCTAssertEqual(IntentParser.parse("explain this one"), .explain(nil))
        XCTAssertEqual(IntentParser.parse("how do i do this"), .explain(nil))
    }

    // MARK: - Questions

    func testQuestions() {
        XCTAssertEqual(IntentParser.parse("what should i eat"), .question("what should i eat"))
        XCTAssertEqual(IntentParser.parse("how much protein do i need"), .question("how much protein do i need"))
        XCTAssertEqual(IntentParser.parse("can you hear me"), .question("can you hear me"))
        XCTAssertEqual(IntentParser.parse("do i need to rest"), .question("do i need to rest"))
    }

    // MARK: - Casual commands and negated commands

    func testCasualCommandsStillCount() {
        XCTAssertEqual(IntentParser.fastPath("ok Max I'm done"), .done(reps: nil))
        XCTAssertEqual(IntentParser.parse("ok Max I'm done"), .done(reps: nil))
        XCTAssertEqual(IntentParser.fastPath("alright let's go"), .go)
        XCTAssertEqual(IntentParser.parse("alright let's go"), .go)
        XCTAssertEqual(IntentParser.fastPath("okay let's go baby"), .go)
        XCTAssertEqual(IntentParser.fastPath("please stop"), .stop)
        XCTAssertEqual(IntentParser.fastPath("stop please"), .stop)
        XCTAssertEqual(IntentParser.fastPath("I'm done with the set"), .done(reps: nil))
        XCTAssertEqual(IntentParser.fastPath("okay done with this set"), .done(reps: nil))
        XCTAssertEqual(IntentParser.fastPath("I finished"), .done(reps: nil))
        XCTAssertEqual(IntentParser.fastPath("alright I'm ready"), .go)
    }

    func testNegatedOrHedgedCommandsDoNotTrigger() {
        let rejected = ["not done", "I'm not done", "almost done", "I'm almost done",
                        "don't stop", "I don't want to stop", "I need to go",
                        "I'm going to go", "I almost said done", "not yet done",
                        "I need to stop", "I'm not ready", "I'm getting ready",
                        "don't stop recording", "I'm almost done with the set"]
        for phrase in rejected {
            XCTAssertNil(IntentParser.fastPath(phrase), "fast path fired on “\(phrase)”")
        }
        for phrase in ["not done", "I'm not done", "almost done", "I'm almost done",
                       "don't stop", "I need to go", "I'm going to go", "not yet done",
                       "I'm getting ready", "don't stop recording",
                       "I'm almost done with the set"] {
            XCTAssertEqual(IntentParser.parse(phrase), .unknown, "full parse acted on “\(phrase)”")
        }
    }

    func testRecordingCommands() {
        XCTAssertEqual(IntentParser.fastPath("ok start recording"), .go)
        XCTAssertEqual(IntentParser.parse("ok start recording"), .go)
        XCTAssertEqual(IntentParser.fastPath("start recording"), .go)
        XCTAssertEqual(IntentParser.fastPath("start recording me"), .go)
        XCTAssertEqual(IntentParser.fastPath("okay record me"), .go)

        for phrase in ["stop recording", "ok stop recording", "stop the recording", "stop the video",
                       "stop the set", "stop the workout", "end the set", "stop the timer",
                       "hold on", "pause", "wait"] {
            XCTAssertEqual(IntentParser.fastPath(phrase), .stopRecording, phrase)
            XCTAssertEqual(IntentParser.parse(phrase), .stopRecording, phrase)
        }

        for phrase in ["stop", "ok stop", "cancel", "cancel recording", "cancel the set", "cancel it"] {
            XCTAssertEqual(IntentParser.fastPath(phrase), .stop, phrase)
            XCTAssertEqual(IntentParser.parse(phrase), .stop, phrase)
        }
    }
}
