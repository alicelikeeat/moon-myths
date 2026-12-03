import XCTest

/// 首页搜索与至高版界面
final class SearchUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testHomeSearchFindsChapters() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-openSearch", "-searchQuery", "空间", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["章节动画"].waitForExistence(timeout: 20), "搜索“空间”应找到章节动画")
        let supreme = app.staticTexts["至高动画"].waitForExistence(timeout: 30)
        print("SUPREME SECTION: \(supreme)")
    }

    func testSupremeReaderHeader() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-openReader", "kant-cpr", "-autoDownload", "-appearance", "light"]
        app.launch()
        let crown = app.buttons["reader.supreme"]
        XCTAssertTrue(crown.waitForExistence(timeout: 90), "至高版的书应在工具栏显示“至高目录”")
        crown.tap()
        XCTAssertTrue(app.navigationBars["至高目录"].waitForExistence(timeout: 10))
    }
}
