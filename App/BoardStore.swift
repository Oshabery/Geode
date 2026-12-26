import SwiftUI
import WidgetKit
import MediaPlayer

@MainActor
final class BoardStore: ObservableObject {
    @Published var board: Board {
        didSet {
            SharedStorage.save(board)
            // ページが減ったら、残っているページへ移る
            if currentPage >= board.pageCount { currentPage = board.pageCount - 1 }
            WidgetCenter.shared.reloadAllTimelines()
            // 新しく置いたオン / オフのボタンも、すぐに実際の状態で表示する
            refreshDirectStates()
        }
    }
    /// ウィジェットからグループを開く要求
    @Published var requestedGroup: UUID?
    @Published var errorMessage: String?
    /// グループ階層を開いている間 true（ContentView がグリッドを最前面に描くために使う）
    @Published var groupLayerOpen = false
    /// 編集モードで中身を配置しているグループのマス（nil ならホーム階層を編集中）。
    /// グループの中身はホーム画面と同じグリッドの上で、アクションと同じ操作で配置する（ユーザーの指定）
    @Published var editingGroupSlot: Int?
    /// 表示しているページ（0 が 1 ページ目）。次に開いたときも同じページから始める
    @Published var currentPage: Int {
        didSet {
            if currentPage != oldValue {
                UserDefaults.standard.set(currentPage, forKey: Self.currentPageKey)
                editingGroupSlot = nil
            }
        }
    }
    /// 通常モードで、ページの点を押してページを切り替える要求（`LauncherGridView` が横へすべらせて切り替える）
    @Published var pageRequest: Int?
    private static let currentPageKey = "currentPage"
    /// 最後に実行したショートカット名（失敗して戻ってきたときの表示用）
    private var lastShortcutName = ""

    /// Geode で直接操作するスイッチの実際の状態（キーは DirectKind.rawValue）
    @Published private(set) var directStates: [String: Bool] = [:]
    private var musicNotificationsStarted = false
    /// ショートカット経由のスイッチの状態（Geode の推定値）。キーは LaunchItem.id の文字列。
    /// 盤面と分けて保存する（切り替えのたびに board.json とウィジェットを更新しないため）
    @Published private(set) var toggleStates: [String: Bool]
    /// ショートカットの成功通知を待っているスイッチ
    private var pendingToggleID: UUID?
    private static let toggleStatesKey = "toggleStates"

