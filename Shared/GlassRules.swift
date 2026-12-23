import SwiftUI

/// geode と作者のほかの 2 つの iOS アプリ（全部で 3 つ）で共通にする Liquid Glass の決まり。
/// 値は 3 つのアプリで同じにする（変えるときは 3 つとも変える）。考え方は docs/GLASS_RULES.md。
/// 画面のコードには数値を直書きせず、ここの役割の名前を使う。
enum GlassRules {
    /// 角の丸み。入れ子にするときは「外側の半径 − 余白 = 内側の半径」（同心）にする。
    enum Radius {
        /// 浮いたパネル、シート、大きなカード
        static let panel: CGFloat = 28
        /// パネルの中の囲み（28 − 余白 8）
        static let card: CGFloat = 20
        /// パネルの中の部品（28 − 余白 12）
        static let inner: CGFloat = 16
        /// 一覧の選択中の行、小さな囲み
        static let row: CGFloat = 12

        /// 外側の半径と余白から、同心になる内側の半径を求める。
        static func concentric(outer: CGFloat, padding: CGFloat) -> CGFloat {
            max(outer - padding, 0)
        }
    }

    /// 間隔。4pt を最小単位、8pt を基本にする。
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48

        /// 並んだガラスを GlassEffectContainer でまとめるときの、溶け合い始める距離
        static let glassMerge: CGFloat = 12
        /// 止まっているときは別々に見せたいガラスどうしの間隔（glassMerge より広く取る）
        static let glassGap: CGFloat = 16
    }

    /// 大きさ
    enum Size {
        /// 押せる範囲の最小（Apple の基準の 44pt）。見た目が小さくても当たり判定はこれ以上にする
        static let minTap: CGFloat = 44
    }

    /// ガラスに乗せる色。ふだんのガラスは色なしにし、色はオン・選択中・いちばん大事な操作だけに使う。
    enum Tint {
        /// オン・選択中のガラスに乗せるアクセント色の濃さ。上の文字は白の太字にする
        static let onOpacity: Double = 0.85
    }

    /// 動き。位置・大きさ・形はばね（少し行き過ぎてよい）、色・透明度は行き過ぎない短い変化にする。
    enum Motion {
        /// 部品が出る・消える・形を変えるときのばね
        static let fluidSpring: Animation = .spring(response: 0.38, dampingFraction: 0.82)
        /// 押したときの反応など、すぐ止まってほしい小さな動き
        static let snappySpring: Animation = .spring(response: 0.28, dampingFraction: 0.86)
        /// 色・透明度の変化（行き過ぎない）
        static let effect: Animation = .easeOut(duration: 0.2)
        /// 「視差効果を減らす」がオンのときの動き（動かさずに、ふわっと切り替えるだけ）
        static let reduced: Animation = .easeInOut(duration: 0.2)

        static func fluid(reduceMotion: Bool) -> Animation {
            reduceMotion ? reduced : fluidSpring
        }

        static func snappy(reduceMotion: Bool) -> Animation {
            reduceMotion ? reduced : snappySpring
        }

        /// 文字や記号が入れ替わるとき（曲名、ボタンの記号など）。ぼかしながら入れ替え、
        /// 「視差効果を減らす」では短いフェードだけにする
        static func swap(reduceMotion: Bool) -> AnyTransition {
            reduceMotion ? .opacity : AnyTransition(.blurReplace)
        }

        /// 動きの長さの上限（秒）。ばねの response もこの中に収める
        enum Timing {
            /// 押したときの反応、選択の印の移動など小さな反応
            static let feedback: Double = 0.2
            /// メニュー・パネル・トレイの開閉
            static let openClose: Double = 0.3
            /// ボタンがパネルに変わるなど、形が変わる動き
            static let morph: Double = 0.45
        }
    }

    /// 「コントラストを上げる」のときのガラスの縁
    enum Contrast {
        static let edgeWidth: CGFloat = 1
        static let edgeOpacity: Double = 0.6
    }
}

/// 「コントラストを上げる」がオンのときだけ、面の縁に濃い線を足す。
/// iOS 26 以降の Liquid Glass は OS が自動で合わせるので、それより前の OS の代わりの見た目（すりガラスの素材）に付ける。
struct GlassContrastEdge<S: Shape>: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S

    func body(content: Content) -> some View {
        content.overlay {
            if contrast == .increased {
                shape
                    .stroke(Color.primary.opacity(GlassRules.Contrast.edgeOpacity), lineWidth: GlassRules.Contrast.edgeWidth)
                    .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    /// 「コントラストを上げる」がオンのときだけ、面の縁に濃い線を足す（GlassContrastEdge）。
    func glassContrastEdge<S: Shape>(in shape: S) -> some View {
        modifier(GlassContrastEdge(shape: shape))
    }
}
