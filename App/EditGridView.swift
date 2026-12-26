import SwiftUI

struct EditorTarget: Identifiable {
    let id = UUID()
    let slot: Int
    let item: LaunchItem
}

/// 編集モードのグリッド。＋で追加、×で削除、タップで編集、ドラッグで移動/入れ替え。
/// ホーム階層とグループの中の両方で、同じ大きさ・同じ操作で使う（ユーザーの指定）。
/// ホーム階層でグループをタップすると、同じグリッドの上でそのグループの中身の配置に切り替わる
/// （グループ自身のマスにはグループのアイコン、まわりのマスに中身。`BoardStore.editingGroupSlot`）
struct EditGridView: View {
    @Binding var slots: [Int: LaunchItem]
    let layout: GridLayout
    let allowGroups: Bool
    /// グループの中を編集しているとき: グループ自身が占めるマス（中身は置けない）
    var reservedSlot: Int? = nil
    var reservedItem: LaunchItem? = nil
    /// グループの中を編集しているとき: グループ自身のマスをタップした（グループの名前やアイコンを編集する）
    var onReservedTap: (() -> Void)? = nil
    /// グループの中を編集しているとき: 中身（マスの番号）をグループの外へ出す。編集画面からは直した内容も渡す
    var onTakeOut: ((Int, LaunchItem?) -> Bool)? = nil
    /// グループの外（ホームの今のページ）に、出したアイテムを置く空きマスがあるか
    var canTakeOut = false
    /// 編集している並びの向き（アイコンを隣のページへ移すときに使う）
    var orientation: BoardOrientation = .portrait
    /// iPad の小さなウィンドウ（全画面でない）: 行と列の操作はグリッドに重ねず、下の帯（`GridSizeBar`）に出す。
    /// 狭くてアイコンが小さくなるときは、アプリ名を隠してアイコンを大きくし、× も小さくする
    var windowed = false
    @EnvironmentObject private var store: BoardStore

    @AppStorage("showLabels") private var showLabels = true
    @AppStorage("gridGap") private var gridGapX = GridDefaults.gapX
    @AppStorage("gridGapY") private var gridGapY = GridDefaults.gapY
    @AppStorage("iconScale") private var iconScale = GridDefaults.iconScale
    @AppStorage("showGridLines") private var showGridLines = true
    @AppStorage("labelSpacing") private var labelSpacing = GridDefaults.labelSpacing
    @AppStorage("uiStyle") private var uiStyle = UIStyle.standard.rawValue
    @AppStorage("outerMargin") private var outerMargin = GridDefaults.outerMargin
    @AppStorage("gridOffsetY") private var gridOffsetY = 0.0
    @State private var createSlot: Int?
    @State private var target: EditorTarget?
    @State private var dragFrom: Int?
    @State private var dragOffset: CGSize = .zero
    /// ドラッグ中、指の下にあるマス（落とし先）。持ち上げたマス自身・グループ自身のマス・格子の外では nil
    @State private var hoverSlot: Int?
    /// 落とし先の上で少し止まると、入れ替えではなく「グループに入れる / 新しいグループを作る」になる
    @State private var mergeSlot: Int?
    @State private var dwellTask: Task<Void, Never>?
    /// トレイのアプリをドラッグして、指の下にあるマス（置ける場所のときだけ）
    @State private var trayHover: Int?
    /// 2 本指のピンチで行・列を変えている間（その間はアイコンのドラッグを止める）
    @State private var pinching = false
    /// アイコンを持ったまま画面の左右の端に来ている（+1: 次のページの側、-1: 前のページの側）。少し止まると隣のページへ移す
    @State private var edgeSide: Int?
    @State private var edgeTask: Task<Void, Never>?
    /// 最後にアイコンを動かした時刻（アイコンのドラッグをページのスワイプと取り違えないため）
    @State private var lastTileDrag: TimeInterval = 0
    /// 端で止まってから隣のページへ移すまでの時間（iPhone のホーム画面と同じ考え方）
    private static let edgeDwell: Duration = .milliseconds(600)
    /// 重ねて「グループに入れる」に切り替わるまで、落とし先の上で止まる時間（iPhone のフォルダと同じ考え方）
    private static let mergeDwell: Duration = .milliseconds(450)
    /// iPad: グリッドは端末に対して動かさず、アイコンだけを持った向きに回す（iPhone では 0）
    @Environment(\.geodeIconAngle) private var iconAngle
    /// iPad: 向きが変わったらアイコンを一度消して、ぷよっと出し直す
    @Environment(\.geodeRevealToken) private var revealToken
    @Environment(\.geodeIconsHidden) private var iconsHidden
    /// 並べ替え・重ねる・開くの動きは共通の GlassRules.Motion にそろえる（減らす設定ではフェードだけ）
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 空きマスの「＋」タイルの色
    private static let addColor = Theme.addColor

