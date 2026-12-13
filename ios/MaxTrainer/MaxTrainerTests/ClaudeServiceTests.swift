import XCTest
@testable import MaxTrainer

final class ClaudeServiceTests: XCTestCase {
    private var snapshot: SettingsSnapshot!

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
        AppSettings.shared.anthropicKey = ""
    }

    override func tearDown() {
        snapshot.restore()
        snapshot = nil
        super.tearDown()
    }

    func testParseIntentNeedsAKey() async {
        let service = ClaudeService(settings: AppSettings.shared)
        do {
            _ = try await service.parseIntent("hello", context: "")
            XCTFail("expected noKey")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No Claude API key set")
        }
    }

    func testFormFeedbackNeedsAKey() async {
        let set = WorkoutSet(exercise: "Planks", reps: nil, durationSeconds: 30, setNumber: 1,
                             timestamp: "2026-10-24T19:57:30Z")
        do {
            _ = try await ClaudeService(settings: AppSettings.shared).formFeedback(frame: Data([0xFF]), set: set)
            XCTFail("expected noKey")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No Claude API key set")
        }
    }

    func testSessionSummaryNeedsAKey() async {
        do {
            _ = try await ClaudeService(settings: AppSettings.shared).sessionSummary([])
            XCTFail("expected noKey")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No Claude API key set")
        }
    }

    func testIntentSchemaCoversEveryActionTheAppCanApply() {
        let props = ClaudeService.intentSchema["properties"] as? [String: Any]
        let action = props?["action"] as? [String: Any]
        let values = Set(action?["enum"] as? [String] ?? [])
        XCTAssertEqual(values, Set(["plan", "go", "done", "more_sets", "stop", "rest", "end_session",
                                    "set_time", "start_routine", "next", "explain", "browse",
                                    "start_workout", "chat", "unknown"]))
    }

    func testTrainerPersonaIsPlainSpokenText() {
        let persona = ClaudeService.trainerPersona
        XCTAssertTrue(persona.contains("Max"))
        XCTAssertTrue(persona.contains("spoken aloud"))
        XCTAssertFalse(persona.contains("markdown") == false)
    }
}
