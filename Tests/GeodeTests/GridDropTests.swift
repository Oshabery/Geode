import XCTest
@testable import Geode

/// 編集モードのドラッグで落としたときの並びの変え方
final class GridDropTests: XCTestCase {
    private let layout = GridLayout(columns: 3, rows: 6)

    private func action(_ name: String) -> LaunchItem { LaunchItem(kind: .action, name: name) }

    func testSwapExchangesTwoSlots() {
        var slots: [Int: LaunchItem] = [0: action("A"), 1: action("B")]
        GridDrop.swap(&slots, 0, 1)
        XCTAssertEqual(slots[0]?.name, "B")
        XCTAssertEqual(slots[1]?.name, "A")
        GridDrop.swap(&slots, 0, 5)   // 空きマスへ
        XCTAssertNil(slots[0])
        XCTAssertEqual(slots[5]?.name, "B")
    }

    /// 空きマスはグループのマスに近い順（上下左右 → 斜め）
    func testNearestFreeSlotsStartNextToTheCenter() {
        let free = GridDrop.nearestFreeSlots(around: 4, occupied: [1], layout: layout)   // 4 = 1 行目の真ん中
        XCTAssertEqual(Array(free.prefix(3)), [3, 5, 7])   // 上（1）は使用中なので、左・右・下
        XCTAssertFalse(free.contains(4))
        XCTAssertFalse(free.contains(1))
    }

    /// アクションをグループに落とすと、グループの中の空きマス（グループのマスに近いところ）に入る
    func testDroppingOntoAGroupPutsTheActionInside() {
        var group = LaunchItem(kind: .group, name: "G")
        group.children = [3: action("in")]
        var slots: [Int: LaunchItem] = [4: group, 0: action("A")]
        XCTAssertTrue(GridDrop.merge(&slots, moving: 0, onto: 4, layout: layout))
        XCTAssertNil(slots[0])
        XCTAssertEqual(slots[4]?.children.count, 2)
        XCTAssertEqual(slots[4]?.children[1]?.name, "A")   // 4 の上（1）が一番近い空き
    }

    /// アクションを別のアクションに落とすと、2 つを中身にした新しいグループができる
    func testDroppingOntoAnActionCreatesAGroup() {
        var slots: [Int: LaunchItem] = [4: action("B"), 0: action("A")]
        XCTAssertTrue(GridDrop.merge(&slots, moving: 0, onto: 4, layout: layout))
        XCTAssertNil(slots[0])
        XCTAssertEqual(slots[4]?.kind, .group)
        XCTAssertEqual(Set(slots[4]?.children.values.map(\.name) ?? []), ["A", "B"])
        XCTAssertNil(slots[4]?.children[4], "中身はグループ自身のマスには置かない")
    }

    /// グループはグループに入れられない。いっぱいのグループには入らず、何も変わらない
    func testMergeIsRefusedForGroupsAndFullGroups() {
        var inner = LaunchItem(kind: .group, name: "Inner")
        inner.children = [:]
        var slots: [Int: LaunchItem] = [0: inner, 4: action("B")]
        XCTAssertFalse(GridDrop.merge(&slots, moving: 0, onto: 4, layout: layout))
        XCTAssertEqual(slots[0]?.name, "Inner")

        var full = LaunchItem(kind: .group, name: "Full")
        for i in 0..<layout.capacity where i != 4 { full.children[i] = action("c\(i)") }
        slots = [4: full, 0: action("A")]
        XCTAssertFalse(GridDrop.merge(&slots, moving: 0, onto: 4, layout: layout))
        XCTAssertEqual(slots[0]?.name, "A")
    }

    /// グループの中身を外に出すと、グループに一番近い空きマスへ移る。空になったグループは残る
    func testTakeOutMovesTheChildNextToTheGroup() {
        var group = LaunchItem(kind: .group, name: "G")
        group.children = [0: action("in")]
        var slots: [Int: LaunchItem] = [4: group, 1: action("A")]
        XCTAssertTrue(GridDrop.takeOut(&slots, child: 0, from: 4, layout: layout))
        XCTAssertEqual(slots[3]?.name, "in")   // 上（1）は使用中なので左
        XCTAssertEqual(slots[1]?.name, "A")
        XCTAssertEqual(slots[4]?.children.count, 0)
        XCTAssertEqual(slots.count, 3)
    }

    /// 編集画面から出すときは、直した内容で出る
    func testTakeOutKeepsTheEdits() {
        var group = LaunchItem(kind: .group, name: "G")
        var edited = action("in")
        group.children = [0: edited]
        edited.name = "renamed"
        var slots: [Int: LaunchItem] = [4: group]
        XCTAssertTrue(GridDrop.takeOut(&slots, child: 0, from: 4, layout: layout, edited: edited))
        XCTAssertEqual(slots[1]?.name, "renamed")
        XCTAssertEqual(slots[1]?.id, edited.id)
    }

    /// ホームに空きが無い・中身が無いときは何も変わらない
    func testTakeOutIsRefusedWithoutRoom() {
        var group = LaunchItem(kind: .group, name: "G")
        group.children = [0: action("in")]
        var slots: [Int: LaunchItem] = [4: group]
        XCTAssertFalse(GridDrop.takeOut(&slots, child: 5, from: 4, layout: layout))
        for i in 0..<layout.capacity where i != 4 { slots[i] = action("a\(i)") }
        XCTAssertFalse(GridDrop.takeOut(&slots, child: 0, from: 4, layout: layout))
        XCTAssertEqual(slots[4]?.children[0]?.name, "in")
        XCTAssertEqual(slots[0]?.name, "a0")
    }

    /// トレイから置いたアイテムのアイコン画像は、どこにあっても（グループの中、横の並び）ID で差し替わる
    func testSetIconFindsTheItemAnywhere() {
        var board = Board()
        let top = action("top"), inner = action("inner"), side = action("side")
        var group = LaunchItem(kind: .group, name: "G")
        group.children = [2: inner]
        board.slots = [0: top, 1: group]
        board.setSlots([5: side], for: .landscape)

        XCTAssertTrue(board.setIcon("a.png", forItem: top.id))
        XCTAssertTrue(board.setIcon("b.png", forItem: inner.id))
        XCTAssertTrue(board.setIcon("c.png", forItem: side.id))
        XCTAssertFalse(board.setIcon("d.png", forItem: UUID()))
        XCTAssertEqual(board.slots[0]?.iconFile, "a.png")
        XCTAssertEqual(board.slots[1]?.children[2]?.iconFile, "b.png")
        XCTAssertEqual(board.slots(for: .landscape)[5]?.iconFile, "c.png")
    }
}
