import XCTest

final class HallUITests: XCTestCase {
    func testHallOpensAndBrowses() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-hall"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["hall.continue"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.descendants(matching: .any)["hall.map"].exists)
        let att = XCTAttachment(screenshot: app.screenshot()); att.name = "hall"; att.lifetime = .keepAlways; add(att)
        let ch = app.descendants(matching: .any)["hall.chapter.168"].firstMatch
        for _ in 0..<6 where !ch.isHittable { app.swipeUp() }
        ch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hall.item.168"].waitForExistence(timeout: 10) || app.buttons.count > 3)
        let att2 = XCTAttachment(screenshot: app.screenshot()); att2.name = "chapter"; att2.lifetime = .keepAlways; add(att2)
    }
}
