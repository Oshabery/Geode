import SwiftUI

/// 外観設定（@AppStorage("appearance") に保存）
enum Appearance: Int, CaseIterable, Identifiable {
    case auto, light, dark
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .auto: return "自動"
        case .light: return "ライト"
        case .dark: return "ダーク"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: BoardStore
    @AppStorage("appearance") private var appearance = Appearance.auto.rawValue
    @AppStorage("useCustomBackground") private var useCustomBackground = false
    @AppStorage("backgroundColor") private var backgroundColor = Theme.defaultBackground
    @AppStorage("useCustomTint") private var useCustomTint = false
    @AppStorage("tintColor") private var tintColor = Theme.defaultTint
    @AppStorage("uiStyle") private var uiStyle = UIStyle.standard.rawValue
    @AppStorage("preferBottomTouches") private var preferBottomTouches = false
    @AppStorage("glowLight") private var glowLight = false
    @AppStorage("glowMotion") private var glowMotion = true
    @AppStorage("glowMotionStrength") private var glowMotionStrength = 1.0
    @State private var editing = false
    /// 中身のあるページを消す前の確認
    @State private var confirmDeletePage = false
    /// 「編集前に戻す」の確認
    @State private var confirmRevertEdit = false
    /// 小さなウィンドウでスライドで選ぶ表示にするか（iPad）と、その判断に使うグリッドの設定
    @AppStorage(CompactStrip.settingKey) private var compactStrip = true
    @AppStorage(CompactMode.settingKey) private var compactMode = CompactMode.auto.rawValue
    @AppStorage("showLabels") private var showLabels = true
    @AppStorage("gridGap") private var gridGapX = GridDefaults.gapX
    @AppStorage("gridGapY") private var gridGapY = GridDefaults.gapY
    @AppStorage("labelSpacing") private var labelSpacing = GridDefaults.labelSpacing
    @AppStorage("outerMargin") private var outerMargin = GridDefaults.outerMargin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSettings = false
    /// 編集中に下に出している帯とトレイの高さ（小さなウィンドウで、グリッドを重ねないために測る）
    @State private var trayHeight = GlassRules.Size.minTap + GlassRules.Spacing.s
    /// iPad の向き（アイコンを回す角度と、縦 / 横どちらの配置を出すか）
    @ObservedObject private var canvas = CanvasOrientation.shared
    private let isPad = UIDevice.current.userInterfaceIdiom == .pad

    /// いま使う配置の向き。iPad を横に持っていれば横画面の配置。iPhone は常に縦
    private var orientation: BoardOrientation {
        isPad && canvas.isLandscape ? .landscape : .portrait
    }

    /// 向きごと・ページごとの配置を編集するためのバインディング
    private var pageSlots: Binding<[Int: LaunchItem]> {
        let orientation = orientation
        let page = store.currentPage
        return Binding(get: { store.board.slots(for: orientation, page: page) },
                       set: { store.board.setSlots($0, for: orientation, page: page) })
    }

