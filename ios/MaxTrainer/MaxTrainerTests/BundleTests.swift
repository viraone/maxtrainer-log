import XCTest
@testable import MaxTrainer

final class BundleTests: XCTestCase {

    func testAppIdentity() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.viraone.maxtrainer")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, "1.0")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String, "1")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "MaxTrainer")
    }

    func testPermissionDescriptionsArePresent() {
        for key in ["NSCameraUsageDescription", "NSMicrophoneUsageDescription",
                    "NSSpeechRecognitionUsageDescription", "NSPhotoLibraryAddUsageDescription"] {
            let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
            XCTAssertNotNil(value, "missing \(key)")
            XCTAssertFalse(value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true,
                           "empty \(key)")
        }
    }

    func testFontsAreBundled() {
        let fonts = Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String] ?? []
        XCTAssertEqual(fonts.count, 7)
        for file in fonts {
            let name = (file as NSString).deletingPathExtension
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "ttf"),
                            "font not copied into the app: \(file)")
        }
    }

    func testLaunchScreenUsesTheBrandAssets() {
        let launch = Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any]
        XCTAssertEqual(launch?["UIColorName"] as? String, "LaunchBackground")
        XCTAssertEqual(launch?["UIImageName"] as? String, "LaunchLogo")
    }

    func testPortraitOnly() {
        let orientations = Bundle.main.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations") as? [String]
        XCTAssertEqual(orientations, ["UIInterfaceOrientationPortrait"])
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIRequiresFullScreen") as? Bool, true)
    }

    func testExerciseLibraryIsInTheBundle() {
        XCTAssertNotNil(Bundle.main.url(forResource: "exercises", withExtension: "json"))
        XCTAssertEqual(ExerciseLibrary.shared.all.count, 277)
    }
}
