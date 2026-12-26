import Foundation

enum ItemKind: String, Codable {
    case action, group
}

/// グリッドの 1 マスに置かれるもの。group は children に「1 レイヤー上」のグリッドを持つ。
struct LaunchItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: ItemKind
    var name: String
    var urlString: String = ""
    var symbol: String = "app.dashed"
    /// 共有コンテナ内 icons/ のファイル名。nil なら symbol を表示。
    var iconFile: String? = nil
    /// スロット番号 → アイテム（group のみ使用）
    var children: [Int: LaunchItem] = [:]
    /// シンボルアイコンのベース色（HSB の "h,s,b" 文字列）。nil なら UI の色を薄くしたもの
    var baseColor: String? = nil
    /// オン / オフのスイッチとして表示するか（ショートカット経由の操作用。ライトは URL から自動判定）
    var isToggle: Bool? = nil
    /// スイッチの状態がまだ記録されていないときの初期値（Wi-Fi など普段オンのもの用）
    var toggleStartsOn: Bool? = nil
    /// 通知バッジ（赤い点）を表示するか。未読などの目印として利用者が自分で付け外しする
    /// （iOS ではほかのアプリの未読を読み取れないため、自動では付かない）
    var showBadge: Bool? = nil
}

struct GridLayout: Codable, Hashable {
    var columns = 3
    var rows = 6
    var capacity: Int { columns * rows }
}

/// 2 ページ目以降の配置（iPhone のホーム画面のページと同じ考え方。ユーザーの指定: 配置を 2 パターン目以降も作って切り替える）。
/// 行と列は 1 ページ目と共通。横の配置は nil の間は縦と同じ
struct BoardPage: Codable, Hashable {
    var slots: [Int: LaunchItem] = [:]
    var landscapeSlots: [Int: LaunchItem]? = nil
    /// このページの行と列（ユーザーの指定: ページごとに決められる）。nil は 1 ページ目と同じ
    /// （行と列がページごとになる前に作ったページ用。1 ページ目の行と列を変えるときに、その時点の値で固定する）
    var layout: GridLayout? = nil
}

/// 盤面の向き。iPad の横画面だけ別の配置を持てる（iPhone は常に縦）
enum BoardOrientation: Hashable {
    case portrait, landscape
}

struct Board: Codable, Equatable {
    var layout = GridLayout()
    var slots: [Int: LaunchItem] = [:]
    /// 画面下部の 3 つのボタン（0...2）。既存の board.json に無くても読めるよう Optional
    var dock: [Int: LaunchItem]? = nil
    /// iPad の横画面のアイコンの配置。グリッド（行と列）は縦と共通で、アイコンの位置だけが縦と別。
    /// nil の間は縦の配置と同じ。横画面で最初に編集したときに保存する。既存の board.json に無くても読めるよう Optional
    var landscapeSlots: [Int: LaunchItem]? = nil
    /// landscapeSlots が「縦と同じ行と列のグリッド」用に保存されたものか。
    /// 以前（横画面で行と列を入れ替えていた頃）に保存した横の配置はマス番号の意味が違うので使わない（データは消さずに残す）
    var landscapeSharesGrid: Bool? = nil
    /// 以前の版で保存していた横画面の行と列（今は使わない。読み書きできるように残す）
    var landscapeLayout: GridLayout? = nil
    /// 2 ページ目以降。1 ページ目は上の slots / landscapeSlots（以前の board.json のまま読めるよう、ここは Optional）
    var extraPages: [BoardPage]? = nil

    static let dockCount = 3
    /// ページの数の上限
    static let maxPages = 5

    /// ページの数（1 ページ目を含む）
    var pageCount: Int { 1 + (extraPages?.count ?? 0) }

    /// 設定できる行・列の範囲（ユーザーの指定: どれも 1 まで減らせる）。横画面の配置もこの範囲に収める
    static let padColumns = 1...8
    static let padRows = 1...10
    static let phoneColumns = 1...5
    static let phoneRows = 1...8

