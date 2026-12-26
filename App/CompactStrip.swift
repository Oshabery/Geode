import SwiftUI

/// iPad の小さなウィンドウ用の「スライドで選ぶ」表示（ユーザーの指定: ウィンドウを小さくすると、
/// 行と列がウィンドウの大きさに合わせて変わり、横にスライドしてアプリを選べる）。
/// グリッドのマスが小さくなりすぎるとき（`CompactStrip.threshold` 未満）に、普段のグリッドの代わりに出す。
/// 並びは今のページのマスの番号順（左上から右へ、上から下へ）。並べ方（`CompactMode`）は「スライド」と「グリッド」から選べる
/// （ユーザーの指定）。スライドは 1 列から始まり、アプリが増えて入りきらなくなるたびに 2 列、3 列…と増える（ユーザーの指定）。
/// 横長のウィンドウでは列（横の並び）を下へ足して横にスクロール、縦長では右へ足して縦にスクロールする。
/// グリッドは、幅に入るだけ列を並べて縦にスクロールする。グループを押すと、その中身に入れ替わる（先頭の「‹」で戻る）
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

    /// スライドで列を増やすとき、アイコンをこれより小さくはしない（pt。これ以上増やせなければスクロールで選ぶ）
    static let growIconMin: CGFloat = 36
    /// 横長で 2 列以上のときの、上下の間隔（pt。低いウィンドウでも列を増やせるように詰める）
    static let tightGap: CGFloat = 6
    /// 設定「列の上限」（1 なら必ず 1 列）
    static let maxLinesKey = "compactMaxLines"
    static let maxLinesRange = 1...8

    /// 並びの寸法。columns は横に並ぶ数、lines はスライドの列の数
    struct Layout: Equatable {
        var columns = 1
        var lines = 1
        var icon: CGFloat
        var labels: Bool
        /// 上下の間隔
        var gap: CGFloat = CompactStrip.spacing
        /// アイコンと名前を合わせた高さ
        var rowHeight: CGFloat { icon + (labels ? CompactStrip.labelHeight + CompactStrip.labelGap : 0) }
    }

    /// 高さに 1 行だけ入れるときの、アイコンの大きさ（limit まで）と名前を出すか。低いときは名前を消してアイコンを大きく保つ
    private static func fit(height: CGFloat, limit: CGFloat, showLabels: Bool) -> Layout {
        let usable = max(height - 2 * singleRowMargin, 0)
        let labels = showLabels && usable - labelHeight - labelGap >= labelIconMin
        let used = labels ? labelHeight + labelGap : 0
        return Layout(icon: min(limit, max(iconMin, usable - used)), labels: labels)
    }

    /// スライド: count 個がスクロールせずに入る、一番少ない列の数にする。
    /// 上限（maxLines・growIconMin）まで増やしても入らないときは、上限の列の数でスクロールする
    static func slide(size: CGSize, wide: Bool, count: Int, maxLines: Int, showLabels: Bool) -> Layout {
        var best = slideLayout(size: size, wide: wide, lines: 1, showLabels: showLabels)
        for lines in 1...max(1, maxLines) {
            let next = slideLayout(size: size, wide: wide, lines: lines, showLabels: showLabels)
            if lines > 1 && next.icon < growIconMin { break }
            best = next
            let visible = wide ? next.columns
                : max(1, Int((size.height - spacing) / (next.rowHeight + next.gap)))
            if visible * lines >= count { return best }
        }
        // 横長では、入りきらない分だけ横へ長くする
        if wide { best.columns = max(best.columns, (count + best.lines - 1) / best.lines) }
        return best
    }

    /// スライドで、列の数を決めたときの寸法。横長では高さ、縦長では幅を列で分ける
    private static func slideLayout(size: CGSize, wide: Bool, lines: Int, showLabels: Bool) -> Layout {
        guard wide else {
            let icon = (size.width - spacing) / CGFloat(lines) - spacing
            return Layout(columns: lines, lines: lines, icon: min(singleRowIconMax, max(iconMin, icon)),
                          labels: showLabels && icon >= labelIconMin)
        }
        let height = (size.height - 2 * singleRowMargin - CGFloat(lines - 1) * tightGap) / CGFloat(lines)
        var layout = fit(height: height + 2 * singleRowMargin, limit: singleRowIconMax, showLabels: showLabels)
        layout.lines = lines
        layout.gap = tightGap
        layout.columns = max(1, Int((size.width - spacing) / (layout.icon + spacing)))
        return layout
    }

    /// グリッド: 幅に入るだけ列を並べる（1 列以上）。とても低いウィンドウでも 1 行は全部見える大きさにする
    static func grid(size: CGSize, showLabels: Bool) -> Layout {
        var layout = fit(height: size.height, limit: iconMax, showLabels: showLabels)
        layout.columns = max(1, Int((size.width - spacing) / (layout.icon + spacing)))
        return layout
    }

    /// 縦のスクロールで、1 行しか入らない低いウィンドウか（行ごとに止めて、いつも 1 行がきちんと見えるようにする）
    static func snapsRows(_ layout: Layout, height: CGFloat) -> Bool {
        height < 2 * layout.rowHeight + spacing
    }

    /// 1 ページ分の並びを、マスの番号順に並べたもの
    static func ordered(_ slots: [Int: LaunchItem]) -> [LaunchItem] {
        slots.sorted { $0.key < $1.key }.map(\.value)
    }
}

