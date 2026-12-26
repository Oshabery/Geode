import SwiftUI

/// ページ（配置の 2 パターン目以降）の切り替え。ユーザーの指定: iPhone のホーム画面のように横のスワイプで切り替える。
/// iPad ではグリッドが端末に対して動かず、アイコンだけが持った向きに回るので、
/// 「持った向きから見た左右」をキャンバスの中の向きに直して使う（`geodeIconAngle` = ウィンドウが端末に対して回っている角度）
enum PageSwipe {
    /// 指を横へこれだけ動かしたらページのスワイプとみなす（pt）
    static let threshold: CGFloat = 14
    /// 離したとき、ページの幅のこの割合を超えて動かしていれば切り替える
    static let commitFraction: CGFloat = 0.25
    /// これより速くはじいたら、短くても切り替える（pt/秒）
    static let flickVelocity: CGFloat = 400
    /// 端のページでそれ以上進めないとき、指の動きに対してずらす割合（ゴムのように戻る）
    static let rubberBand: CGFloat = 0.3
    /// 切り替わる動き（Apple 標準のばね。ページが横へすべって止まる）
    static let animation = Animation.snappy(duration: 0.32)

    /// ベクトルを時計回りに degrees 度回す（SwiftUI の rotationEffect・UIKit の変換と同じ向き。y は下向き）
    static func rotate(_ v: CGSize, by degrees: Double) -> CGSize {
        let r = degrees * .pi / 180
        let c = CGFloat(cos(r)), s = CGFloat(sin(r))
        return CGSize(width: v.width * c - v.height * s, height: v.width * s + v.height * c)
    }

    /// キャンバスの中の移動量を、持った向きから見た移動量に直す
    static func userVector(_ v: CGSize, iconDegrees: Double) -> CGSize { rotate(v, by: -iconDegrees) }

    /// 持った向きから見た移動量を、キャンバスの中の移動量に直す
    static func canvasVector(_ v: CGSize, iconDegrees: Double) -> CGSize { rotate(v, by: iconDegrees) }

    /// 持った向きから見たページの幅（横へすべらせる距離）
    static func pageWidth(of size: CGSize, iconDegrees: Double) -> CGFloat {
        CanvasRotation.isQuarterTurn(iconDegrees) ? size.height : size.width
    }

    /// 離したときに隣のページへ切り替えるか。offset は持った向きでの横のずれ（左へ動かすと負）、
    /// velocity は同じ向きの速さ、side は隣のページの側（次のページ = +1、前のページ = -1）
    static func shouldCommit(offset: CGFloat, velocity: CGFloat, side: Int, pageWidth: CGFloat) -> Bool {
        // 次のページへは左へ動かす（offset が負）。前のページへは右
        let toward = -offset * CGFloat(side)
        let speed = -velocity * CGFloat(side)
        guard toward > 0 else { return false }
        return toward > pageWidth * commitFraction || (speed > flickVelocity && toward > threshold)
    }
}

/// ページの点（iOS のホーム画面と同じ）。押すとそのページへ。VoiceOver では上下のスワイプで前後のページへ
struct PageDots: View {
    let count: Int
    let current: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { page in
                Circle()
                    .fill(page == current ? Color.primary : Color.secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                    .frame(width: 14, height: 28)
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(page) }
            }
        }
        .padding(.horizontal, 6)
        .animation(.easeOut(duration: 0.15), value: current)
        .accessibilityElement()
        .accessibilityLabel("ページ")
        .accessibilityValue("\(current + 1) / \(count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if current + 1 < count { onSelect(current + 1) }
            case .decrement: if current > 0 { onSelect(current - 1) }
            @unknown default: break
            }
        }
        .accessibilityIdentifier("geode-page-dots")
    }
}

/// 編集モードの上に出す、ページの切り替え・追加・複製・削除
struct EditPageControl: View {
    /// full: ‹ 点 › とメニュー、dots: 点とメニュー、menu: 「1/2」のメニューだけ（前後のページもメニューに入れる）。
    /// 下の 2 つは iPad の小さなウィンドウで幅が足りないとき
    enum Style { case full, dots, menu }
    var style = Style.full
    let count: Int
    let current: Int
    let onSelect: (Int) -> Void
    let onAdd: (_ duplicate: Bool) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if style == .full {
                Button { onSelect(current - 1) } label: {
                    Image(systemName: "chevron.backward").frame(width: 30, height: 36)
                }
                .disabled(current == 0)
                .accessibilityLabel("前のページ")
                .accessibilityIdentifier("geode-page-prev")
            }
            if style != .menu { PageDots(count: count, current: current, onSelect: onSelect) }
            if style == .full {
                Button { onSelect(current + 1) } label: {
                    Image(systemName: "chevron.forward").frame(width: 30, height: 36)
                }
                .disabled(current + 1 >= count)
                .accessibilityLabel("次のページ")
                .accessibilityIdentifier("geode-page-next")
            }
            Menu {
                if style == .menu && count > 1 {
                    Button { onSelect(current - 1) } label: { Label("前のページ", systemImage: "chevron.backward") }
                        .disabled(current == 0)
                    Button { onSelect(current + 1) } label: { Label("次のページ", systemImage: "chevron.forward") }
                        .disabled(current + 1 >= count)
                    Divider()
                }
                Button { onAdd(false) } label: { Label("空のページを追加", systemImage: "plus.rectangle") }
                    .disabled(count >= Board.maxPages)
                    .accessibilityIdentifier("geode-page-add-empty")
                Button { onAdd(true) } label: { Label("このページを複製して追加", systemImage: "plus.rectangle.on.rectangle") }
                    .disabled(count >= Board.maxPages)
                    .accessibilityIdentifier("geode-page-duplicate")
                if current > 0 {
                    Button(role: .destructive, action: onDelete) { Label("このページを削除", systemImage: "trash") }
                        .accessibilityIdentifier("geode-page-delete")
                }
            } label: {
                if style == .menu {
                    Text("\(current + 1)/\(count)").monospacedDigit().fixedSize().frame(minWidth: 36, minHeight: 36)
                } else {
                    Image(systemName: "plus.rectangle.on.rectangle").frame(width: 34, height: 36)
                }
            }
            .accessibilityLabel("ページの追加と削除")
            .accessibilityIdentifier("geode-page-menu")
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 4)
        .frame(height: 36)
        .glass(in: Capsule(), interactive: true)
        .glassMaterialize()
    }
}