    /// グリッド（縦・横）とドックの全アイテム（グループの中身は含まない）。
    /// 横の配置は縦の配置のコピーとして始まるので、同じアイテムが 2 回入ることがある
    var topLevelItems: [LaunchItem] {
        var items = Array(slots.values) + Array((landscapeSlots ?? [:]).values) + Array((dock ?? [:]).values)
        for page in extraPages ?? [] {
            items += Array(page.slots.values) + Array((page.landscapeSlots ?? [:]).values)
        }
        return items
    }

    // MARK: 向きごとの配置

    /// 横画面用の配置を持っているか（今のグリッド用に保存されたものだけ）
    var hasLandscapeArrangement: Bool { landscapeSharesGrid == true && landscapeSlots != nil }

    /// ページの行と列（縦と横で共通）。1 ページ目は layout、2 ページ目以降はそのページの layout（無ければ 1 ページ目と同じ）
    func layout(for orientation: BoardOrientation, page: Int = 0) -> GridLayout {
        if page > 0, let pages = extraPages, pages.indices.contains(page - 1), let own = pages[page - 1].layout {
            return own
        }
        return layout
    }

    /// 向きごと・ページごとのアイコンの配置。横の配置がまだ無ければ縦と同じ。無いページは空
    func slots(for orientation: BoardOrientation, page: Int = 0) -> [Int: LaunchItem] {
        if page > 0 {
            guard let pages = extraPages, pages.indices.contains(page - 1) else { return [:] }
            let p = pages[page - 1]
            if orientation == .landscape, let landscape = p.landscapeSlots { return landscape }
            return p.slots
        }
        if orientation == .landscape, hasLandscapeArrangement, let landscape = landscapeSlots { return landscape }
        return slots
    }

    /// 向きごと・ページごとの配置を書き換える。横画面を初めて書き換えたときから、横は縦と別の配置になる
    mutating func setSlots(_ newSlots: [Int: LaunchItem], for orientation: BoardOrientation, page: Int = 0) {
        if page > 0 {
            guard var pages = extraPages, pages.indices.contains(page - 1) else { return }
            switch orientation {
            case .portrait: pages[page - 1].slots = newSlots
            case .landscape: pages[page - 1].landscapeSlots = newSlots
            }
            extraPages = pages
            return
        }
        switch orientation {
        case .portrait:
            slots = newSlots
        case .landscape:
            landscapeSlots = newSlots
            landscapeSharesGrid = true
        }
    }

    // MARK: ページ

    /// ページを最後に足す。source を渡すとそのページの並び（縦と、別にしてあれば横も）を写す。
    /// 足したページの番号を返す。上限に達していれば nil
    @discardableResult
    mutating func addPage(copying source: Int? = nil, layout pageLayout: GridLayout? = nil) -> Int? {
        guard pageCount < Self.maxPages else { return nil }
        var page = BoardPage()
        // 行と列: 指定があればそれ、複製なら元のページと同じ、どちらでもなければ 1 ページ目と同じ
        page.layout = pageLayout ?? source.map { layout(for: .portrait, page: $0) } ?? layout
        if let source {
            page.slots = slots(for: .portrait, page: source)
            let hasLandscape: Bool
            if source == 0 {
                hasLandscape = hasLandscapeArrangement
            } else if let pages = extraPages, pages.indices.contains(source - 1) {
                hasLandscape = pages[source - 1].landscapeSlots != nil
            } else {
                hasLandscape = false
            }
            if hasLandscape { page.landscapeSlots = slots(for: .landscape, page: source) }
        }
        extraPages = (extraPages ?? []) + [page]
        return pageCount - 1
    }

