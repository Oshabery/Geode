import XCTest

/// 主要な操作の確認と、画面の撮影（結果の .xcresult に添付される）。
/// 実機の設定を書き換えないよう、シミュレータでだけ実行する。盤面は一時フォルダを使う（-GeodeUITesting）
final class GeodeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("UI テストはシミュレータでのみ実行します（実機の設定を書き換えないため）")
        #endif
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-GeodeUITesting"] + extra
        app.launch()
        return app
    }

    /// row の高さで、画面の x 座標 fromX から toX まで横にすばやくスワイプする（座標は row を基準に決める）
    private func swipe(across row: XCUIElement, fromX: CGFloat, toX: CGFloat) {
        let base = row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        let start = base.withOffset(CGVector(dx: fromX - row.frame.minX, dy: 0))
        let end = base.withOffset(CGVector(dx: toX - row.frame.minX, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testHomeShowsTopButtons() {
        let app = launch()
        XCTAssertTrue(app.buttons["設定"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["編集"].exists)
        capture(app, "01-home")
    }

    func testOpenAndCloseSettings() {
        let app = launch()
        app.buttons["設定"].tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 5))
        capture(app, "02-settings")
        app.navigationBars["設定"].buttons["完了"].tap()
        XCTAssertTrue(app.buttons["設定"].waitForExistence(timeout: 5))
    }

    func testEnterAndLeaveEditMode() {
        let app = launch()
        app.buttons["編集"].tap()
        XCTAssertTrue(app.buttons["編集を完了"].waitForExistence(timeout: 5))
        capture(app, "03-edit")
        app.buttons["編集を完了"].tap()
        XCTAssertTrue(app.buttons["編集"].waitForExistence(timeout: 5))
    }

    /// グループの中身は、ホーム画面と同じグリッドの上で配置する。編集モードでグループをタップすると中身に切り替わり、
    /// 上のボタンでホームの編集に戻る
    func testEditGroupContentsOnFullGrid() {
        let app = launch(["-GeodeSampleBoard"])
        app.buttons["編集"].tap()
        let folder = app.staticTexts["Folder"]
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Alpha"].exists)
        folder.tap()

        let back = app.buttons["geode-editing-group"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "グループの中身の配置に切り替わる")
        XCTAssertTrue(app.staticTexts["Child"].waitForExistence(timeout: 5), "グループの中身が出る")
        XCTAssertFalse(app.staticTexts["Alpha"].exists, "ホームのほかのアイコンは出ない")
        capture(app, "04-group-edit")

        back.tap()
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 5), "ホームの編集に戻る")
        XCTAssertFalse(app.staticTexts["Child"].exists)
        app.buttons["編集を完了"].tap()
    }

    /// 編集モードのドラッグ: さっと落とすと入れ替え、グループの上で止まってから離すとグループに入る、
    /// アクションの上で止まってから離すと 2 つを中身にした新しいグループができる
    /// ページ（配置の 2 パターン目）: 横のスワイプで切り替わる。編集モードでページを複製・削除できる
    func testPagesSwipeAndEdit() {
        let app = launch(["-GeodeSampleBoard", "-GeodeSamplePages"])
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Page2"].exists)
        // スワイプの位置は、画面の中のアイコンの名前と上のボタンを基準に決める
        // （app.windows.firstMatch は、機種によって Geode の画面ではないウィンドウを指すことがある）
        let leftX = app.buttons["設定"].frame.midX, rightX = app.buttons["編集"].frame.midX
        // 右から左へスワイプ（途中でグループの上を通っても開かない）
        swipe(across: app.staticTexts["Alpha"], fromX: rightX, toX: leftX)
        let moved = app.staticTexts["Page2"].waitForExistence(timeout: 5)
        capture(app, "pages-00-after-swipe")   // 失敗したときに、スワイプのあとの画面を見られるように
        XCTAssertTrue(moved, "2 ページ目へ移った")
        XCTAssertFalse(app.staticTexts["Alpha"].exists)
        capture(app, "pages-01-second")
        swipe(across: app.staticTexts["Page2"], fromX: leftX, toX: rightX)
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 5), "1 ページ目へ戻った")

        // 編集モード: 今のページ（1 ページ目）を複製すると、3 ページ目ができてそこへ移る
        app.buttons["編集"].tap()
        let menu = app.buttons["geode-page-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["このページを複製して追加"].tap()
        let dots = app.descendants(matching: .any)["geode-page-dots"].firstMatch
        let three = expectation(for: NSPredicate(format: "value == '3 / 3'"), evaluatedWith: dots)
        wait(for: [three], timeout: 5)
        XCTAssertTrue(app.staticTexts["Alpha"].exists, "複製したページに同じ並び")
        capture(app, "pages-02-duplicated")

        // 削除（中身があるので確かめてから）
        menu.tap()
        app.buttons["このページを削除"].tap()
        app.buttons["ページを削除"].tap()
        let two = expectation(for: NSPredicate(format: "value == '2 / 2'"), evaluatedWith: dots)
        wait(for: [two], timeout: 5)
    }

    func testDragToSwapAndGroup() {
        let app = launch(["-GeodeSampleBoard"])
        app.buttons["編集"].tap()
        let alpha = app.staticTexts["Alpha"], bravo = app.staticTexts["Bravo"]
        XCTAssertTrue(alpha.waitForExistence(timeout: 5))
        XCTAssertLessThan(alpha.frame.midX, bravo.frame.midX)

        // 入れ替え
        alpha.press(forDuration: 0.3, thenDragTo: bravo)
        let swapped = expectation(for: NSPredicate { _, _ in alpha.frame.midX > bravo.frame.midX }, evaluatedWith: nil)
        wait(for: [swapped], timeout: 5)
        capture(app, "05-drag-swapped")

        // グループに入れる（グループの上で止まってから離す）
        let charlie = app.staticTexts["Charlie"], folder = app.staticTexts["Folder"]
        charlie.press(forDuration: 0.3, thenDragTo: folder, withVelocity: .default, thenHoldForDuration: 1.2)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: charlie)
        wait(for: [gone], timeout: 5)
        folder.tap()
        XCTAssertTrue(app.staticTexts["Charlie"].waitForExistence(timeout: 5), "グループの中に入った")
        capture(app, "06-drag-into-group")
        app.buttons["geode-editing-group"].tap()

        // 新しいグループ（アクションの上で止まってから離す）
        let delta = app.staticTexts["Delta"]
        XCTAssertTrue(delta.waitForExistence(timeout: 5))
        alpha.press(forDuration: 0.3, thenDragTo: delta, withVelocity: .default, thenHoldForDuration: 1.2)
        XCTAssertTrue(app.staticTexts["グループ"].waitForExistence(timeout: 5), "新しいグループができた")
        XCTAssertFalse(app.staticTexts["Alpha"].exists)
        XCTAssertFalse(app.staticTexts["Delta"].exists)
        capture(app, "07-drag-new-group")
        app.buttons["編集を完了"].tap()
    }

    /// グループの中身を外に出す: グループ自身のアイコンに重ねて離す / 編集画面の「グループの外に出す」
    func testTakeOutOfGroup() {
        let app = launch(["-GeodeSampleBoard"])
        app.buttons["編集"].tap()
        let folder = app.staticTexts["Folder"], child = app.staticTexts["Child"], alpha = app.staticTexts["Alpha"]
        let back = app.buttons["geode-editing-group"]
        XCTAssertTrue(folder.waitForExistence(timeout: 5))

        // ドラッグで出す
        folder.tap()
        XCTAssertTrue(child.waitForExistence(timeout: 5))
        let groupSelf = app.descendants(matching: .any).matching(identifier: "geode-group-self").firstMatch
        XCTAssertTrue(groupSelf.exists)
        child.press(forDuration: 0.3, thenDragTo: groupSelf, withVelocity: .default, thenHoldForDuration: 0.5)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: child)
        wait(for: [gone], timeout: 5)
        back.tap()
        XCTAssertTrue(alpha.waitForExistence(timeout: 5))
        XCTAssertTrue(child.waitForExistence(timeout: 5), "ホームに出た")
        capture(app, "08-take-out-drag")

        // グループに戻してから、編集画面のボタンで出す
        child.press(forDuration: 0.3, thenDragTo: folder, withVelocity: .default, thenHoldForDuration: 1.2)
        let inside = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: child)
        wait(for: [inside], timeout: 5)
        folder.tap()
        XCTAssertTrue(child.waitForExistence(timeout: 5))
        child.tap()
        let takeOut = app.buttons["グループの外に出す"]
        XCTAssertTrue(takeOut.waitForExistence(timeout: 5))
        takeOut.tap()
        let goneAgain = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: child)
        wait(for: [goneAgain], timeout: 5)
        back.tap()
        XCTAssertTrue(alpha.waitForExistence(timeout: 5))
        XCTAssertTrue(child.waitForExistence(timeout: 5), "ホームに出た")
        app.buttons["編集を完了"].tap()
    }

    /// トレイ: 開いて「本体の操作」の項目をタップすると空いているマスに置かれ、ドラッグすると落としたマスに置かれる
    func testTrayPlacesItems() {
        let app = launch(["-GeodeSampleBoard"])
        app.buttons["編集"].tap()
        let toggle = app.buttons["geode-tray-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if !app.segmentedControls.buttons["本体の操作"].exists { toggle.tap() }
        app.segmentedControls.buttons["本体の操作"].tap()

        // タップで置く（最初の空きマス = 3 番）
        let next = app.buttons["tray-action:music-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["empty-slot-3"].exists)
        next.tap()
        let placed = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["empty-slot-3"])
        wait(for: [placed], timeout: 5)
        capture(app, "08-tray-tap")

        // ドラッグで置く（5 番の空きマスへ。トレイの先頭のライトを使う。後ろの項目は横にスクロールしないと見えない）
        let torch = app.buttons["tray-action:torch"]
        let target = app.buttons["empty-slot-5"]
        XCTAssertTrue(torch.isHittable)
        XCTAssertTrue(target.exists)
        torch.press(forDuration: 1.0, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.5)
        let dropped = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: target)
        wait(for: [dropped], timeout: 8)
        capture(app, "09-tray-drag")
        toggle.tap()
        app.buttons["編集を完了"].tap()
    }

    /// 行と列の取っ手: ＋で列が増え（マスが増える）、−で元に戻る。ピンチで広げると行か列が減る
    func testGridSizeHandlesAndPinch() {
        let app = launch(["-GeodeSampleBoard"])
        app.buttons["編集"].tap()
        let plus = app.buttons["grid-columns-plus"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["empty-slot-20"].exists, "3 列 × 6 行 = 18 マス")
        plus.tap()
        XCTAssertTrue(app.buttons["empty-slot-20"].waitForExistence(timeout: 5), "4 列で 24 マスになる")
        capture(app, "10-grid-4-columns")
        app.buttons["grid-columns-minus"].tap()
        let back = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["empty-slot-20"])
        wait(for: [back], timeout: 5)

        // 行の取っ手で 1 行増やしてから、ピンチで広げて減らす
        app.buttons["grid-rows-plus"].tap()
        XCTAssertTrue(app.buttons["empty-slot-20"].waitForExistence(timeout: 5), "3 列 × 7 行 = 21 マス")
        app.otherElements["geode-edit-grid"].pinch(withScale: 2.2, velocity: 2)
        let pinched = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["empty-slot-20"])
        wait(for: [pinched], timeout: 5)
        capture(app, "11-grid-pinched")
        app.buttons["編集を完了"].tap()
    }

    /// iPad の小さなウィンドウの編集画面: 行・列の操作が、マス・×・ほかのボタンに重ならない（ユーザーの指摘）。
    /// 重なりは最後にまとめて報告し、どの大きさの画面も撮る
    func testPadSmallWindowEditing() throws {
        XCUIDevice.shared.orientation = .portrait
        var problems: [String] = []
        let cases: [(String, String, UIDeviceOrientation)] = [
            ("700x560", "3x6", .portrait), ("480x640", "3x6", .portrait), ("375x480", "4x5", .portrait),
            ("620x340", "6x4", .portrait), ("320x320", "3x4", .portrait),
            ("480x640", "6x8", .portrait), ("700x560", "6x8", .portrait),
            ("700x500", "6x5", .landscapeLeft), ("420x560", "4x6", .landscapeLeft),
            ("367x676", "4x6", .landscapeLeft), // ユーザーの実機のスクリーンショットと同じ形（端末は横、ウィンドウは縦長）
        ]
        for (size, grid, orientation) in cases {
            let app = launch(["-GeodeSampleBoard", "-GeodeSamplePages", "-GeodeWindow", size, "-GeodeGrid", grid])
            try padOnly(app)
            if orientation != .portrait {
                XCUIDevice.shared.orientation = orientation
                waitForLandscapeWindow(app)
            }
            let name = "window-\(size)-grid-\(grid)\(orientation == .portrait ? "" : "-landscape")"
            capture(app, "\(name)-normal")
            app.buttons["編集"].tap()
            XCTAssertTrue(app.buttons["編集を完了"].waitForExistence(timeout: 5))
            // トレイの開閉は覚えているので、閉じた状態から始める
            let tray = app.buttons["geode-tray-toggle"]
            XCTAssertTrue(tray.waitForExistence(timeout: 5))
            if tray.label.contains("閉じる") { tray.tap() }
            sleep(1)
            capture(app, "\(name)-edit")
            problems += overlaps(app).map { "\(name): \($0)" }
            // 列と行の操作は、幅があればボタン、狭ければメニューで必ず出す
            let plus = app.buttons["grid-columns-plus"]
            XCTAssertTrue(plus.exists || app.buttons["grid-size-menu"].exists, "\(name): 列と行の操作が無い")
            if grid == "3x6", plus.exists {
                XCTAssertFalse(app.buttons["empty-slot-23"].exists)
                plus.tap()
                XCTAssertTrue(app.buttons["empty-slot-23"].waitForExistence(timeout: 5), "4 列で 24 マスになる")
                app.buttons["grid-columns-minus"].tap()
                sleep(1)
            }
            // トレイを開いたところも撮る
            tray.tap()
            sleep(1)
            capture(app, "\(name)-tray")
            tray.tap()
            app.terminate()
        }
        problems.forEach { print("GEODE-OVERLAP \($0)") }
        XCTAssertTrue(problems.isEmpty, "\(problems.count) か所で重なっている")
    }

    /// 編集画面の操作（行・列、トレイ、上のボタン）が、マス・×・お互いに 1pt より大きく重なっているもの
    private func overlaps(_ app: XCUIApplication) -> [String] {
        var controls: [(String, CGRect)] = [], tiles: [(String, CGRect)] = []
        for button in app.buttons.allElementsBoundByIndex where button.exists {
            let id = button.identifier.isEmpty ? button.label : button.identifier
            // メニューの中に入れ子で出てくる、名前の無いボタン（メニュー自身と同じ場所）は数えない
            if id.isEmpty { continue }
            if id.hasPrefix("empty-slot-") || id.hasSuffix("を削除") {
                tiles.append((id, button.frame))
            } else {
                controls.append((id, button.frame))
            }
        }
        func hits(_ a: CGRect, _ b: CGRect) -> Bool {
            let common = a.intersection(b)
            return !common.isNull && common.width > 1 && common.height > 1
        }
        var found: [String] = []
        for (i, control) in controls.enumerated() {
            for tile in tiles where hits(control.1, tile.1) { found.append("\(control.0) と \(tile.0)") }
            for other in controls[(i + 1)...] where hits(control.1, other.1) { found.append("\(control.0) と \(other.0)") }
        }
        return found
    }

    // MARK: iPad の回転
    // グリッドと背景は端末に対して動かさず、アイコンだけが持った向きに回る。上のボタンは持った向きの上の角へ移る。
    // iPad のシミュレータでは tools/test.sh が画面を録画する（build/ui-ipad.mp4）。回す直前に時刻を出力するので、録画と照らし合わせる

    private func padOnly(_ app: XCUIApplication) throws {
        guard app.windows.firstMatch.waitForExistence(timeout: 10),
              UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("iPad でだけ確認する（iPhone は縦のみ）")
        }
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    /// 回転を始める時刻を出力する（録画と照らし合わせるため）
    private func rotate(to orientation: UIDeviceOrientation, _ label: String) {
        print("GEODE-ROTATE \(label) \(ISO8601DateFormatter().string(from: Date())) \(Date().timeIntervalSince1970)")
        XCUIDevice.shared.orientation = orientation
    }

    /// ウィンドウが横長になるまで待つ
    private func waitForLandscapeWindow(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let landscape = expectation(for: NSPredicate { _, _ in window.frame.width > window.frame.height },
                                    evaluatedWith: nil)
        wait(for: [landscape], timeout: 5)
        sleep(1)
    }

    /// 端末を横（ホームボタン側を右）にしても、キャンバスの左上の角は画面上の同じ場所（横持ちで見て左下）に残る。
    /// 上の「設定」ボタンは持った向きの左上へ移り、押せる
    func testPadGridStaysFixedWhenRotated() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-GeodeSampleBoard"])
        try padOnly(app)
        let origin = app.otherElements["geode-canvas-origin"]
        XCTAssertTrue(origin.waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertLessThan(origin.frame.midX, 20)
        XCTAssertLessThan(origin.frame.midY, 20)
        let alphaBefore = app.staticTexts["Alpha"].frame
        print("縦: Alpha \(alphaBefore)")
        capture(app, "06-pad-portrait")

        sleep(2)
        rotate(to: .landscapeLeft, "fixed")
        waitForLandscapeWindow(app)
        capture(app, "07-pad-landscape")

        let window = app.windows.firstMatch.frame
        print("横: ウィンドウ \(window.size)、キャンバスの角 \(origin.frame)、設定ボタン \(app.buttons["設定"].frame)")
        XCTAssertLessThan(origin.frame.midX, 20, "キャンバスの角は横持ちで見て左下に残る")
        XCTAssertGreaterThan(origin.frame.midY, window.height - 20, "キャンバスの角は横持ちで見て左下に残る")

        // 見本の盤面: 縦は 0〜2 番のマス、横は 15〜17 番のマスにアイコンがある（横は縦と別の並び）
        let alpha = app.staticTexts["Alpha"]
        XCTAssertTrue(alpha.exists)
        print("横: Alpha \(alpha.frame)")

        let gear = app.buttons["設定"]
        XCTAssertLessThan(gear.frame.midX, 120, "設定ボタンは持った向きの左上")
        XCTAssertLessThan(gear.frame.midY, 120, "設定ボタンは持った向きの左上")
        gear.tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 5), "回した後もボタンを押せる")
        app.navigationBars["設定"].buttons["完了"].tap()

        // 録画で見比べるため、何度か回す（1 回の CI で複数の例を撮る）
        sleep(2)
        for (i, orientation) in [UIDeviceOrientation.portrait, .landscapeRight, .portrait, .landscapeLeft].enumerated() {
            rotate(to: orientation, "fixed-\(i + 2)")
            sleep(3)
        }
    }

    /// アイコンの出直し（ぷよっと出る）の動きだけを録画する。-GeodeRevealLoop で、回さずに 3 秒ごとに出直す
    func testPadRevealAnimation() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-GeodeSampleBoard", "-GeodeRevealLoop"])
        try padOnly(app)
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 10))
        print("GEODE-REVEAL start \(Date().timeIntervalSince1970)")
        sleep(10)
    }

    /// 横に持ったまま起動しても、縦から回したときと同じ置き方になる（起動時の向きの読み違いがない）
    func testPadLaunchInLandscapeMatchesRotation() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch()
        try padOnly(app)
        let origin = app.otherElements["geode-canvas-origin"]
        XCTAssertTrue(origin.waitForExistence(timeout: 10))
        waitForLandscapeWindow(app)
        capture(app, "08-pad-launch-landscape")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(origin.frame.midX, 20)
        XCTAssertGreaterThan(origin.frame.midY, window.height - 20)
    }

    /// 縦と横で別々の並び: 横に持って編集した変更は横だけに効き、縦の並びは変わらない
    func testPadLandscapeArrangementIsSeparate() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch(["-GeodeSampleBoard"])
        try padOnly(app)
        waitForLandscapeWindow(app)
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 5))

        app.buttons["編集"].tap()
        XCTAssertTrue(app.staticTexts["横画面の並びを編集中"].waitForExistence(timeout: 5))
        app.buttons["Alphaを削除"].tap()
        capture(app, "09-pad-edit-landscape")
        app.buttons["編集を完了"].tap()
        XCTAssertFalse(app.staticTexts["Alpha"].waitForExistence(timeout: 2), "横の並びから消えた")

        XCUIDevice.shared.orientation = .portrait
        let window = app.windows.firstMatch
        let portrait = expectation(for: NSPredicate { _, _ in window.frame.height > window.frame.width },
                                   evaluatedWith: nil)
        wait(for: [portrait], timeout: 5)
        XCTAssertTrue(app.staticTexts["Alpha"].waitForExistence(timeout: 5), "縦の並びには残っている")
        capture(app, "10-pad-portrait-after-landscape-edit")
    }

    /// 横に持っているときは、グループの中身の配置も横画面: 横の並びのグループの中身（Side）が、横に持って読める向きで出る。
    /// 縦の並びのグループの中身（Child）は出ない
    func testPadGroupContentsInLandscape() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch(["-GeodeSampleBoard"])
        try padOnly(app)
        waitForLandscapeWindow(app)
        app.buttons["編集"].tap()
        let folder = app.staticTexts["Folder"]
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        folder.tap()

        XCTAssertTrue(app.buttons["geode-editing-group"].waitForExistence(timeout: 5))
        let side = app.staticTexts["Side"]
        XCTAssertTrue(side.waitForExistence(timeout: 5), "横の並びのグループの中身が出る")
        XCTAssertFalse(app.staticTexts["Child"].exists, "縦の並びのグループの中身は出ない")
        // 名前が横書きのまま横長に見える = 横に持って読める向き
        XCTAssertGreaterThan(side.frame.width, side.frame.height, "中身は横画面の向きで出る")
        capture(app, "12-pad-group-edit-landscape")
        app.buttons["編集を完了"].tap()
    }

    /// 比較用: 以前と同じ iOS の回転のまま（-GeodeSystemRotation）。録画で四隅が黒く見えるかを見比べる。判定はしない
    func testPadSystemRotationBaseline() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-GeodeSampleBoard", "-GeodeSystemRotation"])
        try padOnly(app)
        sleep(2)
        rotate(to: .landscapeLeft, "system")
        waitForLandscapeWindow(app)
    }

    /// 起動時間の計測。時間がかかるので、環境変数 GEODE_PERF=1 のときだけ実行する
    /// （xcodebuild では TEST_RUNNER_GEODE_PERF=1 を付ける）
    func testLaunchPerformance() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GEODE_PERF"] == "1", "GEODE_PERF=1 のときだけ計測")
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launchArguments += ["-GeodeUITesting"]
            app.launch()
        }
    }
}
