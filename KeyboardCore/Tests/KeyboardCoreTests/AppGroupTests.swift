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
}