    /// 2 ページ目以降を消す。1 ページ目（ウィジェットが使う並び）は消さない。消したら true
    @discardableResult
    mutating func removePage(_ page: Int) -> Bool {
        guard page > 0, var pages = extraPages, pages.indices.contains(page - 1) else { return false }
        pages.remove(at: page - 1)
        extraPages = pages.isEmpty ? nil : pages
        return true
    }

    /// 行列数を変える（縦と横で共通なので、横画面の配置も一緒に移す）。同じ行・列の位置へ移し、
    /// はみ出したものは空きマスへ詰める。どちらかが収まらない場合は変えずに false
    /// ページの行と列を変える（ユーザーの指定: ページごと）。そのページの縦と横の並びを一緒に移す。
    /// どちらかが収まらない場合は何も変えずに false
    mutating func changeLayout(to new: GridLayout, page: Int = 0) -> Bool {
        let old = layout(for: .portrait, page: page)
        if page > 0 {
            guard var pages = extraPages, pages.indices.contains(page - 1) else { return false }
            var target = pages[page - 1]
            // 収まるか先に確かめてから書き換える（途中で失敗して一部だけ変わらないように）
            guard let portrait = Self.remapPage(target.slots, from: old, to: new) else { return false }
            if let current = target.landscapeSlots {
                guard let moved = Self.remapPage(current, from: old, to: new) else { return false }
                target.landscapeSlots = moved
            }
            target.slots = portrait
            target.layout = new
            pages[page - 1] = target
            extraPages = pages
            return true
        }
        guard let portrait = Self.remapPage(slots, from: old, to: new) else { return false }
        var landscape: [Int: LaunchItem]? = nil
        if hasLandscapeArrangement, let current = landscapeSlots {
            guard let moved = Self.remapPage(current, from: old, to: new) else { return false }
            landscape = moved
        }
        // 1 ページ目と同じ行と列を使っていたページ（行と列がページごとになる前に作ったもの）は、今の行と列のまま残す
        if var pages = extraPages {
            for i in pages.indices where pages[i].layout == nil { pages[i].layout = old }
            extraPages = pages
        }
        if let landscape { landscapeSlots = landscape }
        layout = new
        slots = portrait
        return true
    }

    /// 1 画面分の配置（グループの中身も）を新しい行列数へ移す。収まらない場合は nil
    static func remapPage(_ slots: [Int: LaunchItem], from old: GridLayout, to new: GridLayout) -> [Int: LaunchItem]? {
        guard var top = remap(slots, from: old, to: new, reserved: nil) else { return nil }
        for (slot, item) in top where item.kind == .group {
            guard let kids = remap(item.children, from: old, to: new, reserved: slot) else { return nil }
            top[slot]?.children = kids
        }
        return top
    }

    private static func remap(_ slots: [Int: LaunchItem], from old: GridLayout, to new: GridLayout,
                              reserved: Int?) -> [Int: LaunchItem]? {
        var result: [Int: LaunchItem] = [:]
        var overflow: [LaunchItem] = []
        for (i, item) in slots.sorted(by: { $0.key < $1.key }) {
            let r = i / old.columns, c = i % old.columns
            let target = r * new.columns + c
            if r < new.rows, c < new.columns, target != reserved {
                result[target] = item
            } else {
                overflow.append(item)
            }
        }
        for item in overflow {
            guard let free = (0..<new.capacity).first(where: { result[$0] == nil && $0 != reserved })
            else { return nil }
            result[free] = item
        }
        return result
    }

    /// ID のアイテム（グループの中、縦・横の並びのどちらでも）のアイコン画像を差し替える。見つかったら true
    @discardableResult
    mutating func setIcon(_ file: String, forItem id: UUID) -> Bool {
        var found = Self.setIcon(file, forItem: id, in: &slots)
        if var landscape = landscapeSlots {
            if Self.setIcon(file, forItem: id, in: &landscape) { found = true }
            landscapeSlots = landscape
        }
        if var pages = extraPages {
            for i in pages.indices {
                if Self.setIcon(file, forItem: id, in: &pages[i].slots) { found = true }
                if var landscape = pages[i].landscapeSlots {
                    if Self.setIcon(file, forItem: id, in: &landscape) { found = true }
                    pages[i].landscapeSlots = landscape
                }
            }
            extraPages = pages
        }
        return found
    }

