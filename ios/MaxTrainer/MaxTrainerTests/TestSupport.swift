import Foundation
import XCTest
@testable import MaxTrainer

enum TestSupport {
    /// A disposable folder for one test.
    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MaxTrainerTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func remove(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// Saves everything a test may change in the app's settings, including the hidden GitHub base URL used to
/// point the services at a fake server. Tests never use a real token.
struct SettingsSnapshot {
    private let anthropicKey: String
    private let githubToken: String
    private let model: String
    private let repoOwner: String
    private let repoName: String
    private let repoPath: String
    private let repoBranch: String
    private let voiceEnabled: Bool
    private let useFrontCamera: Bool
    private let formFeedback: Bool
    private let recordSets: Bool
    private let voiceIdentifier: String
    private let mediaRepoName: String
    private let uploadClips: Bool
    private let apiBase: String?

    init() {
        let s = AppSettings.shared
        anthropicKey = s.anthropicKey
        githubToken = s.githubToken
        model = s.model
        repoOwner = s.repoOwner
        repoName = s.repoName
        repoPath = s.repoPath
        repoBranch = s.repoBranch
        voiceEnabled = s.voiceEnabled
        useFrontCamera = s.useFrontCamera
        formFeedback = s.formFeedback
        recordSets = s.recordSets
        voiceIdentifier = s.voiceIdentifier
        mediaRepoName = s.mediaRepoName
        uploadClips = s.uploadClips
        apiBase = UserDefaults.standard.string(forKey: "githubAPIBase")
    }

    func restore() {
        let s = AppSettings.shared
        s.anthropicKey = anthropicKey
        s.githubToken = githubToken
        s.model = model
        s.repoOwner = repoOwner
        s.repoName = repoName
        s.repoPath = repoPath
        s.repoBranch = repoBranch
        s.voiceEnabled = voiceEnabled
        s.useFrontCamera = useFrontCamera
        s.formFeedback = formFeedback
        s.recordSets = recordSets
        s.voiceIdentifier = voiceIdentifier
        s.mediaRepoName = mediaRepoName
        s.uploadClips = uploadClips
        if let apiBase {
            UserDefaults.standard.set(apiBase, forKey: "githubAPIBase")
        } else {
            UserDefaults.standard.removeObject(forKey: "githubAPIBase")
        }
    }
}

/// Polls a condition on the main actor, for work the engine finishes in a Task.
@MainActor
func waitUntil(timeout: TimeInterval = 5, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return condition()
}
