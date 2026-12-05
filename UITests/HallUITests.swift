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
        let att2 = XCTAttachment(screenshot: app.screenshot()); att2.name = "chapter"; att2.lifetime = .keepAlways; add(att2)
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hall.item.'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        let ok = app.descendants(matching: .any)["player.close"].waitForExistence(timeout: 20)
        if !ok {
            for line in app.debugDescription.split(separator: "\n").prefix(120) { print("SUPREME| \(line)") }
        }
        XCTAssertTrue(ok)
        sleep(3)
        shot(app, "player")
        app.descendants(matching: .any)["player.tab.数学"].firstMatch.tap(); sleep(2); shot(app, "player-math")
        app.descendants(matching: .any)["player.tab.符号"].firstMatch.tap(); sleep(1); shot(app, "player-symbols")
        app.descendants(matching: .any)["player.next"].firstMatch.tap(); sleep(2); shot(app, "player-next")
        app.descendants(matching: .any)["player.immersive"].firstMatch.tap(); sleep(2); shot(app, "player-immersive")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
