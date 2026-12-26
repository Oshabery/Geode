import XCTest
import CoreGraphics
import SwiftUI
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

    /// 行と列はページごと（ユーザーの指定）。変えたページの並びだけが移る
    func testLayoutIsPerPage() {
        var board = Board()                    // 3 列 × 6 行
        board.slots[5] = item("p")             // 2 行目 3 列目
        board.addPage(layout: GridLayout(columns: 3, rows: 6))
        board.setSlots([4: item("q")], for: .portrait, page: 1)   // 2 行目 2 列目
        XCTAssertTrue(board.changeLayout(to: GridLayout(columns: 4, rows: 6), page: 1))
        XCTAssertEqual(board.layout(for: .portrait, page: 1), GridLayout(columns: 4, rows: 6))
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[5]?.name, "q")
        // 1 ページ目はそのまま
        XCTAssertEqual(board.layout, GridLayout(columns: 3, rows: 6))
        XCTAssertEqual(board.slots[5]?.name, "p")

        XCTAssertTrue(board.changeLayout(to: GridLayout(columns: 1, rows: 1), page: 0))
        XCTAssertEqual(board.slots[0]?.name, "p")
        XCTAssertEqual(board.layout(for: .portrait, page: 1), GridLayout(columns: 4, rows: 6))
    }

    /// 行と列がページごとになる前に作ったページ（layout が nil）は、1 ページ目の行と列を変えても今のまま残る
    func testOlderPagesKeepTheirLayoutWhenTheFirstPageChanges() {
        var board = Board()
        board.extraPages = [BoardPage(slots: [5: item("old")])]
        XCTAssertEqual(board.layout(for: .portrait, page: 1), GridLayout(columns: 3, rows: 6))
        XCTAssertTrue(board.changeLayout(to: GridLayout(columns: 5, rows: 6)))
        XCTAssertEqual(board.layout(for: .portrait, page: 1), GridLayout(columns: 3, rows: 6))
        XCTAssertEqual(board.slots(for: .portrait, page: 1)[5]?.name, "old")
    }

    func testChangeLayoutRefusesWhenItemsDoNotFit() {
        var board = Board()
        board.addPage()
        var full: [Int: LaunchItem] = [:]
        for i in 0..<board.layout.capacity { full[i] = item("x\(i)") }
        board.setSlots(full, for: .portrait, page: 1)
        let before = board
        XCTAssertFalse(board.changeLayout(to: GridLayout(columns: 2, rows: 3), page: 1))
        XCTAssertEqual(board, before)
    }

    func testDuplicatedPageKeepsItsLayout() {
        var board = Board()
        XCTAssertTrue(board.changeLayout(to: GridLayout(columns: 2, rows: 2)))
        let page = board.addPage(copying: 0)
        XCTAssertEqual(page.map { board.layout(for: .portrait, page: $0) }, GridLayout(columns: 2, rows: 2))
    }

    func testRangesGoDownToOne() {
        XCTAssertEqual(Board.padColumns.lowerBound, 1)
        XCTAssertEqual(Board.padRows.lowerBound, 1)
        XCTAssertEqual(Board.phoneColumns.lowerBound, 1)
        XCTAssertEqual(Board.phoneRows.lowerBound, 1)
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
        // 余白も同じ回し方: 持った向きの上（0, -1）が、キャンバスのどの辺になるかを canvasVector と照らし合わせる
        let user = EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)
        for degrees in [0.0, 90, -90, 180, 270] {
            let canvas = CanvasRotation.canvasInsets(user, iconDegrees: degrees)
            let sides: [(CGSize, CGFloat)] = [(CGSize(width: 0, height: -1), 1), (CGSize(width: -1, height: 0), 2),
                                              (CGSize(width: 0, height: 1), 3), (CGSize(width: 1, height: 0), 4)]
            for (direction, amount) in sides {
                let v = PageSwipe.canvasVector(direction, iconDegrees: degrees)
                let side = v.height < -0.5 ? canvas.top : v.height > 0.5 ? canvas.bottom
                    : v.width < -0.5 ? canvas.leading : canvas.trailing
                XCTAssertEqual(side, amount, "\(degrees) 度")
            }
        }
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

final class CompactStripTests: XCTestCase {
    private func slide(_ width: CGFloat, _ height: CGFloat, count: Int, maxLines: Int = 8, labels: Bool = true)
        -> CompactStrip.Layout {
        CompactStrip.slide(size: CGSize(width: width, height: height), wide: width > height, count: count,
                           maxLines: maxLines, showLabels: labels)
    }

    /// スライド・横長: アプリが増えるたびに列が 1 → 2 → 3…と増え、減ることはない。どの数でも高さに収まる（ユーザーの指定）
    func testSlideAddsLinesAsAppsAreAdded() {
        var seen: [Int] = []
        for count in 1...120 {
            let layout = slide(500, 230, count: count)
            XCTAssertGreaterThanOrEqual(layout.lines, seen.last ?? 1)
            if layout.lines != seen.last { seen.append(layout.lines) }
            XCTAssertLessThanOrEqual(CGFloat(layout.lines) * layout.rowHeight + CGFloat(layout.lines - 1) * layout.gap, 230)
            XCTAssertGreaterThanOrEqual(layout.columns * layout.lines, count, "\(count) 個すべてに場所がある")
        }
        XCTAssertEqual(seen, [1, 2, 3, 4, 5])
    }

