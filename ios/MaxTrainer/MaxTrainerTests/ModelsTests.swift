import XCTest
@testable import MaxTrainer

final class ModelsTests: XCTestCase {

    func testSpokenDuration() {
        XCTAssertEqual(WorkoutSet.spokenDuration(0), "0 seconds")
        XCTAssertEqual(WorkoutSet.spokenDuration(1), "1 second")
        XCTAssertEqual(WorkoutSet.spokenDuration(30), "30 seconds")
        XCTAssertEqual(WorkoutSet.spokenDuration(60), "one minute")
        XCTAssertEqual(WorkoutSet.spokenDuration(90), "1 minute 30 seconds")
        XCTAssertEqual(WorkoutSet.spokenDuration(120), "2 minutes")
        XCTAssertEqual(WorkoutSet.spokenDuration(125), "2 minutes 5 seconds")
    }

    func testAmountLabel() {
        var set = WorkoutSet(exercise: "Planks", reps: nil, durationSeconds: 30, setNumber: 1, timestamp: "2026-10-24T19:57:30Z")
        XCTAssertEqual(set.amountLabel, "30 seconds")
        set.durationSeconds = nil
        set.reps = 12
        XCTAssertEqual(set.amountLabel, "12 reps")
        set.reps = nil
        XCTAssertEqual(set.amountLabel, "1 set")
    }

    func testRemoteJSONShape() {
        var set = WorkoutSet(exercise: "Barbell Bench Press", reps: 10, durationSeconds: nil,
                             setNumber: 2, timestamp: "2026-10-24T19:57:30Z")
        set.summary = "Strong set."
        set.cues = ["Elbows tucked"]
        set.improvements = ["Slow the descent"]
        let json = set.remoteJSON
        XCTAssertEqual(json["exercise"] as? String, "Barbell Bench Press")
        XCTAssertEqual(json["reps"] as? Int, 10)
        XCTAssertEqual(json["set_number"] as? Int, 2)
        XCTAssertEqual(json["summary"] as? String, "Strong set.")
        XCTAssertEqual(json["cues"] as? [String], ["Elbows tucked"])
        XCTAssertEqual(json["improvements"] as? [String], ["Slow the descent"])
        XCTAssertNil(json["duration_seconds"])
        XCTAssertNil(json["video"])
        XCTAssertNil(json["id"], "local bookkeeping must not be written to the dashboard file")
        XCTAssertNil(json["synced"])
    }

    func testRemoteJSONIncludesOptionalFields() {
        let video = ClipInfo(path: "videos/2026/10/24/x.mp4", bytes: 42, repo: "owner/media")
        var set = WorkoutSet(exercise: "Planks", reps: nil, durationSeconds: 30, setNumber: 1,
                             timestamp: "2026-10-24T19:57:30Z")
        set.video = video
        let json = set.remoteJSON
        XCTAssertEqual(json["duration_seconds"] as? Int, 30)
        let v = json["video"] as? [String: Any]
        XCTAssertEqual(v?["path"] as? String, video.path)
        XCTAssertEqual(v?["bytes"] as? Int, 42)
        XCTAssertEqual(v?["repo"] as? String, "owner/media")
    }

    func testCodableRoundTrip() throws {
        var set = WorkoutSet(exercise: "Planks", reps: nil, durationSeconds: 30, setNumber: 1,
                             timestamp: "2026-10-24T19:57:30Z")
        set.summary = "Held it."
        set.cues = ["Brace"]
        set.improvements = ["Hips down"]
        set.video = ClipInfo(path: "videos/x.mp4", bytes: 12, repo: "o/m")
        set.clipFile = "clip.mp4"
        let data = try JSONEncoder().encode([set])
        let decoded = try JSONDecoder().decode([WorkoutSet].self, from: data)
        XCTAssertEqual(decoded, [set])
    }

    func testExercisePlanLabels() {
        let timed = ExercisePlan(name: "Planks", mode: .timed(seconds: 30), setsRemaining: 3)
        XCTAssertEqual(timed.spoken, "30 seconds of Planks")
        XCTAssertEqual(timed.shortLabel, "30s")

        let reps = ExercisePlan(name: "Push-Ups", mode: .reps(target: 12), setsRemaining: 2)
        XCTAssertEqual(reps.spoken, "12 Push-Ups")
        XCTAssertEqual(reps.shortLabel, "12 reps")

        let freestyle = ExercisePlan(name: "Freestyle", mode: .open, setsRemaining: 1)
        XCTAssertEqual(freestyle.spoken, "Freestyle")
        XCTAssertEqual(freestyle.shortLabel, "recording")

        let openReps = ExercisePlan(name: "Burpees", mode: .reps(target: nil), setsRemaining: 1)
        XCTAssertEqual(openReps.spoken, "Burpees")
        XCTAssertEqual(openReps.shortLabel, "reps")
    }

    func testAbsProgram() {
        XCTAssertEqual(AbsProgram.steps.count, 6)
        XCTAssertEqual(AbsProgram.quickPicks.count, 10)
        XCTAssertEqual(AbsProgram.steps.map(\.name).first, "Planks")
        XCTAssertTrue(AbsProgram.steps.allSatisfy { $0.setsRemaining == 3 })
    }

    func testISOTimestampIsInternetDateTime() {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        XCTAssertNotNil(f.date(from: WorkoutSet.isoNow()))
    }

    func testClipInfoJSON() {
        let info = ClipInfo(path: "p", bytes: 7, repo: "o/r")
        XCTAssertEqual(info.json["path"] as? String, "p")
        XCTAssertEqual(info.json["bytes"] as? Int, 7)
        XCTAssertEqual(info.json["repo"] as? String, "o/r")
    }
}
