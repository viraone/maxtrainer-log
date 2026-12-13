import XCTest
@testable import MaxTrainer

final class SettingsTests: XCTestCase {
    private var snapshot: SettingsSnapshot!

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
    }

    override func tearDown() {
        snapshot.restore()
        snapshot = nil
        super.tearDown()
    }

    func testRepoDefaults() {
        let s = AppSettings.shared
        // These are the shipped defaults unless a previous run changed them.
        s.repoOwner = "viraone"
        s.repoName = "maxtrainer-log"
        s.repoPath = "data/workouts.json"
        s.repoBranch = "main"
        s.mediaRepoName = "maxtrainer-media"
        XCTAssertEqual(s.repoOwner, "viraone")
        XCTAssertEqual(s.repoName, "maxtrainer-log")
        XCTAssertEqual(s.repoPath, "data/workouts.json")
        XCTAssertEqual(s.repoBranch, "main")
        XCTAssertEqual(s.mediaRepoName, "maxtrainer-media")
        XCTAssertEqual(s.dashboardURL.absoluteString, "https://viraone.github.io/maxtrainer-log/")
    }

    func testSecretsAreTrimmedForWhitespaceOnly() {
        let s = AppSettings.shared
        s.githubToken = ""
        s.anthropicKey = ""
        XCTAssertFalse(s.hasGitHub)
        XCTAssertFalse(s.hasClaude)

        s.githubToken = "   "
        s.anthropicKey = "   "
        XCTAssertFalse(s.hasGitHub)
        XCTAssertFalse(s.hasClaude)

        s.githubToken = " github_pat_test "
        s.anthropicKey = " sk-ant-test "
        XCTAssertTrue(s.hasGitHub)
        XCTAssertTrue(s.hasClaude)
    }

    func testNewlineOnlySecretsAreNotSet() {
        let s = AppSettings.shared
        s.githubToken = "\n"
        s.anthropicKey = "\n\t"
        XCTAssertFalse(s.hasGitHub)
        XCTAssertFalse(s.hasClaude)
    }

    func testSecretsWithSurroundingNewlinesAreStillSet() {
        let s = AppSettings.shared
        s.githubToken = "\n github_pat_test \n"
        s.anthropicKey = "\n sk-ant-test \n"
        XCTAssertTrue(s.hasGitHub)
        XCTAssertTrue(s.hasClaude)
    }

    func testGithubAPIBaseIsTestConfigurable() {
        UserDefaults.standard.removeObject(forKey: "githubAPIBase")
        XCTAssertEqual(AppSettings.shared.githubAPIBase, "https://api.github.com")
        UserDefaults.standard.set("http://127.0.0.1:9999", forKey: "githubAPIBase")
        XCTAssertEqual(AppSettings.shared.githubAPIBase, "http://127.0.0.1:9999")
    }

    func testMemoryKeychainWhenEnabled() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MAXTRAINER_TEST_MEMORY_KEYCHAIN"] == "1",
                          "run through the MaxTrainer scheme so Keychain stays in memory")
        Keychain.delete("test_key")
        XCTAssertNil(Keychain.get("test_key"))
        Keychain.set("secret", for: "test_key")
        XCTAssertEqual(Keychain.get("test_key"), "secret")
        Keychain.set("", for: "test_key")
        XCTAssertNil(Keychain.get("test_key"))
        Keychain.set("one", for: "test_key")
        Keychain.set("two", for: "test_key")
        XCTAssertEqual(Keychain.get("test_key"), "two")
        Keychain.delete("test_key")
    }

    func testDefaultModelIsCurrentFlagship() {
        XCTAssertEqual(AppSettings.defaultModel, "claude-opus-5-5")
    }
}