    /// スライド・縦長: 横に列が増え、幅に収まる
    func testSlideAddsColumnsInTallWindows() {
        var last = 1
        for count in 1...80 {
            let layout = slide(260, 500, count: count)
            XCTAssertEqual(layout.columns, layout.lines)
            XCTAssertGreaterThanOrEqual(layout.lines, last)
            XCTAssertLessThanOrEqual(CGFloat(layout.columns) * (layout.icon + CompactStrip.spacing), 260)
            last = layout.lines
        }
        XCTAssertGreaterThanOrEqual(last, 4)
    }

    /// 列の上限を守り、低いウィンドウでは 1 列のまま横へ続く。低いときは名前を消してアイコンを大きく保つ
    func testSlideLimits() {
        XCTAssertEqual(slide(500, 230, count: 100, maxLines: 1).lines, 1)
        XCTAssertEqual(slide(500, 230, count: 100, maxLines: 3).lines, 3)
        XCTAssertGreaterThanOrEqual(slide(500, 230, count: 100, maxLines: 1).columns, 100)

        let low = slide(400, 60, count: 30)
        XCTAssertEqual(low.lines, 1)
        XCTAssertEqual(low.columns, 30)
        XCTAssertFalse(low.labels)
        XCTAssertGreaterThanOrEqual(low.icon, 44)
        XCTAssertTrue(slide(400, 120, count: 3).labels)
        XCTAssertFalse(slide(400, 120, count: 3, labels: false).labels)
    }

    /// グリッド: 列の数が幅で変わり、幅に収まる。低いウィンドウでも 1 行は全部見える
    func testGridColumnsFollowTheWidth() {
        for width in stride(from: CGFloat(100), through: 700, by: 50) {
            let grid = CompactStrip.grid(size: CGSize(width: width, height: 300), showLabels: true)
            XCTAssertGreaterThanOrEqual(grid.columns, 1)
            XCTAssertLessThanOrEqual(CGFloat(grid.columns) * (grid.icon + CompactStrip.spacing), width)
        }
        let narrow = CompactStrip.grid(size: CGSize(width: 200, height: 300), showLabels: true)
        let broad = CompactStrip.grid(size: CGSize(width: 500, height: 300), showLabels: true)
        XCTAssertGreaterThan(broad.columns, narrow.columns)
        XCTAssertFalse(CompactStrip.snapsRows(broad, height: 300))

        let low = CompactStrip.grid(size: CGSize(width: 400, height: 60), showLabels: true)
        XCTAssertLessThanOrEqual(low.rowHeight, 60)
        XCTAssertGreaterThan(low.columns, 1)
        XCTAssertTrue(CompactStrip.snapsRows(low, height: 60))
    }

    /// 並べ方: 自動は横長ならスライド、縦長ならグリッド。選んだものはウィンドウの形に関わらずそのまま
    func testCompactModeChoice() {
        XCTAssertTrue(CompactMode.usesLine("auto", wide: true))
        XCTAssertFalse(CompactMode.usesLine("auto", wide: false))
        for wide in [true, false] {
            XCTAssertTrue(CompactMode.usesLine("line", wide: wide))
            XCTAssertFalse(CompactMode.usesLine("grid", wide: wide))
        }
        XCTAssertTrue(CompactMode.usesLine("unknown", wide: true), "知らない値は自動として扱う")
    }

    /// 端まで送ってさらに引っぱると隣のページへ。途中で離した・勢いで端に当たっただけでは変わらない
    func testPullingPastTheEndsTurnsThePage() {
        func side(_ offset: CGFloat, velocity: CGFloat = 0, began: CGFloat = 200) -> Int? {
            CompactPager.side(offset: offset, start: 0, end: 500, velocity: velocity, began: began)
        }
        XCTAssertNil(side(300, velocity: -2000))
        XCTAssertNil(side(500))
        XCTAssertNil(side(520))
        XCTAssertEqual(side(500 + CompactPager.pull), 1)
        XCTAssertEqual(side(-CompactPager.pull), -1)
        // 端から始めて速くはじいたとき
        XCTAssertEqual(side(510, velocity: -900, began: 500), 1)
        XCTAssertEqual(side(-10, velocity: 900, began: 0), -1)
        XCTAssertNil(side(510, velocity: -900, began: 200), "途中から勢いよく送っただけ")
        XCTAssertNil(side(510, velocity: 900, began: 500), "戻す向き")
        // 全部のアプリが見えている（送れる範囲が無い）ときも、引っぱった側へ
        XCTAssertEqual(CompactPager.side(offset: 40, start: 0, end: 0, velocity: 0, began: 0), 1)
        XCTAssertEqual(CompactPager.side(offset: -40, start: 0, end: 0, velocity: 0, began: 0), -1)
    }

    func testOrderFollowsSlotNumbers() {
        let a = LaunchItem(kind: .action, name: "a"), b = LaunchItem(kind: .action, name: "b")
        XCTAssertEqual(CompactStrip.ordered([7: b, 2: a]).map(\.name), ["a", "b"])
    }
}
