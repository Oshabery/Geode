import SwiftUI

/// トレイに並べる 1 項目（この端末で見つかったアプリ、または本体の操作）
struct TrayEntry: Identifiable, Hashable {
    /// "app:<辞書の ID>" / "action:<操作名>"
    let id: String
    let name: String
    let urlString: String
    let symbol: String
    var isToggle = false
    /// アプリのとき: App Store からアイコンを取るための辞書の項目
    var app: CatalogApp? = nil

    /// ドラッグで渡す文字列
    var payload: String { Self.prefix + id }
    static let prefix = "geode-tray:"

    /// 置くアイテム（アイコン画像は置いた後に取ってきて差し替える）
    func makeItem() -> LaunchItem {
        var item = LaunchItem(kind: .action, name: name, urlString: urlString, symbol: symbol)
        item.isToggle = isToggle ? true : nil
        return item
    }

    /// この端末で見つかったアプリ
    @MainActor static var apps: [TrayEntry] {
        CatalogStore.shared.detected.map {
            TrayEntry(id: "app:" + $0.id, name: $0.name, urlString: $0.scheme, symbol: $0.symbol, app: $0)
        }
    }

    /// 入力の要らない本体の操作（ライト、明るさ、ミュージックの操作など）
    static var actions: [TrayEntry] {
        (DirectAction.switches + DirectAction.others).filter { $0.input == nil }.compactMap { action in
            action.makeURL("").map {
                TrayEntry(id: "action:" + action.id, name: action.title, urlString: $0, symbol: action.symbol,
                          isToggle: SystemActions.directKind($0)?.isSwitch ?? false)
            }
        }
    }

    /// ドラッグで受け取った文字列から項目を探す
    @MainActor static func entry(for payload: String) -> TrayEntry? {
        guard payload.hasPrefix(prefix) else { return nil }
        let id = String(payload.dropFirst(prefix.count))
        return (apps + actions).first { $0.id == id }
    }
}

/// 編集モードの下に出す、アプリのトレイ（ユーザーの指定: グリッドの操作を GUI で直感的に。提案した 3 案のうち 2 つ目）。
/// アプリや本体の操作を、マスへドラッグして置く（iOS のドラッグ＆ドロップ）。タップすると空いているマスに置く
/// （グループの中身を配置中なら、そのグループの中）。閉じると小さなボタンだけになる
struct AppTray: View {
    let orientation: BoardOrientation
    /// iPad の小さなウィンドウ: 開閉ボタンの横に列と行の操作を並べ、トレイは低くして、マスが見えるようにする
    var windowed = false
    @EnvironmentObject private var store: BoardStore
    @ObservedObject private var catalog = CatalogStore.shared
    @AppStorage("trayOpen") private var open = false
    @AppStorage("trayTab") private var tab = 0
    @State private var query = ""
    @State private var message: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 開閉ボタンとトレイのガラスをつなぐ名前（iOS 26 ではボタンのガラスからトレイが広がる）
    @Namespace private var trayGlass