    init() {
        var loaded = SharedStorage.loadBoard()
        if !SharedStorage.isUITesting, Self.fixSavedSchemes(&loaded, defaults: .standard) {
            SharedStorage.save(loaded) // init の中では didSet が動かないので、ここで保存する
        }
        board = loaded
        // UI テストは毎回 1 ページ目から始める
        let savedPage = SharedStorage.isUITesting ? 0 : UserDefaults.standard.integer(forKey: Self.currentPageKey)
        currentPage = min(max(savedPage, 0), loaded.pageCount - 1)
        toggleStates = (UserDefaults.standard.dictionary(forKey: Self.toggleStatesKey) as? [String: Bool]) ?? [:]
        cleanUpIcons()
        // どこから実行しても（テスト起動を含む）状態を読み直す
        NotificationCenter.default.addObserver(forName: SystemActions.directActionPerformed, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDirectStates()
                // ミュージックの状態は少し遅れて変わるので、念のため読み直す
                try? await Task.sleep(for: .milliseconds(600))
                self?.refreshDirectStates()
            }
        }
        refreshDirectStates()
    }

    /// 辞書のスキームを直す前に置いたアイコンの URL を、一度だけ直す。変えたら true。
    /// 一度だけなのは、利用者があとから自分で URL を変えたときに書き戻さないため（済みの印は 1 件ずつ付ける）
    private static let savedSchemeFixes: [(key: String, old: String, new: String)] = [
        // 日本版のスキームに直す（どちらもユーザーの指定）
        ("fixedArknightsJPScheme", "arknights://", "arknightsjp://"),
        ("fixedEndfieldJPScheme", "endfield://", "endfieldjp://"),
    ]

    static func fixSavedSchemes(_ board: inout Board, defaults: UserDefaults) -> Bool {
        // 盤面が空のとき（まだ何も置いていない・読めなかった）は、済みにしない
        guard !board.topLevelItems.isEmpty else { return false }
        var changed = false
        for fix in savedSchemeFixes where !defaults.bool(forKey: fix.key) {
            defaults.set(true, forKey: fix.key)
            if board.replaceURL(fix.old, with: fix.new) { changed = true }
        }
        return changed
    }

    // MARK: スイッチ

    /// スイッチとして表示するアイテムの状態。スイッチでなければ nil
    func switchState(for item: LaunchItem) -> Bool? {
        guard SystemActions.isSwitch(item) else { return nil }
        if let kind = SystemActions.directKind(item.urlString) { return directStates[kind.rawValue] ?? false }
        return toggleStates[item.id.uuidString] ?? (item.toggleStartsOn ?? false)
    }

    /// 実行せずに状態だけ直す（Geode の外で切り替えて表示がずれたとき用）
    func setSwitchState(_ item: LaunchItem, _ on: Bool) {
        toggleStates[item.id.uuidString] = on
        UserDefaults.standard.set(toggleStates, forKey: Self.toggleStatesKey)
    }

    /// ショートカット経由のスイッチ（状態を推定しているもの）の一覧
    var estimatedSwitches: [LaunchItem] {
        var result: [LaunchItem] = []
        for item in board.topLevelItems {
            result.append(item)
            result.append(contentsOf: item.children.values)
        }
        // 横の配置は縦のコピーとして同じアイテムを持つので、1 つにまとめる
        var seen = Set<UUID>()
        return result.filter {
            SystemActions.isSwitch($0) && SystemActions.directKind($0.urlString) == nil && seen.insert($0.id).inserted
        }
    }

    /// 盤面で使われている「Geode で直接」のスイッチの実際の状態を読み直す。
    /// 前面に戻ったとき・操作したときに呼ぶ（ライトは Geode を離れると消えるため）
    func refreshDirectStates() {
        var kinds = Set<DirectKind>()
        for item in board.topLevelItems {
            for i in [item] + Array(item.children.values) {
                if let kind = SystemActions.directKind(i.urlString), kind.isSwitch { kinds.insert(kind) }
            }
        }
        // ミュージックを使うときだけ再生状態の通知を受け取る（使わない人に許可を求めないため）
        if kinds.contains(.musicPlayPause) && !musicNotificationsStarted {
            musicNotificationsStarted = true
            let player = MPMusicPlayerController.systemMusicPlayer
            player.beginGeneratingPlaybackNotifications()
            NotificationCenter.default.addObserver(forName: .MPMusicPlayerControllerPlaybackStateDidChange,
                                                   object: player, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshDirectStates() }
            }
        }
        var states: [String: Bool] = [:]
        for kind in kinds {
            states[kind.rawValue] = SystemActions.readState(kind) ?? false
        }
        if states != directStates { directStates = states }
    }

    // MARK: 起動

    func launch(_ item: LaunchItem) {
        let raw = item.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw) else {
            errorMessage = "「\(item.name)」の URL が正しくありません。"
            return
        }
        // 開いた時点で確認したとみなして、通知バッジを外す
        if BadgeRing.enabled && item.showBadge == true {
            var updated = board
            if updated.clearBadge(item.id) { board = updated }
        }
        // オン / オフのスイッチは押した瞬間にカチッとした触覚を返す
        let isSwitch = SystemActions.isSwitch(item)
        if isSwitch {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1.0)
        }
        // ライトなど Geode 自身が実行する操作（状態は directActionPerformed 通知で読み直す）
        let builtIn = SystemActions.performIfBuiltIn(url)
        if builtIn.handled {
            if let error = builtIn.error { errorMessage = error }
            return
        }
        if url.scheme == "shortcuts" {
            lastShortcutName = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "name" }?.value ?? ""
            // スイッチの表示は、ショートカットが成功して geode:// に戻ってきたときに切り替える
            pendingToggleID = isSwitch ? item.id : nil
        } else {
            pendingToggleID = nil
        }
        UIApplication.shared.open(url, options: [:]) { [weak self] ok in
            if !ok {
                Task { @MainActor in
                    self?.pendingToggleID = nil
                    // アプリに結び付いた公式のリンクがあれば試す（アプリで開けるときだけ。Safari では開かない）
                    if let link = AppCatalog.fallbackLink(for: raw),
                       await UIApplication.shared.open(link, options: [.universalLinksOnly: true]) { return }
                    self?.errorMessage = "「\(item.name)」を開けませんでした。\nアプリが未インストールか、URL スキームが違う可能性があります。\n\(raw)"
                }
            }
        }
    }

    func handle(_ url: URL) {
        // ショートカットの実行に失敗して戻ってきた
        // ショートカットが成功して戻ってきた（geode:// のみ）: 待っていたスイッチを切り替える
        if url.scheme == "geode", (url.host ?? "").isEmpty {
            if let id = pendingToggleID, let item = board.find(id) {
                setSwitchState(item, !(switchState(for: item) ?? false))
            }
            pendingToggleID = nil
            return
        }
        if url.scheme == "geode", url.host == SystemActions.shortcutErrorHost {
            pendingToggleID = nil
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let detail = query.first { $0.name == "errorMessage" }?.value
            errorMessage = "ショートカット「\(lastShortcutName)」を実行できませんでした。\n"
                + (detail ?? "ショートカット App に同じ名前のショートカットがあるか確認してください。")
            return
        }
        guard url.scheme == "geode",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let idString = comps.queryItems?.first(where: { $0.name == "id" })?.value,
              let id = UUID(uuidString: idString),
              let item = board.find(id) else { return }
        if item.kind == .group {
            requestedGroup = id
        } else {
            // シーンがアクティブになるのを少し待ってから外部アプリへ
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.launch(item) }
        }
    }

    // MARK: 自動検出

    /// 検出できたアプリを空きマスへ一括配置。追加件数を返す。
    func addDetectedApps(for orientation: BoardOrientation = .portrait) async -> Int {
        var existing = Set<String>()
        for item in board.topLevelItems {
            existing.insert(item.urlString)
            for c in item.children.values { existing.insert(c.urlString) }
        }
        var added = 0
        let pageIndex = currentPage
        for app in CatalogStore.shared.detected where !existing.contains(app.scheme) {
            var page = board.slots(for: orientation, page: pageIndex)
            guard let free = (0..<board.layout(for: orientation, page: pageIndex).capacity).first(where: { page[$0] == nil })
            else { break }
            var item = LaunchItem(kind: .action, name: app.name, urlString: app.scheme, symbol: app.symbol)
            item.iconFile = await IconService.icon(for: app)
            page[free] = item
            board.setSlots(page, for: orientation, page: pageIndex)
            added += 1
        }
        return added
    }

    // MARK: レイアウト

    // MARK: トレイ

    /// トレイの項目をタップしたとき: 中身を配置しているグループがあればその中（グループのマスに近い空き）、
    /// なければホームの最初の空きマスに置く。置けなければ false
    func addFromTray(_ entry: TrayEntry, orientation: BoardOrientation) -> Bool {
        let item = entry.makeItem()
        var page = board.slots(for: orientation, page: currentPage)
        let layout = board.layout(for: orientation, page: currentPage)
        if let slot = editingGroupSlot, var group = page[slot], group.kind == .group {
            guard let free = GridDrop.nearestFreeSlots(around: slot, occupied: Set(group.children.keys), layout: layout).first
            else { return false }
            group.children[free] = item
            page[slot] = group
        } else {
            guard let free = (0..<layout.capacity).first(where: { page[$0] == nil }) else { return false }
            page[free] = item
        }
        board.setSlots(page, for: orientation, page: currentPage)
        loadTrayIcon(entry, for: item.id)
        return true
    }

    // MARK: ページ

    /// 隣のページへ（編集モード・ページの点から）。端なら何もせず false
    @discardableResult
    func showPage(_ page: Int) -> Bool {
        guard page != currentPage, (0..<board.pageCount).contains(page) else { return false }
        currentPage = page
        return true
    }

    /// ページを足してそこへ移る。duplicate なら今のページの並びを写す。上限なら false
    func addPage(duplicate: Bool) -> Bool {
        var b = board
        // 行と列は今のページと同じで始める（あとでページごとに変えられる）
        guard let page = b.addPage(copying: duplicate ? currentPage : nil,
                                   layout: b.layout(for: .portrait, page: currentPage)) else { return false }
        board = b
        currentPage = page
        return true
    }

    /// 今のページを消す（1 ページ目は消さない）。消したら 1 つ前のページへ移る
    func removeCurrentPage() -> Bool {
        let page = currentPage
        var b = board
        guard b.removePage(page) else { return false }
        currentPage = page - 1
        board = b
        return true
    }

    /// 編集モードでアイコンを画面の端まで運んだとき: 今のページの slot のアイテムを、隣のページの空きマスへ移してそこへ移る。
    /// 移す先が無い・空きが無いときは何も変えずに false
    func moveItem(at slot: Int, orientation: BoardOrientation, toPage target: Int) -> Bool {
        guard target != currentPage, (0..<board.pageCount).contains(target) else { return false }
        var b = board
        var source = b.slots(for: orientation, page: currentPage)
        var destination = b.slots(for: orientation, page: target)
        guard let item = source[slot],
              let free = (0..<b.layout(for: orientation, page: target).capacity).first(where: { destination[$0] == nil })
        else { return false }
        source[slot] = nil
        destination[free] = item
        b.setSlots(source, for: orientation, page: currentPage)
        b.setSlots(destination, for: orientation, page: target)
        board = b
        currentPage = target
        return true
    }

    /// トレイのアプリを置いた後、App Store のアイコンを取ってきて差し替える（取れなければシンボルのまま）
    func loadTrayIcon(_ entry: TrayEntry, for id: UUID) {
        guard let app = entry.app else { return }
        Task {
            guard let file = await IconService.icon(for: app) else { return }
            var b = board
            if b.setIcon(file, forItem: id) { board = b }
        }
    }

    /// 今のページの行列数を変更（ページごと。縦と横で共通なので、iPad の横画面の配置も一緒に移す）。
    /// どちらかが収まらない場合は変えずに false
    func applyLayout(_ new: GridLayout) -> Bool {
        var b = board
        guard b.changeLayout(to: new, page: currentPage) else { return false }
        board = b
        return true
    }

    // MARK: 編集前に戻す

    /// 編集モードに入ったときの盤面とページ（「編集前に戻す」で使う）
    private(set) var editSnapshot: (board: Board, page: Int)?

    func beginEditing() {
        editSnapshot = (board, currentPage)
    }

    func endEditing() {
        editSnapshot = nil
    }

    /// 編集モードに入ってから盤面を変えたか
    var editChanged: Bool {
        guard let snapshot = editSnapshot else { return false }
        return snapshot.board != board
    }

    /// 編集モードに入る前の盤面に戻す（追加・削除・移動・行と列・ページの追加や削除をすべて取り消す）
    func revertEditing() {
        guard let snapshot = editSnapshot else { return }
        editingGroupSlot = nil
        board = snapshot.board
        currentPage = min(snapshot.page, board.pageCount - 1)
    }

    /// 盤面をまるごと置き換える（設定画面の「編集前に戻す」用）
    func restore(_ snapshot: Board) {
        editingGroupSlot = nil
        board = snapshot
    }

    private func cleanUpIcons() {
        let used = board.referencedIconFiles
        let files = (try? FileManager.default.contentsOfDirectory(atPath: SharedStorage.iconsDir.path)) ?? []
        for f in files where !used.contains(f) {
            try? FileManager.default.removeItem(at: SharedStorage.iconURL(f))
        }
    }
}
