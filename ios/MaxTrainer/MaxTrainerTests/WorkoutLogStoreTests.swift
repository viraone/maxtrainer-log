import XCTest
@testable import MaxTrainer

final class WorkoutLogStoreTests: XCTestCase {
    private var snapshot: SettingsSnapshot!
    private var temp: URL!
    private var clips: URL!
    private var server: FakeGitHubServer?

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
        temp = TestSupport.temporaryDirectory()
        clips = TestSupport.temporaryDirectory()
        ClipStorage.directoryOverride = clips
        let s = AppSettings.shared
        s.anthropicKey = ""
        s.githubToken = "test-token"
        s.repoOwner = "test-owner"
        s.repoName = "test-repo"
        s.repoPath = "data/workouts.json"
        s.repoBranch = "main"
        s.mediaRepoName = "test-media"
        s.uploadClips = true
    }

    override func tearDown() {
        server?.stop()
        server = nil
        ClipStorage.directoryOverride = nil
        snapshot.restore()
        TestSupport.remove(temp)
        TestSupport.remove(clips)
        super.tearDown()
    }

    // MARK: - Helpers

    private func start(_ handler: @escaping (FakeGitHubServer.Request) -> FakeGitHubServer.Response) throws -> FakeGitHubServer {
        let server = try FakeGitHubServer(handler: handler)
        try server.start()
        UserDefaults.standard.set(server.baseURL, forKey: "githubAPIBase")
        self.server = server
        return server
    }

    private static func base64(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        let raw = data.base64EncodedString()
        var out = ""
        var i = raw.startIndex
        while i < raw.endIndex {
            let end = raw.index(i, offsetBy: 60, limitedBy: raw.endIndex) ?? raw.endIndex
            out += raw[i..<end] + "\n"
            i = end
        }
        return out
    }

    private func remoteFile(_ workouts: [[String: Any]]) -> [String: Any] {
        ["sha": "sha-1", "content": Self.base64(["workouts": workouts]), "encoding": "base64"]
    }

    private func putJSON(_ request: FakeGitHubServer.Request) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any]
    }

    private func putWorkouts(_ request: FakeGitHubServer.Request) -> [[String: Any]]? {
        guard let body = putJSON(request), let content = body["content"] as? String,
              let data = Data(base64Encoded: content),
              let written = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return written["workouts"] as? [[String: Any]]
    }

    private func sampleSet(exercise: String = "Planks",
                           timestamp: String = "2026-10-24T19:57:30Z") -> WorkoutSet {
        WorkoutSet(exercise: exercise, reps: nil, durationSeconds: 30, setNumber: 1, timestamp: timestamp)
    }

    // MARK: - Local storage

    @MainActor
    func testAppendPersistsAndReloads() {
        let store = WorkoutLogStore(directory: temp)
        var set = sampleSet()
        set.summary = "Held it."
        store.append(set)

        let reloaded = WorkoutLogStore(directory: temp)
        XCTAssertEqual(reloaded.sets, [set])
        XCTAssertEqual(reloaded.pending.count, 1)
    }

    @MainActor
    func testUpdateMergesAndNeverLosesAVideo() {
        let store = WorkoutLogStore(directory: temp)
        var original = sampleSet()
        original.video = ClipInfo(path: "videos/x.mp4", bytes: 12, repo: "o/m")
        original.clipFile = "x.mp4"
        store.append(original)

        var edited = original
        edited.video = nil
        edited.clipFile = nil
        edited.summary = "Better cue."
        store.update(edited)

        XCTAssertEqual(store.sets.count, 1)
        XCTAssertEqual(store.sets[0].summary, "Better cue.")
        XCTAssertEqual(store.sets[0].video, original.video)
        XCTAssertEqual(store.sets[0].clipFile, "x.mp4")
    }

    @MainActor
    func testUpdateUnknownSetIsIgnored() {
        let store = WorkoutLogStore(directory: temp)
        store.update(sampleSet())
        XCTAssertTrue(store.sets.isEmpty)
    }

    @MainActor
    func testClearLocalRemovesSetsAndClips() throws {
        let store = WorkoutLogStore(directory: temp)
        var set = sampleSet()
        set.clipFile = "clip.mp4"
        store.append(set)
        try Data("x".utf8).write(to: ClipStorage.url(for: "clip.mp4"))

        store.clearLocal()

        XCTAssertTrue(store.sets.isEmpty)
        XCTAssertFalse(ClipStorage.exists("clip.mp4"))
    }

    @MainActor
    func testAttachLocalClip() throws {
        let store = WorkoutLogStore(directory: temp)
        let set = sampleSet()
        store.append(set)
        try Data("video".utf8).write(to: ClipStorage.url(for: "clip.mp4"))

        store.attachLocalClip(setID: set.id, fileName: "clip.mp4")

        XCTAssertEqual(store.sets[0].clipFile, "clip.mp4")
        XCTAssertEqual(store.pendingClips.count, 1)
        XCTAssertTrue(ClipStorage.exists("clip.mp4"))
    }

    @MainActor
    func testAttachLocalClipToAMissingSetDeletesTheFile() throws {
        let store = WorkoutLogStore(directory: temp)
        try Data("video".utf8).write(to: ClipStorage.url(for: "orphan.mp4"))

        store.attachLocalClip(setID: "missing", fileName: "orphan.mp4")

        XCTAssertFalse(ClipStorage.exists("orphan.mp4"))
    }

    @MainActor
    func testPendingClipsAreTrimmedToFortyOldestFirst() throws {
        let store = WorkoutLogStore(directory: temp)
        for i in 0..<45 {
            var set = sampleSet(exercise: "Move \(i)", timestamp: "2026-10-24T19:5\(i % 10):30Z")
            set.clipFile = "clip-\(i).mp4"
            store.append(set)
            try Data([0]).write(to: ClipStorage.url(for: "clip-\(i).mp4"))
        }
        let last = sampleSet(exercise: "Last")
        store.append(last)
        try Data([0]).write(to: ClipStorage.url(for: "last.mp4"))

        store.attachLocalClip(setID: last.id, fileName: "last.mp4")

        XCTAssertEqual(store.pendingClips.count, 40)
        for i in 0..<6 {
            XCTAssertNil(store.sets[i].clipFile, "oldest clip \(i) should be dropped")
            XCTAssertFalse(ClipStorage.exists("clip-\(i).mp4"))
        }
        for i in 6..<45 {
            XCTAssertEqual(store.sets[i].clipFile, "clip-\(i).mp4")
        }
        XCTAssertEqual(store.sets.last?.clipFile, "last.mp4")
    }

    // MARK: - Commit messages

    @MainActor
    func testCommitMessages() {
        var one = sampleSet()
        var two = sampleSet(exercise: "Squats", timestamp: "2026-10-24T20:00:00Z")
        two.reps = 10
        two.durationSeconds = nil
        one.setNumber = 2

        XCTAssertEqual(WorkoutLogStore.commitMessage(added: [one], updated: []),
                       "Log set: Planks — 30 seconds")
        XCTAssertEqual(WorkoutLogStore.commitMessage(added: [two, one], updated: []),
                       "Log 2 sets: Planks, Squats")
        XCTAssertEqual(WorkoutLogStore.commitMessage(added: [], updated: [one]),
                       "Add video: Planks set 2")
        XCTAssertEqual(WorkoutLogStore.commitMessage(added: [], updated: [one, two]),
                       "Add video to 2 sets")
    }

    @MainActor
    func testMixedCommitMessageGrammar() {
        var added = sampleSet()
        var updated = sampleSet(exercise: "Squats", timestamp: "2026-10-24T20:00:00Z")
        added.setNumber = 1
        updated.setNumber = 2
        XCTAssertEqual(WorkoutLogStore.commitMessage(added: [added], updated: [updated]),
                       "Log 1 set, update 1")
    }

    // MARK: - GitHub sync against a fake server

    @MainActor
    func testSyncAddsANewSet() async throws {
        let server = try start { request in
            if request.method == "GET" {
                return .json(["sha": "sha-1", "content": Self.base64(["workouts": []]), "encoding": "base64"])
            }
            return .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        store.append(sampleSet())

        let ok = await store.sync()

        XCTAssertTrue(ok)
        XCTAssertTrue(store.sets[0].synced)
        XCTAssertEqual(server.requests.map(\.method), ["GET", "PUT"])

        let put = try XCTUnwrap(server.requests.last)
        let body = try XCTUnwrap(putJSON(put))
        XCTAssertEqual(body["message"] as? String, "Log set: Planks — 30 seconds")
        XCTAssertEqual(body["branch"] as? String, "main")
        XCTAssertEqual(body["sha"] as? String, "sha-1")

        let list = try XCTUnwrap(putWorkouts(put))
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0]["exercise"] as? String, "Planks")
        XCTAssertEqual(list[0]["duration_seconds"] as? Int, 30)
        XCTAssertEqual(list[0]["set_number"] as? Int, 1)
        XCTAssertNil(list[0]["id"])
        XCTAssertNil(list[0]["synced"])
    }

    @MainActor
    func testSyncMergesAVideoIntoAnExistingEntry() async throws {
        let timestamp = "2026-10-24T19:57:30Z"
        let existing: [String: Any] = ["exercise": "Planks", "timestamp": timestamp,
                                       "duration_seconds": 30, "set_number": 1,
                                       "summary": "", "cues": ["Brace"], "improvements": []]
        let server = try start { request in
            if request.method == "GET" {
                return .json(self.remoteFile([existing]))
            }
            return .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        var set = sampleSet(timestamp: timestamp)
        set.video = ClipInfo(path: "videos/2026/10/24/x.mp4", bytes: 99, repo: "test-owner/test-media")
        store.append(set)

        let ok = await store.sync()

        XCTAssertTrue(ok)
        let list = try XCTUnwrap(putWorkouts(try XCTUnwrap(server.requests.last)))
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0]["cues"] as? [String], ["Brace"], "existing feedback must be kept")
        let video = list[0]["video"] as? [String: Any]
        XCTAssertEqual(video?["path"] as? String, "videos/2026/10/24/x.mp4")
        let body = try XCTUnwrap(putJSON(try XCTUnwrap(server.requests.last)))
        XCTAssertEqual(body["message"] as? String, "Add video: Planks set 1")
    }

    @MainActor
    func testSyncUpdatesARepCountOnAnExistingEntry() async throws {
        let timestamp = "2026-10-24T19:57:30Z"
        let existing: [String: Any] = ["exercise": "Banana", "timestamp": timestamp,
                                       "summary": "Banana: set recorded.",
                                       "cues": [], "improvements": []]
        let server = try start { request in
            request.method == "GET" ? .json(self.remoteFile([existing])) : .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        let set = WorkoutSet(exercise: "Banana", reps: 12, durationSeconds: nil,
                             setNumber: 1, timestamp: timestamp)
        store.append(set)

        let ok = await store.sync()

        XCTAssertTrue(ok)
        let list = try XCTUnwrap(putWorkouts(try XCTUnwrap(server.requests.last)))
        XCTAssertEqual(list.first?["reps"] as? Int, 12, "the rep count added after the stop must reach GitHub")
        XCTAssertEqual(list.first?["set_number"] as? Int, 1)
        let body = try XCTUnwrap(putJSON(try XCTUnwrap(server.requests.last)))
        XCTAssertEqual(body["message"] as? String, "Update 1 set")
    }

    @MainActor
    func testSyncCreatesTheFileWhenItDoesNotExist() async throws {
        let server = try start { request in
            request.method == "GET" ? .init(status: 404, body: Data()) : .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        store.append(sampleSet())

        let ok = await store.sync()
        XCTAssertTrue(ok)
        let body = try XCTUnwrap(putJSON(try XCTUnwrap(server.requests.last)))
        XCTAssertNil(body["sha"])
    }

    @MainActor
    func testSyncKeepsTheSetWhenGitHubFails() async throws {
        _ = try start { request in
            if request.method == "GET" {
                return .json(["sha": "sha-1", "content": Self.base64(["workouts": []]), "encoding": "base64"])
            }
            return .json(["message": "boom"], status: 500)
        }
        let store = WorkoutLogStore(directory: temp)
        store.append(sampleSet())

        let ok = await store.sync()

        XCTAssertFalse(ok)
        XCTAssertFalse(store.sets[0].synced)
        XCTAssertEqual(store.lastSyncError, "GitHub HTTP 500: boom")
    }

    @MainActor
    func testSyncDoesNothingWithoutAToken() async {
        AppSettings.shared.githubToken = ""
        let store = WorkoutLogStore(directory: temp)
        store.append(sampleSet())
        let ok = await store.sync()
        XCTAssertFalse(ok)
        XCTAssertFalse(store.sets[0].synced)
    }

    @MainActor
    func testEmptyStoreSyncsTrivially() async throws {
        _ = try start { _ in .json([:]) }
        let store = WorkoutLogStore(directory: temp)
        let ok = await store.sync()
        XCTAssertTrue(ok)
        XCTAssertTrue(server?.requests.isEmpty ?? true)
    }

    // MARK: - Clip upload against the fake media repo

    @MainActor
    func testFlushUploadsAClipThenPushesTheLog() async throws {
        let server = try start { request in
            if request.method == "GET" {
                return .json(["sha": "sha-1", "content": Self.base64(["workouts": []]), "encoding": "base64"])
            }
            return .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        var set = sampleSet()
        store.append(set)
        let clip = Data(repeating: 0xAB, count: 64)
        try clip.write(to: ClipStorage.url(for: "clip.mp4"))
        store.attachLocalClip(setID: set.id, fileName: "clip.mp4")

        await store.flush()

        let updated = try XCTUnwrap(store.sets.first)
        let expectedPath = MediaService.path(for: updated)
        XCTAssertEqual(updated.video?.path, expectedPath)
        XCTAssertEqual(updated.video?.bytes, 64)
        XCTAssertEqual(updated.video?.repo, "test-owner/test-media")
        XCTAssertNil(updated.clipFile)
        XCTAssertFalse(ClipStorage.exists("clip.mp4"))

        let mediaPut = try XCTUnwrap(server.requests.first {
            $0.method == "PUT" && $0.path.contains("/repos/test-owner/test-media/contents/videos/")
        })
        let mediaBody = try XCTUnwrap(putJSON(mediaPut))
        XCTAssertEqual((mediaBody["message"] as? String)?.hasPrefix("Add clip "), true)
        XCTAssertEqual(Data(base64Encoded: try XCTUnwrap(mediaBody["content"] as? String)), clip)

        let logPut = try XCTUnwrap(server.requests.last)
        let list = try XCTUnwrap(putWorkouts(logPut))
        let video = list.first?["video"] as? [String: Any]
        XCTAssertEqual(video?["path"] as? String, expectedPath)
    }

    @MainActor
    func testAClipUploadFailureKeepsTheClipAndIsReported() async throws {
        _ = try start { request in
            if request.method == "PUT" && request.path.contains("/test-media/contents/") {
                return .json(["message": "nope"], status: 401)
            }
            if request.method == "GET" {
                return .json(["sha": "sha-1", "content": Self.base64(["workouts": []]), "encoding": "base64"])
            }
            return .json([:])
        }
        let store = WorkoutLogStore(directory: temp)
        let set = sampleSet()
        store.append(set)
        try Data([1, 2, 3]).write(to: ClipStorage.url(for: "clip.mp4"))
        store.attachLocalClip(setID: set.id, fileName: "clip.mp4")

        await store.flush()

        XCTAssertEqual(store.pendingClips.count, 1)
        XCTAssertEqual(store.sets.first?.clipFile, "clip.mp4")
        XCTAssertTrue(store.lastClipError?.contains("can't write") == true)
        XCTAssertNotNil(store.lastClipAttempt)
        XCTAssertTrue(ClipStorage.exists("clip.mp4"))
    }
}
