import XCTest

/// M1 — key-screen visual archival.
///
/// This is a deliberately dependency-free stand-in for pixel-diff snapshot
/// testing. True golden-image comparison would require adding an SPM package
/// (e.g. swift-snapshot-testing), which we cannot introduce without approval.
/// Instead, every run launches each key screen, verifies it reached a
/// non-empty UI (so a blank frame or a crash fails the test rather than
/// silently archiving an empty image), and attaches a full-screen screenshot
/// with `.keepAlways` lifetime. The attachments ride along in the test result
/// bundle for human review / manual visual diffing on every CI run.
///
/// Runs against the Debug build so `-skipOnboarding`, `-debugScreenAlerts`,
/// `-debugScreenMap`, and `-debugScreenParticles` resolve to real screens.
final class KeyScreenSnapshotUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        // Don't archive (or claim to archive) a screen we never actually
        // reached; stop the method as soon as the content check fails.
        continueAfterFailure = false
    }

    // MARK: - Screens

    /// Main overview (F1). San Francisco is the first seeded location.
    func testOverviewSnapshot() throws {
        let app = launch(["-skipOnboarding"])
        try archive(
            app,
            named: "Overview",
            whenPresent: app.staticTexts["San Francisco"]
        )
    }

    /// Alert center (F3). Rows expose one combined label; we key on the
    /// time-independent "Flood Watch" event name.
    func testAlertsSnapshot() throws {
        let app = launch(["-debugScreenAlerts"])
        try archive(
            app,
            named: "Alerts",
            whenPresent: elementContaining(app, "Flood Watch")
        )
    }

    /// Weather map preview (F6a).
    func testMapSnapshot() throws {
        let app = launch(["-debugScreenMap"])
        try archive(
            app,
            named: "Map",
            whenPresent: app.staticTexts["Map"]
        )
    }

    /// Atmosphere / particle layer (F10). The debug host labels it "Rain
    /// particles".
    func testParticlesSnapshot() throws {
        let app = launch(["-debugScreenParticles"])
        try archive(
            app,
            named: "Particles",
            whenPresent: app.staticTexts["Rain particles"]
        )
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// Any element (regardless of type) whose accessibility label contains the
    /// given substring. Used for rows that expose a single combined label.
    private func elementContaining(_ app: XCUIApplication, _ substring: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS[c] %@", substring)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// Waits for `whenPresent` to prove the screen is non-empty, then attaches a
    /// permanently-retained screenshot named for the screen.
    private func archive(
        _ app: XCUIApplication,
        named name: String,
        whenPresent element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertTrue(
            element.waitForExistence(timeout: 15),
            "\(name) did not reach a non-empty UI; not archiving a blank screen",
            file: file,
            line: line
        )

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