    /// グループの中を編集している層か
    private var isGroupLayer: Bool { reservedSlot != nil }

    /// ホーム階層で、中身を配置しているグループ（そのマスにグループがあるときだけ）
    private var openGroup: (slot: Int, item: LaunchItem)? {
        guard !isGroupLayer, let slot = store.editingGroupSlot, let item = slots[slot], item.kind == .group
        else { return nil }
        return (slot, item)
    }

    /// グループの中身の配置（グループのマスのアイテムの children）
    private func childrenBinding(_ slot: Int) -> Binding<[Int: LaunchItem]> {
        Binding(get: { slots[slot]?.children ?? [:] },
                set: { slots[slot]?.children = $0 })
    }

    var body: some View {
        ZStack {
            if let open = openGroup {
                // グループの中身: ホーム画面と同じグリッドの上に、グループ自身とその中身だけを出す
                EditGridView(slots: childrenBinding(open.slot), layout: layout, allowGroups: false,
                             reservedSlot: open.slot, reservedItem: open.item,
                             onReservedTap: { target = EditorTarget(slot: open.slot, item: open.item) },
                             onTakeOut: { child, edited in
                                 GridDrop.takeOut(&slots, child: child, from: open.slot, layout: layout, edited: edited)
                             },
                             canTakeOut: GridDrop.slotOutside(slots, group: open.slot, layout: layout) != nil,
                             orientation: orientation, windowed: windowed)
                    .transition(.opacity)
            } else {
                grid
                    .transition(.opacity)
            }
        }
        .animation(GlassRules.Motion.fluid(reduceMotion: reduceMotion), value: openGroup?.slot)
        .foregroundStyle(.tint)
        .confirmationDialog("何を作成しますか？",
                            isPresented: Binding(get: { createSlot != nil }, set: { if !$0 { createSlot = nil } }),
                            titleVisibility: .visible,
                            presenting: createSlot) { slot in
            Button("グループ") {
                target = EditorTarget(slot: slot, item: LaunchItem(kind: .group, name: "", symbol: "square.grid.2x2"))
            }
            Button("アクション") {
                target = EditorTarget(slot: slot, item: LaunchItem(kind: .action, name: ""))
            }
        }
        .sheet(item: $target) { t in
            // 既に置いてあるアイテムの編集時だけ、編集画面にも「削除」を出す
            let onDelete: (() -> Void)? = slots[t.slot] == nil ? nil : {
                slots[t.slot] = nil
                if !isGroupLayer && store.editingGroupSlot == t.slot { store.editingGroupSlot = nil }
            }
            // グループの中身の編集時だけ、「グループの外に出す」を出す
            let takeOut: ((LaunchItem) -> Void)? = isGroupLayer && slots[t.slot] != nil ? { edited in
                let ok = onTakeOut?(t.slot, edited) ?? false
                UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
            } : nil
            ItemEditor(item: t.item, onDelete: onDelete, onTakeOut: takeOut, canTakeOut: canTakeOut) { saved in
                let isNew = slots[t.slot] == nil
                slots[t.slot] = saved
                // 新しく作ったグループは、そのまま中身の配置へ進む
                if isNew && saved.kind == .group && !isGroupLayer { store.editingGroupSlot = t.slot }
            }
        }
    }

    private func gridMetrics(_ size: CGSize) -> GridMetrics {
        func make(labels: Bool) -> GridMetrics {
            GridMetrics(size: size, layout: layout, showLabels: labels,
                        gapX: gridGapX, gapY: gridGapY, iconScale: iconScale,
                        labelSpacing: labelSpacing, outerMargin: outerMargin, offsetY: gridOffsetY)
        }
        let metrics = make(labels: showLabels)
        guard windowed, showLabels else { return metrics }
        // 端末を横に持つと、名前はキャンバスの横の間隔の側に出る。間隔が狭いと隣のアイコンに重なるので隠す
        let collides = CanvasRotation.isQuarterTurn(iconAngle) && metrics.gapX < metrics.labelHeight
        return metrics.slotSide < CompactStrip.threshold || collides ? make(labels: false) : metrics
    }