    private var entries: [TrayEntry] {
        let all = tab == 0 ? TrayEntry.apps : TrayEntry.actions
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 10) {
            // 開閉ボタンは右下に置く（下端の真ん中には行の取っ手があるので重ねない）
            if windowed {
                windowedBar
            } else {
                HStack {
                    Spacer()
                    toggleButton()
                }
            }

            if open {
                VStack(spacing: windowed ? GlassRules.Spacing.s : 10) {
                    if windowed {
                        // 切り替えと検索を 1 段にまとめて低くする
                        HStack(spacing: GlassRules.Spacing.s) {
                            tabPicker
                            if tab == 0 { searchField }
                        }
                    } else {
                        tabPicker
                        if tab == 0 { searchField }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(entries) { tile($0) }
                        }
                        .padding(.horizontal, 2)
                    }
                    .frame(height: 86)
                    .overlay {
                        if entries.isEmpty {
                            Text(tab == 0 ? "見つかったアプリはありません" : "項目はありません")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    // 小さなウィンドウでは、知らせることがあるときだけ出す
                    if !windowed || message != nil {
                        Text(message ?? "マスへドラッグするか、タップすると空いているマスに置きます")
                            .font(.caption)
                            .foregroundStyle(message == nil ? Color.secondary : Color.orange)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(windowed ? GlassRules.Spacing.m : 14)
                .frame(maxWidth: 560)
                .glass(in: RoundedRectangle(cornerRadius: GlassRules.Radius.panel, style: .continuous))
                .glassMorphID("trayPanel", in: trayGlass)
                .frame(maxWidth: .infinity)
                .transition(trayTransition)
            }
        }
        // ボタンとトレイを 1 つのガラスのまとまりにする。止まっているときは溶け合わない距離（ボタンとの間 10 より狭い 8）
        .glassGroup(spacing: GlassRules.Spacing.s)
        .padding(.horizontal, 12)
        .onChange(of: tab) { _, _ in message = nil }
    }

    /// トレイの出入り。iOS 26 ではガラスがボタンからつながって広がるので、中身はフェードだけにする。
    /// それより前の OS はこれまでどおり下から（「視差効果を減らす」ではフェードだけ）
    private var trayTransition: AnyTransition {
        if #available(iOS 26.0, *) { return .opacity }
        return reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    private var tabPicker: some View {
        Picker("トレイの中身", selection: $tab) {
            Text("アプリ").tag(0)
            Text("本体の操作").tag(1)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var searchField: some View {
        TextField("アプリを検索", text: $query)
            .textFieldStyle(.roundedBorder)
            .submitLabel(.search)
    }

    /// 小さなウィンドウの下の帯: 列と行の操作と、開閉ボタン。幅が足りなければ、ボタンを記号だけに、次に列と行をメニューにまとめる。
    /// グループの中身を配置している間は、列と行は出さない（グリッドはホームと共通のため。これまでどおり）
    private var windowedBar: some View {
        ViewThatFits(in: .horizontal) {
            barRow(asMenu: false, iconOnly: false)
            barRow(asMenu: false, iconOnly: true)
            barRow(asMenu: true, iconOnly: true)
        }
    }

    private func barRow(asMenu: Bool, iconOnly: Bool) -> some View {
        HStack(spacing: GlassRules.Spacing.m) {
            if store.editingGroupSlot == nil { GridSizeBar(orientation: orientation, asMenu: asMenu) }
            Spacer(minLength: 0)
            toggleButton(iconOnly: iconOnly)
        }
    }

    private func toggleButton(iconOnly: Bool = false) -> some View {
        Button {
            withAnimation(GlassRules.Motion.fluid(reduceMotion: reduceMotion)) { open.toggle() }
        } label: {
            Group {
                if iconOnly {
                    Image(systemName: open ? "chevron.down" : "plus.app")
                        .frame(width: GlassRules.Size.minTap)
                } else {
                    Label(open ? "トレイを閉じる" : "アプリを追加", systemImage: open ? "chevron.down" : "plus")
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                }
            }
            // ＋と下向きの矢印の入れ替えは、記号の入れ替えの動きで
            .contentTransition(.symbolEffect(.replace))
            .font(.subheadline.weight(.semibold))
            .frame(height: windowed ? GlassRules.Size.minTap : 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "トレイを閉じる" : "アプリを追加")
        .glass(in: Capsule(), interactive: true)
        .glassMorphID("trayButton", in: trayGlass)
        .accessibilityIdentifier("geode-tray-toggle")
    }

    private func tile(_ entry: TrayEntry) -> some View {
        Button {
            if store.addFromTray(entry, orientation: orientation) {
                message = nil
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else {
                message = "空いているマスがありません"
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        } label: {
            tileFace(entry)
        }
        .buttonStyle(.plain)
        // 長押しで持ち上げて、マスへ落とす
        .draggable(entry.payload) { tileFace(entry) }
        .accessibilityLabel(entry.name)
        .accessibilityHint("タップで空いているマスに置く。ドラッグで好きなマスに置く")
        .accessibilityIdentifier("tray-" + entry.id)
    }

    private func tileFace(_ entry: TrayEntry) -> some View {
        VStack(spacing: 6) {
            Image(systemName: entry.symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 54, height: 54)
                .background(iconShape(54).fill(Color.accentColor.opacity(0.15)))
            Text(entry.name)
                .font(.caption2)
                .lineLimit(1)
                .frame(width: 66)
        }
        .contentShape(Rectangle())
    }
}