/// 小さなウィンドウの並べ方（ユーザーの指定: 2 つから選べるように）。line は「スライド」（1 列から、アプリの数に合わせて増える）
enum CompactMode: String, CaseIterable, Identifiable {
    case auto, line, grid

    static let settingKey = "compactMode"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "自動"
        case .line: "スライド"
        case .grid: "グリッド"
        }
    }

    /// スライドにするか。自動は、横長のウィンドウならスライド、縦長ならグリッド
    static func usesLine(_ setting: String, wide: Bool) -> Bool {
        switch CompactMode(rawValue: setting) ?? .auto {
        case .auto: wide
        case .line: true
        case .grid: false
        }
    }
}

/// 縦のスクロールを行ごとに止める（pitch が nil なら普段どおり）
private struct RowSnap: ScrollTargetBehavior {
    let pitch: CGFloat?
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard let pitch, pitch > 0 else { return }
        target.rect.origin.y = (target.rect.origin.y / pitch).rounded() * pitch
    }
}

struct CompactStripView: View {
    let orientation: BoardOrientation
    /// スライド（false ならグリッド）
    let line: Bool
    /// 横長のウィンドウか（スライドのとき、横にスクロールするか縦か）
    let wide: Bool
    @EnvironmentObject private var store: BoardStore
    @AppStorage("showLabels") private var showLabels = true
    @AppStorage(CompactStrip.maxLinesKey) private var maxLines = CompactStrip.maxLinesRange.upperBound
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
    /// 横のスワイプのずれ（指を動かすたびに全体を描き直さないよう、ここでは購読しない）
    @State private var drag = StripDrag()
    /// スワイプで切り替えようとしている側（次のページ = 1、前のページ = -1）。ページの出入りの向きに使う
    @State private var dragSide = 0

    private var pageSlots: [Int: LaunchItem] { store.board.slots(for: orientation, page: store.currentPage) }

    private var openGroup: LaunchItem? {
        guard let id = openGroupID else { return nil }
        return pageSlots.values.first { $0.id == id && $0.kind == .group }
    }

    private var isGlow: Bool { uiStyle == UIStyle.glow.rawValue }