    private static func setIcon(_ file: String, forItem id: UUID, in slots: inout [Int: LaunchItem]) -> Bool {
        var found = false
        for key in Array(slots.keys) {
            guard var item = slots[key] else { continue }
            if item.id == id {
                item.iconFile = file
                found = true
            }
            if !item.children.isEmpty, setIcon(file, forItem: id, in: &item.children) { found = true }
            slots[key] = item
        }
        return found
    }

    /// 開く URL が `old` とまったく同じアイテムを `new` に変える（縦・横・全ページ・グループの中・ドックのすべて）。変えたら true
    @discardableResult
    mutating func replaceURL(_ old: String, with new: String) -> Bool {
        var changed = Self.replaceURL(old, with: new, in: &slots)
        if var landscape = landscapeSlots {
            if Self.replaceURL(old, with: new, in: &landscape) { changed = true }
            landscapeSlots = landscape
        }
        if var docked = dock {
            if Self.replaceURL(old, with: new, in: &docked) { changed = true }
            dock = docked
        }
        if var pages = extraPages {
            for i in pages.indices {
                if Self.replaceURL(old, with: new, in: &pages[i].slots) { changed = true }
                if var landscape = pages[i].landscapeSlots {
                    if Self.replaceURL(old, with: new, in: &landscape) { changed = true }
                    pages[i].landscapeSlots = landscape
                }
            }
            extraPages = pages
        }
        return changed
    }

    private static func replaceURL(_ old: String, with new: String, in slots: inout [Int: LaunchItem]) -> Bool {
        var changed = false
        for key in Array(slots.keys) {
            guard var item = slots[key] else { continue }
            if item.urlString == old {
                item.urlString = new
                changed = true
            }
            if !item.children.isEmpty, replaceURL(old, with: new, in: &item.children) { changed = true }
            slots[key] = item
        }
        return changed
    }

    func find(_ id: UUID) -> LaunchItem? {
        for item in topLevelItems {
            if item.id == id { return item }
            if let child = item.children.values.first(where: { $0.id == id }) { return child }
        }
        return nil
    }

    /// 通知バッジを外す（縦・横のグリッド・グループの中・ドックのどこにあっても、同じアイテムをすべて）。外したら true
    @discardableResult
    mutating func clearBadge(_ id: UUID) -> Bool {
        var cleared = Self.clearBadge(id, in: &slots)
        if var landscape = landscapeSlots {
            if Self.clearBadge(id, in: &landscape) { cleared = true }
            landscapeSlots = landscape
        }
        if var docked = dock {
            if Self.clearBadge(id, in: &docked) { cleared = true }
            dock = docked
        }
        if var pages = extraPages {
            for i in pages.indices {
                if Self.clearBadge(id, in: &pages[i].slots) { cleared = true }
                if var landscape = pages[i].landscapeSlots {
                    if Self.clearBadge(id, in: &landscape) { cleared = true }
                    pages[i].landscapeSlots = landscape
                }
            }
            extraPages = pages
        }
        return cleared
    }

    private static func clearBadge(_ id: UUID, in slots: inout [Int: LaunchItem]) -> Bool {
        var cleared = false
        for key in slots.keys {
            if slots[key]?.id == id, slots[key]?.showBadge != nil {
                slots[key]?.showBadge = nil
                cleared = true
            }
            if let childKey = slots[key]?.children.first(where: { $0.value.id == id })?.key,
               slots[key]?.children[childKey]?.showBadge != nil {
                slots[key]?.children[childKey]?.showBadge = nil
                cleared = true
            }
        }
        return cleared
    }

