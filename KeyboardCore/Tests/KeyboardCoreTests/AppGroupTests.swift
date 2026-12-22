import XCTest
@testable import KeyboardCore

/// Which app group is used after the different ways of signing the app.
final class AppGroupTests: XCTestCase {
    private let configured = "group.de.codext.umlaut"
    private let sideloaded = "group.de.codext.umlaut.ABCDE12345"

    private func resolve(granted: [String]? = nil, bundleID: String?, accessible: Set<String>) -> String {
        KeyboardSettings.resolveAppGroup(configured: configured, granted: granted, bundleIdentifier: bundleID) { accessible.contains($0) }
    }

    func testXcodeBuildUsesTheConfiguredGroup() {
        XCTAssertEqual(resolve(bundleID: "de.codext.umlaut", accessible: [configured]), configured)
        XCTAssertEqual(resolve(bundleID: "de.codext.umlaut.keyboard", accessible: [configured]), configured)
    }

    func testAltStoreAndSideStoreListTheirGroup() {
        XCTAssertEqual(resolve(granted: ["group.other", sideloaded], bundleID: "de.codext.umlaut.ABCDE12345", accessible: []), sideloaded)
    }

    func testIloaderGroupFollowsFromTheBundleIDInAppAndExtension() {
        XCTAssertEqual(resolve(bundleID: "de.codext.umlaut.ABCDE12345", accessible: [sideloaded]), sideloaded)
        XCTAssertEqual(resolve(bundleID: "de.codext.umlaut.ABCDE12345.keyboard", accessible: [sideloaded]), sideloaded)
    }

    func testAnInaccessibleOrForeignGroupIsNotUsed() {
        XCTAssertEqual(resolve(bundleID: "de.codext.umlaut.ABCDE12345", accessible: [configured]), configured)
        XCTAssertEqual(resolve(bundleID: "com.example.app", accessible: ["group.com.example.app"]), configured)
        XCTAssertEqual(resolve(bundleID: nil, accessible: []), configured)
    }

    func testValuesOfTheOldGroupMoveOnceAndLeaveNoKeyBehind() {
        let oldName = "old-group-\(UUID())", newName = "new-group-\(UUID())"
        let old = UserDefaults(suiteName: oldName)!, new = UserDefaults(suiteName: newName)!
        defer { old.removePersistentDomain(forName: oldName); new.removePersistentDomain(forName: newName) }
        old.set("moved", forKey: "test.only-old")
        old.set("old", forKey: "test.both")
        new.set("new", forKey: "test.both")
        old.set("sk-plain", forKey: "ai.key.openai")
        old.set("sk-stale", forKey: "ai.key.google")
        new.set("sk-current", forKey: "ai.key.google")

        KeyboardSettings.moveValues(from: old, to: new)

        XCTAssertEqual(new.string(forKey: "test.only-old"), "moved")
        XCTAssertNil(old.object(forKey: "test.only-old"))
        XCTAssertEqual(new.string(forKey: "test.both"), "new")
        XCTAssertEqual(new.string(forKey: "ai.key.openai"), "sk-plain", "the key store moves it on to the keychain")
        XCTAssertEqual(new.string(forKey: "ai.key.google"), "sk-current")
        XCTAssertNil(old.object(forKey: "ai.key.openai"))
        XCTAssertNil(old.object(forKey: "ai.key.google"))
    }
}
