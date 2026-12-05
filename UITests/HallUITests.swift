import XCTest

final class HallUITests: XCTestCase {
    func testHallOpensAndBrowses() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-hall"]
        app.launch()
        let shelf = app.descendants(matching: .any)["shelf.kant-cpr"].firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 60))
        shot(app, "shelf")
        shelf.tap()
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
            let lines = app.debugDescription.split(separator: "\n")
            print("SUPREME| total lines \(lines.count)")
            for line in lines.filter({ $0.contains("player") || $0.contains("Window") || $0.contains("Progress") || $0.contains("关闭") }).prefix(30) { print("SUPREME| \(line)") }
            print("SUPREME| first item: \(first.debugDescription.prefix(300))")
        }
        XCTAssertTrue(ok)
        sleep(3)
        shot(app, "player")
        app.descendants(matching: .any)["player.tab.数学"].firstMatch.tap(); sleep(2); shot(app, "player-math")
        app.descendants(matching: .any)["player.tab.符号"].firstMatch.tap(); sleep(1); shot(app, "player-symbols")
        app.descendants(matching: .any)["player.next"].firstMatch.tap(); sleep(2); shot(app, "player-next")
        app.descendants(matching: .any)["player.immersive"].firstMatch.tap(); sleep(2); shot(app, "player-immersive")
        app.descendants(matching: .any)["player.immersive"].firstMatch.tap(); sleep(1)
        // 纯文字版：切换、翻段、切回
        app.descendants(matching: .any)["player.textOnly"].firstMatch.tap(); sleep(2)
        let next = app.descendants(matching: .any)["player.text.next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        shot(app, "player-text")
        next.tap(); sleep(2); shot(app, "player-text-next")
        app.descendants(matching: .any)["player.textOnly"].firstMatch.tap(); sleep(2)
        XCTAssertTrue(app.descendants(matching: .any)["player.stage"].firstMatch.waitForExistence(timeout: 5))
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}

final class HallLunyuUITests: XCTestCase {
    func testLunyuHall() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-hall"]
        app.launch()
        let shelf = app.descendants(matching: .any)["shelf.lunyu"].firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 60))
        shelf.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hall.continue"].waitForExistence(timeout: 60))
        app.descendants(matching: .any)["hall.continue"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["player.close"].waitForExistence(timeout: 20))
        let lang = app.descendants(matching: .any)["anim.lang"].firstMatch
        XCTAssertTrue(lang.exists)
        lang.tap()
        let en = app.buttons["English"].firstMatch
        if en.waitForExistence(timeout: 5) { en.tap() }
        sleep(6)
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "lunyu-en"; a.lifetime = .keepAlways; add(a)
    }
}
