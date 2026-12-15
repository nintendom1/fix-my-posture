import SwiftData
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class AppEnvironmentConfigurationTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppEnvironmentConfigurationTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testLiveConfigurationKeepsTodaysDefaults() {
        let configuration = AppEnvironmentConfiguration.live
        XCTAssertNil(configuration.storeDirectory)
        XCTAssertNil(configuration.preferencesSuiteName)
        let before = Date()
        let read = configuration.clock()
        XCTAssertLessThan(abs(read.timeIntervalSince(before)), 5)
    }

    func testInMemoryEnvironmentStillWorksWithTheDefaultConfiguration() {
        let environment = AppEnvironment(inMemory: true)
        XCTAssertNotNil(environment.repositories)
        XCTAssertNil(environment.persistenceError)
        XCTAssertNil(environment.personaTraceStore)
        XCTAssertNil(environment.workoutRecordings)
        XCTAssertLessThan(abs(environment.now().timeIntervalSinceNow), 5)
    }

    func testCustomClockIsReturnedByNow() {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let environment = AppEnvironment(inMemory: true, configuration: AppEnvironmentConfiguration(clock: { fixed }))
        XCTAssertEqual(environment.now(), fixed)
    }

    func testStoreDirectoryHoldsTheStoreAndNotTheDefaultLocation() throws {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let defaultStore = ModelConfiguration("PostureAnalysis", schema: schema, cloudKitDatabase: .none).url
        let defaultModified = Self.modificationDate(of: defaultStore)

        let environment = AppEnvironment(
            inMemory: false,
            configuration: AppEnvironmentConfiguration(storeDirectory: directory, preferencesSuiteName: suiteName)
        )
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        XCTAssertNil(environment.persistenceError)
        XCTAssertNotNil(environment.repositories)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("PostureAnalysis.store").path))
        XCTAssertEqual(Self.modificationDate(of: defaultStore), defaultModified,
                       "The default store must be untouched when a store directory is set.")
        let traces = try XCTUnwrap(environment.personaTraceStore as? FilePersonaTraceStore)
        XCTAssertEqual(traces.url.deletingLastPathComponent().standardizedFileURL, directory.standardizedFileURL)
        let recordings = try XCTUnwrap(environment.workoutRecordings as? FileWorkoutRecordingStore)
        XCTAssertTrue(recordings.directory.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path))
    }

    func testPreferencesSuiteNameIsolatesPreferencesFromStandardDefaults() {
        let preferences = UserDefaultsPreferences(suiteName: suiteName)
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let original = UserDefaultsPreferences().showAlignmentTargets
        preferences.showAlignmentTargets = !original
        XCTAssertEqual(UserDefaultsPreferences().showAlignmentTargets, original)
        XCTAssertEqual(UserDefaultsPreferences(suiteName: suiteName).showAlignmentTargets, !original)
    }

    private var suiteName: String { "AppEnvironmentConfigurationTests-suite-\(directory.lastPathComponent)" }

    private static func modificationDate(of url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }
}
