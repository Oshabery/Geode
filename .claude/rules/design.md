---
paths:
  - "App/GlowStyle.swift"
  - "App/Theme.swift"
  - "App/SettingsView.swift"
  - "App/GridViews.swift"
  - "App/EditGridView.swift"
  - "App/ContentView.swift"
  - "App/ItemEditor.swift"
  - "App/AppTray.swift"
  - "App/CompactStrip.swift"
  - "App/Pages.swift"
  - "App/BoardStore.swift"
  - "Shared/*.swift"
  - "Widget/**/*.swift"
---

# 見た目（標準とグロー・設定画面）

- **ベース色**: `LaunchItem.baseColor`（HSB 文字列、Optional）。画像の無いシンボルアイコンの下地に使う。`HSBColor` はウィジェットからも使うので `Shared/HSBColor.swift` に置く
- **スイッチ**: オン / オフの操作は、オンの間アイコンをネガポジ反転して示す（シンボルは記号と下地の色を入れ替え、画像は色を反転。小さなスイッチ表示はユーザーの指定でやめた）。押すと `.rigid` の触覚を返す（`BoardStore.launch` だけで行う）。Geode で直接の操作（`DirectKind.isSwitch`）は URL から判定し、実際の状態を読む（`directActionPerformed` 通知、前面復帰時、ミュージックの再生状態通知で `refreshDirectStates`）。ショートカット経由は `isToggle == true` で、状態を読めないので推定値。`geode://` への成功の戻りで切り替え、設定画面で手動補正できる。推定値は `UserDefaults` の `toggleStates`（盤面とは別）
- **デザイン**: 設定の「デザイン」（`@AppStorage("uiStyle")`）で「標準」と「グロー」を切り替える。標準を選んでいる間はこれまでの見た目を一切変えないこと（ユーザーの条件。グローの描画は `App/GlowStyle.swift` に置き、各所は `if/else` で分岐）。グローの色は `@AppStorage("glowHue")`（色相 0–360、プリセットは `GlowPalette.presets`）で、ベース色を指定したアイテムはその色相を優先する。「グラデ」（`glowGradient`）はアプリアイコンの配色（中心の色相からのずれ `GlowPalette.gradientOffsets`: コーラル・ピンク・パープル・ブルー・シアン）で、背景の下からの光の色を左から右へ 3 色（ピンク → パープル → ブルー）に移り変わらせ、タイルとボタンを上ピンク寄り → 下ブルー寄りにする。色相のスライダーで全体がそろってずれる。「モノトーン」（`glowMono`）は、グローの色から作る背景・タイル・記号・下の光・丸いボタンだけ `.saturation(0)` で色を抜く（ベース色のアイコンと画像は色のまま）。グローの明るさは `glowLight`（既定はダーク）で、グローの各ビューは `colorScheme` を見てライト用の配色に分岐する（ダークの見た目は変えないこと）。グローのライトではグループ階層の背景も明るいすりガラス（中心は透け、離れるほど白い霧）にし、中身もライトの配色で描く。グローは表示時だけ配色を固定し、保存済みの外観・背景色・ガラス風アイコンの設定は書き換えない。グローのタイルではぼかしと影を使わない（グループ表示を重くしないため）。傾き（`GlowMotion`、CoreMotion の重力）で光の向き（`GlowLight`）を動かす。傾き 0 では真下からの光。ライトの強さは `glowIntensity`（1...10、5 が基準）で、背景の色の光の濃さと広がり、タイルの外にこぼれる光、シンボルのタイルと丸いボタンの色の濃さ・明るさ（`GlowPalette.tileScale`、オンの状態は変えない）に効く。地の色は真っ黒ではなく `Color(white: 0.04)`（ユーザーの指定）。タイルの外の光は傾きで動く幅を小さくしてある（`GlowUnderLight.travel`）。グローのライトでは、この光の代わりに同じ形の影を落とす（傾きでは光と反対側へ動く）。視差: 通常モードのグリッド（グループ内を含む）のアイコンは傾きと逆へ最大 `glowParallax` pt ずれる（`GlowParallax`、見た目だけで当たり判定は動かさない。編集中は動かさない）。傾きは重力から角度（左右 asin、前後は y-z 面の角度）に直して縦横同じ感度にし、ベクトルの長さで 1 までに抑える。120 回/秒で読み（`CADisableMinimumFrameDurationOnPhone` で 120Hz 表示を許可）、視差は速い `GlowParallaxMotion`（ほぼ遅れなし）、光・反射・影は `GlowMotion.tilt`（少しなめらか、60 回/秒。全アイコン分の描き直しでタッチへの反応が遅れないよう間引く）と分けている。向きは `GlowMotion.signX/signY` と `GlowLight.direction`。重力は画面の向き（横向き・逆さ）に合わせて画面の座標に直してから使い（`GlowMotion.screenGravity`）、向きが変わったら基準の姿勢を取り直す。傾きは末端の小さなビュー（`GlowEdges` / `GlowSurfaceLight` / `GlowUnderLight` / `GlowBackground`）だけが購読し、`ContentView` や `TileView` では購読しない（毎回グリッド全体が描き直されるため）。アイコンの表面には傾きですべる丸い照明の映り込み（`GlowSpecular`、端がなだらかに消える放射グラデーション）を左上の縁の近くに乗せる（画像・シンボルの両方。中央の絵を白くかすませない。記号は映り込みより手前に描く）。縁の屈折の色は下の色相（グローの色 / ベース色 / 画像の代表色）に合わせ、暗いガラスでは加算（`.plusLighter`）で重ねる。導入前の状態はコミット `793cda4`
- **グローのガラスの厚み**: 縁（`GlowEdges`）は「幅の違う帯 3 本でなだらかに消える厚み」「光の側と反対側の 2 か所で光る輪郭」「細い色の屈折」。画像のアイコンは縁の帯だけ絵を内側から拡大して曲げる（`GlowGlass.refracted`。マスクを重ねると傾きのたびに重いので、アイコンごとに一度だけ画像に焼き込んで使い回す）。厚みは設定の「ガラスの厚み」（`glowGlass`、0...10、5 が基準、0 で厚みと屈折なし。丸いボタンの縁にも効く）。帯の内側に暗い線を引くと枠に見えるので引かない。「透明度を下げる」では厚み・屈折・色の屈折を止め、「コントラストを上げる」では縁に線を足す。押している間は白くかぶせず、縁を光らせて 1.08 倍に膨らませる（標準は 1.06 倍と白のまま）
- **ガラス風アイコン**: 標準デザインの「アイコンをガラス風にする」設定はユーザーの指定で削除した（`ItemIcon` の `glass` 引数と `GlassRim` / `GlassVolume` は使われていない）。ボタンなどの UI は標準の Liquid Glass
- 設定画面（`App/SettingsView.swift`）はユーザーと決めたデザイン（デザインのキャンバス「Geode 設定画面の調整」の「案 3 改」）に合わせる: 一番上にプレビュー（`SettingsPreview`、盤面の左上 8 個をいまの設定で描く）を `.safeAreaInset(edge: .top)` で固定し、一覧をスクロールしても動かさない（ユーザーの指定）。一覧は iOS の設定と同じグループ分けで、各行に今の値を出し、細かい調整は 1 つ下の画面（`SizeSettingsPage` / `LabelGridSettingsPage` / `ColorSettingPage`）へ。グローを選んでいる間は外観モード・背景色・UI の色を出さず、グロー専用の「光の色」（単色 / グラデ / モノトーンの切り替え、プリセット、虹色のバーの色相 `HueSlider`、光の強さ）・「アイコンのガラス」（ガラスの厚み）・「動き」を出す。以前の折りたたみ式（`SettingsGroup`）はやめた
