import XCTest
import AVFoundation
import CoreVideo
@testable import MaxTrainer

final class ClipWriterTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        super.setUp()
        directory = TestSupport.temporaryDirectory()
    }

    override func tearDown() {
        TestSupport.remove(directory)
        directory = nil
        super.tearDown()
    }

    private static func pixelBuffer(width: Int, height: Int) -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferCGImageCompatibilityKey: true,
                          kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary
        let status = CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
        XCTAssertEqual(status, kCVReturnSuccess)
        let pb = buffer!
        CVPixelBufferLockBaseAddress(pb, [])
        if let base = CVPixelBufferGetBaseAddress(pb) {
            memset(base, 0x80, CVPixelBufferGetDataSize(pb))
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        return pb
    }

    private func finish(_ writer: ClipWriter) async -> URL? {
        await withCheckedContinuation { continuation in
            writer.finish { continuation.resume(returning: $0) }
        }
    }

    private func size(of url: URL) async throws -> CGSize {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        return try await track.load(.naturalSize)
    }

    func testWritesAPortraitClipAtTheDocumentedSize() async throws {
        let url = directory.appendingPathComponent("portrait-\(UUID().uuidString).mp4")
        let writer = try XCTUnwrap(ClipWriter(url: url))

        for i in 0..<20 {
            writer.append(Self.pixelBuffer(width: 720, height: 1280), at: CMTime(value: CMTimeValue(i), timescale: 20))
        }
        XCTAssertGreaterThan(writer.framesWritten, 0)

        let result = await finish(writer)
        XCTAssertEqual(result, url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let duration = try await AVURLAsset(url: url).load(.duration)
        XCTAssertGreaterThan(duration.seconds, 0)
        let clipSize = try await size(of: url)
        XCTAssertEqual(clipSize, CGSize(width: 540, height: 960))
    }

    func testWritesALandscapeClipWhenThePhoneIsOnItsSide() async throws {
        let url = directory.appendingPathComponent("landscape-\(UUID().uuidString).mp4")
        let writer = try XCTUnwrap(ClipWriter(url: url))
        for i in 0..<12 {
            writer.append(Self.pixelBuffer(width: 1280, height: 720), at: CMTime(value: CMTimeValue(i), timescale: 20))
        }
        XCTAssertGreaterThan(writer.framesWritten, 0)

        let result = await finish(writer)
        XCTAssertEqual(result, url)
        let clipSize = try await size(of: url)
        XCTAssertEqual(clipSize, CGSize(width: 960, height: 540))
    }

    func testFramesOfAnotherSizeAreSkipped() async throws {
        let url = directory.appendingPathComponent("mixed-\(UUID().uuidString).mp4")
        let writer = try XCTUnwrap(ClipWriter(url: url))
        writer.append(Self.pixelBuffer(width: 720, height: 1280), at: CMTime(value: 0, timescale: 20))
        let afterFirst = writer.framesWritten
        writer.append(Self.pixelBuffer(width: 1280, height: 720), at: CMTime(value: 1, timescale: 20))
        XCTAssertEqual(writer.framesWritten, afterFirst)
        _ = await finish(writer)
    }

    func testFinishWithNoFramesProducesNoFile() async throws {
        let url = directory.appendingPathComponent("empty-\(UUID().uuidString).mp4")
        let writer = try XCTUnwrap(ClipWriter(url: url))
        let result = await finish(writer)
        XCTAssertNil(result)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testCancelThrowsTheFileAway() throws {
        let url = directory.appendingPathComponent("cancel-\(UUID().uuidString).mp4")
        let writer = try XCTUnwrap(ClipWriter(url: url))
        writer.append(Self.pixelBuffer(width: 720, height: 1280), at: CMTime(value: 0, timescale: 20))
        writer.cancel()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testWriterRemovesAnOlderFileAtTheSamePath() throws {
        let url = directory.appendingPathComponent("reused.mp4")
        try Data("old".utf8).write(to: url)
        _ = ClipWriter(url: url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
