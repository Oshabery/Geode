import SwiftUI

/// iPad の小さなウィンドウ用の「スライドで選ぶ」表示（ユーザーの指定: ウィンドウを小さくすると、
/// 行と列がウィンドウの大きさに合わせて変わり、横にスライドしてアプリを選べる）。
/// グリッドのマスが小さくなりすぎるとき（`CompactStrip.threshold` 未満）に、普段のグリッドの代わりに出す。
/// 並びは今のページのマスの番号順（左上から右へ、上から下へ）。横長のウィンドウでは必ず 1 行（ユーザーの指定）、
/// 縦長のウィンドウでは行の数が高さで決まる。入りきらない分は横へ続く（横にスクロール）。グループを押すと、その中身に入れ替わる（先頭の「‹」で戻る）
enum CompactStrip {
    /// 設定「小さなウィンドウではスライドで選ぶ」（iPad。既定オン）
    static let settingKey = "compactStrip"
    /// グリッドのマス（アイコン 100% の 1 辺）がこれより小さくなると、スライドで選ぶ表示にする（pt）
    static let threshold: CGFloat = 44
    /// アイコンの大きさの上限と下限（pt）
    static let iconMax: CGFloat = 60
    static let iconMin: CGFloat = 30
    /// アイコン同士の間隔（pt）
    static let spacing: CGFloat = 12
    /// アプリ名の高さ（pt）と、アイコンとの間
    static let labelHeight: CGFloat = 15
    static let labelGap: CGFloat = 3
    /// 1 行のときのアイコンの上限（縦に余裕があれば大きくする）と、上下に最低限あける距離（pt）
    static let singleRowIconMax: CGFloat = 84
    static let singleRowMargin: CGFloat = 3
    /// アイコンがこれより小さくなるなら、1 行のときはアプリ名を出さずにアイコンを大きくする（pt）
    static let labelIconMin: CGFloat = 40
    /// 横長のウィンドウの高さがこれより低いときは、上下の余白も使い、設定・アイコン・ページの点を横 1 列に置く（pt）
    static let lowHeight: CGFloat = 160

    /// 高さから、行の数・アイコンの大きさ・1 行の高さ・名前を出すかを決める（行の数は 1 以上。singleRow なら必ず 1）
    static func layout(height: CGFloat, showLabels: Bool, singleRow: Bool = false)
        -> (rows: Int, icon: CGFloat, rowHeight: CGFloat, labels: Bool) {
        let label = showLabels ? labelHeight + labelGap : 0
        if singleRow {
            let usable = max(height - 2 * singleRowMargin, 0)
            let labels = showLabels && usable - label >= labelIconMin
            let used = labels ? label : 0
            let icon = min(singleRowIconMax, max(iconMin, usable - used))
            return (1, icon, icon + used, labels)
        }
        let usable = max(height - spacing, 0)
        let rows = max(1, Int((usable + spacing) / (iconMax + label + spacing)))
        let perRow = (usable - CGFloat(rows - 1) * spacing) / CGFloat(rows)
        let icon = min(iconMax, max(iconMin, perRow - label))
        return (rows, icon, icon + label, showLabels)
    }

    /// 1 ページ分の並びを、マスの番号順に並べたもの
    static func ordered(_ slots: [Int: LaunchItem]) -> [LaunchItem] {
        slots.sorted { $0.key < $1.key }.map(\.value)
    }
}

struct CompactStripView: View {
    let orientation: BoardOrientation
    /// 必ず 1 行に並べる（横長のウィンドウ）
    var singleRow = false
    @EnvironmentObject private var store: BoardStore
    @AppStorage("showLabels") private var showLabels = true
    @AppStorage("uiStyle") private var uiStyle = UIStyle.standard.rawValue
    @AppStorage("labelWeight") private var labelWeight = Theme.defaultWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 中身を出しているグループ
    @State private var openGroupID: UUID?
    @State private var openHaptic = UIImpactFeedbackGenerator(style: .rigid)

    private var pageSlots: [Int: LaunchItem] { store.board.slots(for: orientation, page: store.currentPage) }

    private var openGroup: LaunchItem? {
        guard let id = openGroupID else { return nil }
        return pageSlots.values.first { $0.id == id && $0.kind == .group }
    }

