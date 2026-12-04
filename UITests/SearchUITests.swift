import XCTest

/// 首页搜索与至高版界面
final class SearchUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testHomeSearchFindsChapters() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-openSearch", "-searchQuery", "空间", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["章节动画"].waitForExistence(timeout: 60), "搜索“空间”应找到章节动画")
        let supreme = app.staticTexts["至高动画"].waitForExistence(timeout: 30)
        print("SUPREME SECTION: \(supreme)")
    }

    func testSupremeReaderHeader() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-openReader", "kant-cpr", "-autoDownload", "-appearance", "light"]
        app.launch()
        let crown = app.buttons.matching(NSPredicate(format: "identifier == 'reader.supreme' OR label == '至高目录'")).firstMatch
        let found = crown.waitForExistence(timeout: 120)
        if !found {
            print("SUPREME DEBUG: " + app.debugDescription.split(separator: "\n").filter { $0.contains("Button") || $0.contains("StaticText") }.prefix(60).joined(separator: "\nSUPREME DEBUG: "))
        }
        XCTAssertTrue(found, "至高版的书应显示“至高目录”")
        crown.tap()
        XCTAssertTrue(app.navigationBars["至高目录"].waitForExistence(timeout: 10))
    }
}

/// 逐字翻译
final class GlossUITests: XCTestCase {
    func testGlossBarAppears() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-openReader", "kant-cpr", "-autoDownload", "-gloss", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.buttons["gloss.close"].waitForExistence(timeout: 90), "逐字翻译语言条应出现")
        app.buttons["gloss.pill"].tap()
        XCTAssertTrue(app.buttons["拉丁"].waitForExistence(timeout: 5))
    }
}