    private var grid: some View {
        GeometryReader { geo in
            let metrics = gridMetrics(geo.size)
            ZStack {
                Color.clear
                if showGridLines { GridLines(metrics: metrics) }
                // 落とし先のマス: 枠で示す（重ねてグループに入れるときは太い枠）。トレイからのドラッグも同じ
                if let hover = dragFrom != nil ? hoverSlot : trayHover {
                    iconShape(metrics.tile + 12)
                        .fill(Color.accentColor.opacity(mergeSlot == hover ? 0.22 : 0.12))
                        .overlay {
                            iconShape(metrics.tile + 12)
                                .strokeBorder(Color.accentColor, lineWidth: mergeSlot == hover ? 3 : 1.5)
                        }
                        .frame(width: metrics.tile + 12, height: metrics.tile + 12)
                        .position(rotated(metrics.center(hover),
                                          dx: 0, dy: -metrics.cellSize.height / 2 + metrics.tile / 2))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ForEach(0..<layout.capacity, id: \.self) { slot in
                    cell(slot, metrics: metrics)
                        .frame(width: metrics.cellSize.width, height: metrics.cellSize.height, alignment: .top)
                        .position(displayCenter(slot, metrics: metrics))
                        .zIndex(dragFrom == slot ? 2 : slot == hoverSlot ? 1 : 0)
                }
                // 削除ボタン（×）はすべてのタイルより上の層に置く。タイルの中に置くと、iPad でアイコンを回したとき
                // × が隣のマスにかかり、隣のタイルのタップが先に反応していた
                ForEach(slots.keys.sorted(), id: \.self) { slot in
                    if slot != reservedSlot, slot != dragFrom, slot != hoverSlot, showsDelete(metrics), let item = slots[slot] {
                        deleteButton(slot, item, size: deleteSize(metrics))
                            .modifier(OrientationReveal(token: revealToken,
                                                        delay: OrientationReveal.delay(slot: slot, layout: layout),
                                                        hidden: iconsHidden))
                            .position(deleteButtonCenter(slot, metrics: metrics))
                            .zIndex(1)
                    }
                }
                // 行と列の取っ手（ホームのときだけ。グリッドの右端に列、下端に行）。小さなウィンドウでは下の帯に出す
                if !windowed && !isGroupLayer && !iconsHidden && dragFrom == nil {
                    sizeHandles(metrics: metrics, bounds: geo.size)
                }
            }
            .coordinateSpace(name: "editgrid")
            // 横へスワイプして隣のページへ（アイコンを動かしたとき・取っ手を引いたとき・グループの中では切り替えない）
            .simultaneousGesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { v in pageSwipeEnded(v, metrics: metrics) }
            )
            // 2 本指のピンチで行・列を変える（横に広げると列が減ってアイコンが大きく、縦なら行）
            .background {
                PinchReader(enabled: !isGroupLayer && target == nil && createSlot == nil,
                            onBegin: beginPinch, onStep: pinchStep, onEnd: { pinching = false })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(isGroupLayer ? "geode-edit-group-grid" : "geode-edit-grid")
        }
    }

    // MARK: 行と列（取っ手・ピンチ）

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var columnRange: ClosedRange<Int> { isPad ? Board.padColumns : Board.phoneColumns }
    private var rowRange: ClosedRange<Int> { isPad ? Board.padRows : Board.phoneRows }

    /// グリッドの右端（列）と下端（行）に取っ手を出す
    @ViewBuilder
    private func sizeHandles(metrics: GridMetrics, bounds: CGSize) -> some View {
        let first = metrics.center(0), last = metrics.center(layout.capacity - 1)
        GridSizeHandle(axis: .columns, count: layout.columns, range: columnRange,
                       pitch: metrics.pitch.width, iconAngle: iconAngle) { changeLayout(columns: $0) }
            .position(x: min(bounds.width - 22, last.x + metrics.slotSize.width / 2 + 6), y: (first.y + last.y) / 2)
        GridSizeHandle(axis: .rows, count: layout.rows, range: rowRange,
                       pitch: metrics.pitch.height, iconAngle: iconAngle) { changeLayout(rows: $0) }
            .position(x: (first.x + last.x) / 2, y: min(bounds.height - 22, last.y + metrics.slotSize.height / 2 + 6))
    }

    /// 行・列を変える（縦と横の並びの両方を移す）。収まらないときは変えずにエラーの触覚
    @discardableResult
    private func changeLayout(columns: Int? = nil, rows: Int? = nil) -> Bool {
        var new = layout
        if let columns { new.columns = min(max(columns, columnRange.lowerBound), columnRange.upperBound) }
        if let rows { new.rows = min(max(rows, rowRange.lowerBound), rowRange.upperBound) }
        guard new != layout else { return true }
        return store.resizeGrid(to: new, reduceMotion: reduceMotion)
    }

    private func beginPinch() {
        pinching = true
        dwellTask?.cancel()
        withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) {
            dragFrom = nil
            dragOffset = .zero
            hoverSlot = nil
            mergeSlot = nil
        }
    }

