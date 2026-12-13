import XCTest
@testable import MaxTrainer

final class ClipStorageTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        super.setUp()
        directory = TestSupport.temporaryDirectory()
        ClipStorage.directoryOverride = directory
    }

    override func tearDown() {
        ClipStorage.directoryOverride = nil
        TestSupport.remove(directory)
        super.tearDown()
    }

    func testRecordingPathsAreUniqueAndInsideTheStore() {
        let a = ClipStorage.newRecordingURL()
        let b = ClipStorage.newRecordingURL()
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a.deletingLastPathComponent().path, directory.path)
        XCTAssertTrue(a.lastPathComponent.hasPrefix("recording-"))
    }

    func testAdoptMovesAndRenamesTheRecording() throws {
        let recording = ClipStorage.newRecordingURL()
        try Data("video".utf8).write(to: recording)
        let name = ClipStorage.adopt(recording, as: "set-1")
        XCTAssertEqual(name, "set-1.mp4")
        XCTAssertFalse(FileManager.default.fileExists(atPath: recording.path))
        XCTAssertTrue(ClipStorage.exists("set-1.mp4"))
    }

    func testAdoptReplacesAnOlderFileWithTheSameName() throws {
        try Data("old".utf8).write(to: ClipStorage.url(for: "set-1.mp4"))
        let recording = ClipStorage.newRecordingURL()
        try Data("new".utf8).write(to: recording)
        XCTAssertEqual(ClipStorage.adopt(recording, as: "set-1"), "set-1.mp4")
        XCTAssertEqual(try Data(contentsOf: ClipStorage.url(for: "set-1.mp4")), Data("new".utf8))
    }

    func testRemoveAndExists() throws {
        let url = ClipStorage.url(for: "x.mp4")
        try Data("x".utf8).write(to: url)
        XCTAssertTrue(ClipStorage.exists("x.mp4"))
        ClipStorage.remove("x.mp4")
        XCTAssertFalse(ClipStorage.exists("x.mp4"))
        ClipStorage.remove("missing.mp4")   // must not throw
    }

    func testPruneOrphansKeepsReferencedAndRecentFiles() throws {
        let fm = FileManager.default
        let old = Date().addingTimeInterval(-7 * 3600)

        let keep = ClipStorage.url(for: "keep.mp4")
        let oldOrphan = ClipStorage.url(for: "orphan-old.mp4")
        let newOrphan = ClipStorage.url(for: "orphan-new.mp4")
        let oldOther = ClipStorage.url(for: "notes.txt")
        for url in [keep, oldOrphan, oldOther] {
            try Data("x".utf8).write(to: url)
            try fm.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        }
        try Data("x".utf8).write(to: newOrphan)

        ClipStorage.pruneOrphans(keeping: ["keep.mp4"])

        XCTAssertTrue(fm.fileExists(atPath: keep.path))
        XCTAssertFalse(fm.fileExists(atPath: oldOrphan.path))
        XCTAssertTrue(fm.fileExists(atPath: newOrphan.path), "a recent orphan may still be in use")
        XCTAssertTrue(fm.fileExists(atPath: oldOther.path), "only .mp4 files are pruned")
    }
}