    /// 編集モードのページの切り替え・追加・削除
    private func editPageControl(_ style: EditPageControl.Style = .full) -> some View {
        EditPageControl(style: style, count: store.board.pageCount, current: store.currentPage,
                        onSelect: { page in
                            withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { _ = store.showPage(page) }
                        },
                        onAdd: { duplicate in
                            withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) {
                                if !store.addPage(duplicate: duplicate) {
                                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                                }
                            }
                        },
                        onDelete: {
                            if store.board.slots(for: .portrait, page: store.currentPage).isEmpty
                                && store.board.slots(for: .landscape, page: store.currentPage).isEmpty {
                                withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { _ = store.removeCurrentPage() }
                            } else {
                                confirmDeletePage = true
                            }
                        })
    }

    /// 通常モードのページの点（ページが 2 つ以上のときだけ）。押すとそのページへ横にすべって切り替わる。
    /// スライドで選ぶ表示（compact）では、すべらせずにそのまま切り替える
    @ViewBuilder
    private func pageDots(compact: Bool = false) -> some View {
        if !editing && store.board.pageCount > 1 {
            PageDots(count: store.board.pageCount, current: store.currentPage) { page in
                if compact {
                    withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { _ = store.showPage(page) }
                } else {
                    store.pageRequest = page
                }
            }
            .opacity(store.groupLayerOpen ? 0 : 1)
            .allowsHitTesting(!store.groupLayerOpen)
        }
    }

    /// iPad: グリッドのマスが小さくなりすぎるウィンドウか（そのときはスライドで選ぶ表示にする）。編集中は普段のグリッド
    private func wantsCompact(window: CGSize, edge: CGFloat) -> Bool {
        guard isPad, compactStrip, !editing else { return false }
        // とても低い横長のウィンドウでは、行の少ないページでもボタンとグリッドが重なるので、必ずスライドで選ぶ表示にする
        if window.width > window.height, window.height < CompactStrip.lowHeight { return true }
        return gridTooSmall(window: window, edge: edge)
    }

    /// 四辺を edge ずつ空けたとき、今のページのマスが小さくなりすぎるか
    private func gridTooSmall(window: CGSize, edge: CGFloat) -> Bool {
        let canvasSize = CanvasRotation.fixedSize(window: window, windowDegrees: canvas.iconDegrees)
        let area = CGSize(width: canvasSize.width - 2 * edge, height: canvasSize.height - 2 * edge)
        guard area.width > 1, area.height > 1 else { return true }
        let metrics = GridMetrics(size: area, layout: store.board.layout(for: orientation, page: store.currentPage),
                                  showLabels: showLabels, gapX: gridGapX, gapY: gridGapY, iconScale: 1,
                                  labelSpacing: labelSpacing, outerMargin: outerMargin)
        return metrics.slotSide < CompactStrip.threshold
    }

    /// 全画面ではない iPad のウィンドウか
    private func isWindowed(_ window: CGSize) -> Bool {
        let screen = UIScreen.main.bounds.size
        return isPad && window.width * window.height < screen.width * screen.height * 0.95
    }

    /// 小さなウィンドウの編集で、グリッドのまわりに空ける分（持った向きの上下左右）。上のボタンと下の帯（`trayHeight`）に
    /// 重ならない分を空ける。マスが小さくなりすぎるときは、左右の余白をグリッドに回す。それ以外は普段と同じ大きさのまま
    private func windowEditInsets(window: CGSize, safe: EdgeInsets, edge: CGFloat) -> EdgeInsets {
        let side = gridTooSmall(window: window, edge: edge) ? GlassRules.Spacing.s : edge
        let top = safe.top + Self.topBarHeight
        let layout = store.board.layout(for: orientation, page: store.currentPage)
        let lines = CGFloat(orientation == .landscape ? layout.columns : layout.rows)
        // トレイを開いたときも、マスがトレイに隠れないよう縮める。縮めても入らないほど低いときだけ、トレイを上に重ねる
        let withTray = safe.bottom + trayHeight + GlassRules.Spacing.xs
        let bottom = window.height - top - withTray >= lines * 30
            ? withTray : safe.bottom + GlassRules.Size.minTap + GlassRules.Spacing.m
        let small = side < edge
        return EdgeInsets(top: small ? top : max(top, edge), leading: safe.leading + side,
                          bottom: small ? bottom : max(bottom, edge), trailing: safe.trailing + side)
    }

    /// iPad の小さなウィンドウ: 横に長ければボタンを左右に、縦に長ければ上に置き、残りでスライドで選ぶ。
    /// low（横長でとても低い）では、上下の余白も使って設定・アイコン・ページの点を横 1 列に置く。
    /// この高さではグリッドを編集できないので、編集ボタンは出さない（ウィンドウを高くすると出る）。
    /// スライド / グリッドの切り替えボタンは、アプリを並べる幅が残るときだけ出す（狭いときは設定で選ぶ）
    @ViewBuilder
    private func compactContent(window: CGSize, wide: Bool, low: Bool) -> some View {
        let bottom: CGFloat = store.board.pageCount > 1 ? 24 : 6
        let line = CompactMode.usesLine(compactMode, wide: wide)
        let strip = CompactStripView(orientation: orientation, line: line, wide: wide)
        if low {
            HStack(spacing: 8) {
                settingsButton
                strip
                if window.width >= 320 { compactModeButton(line: line, wide: wide) }
                pageDots(compact: true)
            }
            .padding(.horizontal, 10)
            .modifier(WindowControlsClearance())
            .ignoresSafeArea(.container, edges: .vertical)
        } else if wide {
            HStack(spacing: 8) {
                settingsButton
                strip
                if window.width >= 280 { compactModeButton(line: line, wide: wide) }
                editButton
            }
            .padding(.horizontal, 10)
            .modifier(WindowControlsClearance())
            .padding(.top, 6)
            .padding(.bottom, bottom)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    settingsButton
                    Spacer(minLength: 0)
                    if window.width >= 190 { compactModeButton(line: line, wide: wide) }
                    editButton
                }
                .padding(.horizontal, 16)
                .frame(height: Self.topBarHeight)
                .modifier(WindowControlsClearance())
                strip
                    .padding(.bottom, bottom)
            }
        }
    }

    /// 小さなウィンドウの並べ方を切り替える（スライド ⇄ グリッド）。記号は、押すと変わる先の並べ方
    private func compactModeButton(line: Bool, wide: Bool) -> some View {
        Button {
            withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) {
                compactMode = (line ? CompactMode.grid : .line).rawValue
            }
        } label: {
            Image(systemName: line ? "square.grid.2x2" : wide ? "rectangle.split.3x1" : "rectangle.grid.1x2")
                .font(.title3).frame(width: 44, height: 44)
                .contentTransition(.symbolEffect(.replace))
        }
        .styledCircleGlass(interactive: true)
        .accessibilityLabel(line ? "グリッドで表示" : "スライドで表示")
        .accessibilityIdentifier("geode-compact-mode")
    }

    @Environment(\.scenePhase) private var scenePhase

    private var isGlow: Bool { uiStyle == UIStyle.glow.rawValue }
    /// グローは「グローの明るさ」でダーク / ライトを決める。標準の外観モードの設定は書き換えない
    private var scheme: ColorScheme? {
        isGlow ? (glowLight ? .light : .dark) : Appearance(rawValue: appearance)?.colorScheme
    }
    private var tint: Color? { useCustomTint ? tintColor.color : nil }

    /// 傾きの読み取りは、グローを選んでいて、設定がオンで、アプリが前面のときだけ動かす
    private func updateGlowMotion() {
        GlowMotion.shared.strength = glowMotionStrength
        // 「視差効果を減らす」がオンの間は傾きを読まない（途中で切り替えたときも止める）
        if isGlow && glowMotion && scenePhase == .active && !reduceMotion {
            GlowMotion.shared.start()
        } else {
            GlowMotion.shared.stop()
        }
    }

    /// 上の「設定」「編集」ボタン
    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44)
        }
        .styledCircleGlass(interactive: true)
        .accessibilityLabel("設定")
    }

    private var editButton: some View {
        Button { editing.toggle() } label: {
            Image(systemName: editing ? "checkmark" : "pencil").font(.title3).frame(width: 44, height: 44)
                .contentTransition(.symbolEffect(.replace))
                // 編集中は丸が UI の色で塗られるので、チェックは白で描く（同じ色だとチェックが見えなかった）
                .foregroundStyle(editing ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tint))
        }
        .styledCircleGlass(tint: editing ? tint ?? .accentColor : nil, interactive: true)
        .accessibilityLabel(editing ? "編集を完了" : "編集")
    }

    /// 編集モード: 編集を始める前の盤面に戻す（ユーザーの指定）。何も変えていなければ押せない
    private var revertButton: some View {
        Button { confirmRevertEdit = true } label: {
            Image(systemName: "arrow.uturn.backward").font(.title3).frame(width: 44, height: 44)
        }
        .styledCircleGlass(interactive: true)
        .disabled(!store.editChanged)
        .accessibilityLabel("編集前に戻す")
        .accessibilityIdentifier("geode-edit-revert")
    }

    /// iPad: どちらの向きの並びを編集しているか
    private var orientationLabel: some View {
        Text(orientation == .landscape ? "横画面の並びを編集中" : "縦画面の並びを編集中")
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .glass(in: Capsule())
            .glassMaterialize()
            .accessibilityIdentifier("geode-editing-orientation")
    }

    private func topBar(windowed: Bool = false) -> some View {
        HStack(spacing: windowed ? GlassRules.Spacing.s : nil) {
            settingsButton
            Spacer()
            if editing, let slot = store.editingGroupSlot,
               let group = store.board.slots(for: orientation, page: store.currentPage)[slot] {
                // グループの中身を配置中: どのグループかを示し、押すとホームの編集に戻る
                Button { store.editingGroupSlot = nil } label: {
                    Label(group.name.isEmpty ? "グループ" : group.name, systemImage: "chevron.backward")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                }
                .buttonStyle(.plain)
                .glass(in: Capsule(), interactive: true)
                .glassMaterialize()
                .accessibilityLabel("ホームの編集に戻る")
                .accessibilityValue("\(group.name)の中身を編集中")
                .accessibilityIdentifier("geode-editing-group")
                Spacer()
            } else if windowed && editing {
                // 小さなウィンドウ: 残った幅に入る形を選ぶ（入りきらずにボタンがはみ出さないように）
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        orientationLabel
                        editPageControl()
                    }
                    editPageControl(.full)
                    editPageControl(.dots)
                    editPageControl(.menu)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
            } else if isPad && editing {
                // iPad: どちらの向きの並びを編集しているかを示す（縦と横で別々の並び）。狭いウィンドウではページの操作だけ
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        orientationLabel
                        editPageControl()
                    }
                    editPageControl()
                }
                Spacer()
            } else if editing {
                editPageControl()
                Spacer()
            }
            if editing { revertButton }
            editButton
        }
        .padding(.horizontal, 16)
        .frame(height: Self.topBarHeight)
        // 上のボタンを 1 つのガラスのまとまりにし、編集の切り替えでガラスがつながって動くようにする。
        // 動きは上のバーの中だけに付ける（グリッドの切り替えの動きは今のまま）
        .glassGroup()
        .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: editing)
        .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: store.editingGroupSlot)
    }

    private static let topBarHeight: CGFloat = 56

    /// グリッド（通常モード / 編集モード）
    @ViewBuilder
    private func grid(windowed: Bool = false) -> some View {
        if editing {
            EditGridView(slots: pageSlots, layout: store.board.layout(for: orientation, page: store.currentPage),
                         allowGroups: true,
                         orientation: orientation, windowed: windowed)
                // 向き・ページが変わったら、編集中の状態（開いている編集画面など）を捨てて作り直す。
                // 古い向き・ページのマス番号のまま、別の配置へ保存してしまわないようにするため
                .id(EditGridIdentity(orientation: orientation, page: store.currentPage))
                .transition(.opacity)
        } else {
            LauncherGridView(orientation: orientation)
                // グループを開いている間だけ最前面にして、暗い背景が下のボタンも覆うようにする
                .zIndex(store.groupLayerOpen ? 1 : 0)
        }
    }

    /// iPhone: 上のボタンとグリッド
    private var mainContent: some View {
        VStack(spacing: 0) {
            topBar()
            grid()
            if DockBar.enabled {
                DockBar(editing: editing)
            }
        }
        .overlay(alignment: .bottom) { tray() }
        // ページの点はグリッドの下（ホームインジケータとの間の余白）に置き、グリッドの大きさは変えない
        .overlay {
            GeometryReader { geo in
                let inset = geo.safeAreaInsets.bottom
                pageDots()
                    .position(x: geo.size.width / 2, y: geo.size.height + (inset >= 24 ? inset * 0.35 : -14))
            }
        }
    }

    /// 編集モードの下に出す、アプリのトレイ（マスへドラッグ、またはタップで空きマスに置く）
    @ViewBuilder
    private func tray(windowed: Bool = false) -> some View {
        if editing {
            AppTray(orientation: orientation, windowed: windowed)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { trayHeight = $0 }
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var background: some View {
        if isGlow {
            GlowBackground()
        } else {
            (useCustomBackground ? backgroundColor.color : Color(.systemBackground)).ignoresSafeArea()
        }
    }

    /// iPad: グリッドと背景は端末に対して動かさない（`FixedCanvas`）。アイコンだけが持った向きに回り、縦 / 横の配置に入れ替わる。
    /// 上のボタンはウィンドウ側に置くので、持った向きの上の角へ移る
    private var padContent: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            // ボタンはどの辺の上にも来うるので、グリッドは四辺ともボタンとステータスバーの分を空ける。
            // ただし小さなウィンドウ（横に細長くしたときなど）では、グリッドが無くならないよう空ける分を短い辺の 1/5 までにする
            let fullEdge = max(insets.top, insets.bottom, insets.leading, insets.trailing) + Self.topBarHeight
            let shorter = min(geo.size.width + insets.leading + insets.trailing, geo.size.height + insets.top + insets.bottom)
            let edge = min(fullEdge, max(shorter * 0.2, 16))
            let window = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                                height: geo.size.height + insets.top + insets.bottom)
            let compact = wantsCompact(window: window, edge: edge)
            let wide = window.width > window.height
            let low = compact && wide && window.height < CompactStrip.lowHeight
            let windowed = isWindowed(window)
            let around = windowed && editing
                ? windowEditInsets(window: window, safe: insets, edge: edge)
                : EdgeInsets(top: edge, leading: edge, bottom: edge, trailing: edge)
            ZStack(alignment: .top) {
                // 小さなウィンドウでは、キャンバスには背景だけを描き、上にスライドで選ぶ表示を重ねる
                // （キャンバスは残す: 端末の向きを読み続けるため）
                FixedCanvas(content: fixedLayer(around: around, showGrid: !compact, windowed: windowed))
                    .ignoresSafeArea()
                if compact {
                    compactContent(window: window, wide: wide, low: low)
                } else {
                    topBar(windowed: windowed)
                        .modifier(WindowControlsClearance(enabled: windowed))
                        // グループを開いている間は、暗い背景の上に出ないよう隠す
                        .opacity(store.groupLayerOpen ? 0 : 1)
                        .allowsHitTesting(!store.groupLayerOpen)
                        .animation(.easeOut(duration: 0.2), value: store.groupLayerOpen)
                }
            }
            // トレイはウィンドウ側（持った向きの下）に出す。マスへのドラッグは iOS のドラッグ＆ドロップなので、回したキャンバスにも落とせる
            .overlay(alignment: .bottom) { tray(windowed: windowed) }
            // ページの点も持った向きの下（グリッドの外の余白）に出す
            .overlay(alignment: .bottom) {
                // とても低いウィンドウでは、アイコンと同じ列に出す（compactContent）
                if !low {
                    pageDots(compact: compact).padding(.bottom, max(insets.bottom, 4) + 2)
                }
            }
        }
    }

    /// 動かさないキャンバスの中身。別の UIHostingController で描くので、環境の値はここで渡し直す
    /// around はグリッドのまわりに空ける分（持った向きの上下左右）
    private func fixedLayer(around: EdgeInsets, showGrid: Bool, windowed: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                background
                if showGrid {
                    grid(windowed: windowed)
                        .padding(CanvasRotation.canvasInsets(around, iconDegrees: canvas.iconDegrees))
                        // 小さなウィンドウでトレイを開け閉めしたとき
                        .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: around.bottom)
                }
                if SharedStorage.isUITesting {
                    // UI テスト用の目印: キャンバスの左上の角（端末を縦に持ったときの左上）。回しても画面上で動かないことを確かめる
                    Rectangle().fill(Color.black.opacity(0.01))
                        .frame(width: 8, height: 8)
                        .accessibilityElement()
                        .accessibilityIdentifier("geode-canvas-origin")
                }
            }
            .environment(\.geodeCanvasSize, geo.size)
            .coordinateSpace(name: CanvasRotation.coordinateSpace)
        }
        .environment(\.geodeIconAngle, canvas.iconDegrees)
        .environment(\.geodeRevealToken, canvas.revealToken)
        .environment(\.geodeIconsHidden, canvas.iconsHidden)
        .environmentObject(store)
        .tint(tint)
        .preferredColorScheme(scheme)
    }

    var body: some View {
        Group {
            if isPad {
                padContent
            } else {
                mainContent
                    .background { background }
            }
        }
        .tint(tint)
        .preferredColorScheme(scheme)
        // 画面下端の近くは、iOS がホームへ戻るスワイプかを見分けるためにタッチを遅らせる。
        // オンにすると Geode のタッチを優先する（代わりにホームへ戻るには下端を 2 回スワイプする）
        .defersSystemGestures(on: preferBottomTouches ? .bottom : [])
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refreshDirectStates() }
            updateGlowMotion()
        }
        // 編集をやめたとき・向きが変わったときは、グループの中身の配置を閉じてホームに戻る
        .onChange(of: editing) { _, isEditing in
            if isEditing {
                store.beginEditing()
            } else {
                store.editingGroupSlot = nil
                store.endEditing()
            }
        }
        .confirmationDialog("編集前に戻しますか？", isPresented: $confirmRevertEdit, titleVisibility: .visible) {
            Button("編集前に戻す", role: .destructive) {
                withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) {
                    store.revertEditing()
                    editing = false
                }
            }
        } message: {
            Text("編集モードに入ってからの変更（アイコンの追加・削除・移動、行と列、ページ）をすべて取り消します。")
        }
        .onChange(of: orientation) { _, _ in store.editingGroupSlot = nil }
        .confirmationDialog("このページを削除しますか？", isPresented: $confirmDeletePage, titleVisibility: .visible) {
            Button("ページを削除", role: .destructive) {
                withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { _ = store.removeCurrentPage() }
            }
        } message: {
            Text("このページのアイコンとグループもすべて削除されます。")
        }
        .onChange(of: uiStyle) { _, _ in updateGlowMotion() }
        .onChange(of: glowMotion) { _, _ in updateGlowMotion() }
        .onChange(of: glowMotionStrength) { _, _ in updateGlowMotion() }
        .onChange(of: reduceMotion) { _, _ in updateGlowMotion() }
        .onAppear {
            updateGlowMotion()
            // UI テストで出直しの動きを録画する（-GeodeRevealLoop）: 回さずに 3 秒ごとにアイコンを隠して出し直す
            if SharedStorage.isUITesting, CommandLine.arguments.contains("-GeodeRevealLoop") {
                Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
                    Task { @MainActor in
                        print("GEODE-REVEAL \(Date().timeIntervalSince1970)")
                        CanvasOrientation.shared.hideIcons()
                        try? await Task.sleep(for: .milliseconds(300))
                        CanvasOrientation.shared.revealIcons()
                    }
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(orientation: orientation)
                .environmentObject(store)
                .tint(tint)
                .preferredColorScheme(scheme)
        }
        .alert("起動エラー", isPresented: Binding(get: { store.errorMessage != nil },
                                              set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(store.errorMessage ?? "") }
    }
}

/// 編集画面を作り直す単位（向きとページ）
private struct EditGridIdentity: Hashable {
    let orientation: BoardOrientation
    let page: Int
}

/// iPadOS 26 以降のウィンドウの左上のボタン（閉じる・しまう・並べる）を避けて、中身を右へ寄せる。
/// とても低いウィンドウでは上の余白も使うので、ボタンと重ならないようにする（ボタンが無いときは動かない）
private struct WindowControlsClearance: ViewModifier {
    var enabled = true

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), enabled {
            content.containerCornerOffset(.leading, sizeToFit: true)
        } else {
            content
        }
    }
}