    /// ピンチで 1 段広げる（delta > 0）と、その方向の数を 1 つ減らしてアイコンを大きくする。すぼめると増やす
    private func pinchStep(columns: Bool, delta: Int) {
        if columns {
            changeLayout(columns: layout.columns - delta)
        } else {
            changeLayout(rows: layout.rows - delta)
        }
    }

    // MARK: トレイから置く

    /// トレイのアプリを置けるマスか: 空きマス、グループ（ホームのとき。中に入る）、グループの中身の配置ではグループ自身のマス
    private func acceptsTray(_ slot: Int) -> Bool {
        if slot == reservedSlot { return true }
        guard let item = slots[slot] else { return true }
        return item.kind == .group && !isGroupLayer
    }

    private func trayTargeted(_ slot: Int, _ on: Bool) {
        if on && acceptsTray(slot) {
            if trayHover != slot { UISelectionFeedbackGenerator().selectionChanged() }
            withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) { trayHover = slot }
        } else if trayHover == slot {
            withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) { trayHover = nil }
        }
    }

    /// トレイから落とされた: 空きマスならそこへ、グループならその中（グループのマスに近い空き）へ置く
    private func dropFromTray(_ payloads: [String], at slot: Int) -> Bool {
        trayHover = nil
        guard acceptsTray(slot), let payload = payloads.first, let entry = TrayEntry.entry(for: payload) else { return false }
        let item = entry.makeItem()
        if slot == reservedSlot {
            guard let free = GridDrop.nearestFreeSlots(around: slot, occupied: Set(slots.keys), layout: layout).first
            else { return false }
            slots[free] = item
        } else if var group = slots[slot] {
            guard let free = GridDrop.nearestFreeSlots(around: slot, occupied: Set(group.children.keys), layout: layout).first
            else { return false }
            group.children[free] = item
            slots[slot] = group
        } else {
            slots[slot] = item
        }
        store.loadTrayIcon(entry, for: item.id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        return true
    }

    /// × の大きさ。小さなウィンドウでアイコンが小さいときは、アイコンを隠さないよう × も小さくする
    private func deleteSize(_ metrics: GridMetrics) -> CGFloat {
        windowed ? min(26, max(18, metrics.tile * 0.42)) : 26
    }

    /// 小さなウィンドウでアイコンがとても小さいとき（トレイを開いたときなど）は、× がアイコンを隠すので出さない。
    /// その間も、アイコンをタップした編集画面の「削除」で消せる
    private func showsDelete(_ metrics: GridMetrics) -> Bool { !windowed || metrics.tile >= 30 }

    private func deleteButton(_ slot: Int, _ item: LaunchItem, size: CGFloat) -> some View {
        Button {
            slots[slot] = nil
        } label: {
            Image(systemName: "xmark")
                .font(size < 26 ? .system(size: size * 0.46, weight: .bold) : .caption.bold())
                .frame(width: size, height: size)
                .styledCircleGlass(interactive: true)
                // 小さく描いても、押せる範囲は 26pt のまま
                .contentShape(Circle().inset(by: (size - 26) / 2))
        }
        .accessibilityLabel("\(item.name)を削除")
    }

    /// × の中心: アイコンの左上の角から少し外（持った向きで見た左上）。iPad でアイコンを回しているときは、同じだけ回した位置
    private func deleteButtonCenter(_ slot: Int, metrics: GridMetrics) -> CGPoint {
        // マスの中心から見た、回す前の位置（タイルの左上から 8pt 外にはみ出した 26pt の丸の中心）
        let inset = deleteSize(metrics) * 5 / 26
        return rotated(metrics.center(slot), dx: -metrics.cellSize.width / 2 + inset, dy: -metrics.cellSize.height / 2 + inset)
    }

    /// マスの中心から (dx, dy) ずれた点。iPad でアイコンを回しているときは、マスの中心のまわりに同じだけ回す
    private func rotated(_ center: CGPoint, dx: CGFloat, dy: CGFloat) -> CGPoint {
        let a = iconAngle * .pi / 180
        return CGPoint(x: center.x + dx * cos(a) - dy * sin(a), y: center.y + dx * sin(a) + dy * cos(a))
    }

    /// マスを描く位置。ドラッグ中は、落とし先のアイコンが持ち上げたアイコンの元の場所へ先に動いて、
    /// 離したときの入れ替えの結果を見せる（重ねてグループに入れる待ちの間は動かさない）
    private func displayCenter(_ slot: Int, metrics: GridMetrics) -> CGPoint {
        if let from = dragFrom, slot == hoverSlot, mergeSlot == nil, slots[slot] != nil {
            return metrics.center(from)
        }
        return metrics.center(slot)
    }

    // MARK: ページ

    /// 編集中の横のスワイプ: 持った向きで左へ大きく動かすと次のページ、右へなら前のページ
    private func pageSwipeEnded(_ v: DragGesture.Value, metrics: GridMetrics) {
        guard !isGroupLayer, !pinching, dragFrom == nil, store.board.pageCount > 1,
              ProcessInfo.processInfo.systemUptime - lastTileDrag > 0.25,
              // 取っ手（格子の端に重なっている）から始めた動きは除く
              metrics.latticeRect.insetBy(dx: 24, dy: 24).contains(v.startLocation) else { return }
        let move = PageSwipe.userVector(v.translation, iconDegrees: iconAngle)
        guard abs(move.width) > 60, abs(move.width) > abs(move.height) * 1.5 else { return }
        let side = move.width < 0 ? 1 : -1
        withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) {
            _ = store.showPage(store.currentPage + side)
        }
    }

    /// 持っているアイコンが、持った向きで見てグリッドの左右の端（またはその外）にあるか。隣のページがある側だけ返す
    private func pageEdgeSide(_ point: CGPoint, metrics: GridMetrics) -> Int? {
        guard !isGroupLayer, store.board.pageCount > 1 else { return nil }
        let rect = metrics.latticeRect
        let v = PageSwipe.userVector(CGSize(width: point.x - rect.midX, height: point.y - rect.midY),
                                     iconDegrees: iconAngle)
        let half = (CanvasRotation.isQuarterTurn(iconAngle) ? rect.height : rect.width) / 2
        let zone: CGFloat = 18
        let side: Int
        if v.width > half - zone { side = 1 } else if v.width < -half + zone { side = -1 } else { return nil }
        return (0..<store.board.pageCount).contains(store.currentPage + side) ? side : nil
    }

    /// アイコンを端で少し止めると、隣のページの空きマスへ移してそのページを開く
    private func updatePageEdge(_ point: CGPoint, metrics: GridMetrics, from slot: Int) {
        let side = pageEdgeSide(point, metrics: metrics)
        guard side != edgeSide else { return }
        edgeTask?.cancel()
        edgeSide = side
        guard let side else { return }
        edgeTask = Task { @MainActor in
            try? await Task.sleep(for: Self.edgeDwell)
            guard !Task.isCancelled, edgeSide == side, dragFrom == slot else { return }
            dwellTask?.cancel()
            let moved = store.moveItem(at: slot, orientation: orientation, toPage: store.currentPage + side)
            UINotificationFeedbackGenerator().notificationOccurred(moved ? .success : .error)
            if !moved { return }
            // ページが変わると編集画面は作り直されるが、念のため持っている状態を片付ける
            dragFrom = nil
            dragOffset = .zero
            hoverSlot = nil
            mergeSlot = nil
            edgeSide = nil
        }
    }

    // MARK: ドラッグ

    /// 指の下のマスが変わった。落とし先を示し、重ねられる相手なら、少し止まったら「グループに入れる」に切り替える。
    /// グループの中では、グループ自身のマスが「外に出す」の落とし先になる（待たずに切り替える）
    private func updateHover(_ target: Int?, from: Int) {
        let next = (target == from || (target == reservedSlot && !canTakeOut)) ? nil : target
        guard next != hoverSlot else { return }
        dwellTask?.cancel()
        withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) {
            hoverSlot = next
            mergeSlot = next != nil && next == reservedSlot ? next : nil
        }
        guard let next else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        // グループの中ではグループを作らない（入れ替えだけ）
        guard !isGroupLayer, GridDrop.canMerge(slots, moving: from, onto: next) else { return }
        dwellTask = Task { @MainActor in
            try? await Task.sleep(for: Self.mergeDwell)
            guard !Task.isCancelled, hoverSlot == next, dragFrom == from else { return }
            withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) { mergeSlot = next }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    /// 指を離した: 重ねていればグループに入れる / 新しいグループを作る。そうでなければ入れ替える
    private func endDrag(from slot: Int, at target: Int?) {
        dwellTask?.cancel()
        withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) {
            if let target, target == mergeSlot, target == reservedSlot {
                let ok = onTakeOut?(slot, nil) ?? false
                UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
            } else if let target, target == mergeSlot {
                if GridDrop.merge(&slots, moving: slot, onto: target, layout: layout) {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    // グループがいっぱいなどで入らない: 何も変えない
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            } else if let target, target != slot, target != reservedSlot {
                GridDrop.swap(&slots, slot, target)
            }
            // 格子の外で離したときは元の位置のまま
            dragFrom = nil
            dragOffset = .zero
            hoverSlot = nil
            mergeSlot = nil
        }
    }

    @ViewBuilder
    private func cell(_ slot: Int, metrics: GridMetrics) -> some View {
        if slot == reservedSlot {
            // グループ自身: アイコンを縁取りして示す。タップでグループの名前やアイコンを編集する
            TileView(item: reservedItem, metrics: metrics)
                .overlay(alignment: .top) {
                    iconShape(metrics.tile)
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .frame(width: metrics.tile + 8, height: metrics.tile + 8)
                        .offset(y: -4)
                        .accessibilityHidden(true)
                }
                // 中身を持ち上げている間は、ここに重ねると外に出せることを示す
                .overlay(alignment: .top) {
                    if dragFrom != nil {
                        Text(canTakeOut ? "外に出す" : "空きなし")
                            .font(.caption.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.black.opacity(0.7)))
                            .frame(width: metrics.tile, height: metrics.tile)
                            .transition(.opacity)
                            .accessibilityHidden(true)
                    }
                }
                .scaleEffect(mergeSlot == slot ? 1.12 : 1)
                .modifier(OrientationReveal(token: revealToken,
                                            delay: OrientationReveal.delay(slot: slot, layout: layout),
                                            hidden: iconsHidden))
                .rotationEffect(.degrees(iconAngle))
                .contentShape(Rectangle())
                .onTapGesture { onReservedTap?() }
                .dropDestination(for: String.self) { items, _ in dropFromTray(items, at: slot) }
                                 isTargeted: { trayTargeted(slot, $0) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("グループの名前とアイコンを編集")
                .accessibilityIdentifier("geode-group-self")
        } else if let item = slots[slot] {
            TileView(item: item, metrics: metrics)
                .modifier(OrientationReveal(token: revealToken,
                                            delay: OrientationReveal.delay(slot: slot, layout: layout),
                                            hidden: iconsHidden))
                // iPad: アイコンだけを持った向きに回す（ドラッグの移動量は回さない）
                .rotationEffect(.degrees(iconAngle))
                .offset(dragFrom == slot ? dragOffset : .zero)
                // 持ち上げたアイコンは少し大きく。重ねる相手は大きくして「ここに入る」ことを示す
                .scaleEffect(dragFrom == slot ? 1.1 : mergeSlot == slot ? 1.12 : 1)
                .shadow(color: .black.opacity(dragFrom == slot ? 0.25 : 0), radius: 10, y: 6)
                .contentShape(Rectangle())
                .onTapGesture {
                    // グループはタップで中身の配置へ（ホーム画面と同じグリッドの上で）。アクションは編集画面
                    if item.kind == .group && !isGroupLayer {
                        store.editingGroupSlot = slot
                    } else {
                        target = EditorTarget(slot: slot, item: item)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 8, coordinateSpace: .named("editgrid"))
                        .onChanged { v in
                            guard !pinching else { return }
                            if dragFrom != slot {
                                // 持ち上げた: 触覚で知らせる
                                dragFrom = slot
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                            lastTileDrag = ProcessInfo.processInfo.systemUptime
                            dragOffset = v.translation
                            updateHover(metrics.slot(at: v.location), from: slot)
                            updatePageEdge(v.location, metrics: metrics, from: slot)
                        }
                        .onEnded { v in
                            edgeTask?.cancel()
                            edgeSide = nil
                            // ピンチに切り替わったときは何もしない
                            guard dragFrom == slot else { return }
                            endDrag(from: slot, at: metrics.slot(at: v.location))
                        }
                )
                // トレイのアプリをグループに落とすと、中に入る
                .dropDestination(for: String.self) { items, _ in dropFromTray(items, at: slot) }
                                 isTargeted: { trayTargeted(slot, $0) }
        } else {
            // 空きマス: アイコンと同じ角丸のガラスタイル + 中央に＋
            Button {
                if allowGroups {
                    createSlot = slot
                } else {
                    target = EditorTarget(slot: slot, item: LaunchItem(kind: .action, name: ""))
                }
            } label: {
                if uiStyle == UIStyle.glow.rawValue {
                    // グロー: 暗いガラスのタイルに銀色の＋
                    GlowTileBackground(size: metrics.tile, dim: true)
                        .overlay { GlowSymbol(name: "plus", size: metrics.tile * 0.85) }
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: metrics.tile * 0.36, weight: .regular))
                        .foregroundStyle(.white)
                        .frame(width: metrics.tile, height: metrics.tile)
                        .glass(in: iconShape(metrics.tile), tint: Self.addColor, interactive: true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("空きマス")
            .accessibilityIdentifier("empty-slot-\(slot)")
            // トレイのアプリをここへ落とすと置ける
            .dropDestination(for: String.self) { items, _ in dropFromTray(items, at: slot) }
                             isTargeted: { trayTargeted(slot, $0) }
        }
    }
}

/// 行・列を変える取っ手。「＋」「−」で 1 つずつ、取っ手を引っぱると 1 マス分ごとに増減する（列は右へ、行は下へで増える）
struct GridSizeHandle: View {
    enum Axis { case columns, rows }
    let axis: Axis
    let count: Int
    let range: ClosedRange<Int>
    /// 1 マス分の移動量（これだけ引っぱると 1 つ増減）
    let pitch: CGFloat
    /// iPad: 数字だけ持った向きで読めるように回す
    var iconAngle: Double = 0
    /// 下の帯に出すときの名前（「列」「行」）。帯では − 列 4 ＋ の横並びにし、どちらも右へ引くと増える。
    /// 端末を横に持っているときはキャンバスの列が見た目の行になるので、見えているとおりの名前を渡す
    var barTitle: String? = nil
    let change: (Int) -> Bool
    @State private var start: Int?

    private var name: String { barTitle ?? (axis == .columns ? "列" : "行") }
    private var key: String { axis == .columns ? "columns" : "rows" }

    private func button(_ symbol: String, _ label: String, id: String, to value: Int, disabled: Bool) -> some View {
        Button { _ = change(value) } label: {
            Image(systemName: symbol)
                .font(.callout.weight(.semibold))
                .frame(width: barTitle == nil ? 34 : 36, height: barTitle == nil ? 34 : GlassRules.Size.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    var body: some View {
        let vertical = axis == .columns && barTitle == nil
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let plus = button("plus", "\(name)を増やす", id: "grid-\(key)-plus", to: count + 1, disabled: count >= range.upperBound)
        let minus = button("minus", "\(name)を減らす", id: "grid-\(key)-minus", to: count - 1, disabled: count <= range.lowerBound)
        let number = Text("\(count)")
            .font(.caption.monospacedDigit().weight(.semibold))
            .frame(width: 34, height: 20)
            .rotationEffect(.degrees(iconAngle))
            .accessibilityLabel("\(name)の数 \(count)")
        layout {
            if vertical {
                plus
                number
                minus
            } else if let barTitle {
                minus
                Text("\(barTitle) \(count)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 38)
                    .accessibilityLabel("\(name)の数 \(count)")
                plus
            } else {
                minus
                number
                plus
            }
        }
        .glass(in: Capsule(), interactive: true)
        // 取っ手を引っぱる: 1 マス分ごとに 1 つ増減（列は右、行は下へ引くと増える）
        .gesture(DragGesture(minimumDistance: 6).onChanged { v in
            if start == nil { start = count }
            let distance = axis == .columns || barTitle != nil ? v.translation.width : v.translation.height
            let target = min(max((start ?? count) + Int((distance / max(pitch, 1)).rounded()), range.lowerBound),
                             range.upperBound)
            if target != count { _ = change(target) }
        }.onEnded { _ in start = nil })
        .accessibilityElement(children: .contain)
    }
}

extension BoardStore {
    /// 今のページの行と列を変え、触覚で知らせる。アイコンが収まらないときは変えずに false
    func resizeGrid(to new: GridLayout, reduceMotion: Bool) -> Bool {
        var ok = false
        withAnimation(GlassRules.Motion.snappy(reduceMotion: reduceMotion)) { ok = applyLayout(new) }
        if ok {
            UISelectionFeedbackGenerator().selectionChanged()
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        return ok
    }
}

/// iPad の小さなウィンドウの編集で、下の帯に出す列と行の操作（ユーザーの指摘: グリッドに重なる取っ手は操作しづらい）。
/// 列・行の名前は、いま見えている向きのとおり（端末を横に持つと、キャンバスの行が見た目の列になる）
struct GridSizeBar: View {
    let orientation: BoardOrientation
    /// 狭くて並べられないとき: 1 つのボタンにまとめ、メニューで増減する
    var asMenu = false
    @EnvironmentObject private var store: BoardStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var layout: GridLayout { store.board.layout(for: orientation, page: store.currentPage) }

    private struct Entry: Identifiable {
        let title: String
        let axis: GridSizeHandle.Axis
        var id: String { title }
    }

    /// 見た目の列 → 行の順に並べる
    private var entries: [Entry] {
        orientation == .landscape
            ? [Entry(title: "列", axis: .rows), Entry(title: "行", axis: .columns)]
            : [Entry(title: "列", axis: .columns), Entry(title: "行", axis: .rows)]
    }

    private func count(_ axis: GridSizeHandle.Axis) -> Int { axis == .columns ? layout.columns : layout.rows }
    private func range(_ axis: GridSizeHandle.Axis) -> ClosedRange<Int> { axis == .columns ? Board.padColumns : Board.padRows }

    private func change(_ axis: GridSizeHandle.Axis, to value: Int) -> Bool {
        var new = layout
        if axis == .columns { new.columns = value } else { new.rows = value }
        return store.resizeGrid(to: new, reduceMotion: reduceMotion)
    }

    var body: some View {
        if asMenu {
            Menu {
                ForEach(entries) { entry in
                    let value = count(entry.axis)
                    Section("\(entry.title) \(value)") {
                        Button { _ = change(entry.axis, to: value + 1) } label: { Label("\(entry.title)を増やす", systemImage: "plus") }
                            .disabled(value >= range(entry.axis).upperBound)
                        Button { _ = change(entry.axis, to: value - 1) } label: { Label("\(entry.title)を減らす", systemImage: "minus") }
                            .disabled(value <= range(entry.axis).lowerBound)
                    }
                }
            } label: {
                Text("\(count(entries[0].axis)) × \(count(entries[1].axis))")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .fixedSize()
                    .padding(.horizontal, GlassRules.Spacing.m)
                    .frame(minWidth: GlassRules.Size.minTap, minHeight: GlassRules.Size.minTap)
            }
            // 続けて増減できるよう、選んでもメニューを閉じない
            .menuActionDismissBehavior(.disabled)
            .glass(in: Capsule(), interactive: true)
            .accessibilityLabel("列と行")
            .accessibilityIdentifier("grid-size-menu")
        } else {
            HStack(spacing: GlassRules.Spacing.m) {
                ForEach(entries) { entry in
                    GridSizeHandle(axis: entry.axis, count: count(entry.axis), range: range(entry.axis), pitch: 44,
                                   barTitle: entry.title) { change(entry.axis, to: $0) }
                }
            }
        }
    }
}

/// 2 本指のピンチを読む（UIKit）。指 2 本の並びが横なら列、縦なら行。1.3 倍ごとに 1 段。
/// ウィンドウに付けて、グリッドの範囲の中で始まったピンチだけを受ける（ほかのタッチは邪魔しない）
struct PinchReader: UIViewRepresentable {
    var enabled: Bool
    let onBegin: () -> Void
    /// delta > 0: 広げた（その方向の数を減らす）、delta < 0: すぼめた
    let onStep: (_ columns: Bool, _ delta: Int) -> Void
    let onEnd: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.coordinator = context.coordinator
        context.coordinator.parent = self
        return view
    }

    func updateUIView(_ view: AnchorView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ view: AnchorView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: PinchReader?
        private weak var anchor: UIView?
        private var recognizer: UIPinchGestureRecognizer?
        private var columns = true
        private var applied = 0

        func attach(to anchor: UIView) {
            detach()
            guard let window = anchor.window else { return }
            self.anchor = anchor
            let recognizer = UIPinchGestureRecognizer(target: self, action: #selector(handle(_:)))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
        }

        func detach() {
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard parent?.enabled == true, let anchor, let window = anchor.window else { return false }
            // シート（設定・編集画面）が開いている間は受けない
            if window.rootViewController?.presentedViewController != nil { return false }
            return anchor.bounds.contains(touch.location(in: anchor))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func handle(_ recognizer: UIPinchGestureRecognizer) {
            guard let anchor, let parent else { return }
            switch recognizer.state {
            case .began:
                applied = 0
                if recognizer.numberOfTouches >= 2 {
                    let a = recognizer.location(ofTouch: 0, in: anchor), b = recognizer.location(ofTouch: 1, in: anchor)
                    columns = abs(a.x - b.x) >= abs(a.y - b.y)
                }
                parent.onBegin()
            case .changed:
                let steps = Int((log(max(recognizer.scale, 0.01)) / log(1.3)).rounded(.towardZero))
                if steps != applied {
                    parent.onStep(columns, steps - applied)
                    applied = steps
                }
            case .ended, .cancelled, .failed:
                parent.onEnd()
            default:
                break
            }
        }
    }
}
