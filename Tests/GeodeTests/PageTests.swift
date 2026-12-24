import XCTest
import CoreGraphics
@testable import Geode

/// ページ（配置の 2 パターン目以降）の保存と切り替えの計算
final class BoardPageTests: XCTestCase {
    private func item(_ name: String, icon: String? = nil) -> LaunchItem {
        LaunchItem(kind: .action, name: name, urlString: "geode://torch", iconFile: icon)
    }

    func testOldBoardHasOnePage() throws {
        var board = Board()
        board.slots[0] = item("a")
        let data = try JSONEncoder().encode(board)
        // extraPages の無い以前の board.json も読める
        let json = String(data: data, encoding: .utf8)!
        XCTAssertFalse(json.contains("extraPages"))
        let decoded = try JSONDecoder().decode(Board.self, from: data)
        XCTAssertEqual(decoded.pageCount, 1)
        XCTAssertEqual(decoded.slots(for: .portrait, page: 0)[0]?.name, "a")
        XCTAssertTrue(decoded.slots(for: .portrait, page: 1).isEmpty)
    }

    func testAddEmptyAndDuplicatedPages() {
        var board = Board()
        board.slots[0] = item("a")
        board.setSlots([5: item("landscape")], for: .landscape)
        XCTAssertEqual(board.addPage(), 1)
        XCTAssertTrue(board.slots(for: .portrait, page: 1).isEmpty)
        XCTAssertEqual(board.addPage(copying: 0), 2)
        XCTAssertEqual(board.slots(for: .portrait, page: 2)[0]?.name, "a")
        // 横の並びを別にしていれば、それも写す
        XCTAssertEqual(board.slots(for: .landscape, page: 2)[5]?.name, "landscape")
        XCTAssertEqual(board.pageCount, 3)
    }

    func testPagesAreSeparateAndLandscapeFallsBackToPortrait() {
        var board = Board()
        board.slots[0] = item("first")
        board.addPage()
        board.setSlots([3: item("second")], for: .portrait, page: 1)
        XCTAssertEqual(board.slots[0]?.name, "first")
        XCTAssertNil(board.slots[3])
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[3]?.name, "second")
        // 横の並びがまだ無いページは縦と同じ
        XCTAssertEqual(board.slots(for: .landscape, page: 1)[3]?.name, "second")
        board.setSlots([7: item("side")], for: .landscape, page: 1)
        XCTAssertEqual(board.slots(for: .landscape, page: 1)[7]?.name, "side")
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[3]?.name, "second")
    }

    func testPageLimitAndRemoval() {
        var board = Board()
        for _ in 1..<Board.maxPages { XCTAssertNotNil(board.addPage()) }
        XCTAssertNil(board.addPage(), "上限を超えて足せない")
        XCTAssertFalse(board.removePage(0), "1 ページ目は消さない")
        XCTAssertTrue(board.removePage(1))
        XCTAssertEqual(board.pageCount, Board.maxPages - 1)
        while board.pageCount > 1 { board.removePage(board.pageCount - 1) }
        XCTAssertNil(board.extraPages, "2 ページ目以降が無くなったら以前と同じ形に戻る")
    }

    func testOtherPagesAreSeenByIconsAndBadges() {
        var board = Board()
        board.addPage()
        var badged = item("b", icon: "page2.png")
        badged.showBadge = true
        board.setSlots([1: badged], for: .portrait, page: 1)
        XCTAssertTrue(board.referencedIconFiles.contains("page2.png"), "アイコン画像の片付けで消されない")
        XCTAssertNotNil(board.find(badged.id))
        XCTAssertTrue(board.setIcon("new.png", forItem: badged.id))
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[1]?.iconFile, "new.png")
        XCTAssertTrue(board.clearBadge(badged.id))
        XCTAssertNil(board.slots(for: .portrait, page: 1)[1]?.showBadge)
    }

    func testChangeLayoutMovesEveryPageOrNothing() {
        var board = Board()                    // 3 列 × 6 行
        board.slots[5] = item("p")             // 2 行目 3 列目
        board.addPage()
        board.setSlots([4: item("q")], for: .portrait, page: 1)   // 2 行目 2 列目
        XCTAssertTrue(board.changeLayout(to: GridLayout(columns: 4, rows: 6)))
        XCTAssertEqual(board.slots[6]?.name, "p")
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[5]?.name, "q")

        // 2 ページ目が収まらないときは、1 ページ目も含めて何も変えない
        var full: [Int: LaunchItem] = [:]
        for i in 0..<board.layout.capacity { full[i] = item("x\(i)") }
        board.setSlots(full, for: .portrait, page: 1)
        let before = board.slots
        XCTAssertFalse(board.changeLayout(to: GridLayout(columns: 2, rows: 3)))
        XCTAssertEqual(board.layout, GridLayout(columns: 4, rows: 6))
        XCTAssertEqual(board.slots, before)
    }

    func testRoundTrip() throws {
        var board = Board()
        board.addPage()
        board.setSlots([2: item("two")], for: .portrait, page: 1)
        let decoded = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
        XCTAssertEqual(decoded.pageCount, 2)
        XCTAssertEqual(decoded.slots(for: .portrait, page: 1)[2]?.name, "two")
    }
}

final class PageSwipeTests: XCTestCase {
    private func assertClose(_ a: CGSize, _ b: CGSize, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.width, b.width, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(a.height, b.height, accuracy: 0.001, file: file, line: line)
    }

    func testRotationIsClockwise() {
        assertClose(PageSwipe.rotate(CGSize(width: 1, height: 0), by: 90), CGSize(width: 0, height: 1))
        assertClose(PageSwipe.rotate(CGSize(width: 1, height: 0), by: 180), CGSize(width: -1, height: 0))
    }

    /// iPad を landscapeRight（ホームボタンが右）に持つと、キャンバス（端末を縦に持ったときの向き）の右は、持った人から見て上
    func testUserVectorInLandscape() {
        assertClose(PageSwipe.userVector(CGSize(width: 1, height: 0), iconDegrees: 90), CGSize(width: 0, height: -1))
        // 持った人の右へ動かすには、キャンバスの下へ動かす
        assertClose(PageSwipe.canvasVector(CGSize(width: 1, height: 0), iconDegrees: 90), CGSize(width: 0, height: 1))
        assertClose(PageSwipe.userVector(CGSize(width: 3, height: 4), iconDegrees: 0), CGSize(width: 3, height: 4))
    }

    func testPageWidthFollowsTheHeldOrientation() {
        let size = CGSize(width: 300, height: 500)
        XCTAssertEqual(PageSwipe.pageWidth(of: size, iconDegrees: 0), 300)
        XCTAssertEqual(PageSwipe.pageWidth(of: size, iconDegrees: -90), 500)
    }

    func testCommit() {
        // 次のページ（side +1）へは左へ動かす
        XCTAssertTrue(PageSwipe.shouldCommit(offset: -120, velocity: 0, side: 1, pageWidth: 400))
        XCTAssertFalse(PageSwipe.shouldCommit(offset: -60, velocity: 0, side: 1, pageWidth: 400))
        // 短くても速くはじけば切り替える
        XCTAssertTrue(PageSwipe.shouldCommit(offset: -40, velocity: -900, side: 1, pageWidth: 400))
        // 逆向きに動かしていれば切り替えない
        XCTAssertFalse(PageSwipe.shouldCommit(offset: 150, velocity: 900, side: 1, pageWidth: 400))
        // 前のページ（side -1）へは右へ
        XCTAssertTrue(PageSwipe.shouldCommit(offset: 150, velocity: 0, side: -1, pageWidth: 400))
    }
}