    var groups: [LaunchItem] {
        slots.sorted { $0.key < $1.key }.map(\.value).filter { $0.kind == .group }
    }

    var referencedIconFiles: Set<String> {
        var s = Set<String>()
        for item in topLevelItems {
            if let f = item.iconFile { s.insert(f) }
            for c in item.children.values { if let f = c.iconFile { s.insert(f) } }
        }
        return s
    }
}

/// アプリ本体とウィジェットで共有する保存領域（App Group）。
/// 編集モードのドラッグで、落としたときの並びの変え方（入れ替え、グループに入れる、新しいグループを作る）
enum GridDrop {
    /// center のマスから近い順の空きマス（center 自身と使用中のマスは除く）。距離が同じなら番号の小さい順
    static func nearestFreeSlots(around center: Int, occupied: Set<Int>, layout: GridLayout) -> [Int] {
        let cr = center / layout.columns, cc = center % layout.columns
        return (0..<layout.capacity)
            .filter { $0 != center && !occupied.contains($0) }
            .sorted { a, b in
                let da = (a / layout.columns - cr) * (a / layout.columns - cr) + (a % layout.columns - cc) * (a % layout.columns - cc)
                let db = (b / layout.columns - cr) * (b / layout.columns - cr) + (b % layout.columns - cc) * (b % layout.columns - cc)
                return da == db ? a < b : da < db
            }
    }

    /// 2 つのマスの中身を入れ替える（片方が空でもよい）
    static func swap(_ slots: inout [Int: LaunchItem], _ a: Int, _ b: Int) {
        let moving = slots[a]
        slots[a] = slots[b]
        slots[b] = moving
    }

    /// 重ねて「グループに入れる / 新しいグループを作る」ができるか: アクションを、別のアイテムの上に落としたとき
    /// （グループの中にグループは作れない）
    static func canMerge(_ slots: [Int: LaunchItem], moving from: Int, onto to: Int) -> Bool {
        guard from != to, let moving = slots[from], moving.kind == .action, slots[to] != nil else { return false }
        return true
    }

    /// from のアクションを to に重ねる。to がグループならその中の空きマス（グループのマスに近い順）へ入れ、
    /// アクションなら 2 つを中身にした新しいグループを to に作る。入らない・できないときは何も変えずに false
    @discardableResult
    static func merge(_ slots: inout [Int: LaunchItem], moving from: Int, onto to: Int, layout: GridLayout) -> Bool {
        guard canMerge(slots, moving: from, onto: to), let moving = slots[from], var target = slots[to] else { return false }
        if target.kind == .group {
            guard let free = nearestFreeSlots(around: to, occupied: Set(target.children.keys), layout: layout).first
            else { return false }
            target.children[free] = moving
            slots[to] = target
        } else {
            let free = nearestFreeSlots(around: to, occupied: [], layout: layout)
            guard free.count >= 2 else { return false }
            var group = LaunchItem(kind: .group, name: "グループ", symbol: "square.grid.2x2")
            group.children = [free[0]: target, free[1]: moving]
            slots[to] = group
        }
        slots[from] = nil
        return true
    }

    /// group のマスのグループから出したアイテムを置くマス（グループに一番近い空き）。いっぱいなら nil
    static func slotOutside(_ slots: [Int: LaunchItem], group: Int, layout: GridLayout) -> Int? {
        nearestFreeSlots(around: group, occupied: Set(slots.keys), layout: layout).first
    }

    /// グループの中身（child のマス）を、グループの外の一番近い空きマスへ出す。edited を渡すとその内容で出す。
    /// 空きマスが無い・中身が無いときは何も変えずに false（空になったグループは残す）
    @discardableResult
    static func takeOut(_ slots: inout [Int: LaunchItem], child: Int, from group: Int, layout: GridLayout,
                        edited: LaunchItem? = nil) -> Bool {
        guard var source = slots[group], source.kind == .group, let item = source.children[child],
              let free = slotOutside(slots, group: group, layout: layout) else { return false }
        source.children[child] = nil
        slots[group] = source
        slots[free] = edited ?? item
        return true
    }
}

