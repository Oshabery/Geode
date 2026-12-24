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
    /// 最後に出していたページ（新しいページが左右どちらから入ってくるかを決める）
    @State private var shownPage: Int?
    /// 先頭から引っぱって前のページへ戻ったとき: 前のページの最後のアプリから見せる
    @State private var enterAtEnd = false

    private var pageSlots: [Int: LaunchItem] { store.board.slots(for: orientation, page: store.currentPage) }

    private var openGroup: LaunchItem? {
        guard let id = openGroupID else { return nil }
        return pageSlots.values.first { $0.id == id && $0.kind == .group }
    }

    private var isGlow: Bool { uiStyle == UIStyle.glow.rawValue }

    var body: some View {
        GeometryReader { geo in
            // ページが変わると、並びごと入れ替えて（id）、次のページは右から、前のページは左から入ってくる
            ZStack(alignment: .topLeading) {
                strip(size: geo.size)
                    .id(store.currentPage)
                    .transition(pageTransition)
            }
        }
        .clipped()
        .onAppear {
            openHaptic.prepare()
            shownPage = store.currentPage
        }
        // ページや向きが変わったら、開いているグループを閉じる
        .onChange(of: store.currentPage) { _, page in
            openGroupID = nil
            shownPage = page
        }
        .onChange(of: orientation) { _, _ in openGroupID = nil }
    }

    /// 新しいページの入り方。減らす設定ではフェードだけ
    private var pageTransition: AnyTransition {
        let side: CGFloat = store.currentPage >= (shownPage ?? store.currentPage) ? 1 : -1
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .offset(x: 90 * side).combined(with: .opacity), removal: .opacity)
    }

    /// 最後のアプリの先まで引っぱった（side = 1）/ 先頭より手前へ引っぱった（-1）: 隣のページへ
    private func turnPage(_ side: Int, from page: Int) {
        guard page == store.currentPage, openGroupID == nil else { return }
        enterAtEnd = side < 0
        withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { _ = store.showPage(page + side) }
    }

    /// 今のページのアプリの並び
    private func strip(size: CGSize) -> some View {
        let layout = CompactStrip.layout(height: size.height, showLabels: showLabels, singleRow: singleRow)
        let page = store.currentPage
        let items = CompactStrip.ordered(pageSlots)
        return ScrollViewReader { proxy in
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
                        ForEach(items) { item in
                            tile(item, size: layout.icon, labels: layout.labels)
                        }
                    }
                }
                .padding(.horizontal, CompactStrip.spacing)
                .frame(minHeight: size.height)
                .background {
                    StripPagePull(canTurn: { side in
                        openGroupID == nil && (0..<store.board.pageCount).contains(page + side)
                    }, onTurn: { turnPage($0, from: page) })
                }
                .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: openGroupID)
            }
            .accessibilityIdentifier("geode-compact-strip")
            .onAppear {
                if enterAtEnd, let last = items.last { proxy.scrollTo(last.id, anchor: .trailing) }
                enterAtEnd = false
            }
        }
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

// MARK: - 端まで送ったらページを切り替える

/// スライドで選ぶ表示で、アプリを端まで送ったあと、さらに引っぱったら隣のページへ（ユーザーの指定）
enum CompactPager {
    /// 端を越えてこれだけ引っぱって離すと切り替える（pt。ゴムのように縮んだあとの量で、指の動きはこの約 2 倍）
    static let pull: CGFloat = 36
    /// 端から始めて速くはじいたときは、短くても切り替える（端を越えた量 pt と、速さ pt/秒）
    static let flickPull: CGFloat = 6
    static let flickVelocity: CGFloat = 400
    /// 指を置いたとき、端からこの距離までは端にいたとみなす（並びの外側の余白の分）
    static let edgeSlop: CGFloat = 16

    /// 切り替える側（次のページ = 1、前のページ = -1、切り替えないなら nil）。
    /// offset はスクロールの位置、start...end は止まれる範囲、velocity は指の速さ（左へ動かすと負）、
    /// began は指を置いたときの位置（途中から勢いよく送って端に当たっただけでは切り替えない）
    static func side(offset: CGFloat, start: CGFloat, end: CGFloat, velocity: CGFloat, began: CGFloat) -> Int? {
        let past = offset - end, before = start - offset
        if past >= pull || (past >= flickPull && began >= end - edgeSlop && -velocity > flickVelocity) { return 1 }
        if before >= pull || (before >= flickPull && began <= start + edgeSlop && velocity > flickVelocity) { return -1 }
        return nil
    }
}

/// 並びの UIScrollView の指の動きを読み、端を越えて引っぱって離したときに知らせる。
/// SwiftUI では「離した」ことが iOS 18 以降でしか分からないので、UIKit で読む（スクロール自体は変えない）
private struct StripPagePull: UIViewRepresentable {
    let canTurn: (Int) -> Bool
    let onTurn: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: AnchorView, context: Context) { context.coordinator.parent = self }

    static func dismantleUIView(_ view: AnchorView, coordinator: Coordinator) { coordinator.detach() }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { coordinator?.attach(to: self) } else { coordinator?.detach() }
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: StripPagePull
        private weak var scroll: UIScrollView?
        private var began: CGFloat = 0
        /// いま離すと切り替わる側（変わったときに触覚で知らせる）
        private var armed: Int?
        private let haptic = UISelectionFeedbackGenerator()

        init(_ parent: StripPagePull) { self.parent = parent }

        func attach(to view: UIView) {
            detach()
            var next = view.superview
            while let current = next, !(current is UIScrollView) { next = current.superview }
            guard let scroll = next as? UIScrollView else { return }
            // アプリが少なくて全部見えているときも、引っぱってページを切り替えられるようにする
            scroll.alwaysBounceHorizontal = true
            scroll.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
            self.scroll = scroll
        }

        func detach() {
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
            scroll = nil
        }

        private func side(in scroll: UIScrollView, velocity: CGFloat) -> Int? {
            let inset = scroll.adjustedContentInset
            let start = -inset.left
            let end = max(start, scroll.contentSize.width + inset.right - scroll.bounds.width)
            guard let side = CompactPager.side(offset: scroll.contentOffset.x, start: start, end: end,
                                               velocity: velocity, began: began),
                  parent.canTurn(side) else { return nil }
            return side
        }

        @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
            guard let scroll else { return }
            switch recognizer.state {
            case .began:
                began = scroll.contentOffset.x
                armed = nil
                haptic.prepare()
            case .changed:
                let now = side(in: scroll, velocity: 0)
                if let now, now != armed { haptic.selectionChanged() }
                armed = now
            case .ended:
                armed = nil
                if let side = side(in: scroll, velocity: recognizer.velocity(in: scroll).x) { parent.onTurn(side) }
            default:
                armed = nil
            }
        }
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