    private var isGlow: Bool { uiStyle == UIStyle.glow.rawValue }

    var body: some View {
        GeometryReader { geo in
            let layout = CompactStrip.layout(height: geo.size.height, showLabels: showLabels, singleRow: singleRow)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(layout.rowHeight), spacing: CompactStrip.spacing),
                                      count: layout.rows),
                          spacing: CompactStrip.spacing) {
                    if let group = openGroup {
                        backTile(size: layout.icon, labels: layout.labels)
                        ForEach(CompactStrip.ordered(group.children)) { child in
                            tile(child, size: layout.icon, labels: layout.labels)
                        }
                    } else {
                        ForEach(CompactStrip.ordered(pageSlots)) { item in
                            tile(item, size: layout.icon, labels: layout.labels)
                        }
                    }
                }
                .padding(.horizontal, CompactStrip.spacing)
                .frame(minHeight: geo.size.height)
                .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: openGroupID)
            }
            .accessibilityIdentifier("geode-compact-strip")
        }
        .onAppear { openHaptic.prepare() }
        // ページや向きが変わったら、開いているグループを閉じる
        .onChange(of: store.currentPage) { _, _ in openGroupID = nil }
        .onChange(of: orientation) { _, _ in openGroupID = nil }
    }

    private func tile(_ item: LaunchItem, size: CGFloat, labels: Bool) -> some View {
        Button {
            if item.kind == .group {
                openGroupID = item.id
                openHaptic.impactOccurred(intensity: 1.0)
                openHaptic.prepare()
            } else {
                store.launch(item)
                openGroupID = nil
            }
        } label: {
            VStack(spacing: CompactStrip.labelGap) {
                Group {
                    if isGlow {
                        GlowIcon(item: item, size: size, isOn: store.switchState(for: item) ?? false)
                    } else {
                        ItemIcon(item: item, size: size, isOn: store.switchState(for: item) ?? false)
                    }
                }
                if labels {
                    Text(item.name)
                        .font(.caption2.weight(Theme.weight(labelWeight)))
                        .lineLimit(1)
                        .frame(width: size + CompactStrip.spacing, height: CompactStrip.labelHeight)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel(item.name)
        .accessibilityHint(item.kind == .group ? "グループの中身を出す" : "")
    }

    /// グループの中身を出しているときの先頭: 押すとページの並びに戻る
    private func backTile(size: CGFloat, labels: Bool) -> some View {
        Button { openGroupID = nil } label: {
            VStack(spacing: CompactStrip.labelGap) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .frame(width: size, height: size)
                    .glass(in: iconShape(size), interactive: true)
                if labels {
                    Text(openGroup?.name ?? "")
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .frame(width: size + CompactStrip.spacing, height: CompactStrip.labelHeight)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel("戻る")
        .accessibilityIdentifier("geode-compact-back")
    }
}

// MARK: - 設定の「編集前に戻す」

/// 設定画面を開いたときの設定と盤面（ユーザーの指定: 設定も編集前に戻せるように）。
/// 設定はすべて UserDefaults（@AppStorage）にあるので、アプリの UserDefaults をまるごと控えておき、
/// 戻すときは控えに無いキーを消し、あるキーを元の値にする（@AppStorage の表示もそれに合わせて変わる）
struct SettingsSnapshot {
    /// 設定ではない、操作の途中の状態（戻さない）
    static let excludedKeys: Set<String> = ["toggleStates", "currentPage", "trayOpen", "trayTab"]

    let defaults: [String: Any]
    let board: Board

    static func currentDefaults() -> [String: Any] {
        guard let id = Bundle.main.bundleIdentifier,
              let domain = UserDefaults.standard.persistentDomain(forName: id) else { return [:] }
        return domain.filter { !excludedKeys.contains($0.key) }
    }

    static func take(board: Board) -> SettingsSnapshot {
        SettingsSnapshot(defaults: currentDefaults(), board: board)
    }

    /// 開いたときの設定と盤面に戻す
    @MainActor
    func restore(into store: BoardStore) {
        let now = Self.currentDefaults()
        for key in Set(now.keys).union(defaults.keys) {
            if let value = defaults[key] {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        if store.board != board { store.restore(board) }
    }
}