    var body: some View {
        GeometryReader { geo in
            // ページが変わると、並びごと入れ替えて（id）、次のページは右から、前のページは左から入ってくる（ページの点と同じ向き）
            ZStack(alignment: .topLeading) {
                strip(size: geo.size)
                    // 並べ方が変わったときも作り直す（スクロールの向きが変わるため）
                    .id("\(store.currentPage)-\(line)-\(wide)")
                    .transition(pageTransition)
            }
            .modifier(StripDragOffset(drag: drag))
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
            dragSide = 0
        }
        .onChange(of: orientation) { _, _ in openGroupID = nil }
    }

    /// 横にスクロールするか（スライド・横長のとき）。ほかは縦
    private var horizontal: Bool { line && wide }

    /// 新しいページの入り方（いつも横から）。並べ方の切り替え・減らす設定ではフェードだけ。
    /// スワイプで切り替えたときは、前のページも指を動かした向きへ抜ける
    private var pageTransition: AnyTransition {
        let side = dragSide != 0 ? dragSide : (store.currentPage - (shownPage ?? store.currentPage)).signum()
        let distance = 90 * CGFloat(side)
        guard !reduceMotion, side != 0 else { return .opacity }
        return .asymmetric(insertion: .offset(x: distance).combined(with: .opacity),
                           removal: dragSide != 0 ? .offset(x: -distance).combined(with: .opacity) : .opacity)
    }