enum SharedStorage {
    /// project.yml の App Group と必ず一致させる
    static let appGroup = "group.com.oshabery.geode"

    /// UI テスト中か（起動引数 -GeodeUITesting）。このときは本来のデータに触れないよう一時フォルダを使う
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-GeodeUITesting")

    /// UI テスト用の一時フォルダ。起動ごとに空から始める
    private static let uiTestingContainer: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GeodeUITesting", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// 本来の保存先（App Group。使えないときは書類フォルダ）
    static var appContainer: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var container: URL {
        isUITesting ? uiTestingContainer : appContainer
    }
    static var boardURL: URL { container.appendingPathComponent("board.json") }
    static var iconsDir: URL {
        let dir = container.appendingPathComponent("icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func iconURL(_ file: String) -> URL { iconsDir.appendingPathComponent(file) }

    static func loadBoard() -> Board {
        // UI テスト用の見本の盤面（-GeodeSampleBoard）: 縦と横で並びの違うアイコンを置く
        if isUITesting, ProcessInfo.processInfo.arguments.contains("-GeodeSampleBoard") {
            return sampleBoard
        }
        guard let data = try? Data(contentsOf: boardURL),
              let board = try? JSONDecoder().decode(Board.self, from: data) else { return Board() }
        return board
    }

    private static var sampleBoard: Board {
        func item(_ name: String, _ symbol: String) -> LaunchItem {
            LaunchItem(kind: .action, name: name, urlString: "geode://brightness", symbol: symbol)
        }
        let a = item("Alpha", "star.fill"), b = item("Bravo", "heart.fill"), c = item("Charlie", "bolt.fill")
        let d = item("Delta", "leaf.fill"), e = item("Echo", "moon.fill")
        // グループ（中身の配置の確認用）。中身はグループのマスのまわりに置く
        var group = LaunchItem(kind: .group, name: "Folder", symbol: "square.grid.2x2")
        group.children = [9: item("Child", "sparkles")]
        var board = Board()
        // 縦だけにあるアイコン（Delta）と横だけにあるアイコン（Echo）も置く（並びの切り替えで新しく作られるアイコンの確認用）
        // 横の並びのグループは、中身も横用（Side）
        var landscapeGroup = group
        landscapeGroup.children = [4: item("Side", "rectangle.landscape.rotate")]
        board.slots = [0: a, 1: b, 2: c, 7: d, 12: group]
        board.setSlots([15: a, 16: b, 17: c, 10: e, 1: landscapeGroup], for: .landscape)
        // 2 ページ目（ページの切り替えの確認用）
        if ProcessInfo.processInfo.arguments.contains("-GeodeSamplePages") {
            board.extraPages = [BoardPage(slots: [4: item("Page2", "2.circle.fill")])]
        }
        // 1 ページ目をマスの多いグリッドにして、アイコンで半分ほど埋める（-GeodeGrid 列x行。小さなウィンドウの確認用）
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-GeodeGrid"), i + 1 < arguments.count {
            let parts = arguments[i + 1].split(separator: "x").compactMap { Int($0) }
            if parts.count == 2 {
                board.layout = GridLayout(columns: parts[0], rows: parts[1])
                for slot in stride(from: 20, to: board.layout.capacity, by: 2) { board.slots[slot] = item("App\(slot)", "app.fill") }
                board.slots = board.slots.filter { $0.key < board.layout.capacity }
                board.landscapeSlots = nil
            }
        }
        return board
    }

    static func save(_ board: Board) {
        guard let data = try? JSONEncoder().encode(board) else { return }
        try? data.write(to: boardURL, options: .atomic)
    }
}