    /// 隣のページへ（次 = 1、前 = -1）。横にスクロールする並べ方では、最後のアプリの先（先頭の手前）まで引っぱったとき、
    /// 縦にスクロールする並べ方では、横にスワイプしたときに呼ばれる
    private func turnPage(_ side: Int, from page: Int) {
        withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) {
            drag.offset = 0
            guard page == store.currentPage, openGroupID == nil else { return }
            enterAtEnd = horizontal && side < 0
            _ = store.showPage(page + side)
        }
    }

    /// 並び全体の ID（最後までスクロールするときに使う）
    private static let contentID = "geode-compact-content"

    /// 今のページのアプリの並び
    private func strip(size: CGSize) -> some View {
        let page = store.currentPage
        let items = CompactStrip.ordered(pageSlots)
        // グループの中身を出しているときは、先頭の「‹」も数える
        let count = openGroup.map { $0.children.count + 1 } ?? items.count
        let layout = line ? CompactStrip.slide(size: size, wide: wide, count: count, maxLines: maxLines, showLabels: showLabels)
            : CompactStrip.grid(size: size, showLabels: showLabels)
        let horizontal = self.horizontal
        let snaps = !horizontal && CompactStrip.snapsRows(layout, height: size.height)
        // 1 行ずつ止めるときは、その行がウィンドウの上下の中央に来る余白にする
        let edge = snaps ? max((size.height - layout.rowHeight) / 2, 0) : CompactStrip.spacing
        return ScrollViewReader { proxy in
            ScrollView(horizontal ? .horizontal : .vertical, showsIndicators: false) {
                Group {
                    if horizontal {
                        // 左から右へ並べ、入りきらなくなったら下に列を足す（それでも入らない分は横へ続く）
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(layout.icon + CompactStrip.spacing), spacing: 0),
                                                 count: layout.columns),
                                  spacing: layout.gap) {
                            tiles(items, layout: layout)
                        }
                        .padding(.horizontal, CompactStrip.spacing / 2)
                        .frame(minHeight: size.height)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0),
                                                 count: layout.columns),
                                  spacing: layout.gap) {
                            tiles(items, layout: layout)
                        }
                        .padding(.horizontal, CompactStrip.spacing / 2)
                        .padding(.vertical, edge)
                        .frame(width: size.width)
                    }
                }
                .background {
                    StripPagePull(vertical: !horizontal, canTurn: { side in
                        openGroupID == nil && (0..<store.board.pageCount).contains(page + side)
                    }, onTurn: { turnPage($0, from: page) }, drag: drag, onSide: { side in
                        if dragSide != side { dragSide = side }
                    })
                }
                .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: openGroupID)
                .id(Self.contentID)
            }
            .scrollTargetBehavior(RowSnap(pitch: snaps ? layout.rowHeight + layout.gap : nil))
            .accessibilityIdentifier("geode-compact-strip")
            .onAppear {
                // 並び全体（外側の余白も含む）の終わりに合わせる
                if enterAtEnd { proxy.scrollTo(Self.contentID, anchor: horizontal ? .trailing : .bottom) }
                enterAtEnd = false
            }
        }
    }

    /// 並べるもの: ページのアイテム、またはグループの中身（先頭に「‹」）
    @ViewBuilder
    private func tiles(_ items: [LaunchItem], layout: CompactStrip.Layout) -> some View {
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

    private func tile(_ item: LaunchItem, size: CGFloat, labels: Bool) -> some View {
        Button {
            // 横のスワイプで指を離した場所のアイコンは押さない
            guard !drag.swallowsTap else { return }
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

// MARK: - 指を横に動かしてページを切り替える

/// 縦にスクロールする並べ方で、横のスワイプに付いて動くずれ（pt）
@MainActor
final class StripDrag: ObservableObject {
    @Published var offset: CGFloat = 0
    /// スワイプの最中か
    var active = false
    /// 最後に指が動いた時刻
    var lastMove: TimeInterval = 0
    /// スワイプの最中と直後は、アイコンを押したことにしない
    var swallowsTap: Bool { active || ProcessInfo.processInfo.systemUptime - lastMove < 0.25 }
}

/// ずれだけを購読する（並び全体は描き直さない）
private struct StripDragOffset: ViewModifier {
    @ObservedObject var drag: StripDrag
    func body(content: Content) -> some View { content.offset(x: drag.offset) }
}

/// 横にスクロールする並べ方で、アプリを端まで送ったあと、さらに引っぱったら隣のページへ（ユーザーの指定）
enum CompactPager {
    /// 端を越えてこれだけ引っぱって離すと切り替える（pt。ゴムのように縮んだあとの量で、指の動きはこの約 2 倍）
    static let pull: CGFloat = 36
    /// 端から始めて速くはじいたときは、短くても切り替える（端を越えた量 pt と、速さ pt/秒）
    static let flickPull: CGFloat = 6
    static let flickVelocity: CGFloat = 400
    /// 指を置いたとき、端からこの距離までは端にいたとみなす（並びの外側の余白の分）
    static let edgeSlop: CGFloat = 16

    /// 切り替える側（次のページ = 1、前のページ = -1、切り替えないなら nil）。
    /// offset はスクロールの位置、start...end は止まれる範囲、velocity は指の速さ（左・上へ動かすと負）、
    /// began は指を置いたときの位置（途中から勢いよく送って端に当たっただけでは切り替えない）
    static func side(offset: CGFloat, start: CGFloat, end: CGFloat, velocity: CGFloat, began: CGFloat) -> Int? {
        let past = offset - end, before = start - offset
        if past >= pull || (past >= flickPull && began >= end - edgeSlop && -velocity > flickVelocity) { return 1 }
        if before >= pull || (before >= flickPull && began <= start + edgeSlop && velocity > flickVelocity) { return -1 }
        return nil
    }
}

/// 並びの UIScrollView の指の動きを読んで、ページの切り替えを知らせる。ページはいつも指を横に動かして変える（ユーザーの指定）。
/// - 横にスクロールする並べ方: 端を越えて引っぱって離したとき（スクロール自体は変えない）
/// - 縦にスクロールする並べ方: 横にスワイプしたとき（上下に動かしたときは、いままでどおりスクロールするだけ）
/// SwiftUI では「離した」ことが iOS 18 以降でしか分からないので、UIKit で読む
private struct StripPagePull: UIViewRepresentable {
    /// 縦のスクロールか（false なら横）
    let vertical: Bool
    let canTurn: (Int) -> Bool
    let onTurn: (Int) -> Void
    /// 横のスワイプのずれ（縦のスクロールのときだけ使う）
    let drag: StripDrag
    /// 横のスワイプで切り替わる側が変わった（切り替えられない側・終わったときは 0）
    let onSide: (Int) -> Void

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
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: StripPagePull
        private weak var scroll: UIScrollView?
        private var began: CGFloat = 0
        /// いま離すと切り替わる側（変わったときに触覚で知らせる）
        private var armed: Int?
        private let haptic = UISelectionFeedbackGenerator()
        /// 縦のスクロールのときの、横のスワイプ
        private lazy var swipe: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
            recognizer.maximumNumberOfTouches = 1
            recognizer.delegate = self
            return recognizer
        }()

        init(_ parent: StripPagePull) { self.parent = parent }

        func attach(to view: UIView) {
            detach()
            var next = view.superview
            while let current = next, !(current is UIScrollView) { next = current.superview }
            guard let scroll = next as? UIScrollView else { return }
            if parent.vertical {
                scroll.addGestureRecognizer(swipe)
            } else {
                // アプリが少なくて全部見えているときも、引っぱってページを切り替えられるようにする
                scroll.alwaysBounceHorizontal = true
                scroll.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
            }
            self.scroll = scroll
        }

        func detach() {
            guard let scroll else { return }
            if parent.vertical {
                scroll.removeGestureRecognizer(swipe)
                // スワイプの途中で並べ方やウィンドウが変わったとき、ずれたまま残さない
                let drag = parent.drag
                if drag.active {
                    drag.active = false
                    DispatchQueue.main.async { drag.offset = 0 }
                }
            } else {
                scroll.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
            }
            self.scroll = nil
        }

        // MARK: 横のスクロール: 端を越えて引っぱる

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
                arm(side(in: scroll, velocity: 0))
            case .ended:
                armed = nil
                if let side = side(in: scroll, velocity: recognizer.velocity(in: scroll).x) { parent.onTurn(side) }
            default:
                armed = nil
            }
        }

        private func arm(_ side: Int?) {
            if let side, side != armed { haptic.selectionChanged() }
            armed = side
        }

        // MARK: 縦のスクロール: 横にスワイプする

        @objc private func swiped(_ recognizer: UIPanGestureRecognizer) {
            guard let scroll else { return }
            // 並び自体が指に付いて動くので、動かないウィンドウの座標で測る
            let x = recognizer.translation(in: scroll.window).x
            let speed = recognizer.velocity(in: scroll.window).x
            let side = x < 0 ? 1 : -1
            let can = parent.canTurn(side)
            func commits(_ velocity: CGFloat) -> Bool {
                can && PageSwipe.shouldCommit(offset: x, velocity: velocity, side: side, pageWidth: scroll.bounds.width)
            }
            parent.drag.lastMove = ProcessInfo.processInfo.systemUptime
            switch recognizer.state {
            case .began, .changed:
                if recognizer.state == .began {
                    parent.drag.active = true
                    armed = nil
                    haptic.prepare()
                }
                parent.onSide(can ? side : 0)
                // 隣のページが無い側へは、ゴムのように少しだけ動く
                parent.drag.offset = can ? x : x * PageSwipe.rubberBand
                arm(commits(0) ? side : nil)
            case .ended where commits(speed):
                parent.drag.active = false
                armed = nil
                parent.onTurn(side)
            default:
                parent.drag.active = false
                armed = nil
                parent.onSide(0)
                withAnimation(PageSwipe.animation) { parent.drag.offset = 0 }
            }
        }

        /// 横向きに動かし始めたときだけ、ページのスワイプにする（ページが 1 つ・グループの中では始めない）
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard recognizer === swipe else { return true }
            let v = swipe.velocity(in: scroll?.window)
            return abs(v.x) > abs(v.y) * 1.2 && (parent.canTurn(1) || parent.canTurn(-1))
        }

        /// スクロールは、横のスワイプではないと分かってから始める（同時に動かさない）
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            recognizer === swipe && other === scroll?.panGestureRecognizer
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
