# Geode

URL スキームでアプリを起動する iPhone / iPad 用ランチャー（Launch Center Pro 風）。SwiftUI + WidgetKit、iOS 17 以上、Liquid Glass の API を使うため Xcode 26 以降でビルドする。ユーザーとのやり取りは日本語で行う。

## ビルド

Xcode プロジェクトは XcodeGen で生成する。`Geode.xcodeproj` と `Config/` は生成物で git 管理外なので、直接編集しない。設定は `project.yml` を変える。

Mac の作業コピーでは、作者のほかのアプリと同じく `./sync.sh` を入口にする（作業ブランチを開いたまま pull → Team ID の用意 → `xcodegen` → 目的の処理。中身は `tools/update.sh` と `tools/test.sh` を呼ぶだけで、両方とも残す）。

- `./sync.sh`: 取り込んで Xcode で開く
- `./sync.sh build`: シミュレータ向けにビルド（署名なし）
- `./sync.sh test`: iPhone のシミュレータでユニットテストと UI テスト（CI と同じ手順）
- `./sync.sh test-ipad`: iPad のシミュレータでユニットテストと iPad の回転の UI テスト（録画つき）
- 結果は `build/` に残る。ユーザーに確かめてもらうときは Mac の Geode のフォルダで `./sync.sh test` のように渡す

`xcodegen` を直接実行してもよい（Team ID が無いと署名エラーになるので、通常は `./sync.sh`）。

```bash
xcodegen
```

```bash
xcodebuild -project Geode.xcodeproj -scheme Geode -destination 'generic/platform=iOS Simulator' build
```

- ファイルを追加・削除・改名したとき、`project.yml` を変えたときは `xcodegen` を再実行する
- 実機の署名は `Local.xcconfig`（git 管理外）の `DEVELOPMENT_TEAM` から読む。無い・空だと Team が None になり署名エラーになる。`./tools/update.sh` が git pull、Team ID の自動検出と保存、`xcodegen` をまとめて行う（`./sync.sh` が最初に呼ぶ）
- Bundle ID は `com.oshabery.geode` / `com.oshabery.geode.widget`、App Group は `group.com.oshabery.geode`。App Group は `project.yml` と `Shared/Models.swift` の `SharedStorage.appGroup` を必ず一致させる
- 対応端末は iPhone と iPad（`TARGETED_DEVICE_FAMILY: "1,2"`）。iPhone は縦向きのみ、iPad は 4 方向すべてと Split View / Stage Manager に対応する（iPadOS 26 では縦に固定しても無視され、縮小・黒帯つきで表示されたため。CI の iPadOS 26.5 シミュレータで確認）。iPad を回したときの見せ方は下の「iPad の縦と横」。iPad では設定の列を 8、行を 10 まで増やせる（iPhone は 5 と 8）。下限はどれも 1（ユーザーの指定。`Board.padColumns` / `padRows` / `phoneColumns` / `phoneRows`）
- **iPad の縦と横（ユーザーの指定）**: グリッド（マス目・行と列）と背景は、端末を回してもガラス面に貼り付いたように動かさない。行と列は縦横で共通（`Board.layout`）で、アイコンの並びだけが縦と横で別（`Board.landscapeSlots`、Optional。横で最初に編集するまでは縦と同じ並び）。アイコン（と名前）は持った向きで読めるように回る（環境値 `geodeIconAngle` を `GridCells` と編集画面のタイルが使う。ドラッグの移動量は回さない）。上の「設定」「編集」ボタンはウィンドウ側にあり、持った向きの上の角へ移る（グループを開いている間は隠す）。グリッドは、ボタンがどの辺にも来うるので四辺ともボタンとステータスバーの分を空ける。向きは `CanvasOrientation.isLandscape`（ウィンドウが端末に対して 90° 回っているか）で決め、表示・タッチ・編集・一括配置は `Board.slots(for:)` / `setSlots(_:for:)` を通す。行と列の変更（`Board.changeLayout`）は縦と横の両方の並びを移し、どちらかが収まらなければ変えない。ウィジェットは縦の並びを使う。向きが変わると編集中の状態は作り直し、開いているグループは閉じる。通常モードのアイコンはアイテムの ID で識別し、並びの切り替えで新しいマスへ動く。左右どちらの横向きでも同じ横の並びを使うので、ホームボタン（またはカメラ）の位置で見え方が 180° 変わる。以前の版（横画面で行と列を入れ替えていた頃）に保存した横の並びは `landscapeSharesGrid` が無いので使わない（データは消さずに残し、ユーザーの承認済み）
- **回転の仕組み**（`App/CanvasRotation.swift`）: ウィンドウの向きは iOS が変えるが、`FixedCanvasController.viewWillTransition` で `UIView.setAnimationsEnabled(false)` にして回転のアニメーションを止め、一瞬で切り替える（終わったら戻す）。グリッドと背景は `FixedCanvas`（UIKit の UIHostingController）に入れ、端末を縦に持ったときの大きさで描いて、ウィンドウの回転の逆向きに回して置くので、切り替わっても画面上の位置が変わらない。回転が始まったら、アイコンをぼかしながら少し小さくして消し（`CanvasOrientation.hideIcons`。出てくるときと同じ約 0.18 秒、ユーザーの指定。UIView のアニメーションを止めたままだと消える動きも止まるので、回転のアニメーションが作られた次の周回で戻してから始める）、完了時にキャンバスを置き直し、消え終わってからアイコンの向きと縦 / 横の並びを変え、消え終わって並びを変えた 0.03 秒後に、アイコンを弾ませて出し直す（`revealIcons` → `OrientationReveal`。ユーザーの指定: Apple らしい動き。iOS 26 の Liquid Glass のように、ぼけた状態から焦点が合いながら現れ、大きさは Apple 標準のばね `.bouncy` で少しだけ行き過ぎて戻る。消えるときは逆に、ぼけながら少し小さくなって弾まずに消える `.smooth`。出るのも消えるのも約 0.18 秒（ユーザーの指定で短くしてきた）。最初は縦横別々に伸び縮みする動きだったが、Apple らしくないのでやめた。グリッドの中央から外へ最大 0.04 秒ずつ遅らせる）。すぐに出し直すと、新しい並びで新しく作られるアイコン（縦と横で置き場所の違うアイコン、作り直される編集画面）が出し直しの後に作られ、それらだけ動かずに出てしまう（ユーザーの指摘）ので、少しおいてから始める。アニメーションを止めている間に始めた SwiftUI のアニメーションは一瞬で終わってしまうので、出し直しは必ず回転の後に始める（CI の録画で確認）。`setAnimationsEnabled(false)` では iOS の回転のアニメーションを確実には止められず、回し始めに 0.1〜0.3 秒傾いた画面が見えることがある（CI の録画で回によって違う）。端末の向きの通知で先に止める方式も試したが改善せず、アプリ全体のアニメーションを止めてしまうのでやめた。編集モードでは上に「縦画面の並びを編集中 / 横画面の並びを編集中」を出す。編集モードの削除ボタン（×）はタイルより上の層に置く（タイルの中だと、アイコンを回したとき × が隣のマスにかかり、隣のタイルのタップが先に反応した）。試してやめた方式: Info.plist で縦固定（iPadOS 26 で無視され縮小・黒帯）、`prefersInterfaceOrientationLocked`（シミュレータで効かず、実機で 2 回回って見えた）、iOS の回転アニメーションに合わせて `animate(alongsideTransition:)` で逆に回す（iPadOS 26 ではウィンドウごと回る様子が見え、グリッドが大きく傾いた）。`FixedCanvas` の中は別の UIHostingController なので、`environmentObject`・tint・配色はそこで渡し直す。安全領域は Geode が空ける（`safeAreaRegions = []`）。グローの傾きは、iPad では端末の座標のまま使う。UI テスト（iPad）: `testPadGridStaysFixedWhenRotated`（キャンバスの角の目印 `geode-canvas-origin` が回しても画面上の同じ場所に残る、設定ボタンが持った向きの左上へ移って押せる）、`testPadLaunchInLandscapeMatchesRotation`（横に持ったまま起動しても同じ置き方）、`testPadLandscapeArrangementIsSeparate`（横で消したアイコンが縦には残る）、`testPadGroupContentsInLandscape`（横に持ってグループの中身を配置すると、横の並びのグループの中身が横画面の向きで出る）、`testPadRevealAnimation`（起動引数 `-GeodeRevealLoop` で、回さずに 3 秒ごとに出し直す。動きを録画で見る）、`testPadSystemRotationBaseline`（起動引数 `-GeodeSystemRotation` で従来の iOS の回転。比較用で判定しない）。見本の盤面は起動引数 `-GeodeSampleBoard`（縦と横で並びの違うアイコン、縦だけ・横だけのアイコン、縦と横で中身の違うグループ「Folder」）。`tools/test.sh` は iPad では iPad の回転のテストだけを行って録画し（`build/ui-ipad.mp4` と開始時刻 `build/ui-ipad-video-start.txt`、CI の成果物）、テストは回す直前に `GEODE-ROTATE` と時刻を出す。回転中の見え方は録画のコマで確かめる
- 無料の Apple ID（Personal Team）で署名している。実機のアプリは 7 日で期限切れになる

## 経緯と注意

このコードは当初、Swift ツールチェーンの無い環境で、ビルドせずに書かれた。ユーザーが Xcode でビルドと実機確認を行い、動作は確認済みだが、次は未検証のまま残っている。

- `App/AppCatalog.swift` の URL スキームと Bundle ID は記憶ベース。特に Leica FOTOS、VOX、アークナイツ、エンドフィールド、ポケポケのスキームは推定値
- `tools/import_installed_apps.py` は `xcrun devicectl` の JSON 出力形式を記憶で書いており、実行確認していない
- ウィジェット（`Widget/LaunchWidget.swift`）の実機での見た目と動作
- 本体の操作（`App/SystemActions.swift`）: ショートカット App のアクション名（日本語）と消音モードのアクションの有無は記憶ベース。ショートカット経由のライトが点いたままになるか。Geode で上げた画面の明るさが Geode を離れても保たれるか。ミュージックの操作で許可を求められるか、再生状態の通知が届くか
- グローのライト（`glowLight`）: 文字・記号・縁・下のボタンの見やすさ、オン / オフの分かりやすさ、明るい画面の上でグループ階層の背景が暗く見えるか（初回の配色）
- iPad: 実機での回転の見え方（グリッドが動かないか、黒い部分が出ないか、逆さ向き）、横向きでのグリッドのタッチ位置と編集のドラッグ、Split View / Stage Manager の小さなウィンドウ、ボタン（上の角）とグリッドの重なり
- ページ: 実機でのスワイプの手ざわり（指への付き方、切り替わる距離と速さ）、iPad の横向きでスワイプの向きが持った向きの左右になっているか、編集モードで端に運んで隣のページへ移す操作
- iPad のウィンドウ: 最小の大きさ（幅 160 × 高さ 60）がどこまで守られるか、低いウィンドウで設定ボタンが左上のウィンドウのボタンと重ならないか、スライドで選ぶ表示に切り替わる大きさと使い心地（一列・グリッドのそれぞれ、切り替えボタン）、横に細長いウィンドウでの見え方（上のボタンがグリッドに重なる、アイコンが小さくなる）
- グローの傾き: 光が動く向きが自然か（`GlowLight.direction` の符号）、滑らかさ、寝転んだときの挙動、発熱や電池の減り

変更したらビルドして確認すること。シミュレータでは他アプリの URL スキームをほとんど開けない（「起動エラー」になるのは正常）ので、起動の確認は実機で行う。

## 構成

| パス | 役割 |
|---|---|
| `Shared/Models.swift` | `LaunchItem` / `Board` / `GridLayout` と、App Group への保存（アプリとウィジェット共通） |
| `Shared/ItemIcon.swift` | アイコン表示、Liquid Glass のヘルパー（`glass` は UI 用、`iconGlass` はアイコン専用の強調版） |
| `App/BoardStore.swift` | 盤面の状態、URL 起動、ウィジェットからの `geode://run?id=` 処理、レイアウト変更 |
| `App/GridViews.swift` | `GridMetrics`（寸法計算）、通常モードのグリッド、グループ階層、グリッド線 |
| `App/EditGridView.swift` | 編集モード（追加・削除・ドラッグ移動） |
| `App/ItemEditor.swift` | アクション / グループの編集シート |
| `App/AppTray.swift` | 編集モードのアプリのトレイ（ドラッグ・タップで置く） |
| `App/CompactStrip.swift` | iPad の小さなウィンドウの「スライドで選ぶ」表示（`CompactStripView`）、設定の「編集前に戻す」（`SettingsSnapshot`） |
| `App/Pages.swift` | ページ（配置の 2 パターン目以降）のスワイプの計算、ページの点、編集モードのページの操作 |
| `App/AppCatalog.swift` | 内蔵のアプリ辞書（URL スキーム） |
| `App/CatalogStore.swift` | 辞書全体（内蔵 + ユーザー登録 + 実機一覧）、非表示の管理 |
| `App/AppPicker.swift` | アプリ選択、非表示の項目、辞書への登録フォーム |
| `App/IconService.swift` | iTunes Search API からアイコン取得 |
| `App/ContentView.swift` | 上部バー（歯車 / 鉛筆）、iPad の動かさないキャンバス |
| `App/SettingsView.swift` | 設定画面（固定のプレビュー、グループ分けした一覧、1 つ下の画面） |
| `App/DockBar.swift` | 画面下部の 3 つのボタン |
| `App/SystemActions.swift` | 本体の操作（ライト・明るさ・ミュージックなどは Geode で直接、消音・Wi-Fi などはショートカット経由）と選択画面 |
| `Shared/HSBColor.swift` | HSB カラー（アプリとウィジェット共通） |
| `App/GlowStyle.swift` | 2 つ目のデザイン「グロー」（黒地に青い光、すりガラスのタイル、虹色の縁）の描画 |
| `App/Theme.swift` | 色の初期値、文字の太さ、HSB 編集 UI |
| `Widget/LaunchWidget.swift` | ウィジェット（small / medium / large） |

## 設計上の決まり

- **グリッド**: スロット番号は `row * columns + column`。アイコンは正方形で、格子を表示領域（上部バーと下部ボタンの間）の中央に置く。横・縦の間隔（`gridGap` / `gridGapY`）は隣のアイコンとの距離で設定値そのまま、外側の余白（`outerMargin`）は端から最低限あける距離でアイコンの最大サイズを決める。余裕のある方向では端までの距離が設定より広くなる（仕様）。上下の位置（`gridOffsetY`）で格子全体をずらせるが、表示領域からはみ出さない範囲まで（空いている高さの分だけ）。アイコンの大きさ（`iconScale`）はグリッドを変えない（ユーザーの指定）: マス（`GridMetrics.slotSide` / `slotSize` / `pitch`）は大きさ 100% で割り付け、アイコン（`tile`）だけを各マスの中心を基準に縮める（名前の幅はマスの幅）。間隔は 100% のときのアイコン同士の距離。位置・当たり判定・グリッド線はすべて `GridMetrics` の値を使う
- **ページ（ユーザーの指定: 配置の 2 パターン目を作って切り替える。iPhone のホーム画面のようにスワイプで）**: 1 ページ目はこれまでの `Board.slots` / `landscapeSlots`、2 ページ目以降は `Board.extraPages`（`BoardPage`、Optional。以前の board.json もそのまま読める）。行と列はページごと（ユーザーの指定。`BoardPage.layout`、nil は 1 ページ目と同じ。`Board.layout(for:page:)` を通す。新しいページは今のページの行と列で始まる。1 ページ目を変えるときは、nil のページをその時点の行と列で固定する）。設定・取っ手・ピンチは今のページの行と列を変える（`changeLayout(to:page:)`、そのページの縦と横の並びだけを移す）。グループの中身もそのページの行と列。各ページが縦と横の並びを持つ（横は nil の間は縦と同じ）。上限は `Board.maxPages` = 5。表示しているページは `BoardStore.currentPage`（`UserDefaults` の `currentPage`、次に開いたときも同じページ。UI テストは毎回 1 ページ目）。並びは必ず `slots(for:page:)` / `setSlots(_:for:page:)` を通す。盤面全体をたどる処理（`topLevelItems`・`setIcon`・`clearBadge`）は全ページを含める。ウィジェットとそのグループの選択は 1 ページ目だけ（ウィジェットから 1 ページ目のグループを開くときは 1 ページ目へ移る）。通常モード: ページが 2 つ以上あれば、横へ 14pt 以上動かすとページのスワイプ（`LauncherGridView` の `TouchSurface` で受ける。指に付いてアイコンだけが横へすべり、隣のページが入ってくる。グリッド線と背景は動かさない。ページの幅の 25% 以上動かすか速くはじくと切り替え、端のページではゴムのように戻る。スワイプ中・切り替わりの最中は起動しない。グループの上で指を置いたときは今までどおりすぐ開くので、スワイプはアイコンや空きマスから始める）。ページの点（`PageDots`）は iPhone ではグリッドとホームインジケータの間、iPad はウィンドウの下（持った向きの下）に出し、押すとそのページへすべって切り替わる（`BoardStore.pageRequest`）。iPad では「持った向きの左右」を `PageSwipe.userVector` / `canvasVector`（`geodeIconAngle` で回す）でキャンバスの向きに直す。編集モード: 上のバーの中央にページの操作（`EditPageControl`: ‹ 点 ›、メニューで空のページを追加・このページを複製して追加・このページを削除。1 ページ目は消せない。中身があれば確かめてから消す）、グリッドの上で横に大きくスワイプしても切り替わる（アイコンのドラッグ・取っ手・グループの中では切り替えない）。アイコンを持ったまま左右の端で 0.6 秒止めると隣のページの空きマスへ移してそのページを開く（新しいページは作らない）。単体テストは `BoardPageTests` / `PageSwipeTests`、UI テストは `testPagesSwipeAndEdit`（起動引数 `-GeodeSamplePages` で見本の盤面に 2 ページ目）
- **iPad のウィンドウの大きさ**: ユーザーの指定で、ウィンドウを小さく（横に細長くも）縮められるよう、`UIWindowScene.sizeRestrictions.minimumSize` を `CanvasRotation.minimumWindowSize`（幅 160 × 高さ 60）にする（`WindowSizeLimit`。Apple の勧めに合わせ、シーンがつながるとき `UIScene.willConnectNotification` に伝え、`FixedCanvasController.viewDidAppear` で違っていれば伝え直す）。iPadOS は「できるだけ守る」扱いで、システムの最小の方が大きければそちらになる。小さなウィンドウでもグリッドが無くならないよう、グリッドの四辺の空き（ボタンとステータスバーの分）は短い辺の 1/5 までにする（全画面では今までどおり）。**スライドで選ぶ表示**（ユーザーの指定: 小さくするとレスポンシブに行と列が変わり、スライドでアプリを選ぶ）: 通常モードで、今のページの行と列ではマス（アイコン 100%）が `CompactStrip.threshold`（44pt）より小さくなるとき、グリッドの代わりに `CompactStripView` を出す（設定「小さなウィンドウではスライドで選ぶ」`compactStrip`、既定オン、iPad のみ）。今のページのアイテムをマスの番号順に並べ、スクロールして選ぶ。**並べ方は「一列」と「グリッド」から選べる**（ユーザーの指定。`CompactMode`、`@AppStorage("compactMode")`、既定は自動 = 横長なら一列、縦長ならグリッド）。設定「小さなウィンドウの並べ方」と、小さなウィンドウの中の切り替えボタン（`geode-compact-mode`。アプリを並べる幅が残るときだけ出す）で変える。一列は、横長なら必ず横 1 行（ユーザーの指定。横にスクロール）、縦長なら縦 1 列（縦にスクロール）で、アイコンは 84pt まで。グリッドは幅に入るだけ列を並べて縦にスクロールし、アイコンは 60pt まで。1 行しか入らない低いウィンドウでは行ごとに止まる（`RowSnap`）。低いときは名前を消す。グループを押すと中身に入れ替わり（`.rigid` の触覚）、先頭の「‹」で戻る。**端まで送ってさらに引っぱると隣のページへ**（ユーザーの指定。`CompactPager`: 端を 36pt 越えて離すか、端から速くはじく。次のページは先頭から、前のページは最後のアプリから見せる。アプリが少なくて全部見えているときも同じ。途中から勢いよく送って端に当たっただけでは変えない。グループの中身を出している間も変えない。縦のスクロールでは上下に引っぱる。`StripPagePull` が UIScrollView の指の動きを読む）。ウィンドウ側（持った向き）に描き、背景だけは動かさないキャンバスに残す。横長なら設定・編集のボタンを左右、縦長なら上に置く。横長で高さが `CompactStrip.lowHeight`（160pt）より低いときは、上下の安全領域も使って設定・アイコン・ページの点を横 1 列にし、左上のウィンドウのボタンは `containerCornerOffset` で避ける（この高さではグリッドを編集できないので編集ボタンは出さない）。編集モードでは普段のグリッドに戻る
- **編集前に戻す**（ユーザーの指定）: 編集モードでは、入ったときの盤面とページを `BoardStore.beginEditing` で控え、上のバーの「↩︎」（`geode-edit-revert`、変えたときだけ押せる）で確かめてから戻して編集を終える。設定画面では、開いたときの UserDefaults（`toggleStates`・`currentPage`・`trayOpen`・`trayTab` を除く）と盤面を `SettingsSnapshot` で控え、左上の「編集前に戻す」で確かめてから戻す（キーごとに書き戻すので @AppStorage の表示も変わる）
- **画面下端**: iOS は下端付近のタッチをホームへのスワイプか見分けるために遅らせる。設定「下端のタッチを優先する」（`preferBottomTouches`、既定オフ）で `.defersSystemGestures(on: .bottom)` を有効にできる（代わりにホームへ戻るのは 2 回スワイプ）
- **当たり判定**: `GridMetrics.slot(at:)` は格子の外で nil を返す（格子の外周から `edgeHitSlop` = 24pt までは一番近いマスに当てる。外周のアイコンだけ反応しにくかったため）。それより外でのタップや指を離す操作では何も起動しない
- **グリッド線**: 各アイコンを同じ大きさのボックス（アイコン + 間隔の半分ずつ）で区切る。一番外側の枠線は引かない（ユーザーの指定）。濃さは `gridLineOpacity`（0.05...1、1 が既定）を色指定あり・なしの両方に掛ける。アプリ名を表示しているときは「アイコン + 名前」のまとまりがボックスの中央に来る
- **ドック**: ユーザーの指定で一旦外している（`DockBar.enabled = false`。画面にも設定にも出さないが、コードと `Board.dock` のデータは残してあり、true に戻せば元どおり）。画面下部の 3 つのボタン（`App/DockBar.swift`）。`Board.dock`（Optional）に保存し、アクションのみ置ける。未割り当てのボタンは通常モードでは表示せず（位置は空けておく）、編集モードでだけ灰色の「＋」を出す（ユーザーの指定）。編集モードの操作はグリッドとそろえる（× で削除、タップで編集、ドラッグで入れ替え）。盤面全体をたどる処理は `Board.topLevelItems` を使い、ドックを漏らさない（`cleanUpIcons` がアイコン画像を消してしまうため）
- **通知バッジ**: ユーザーの指定で外している（`BadgeRing.enabled = false`）。オフの間は、画面にも編集画面にも出さず、起動時にバッジを外す処理も動かさない（保存済みの `showBadge` はそのまま残るので、true に戻せば元どおり）。オンのときの仕様: `LaunchItem.showBadge`（Optional）を編集画面で付け外しし、アイコンを薄く透き通った赤いガラスの細い縁（`BadgeRing`）で囲む。Geode から起動すると外れる（`Board.clearBadge`）。iOS はほかのアプリの未読を読み取れないので自動では付かない
- **ベース色**: `LaunchItem.baseColor`（HSB 文字列、Optional）。画像の無いシンボルアイコンの下地に使う。`HSBColor` はウィジェットからも使うので `Shared/HSBColor.swift` に置く
- **グループ**: 指で触れている間だけ階層を表示する。指がグループの上に来た時点で開き（置いた位置が少しずれていても、滑らせて乗せても開く）、離すかタッチが取り消されるまで開いたまま。タッチは SwiftUI のジェスチャーではなく `TouchSurface`（UIKit の touchesBegan/Moved/Ended/Cancelled）で直接受け取る。SwiftUI の DragGesture では、指を置いたまま動かさないと開くまで数秒かかることがあったため。タッチの始まりは `TouchSession` でも判断する。アプリのあるマスで離すと起動、グループ自身のマスや空きマスで離すとホームに戻る。階層に入るとき `.rigid` の触覚を返す。階層の背景（`GroupBackdrop`）は画面全体を覆い（グリッドの枠で切ると四角い境界が見えるため）、押しているグループの周りだけ薄くする。開いている間は `store.groupLayerOpen` で `LauncherGridView` を最前面にし、背景は触っても反応しない。中身のアイコンはグループのマスから外へ、近いものから順に出る（`GroupChildAppear`）。距離は上下左右 1 マスを 1、斜め 1 マスを 1.5 として数え、3 で頭打ち。隣のマス（距離 1）は遅れなしで、それより遠いものは距離 1 増えるごとに 0.035 秒遅れる。移動量はマスの間隔の 9% × 距離（`entranceDelayPerUnit` / `entranceTravelPerUnit`）。大きく動かすと定位置に着くまで遅く見えるため、移動距離は小さく保つ（押しているグループ自身は別の層で薄く出すだけ）。入るときの動きは、出だしが速く終わりに余韻が残るカーブ（`LauncherGridView.openAnimation`、0.3 秒）。出だしを遅くしないこと（ユーザーがもたつきを嫌う）。戻るときは短く（0.22 秒）。**グループの中身の配置（編集モード）**: ユーザーの指定で、ホーム画面と同じグリッドの上で、アクションと同じ操作（＋で追加、×で削除、タップで編集、ドラッグで入れ替え）で行う。編集モードでグループをタップすると、同じグリッドがそのグループの中身に切り替わる（`BoardStore.editingGroupSlot`。グループ自身のマスにはグループのアイコンを縁取りして出し、タップで名前・アイコンの編集。ほかのマスに中身）。上の「‹ グループ名」ボタンでホームの編集に戻る。新しく作ったグループは保存するとそのまま中身の配置へ進む。編集をやめたとき・iPad の向きが変わったときはホームに戻る。iPad では縦と横の並びが別なので、グループの中身も向きごとの並びのグループに入る。**中身を外に出す**（ユーザーの指定）: 中身を持ち上げるとグループ自身のアイコンに「外に出す」と出て、そこに重ねて離すと出る（止まって待たなくてよい）。中身をタップした編集画面の「グループの外に出す」でも出せる（直した内容ごと）。どちらもホームの今のページで、グループに一番近い空きマスへ移す（`GridDrop.takeOut`）。空きが無ければ変えない（「空きなし」と出す）。続けて出せるよう中身の配置に留まり、空になったグループは消さない。iPad では今の向きの並びだけが変わる。UI テストは `testTakeOutOfGroup`。以前の、グループの編集画面の中の小さなグリッド（iPad の横向きでも縦のまま小さく表示された）はやめた
- **編集モードのドラッグ**（ユーザーの指定: グリッドの操作を GUI で直感的に。提案した 3 案のうち 1 つ目）: 持ち上げると触覚とともにアイコンが少し大きくなり影が付く。指の下のマスを枠で示し、入れ替わる相手のアイコンは持ち上げたアイコンの元の場所へ先に動いて結果を見せる。アクションを別のアイテムの上で 0.45 秒止めると（iPhone のフォルダと同じ考え方）枠が太くなり相手が大きくなって、離すとグループに入れる（相手がグループ: 中の空きマスのうちグループのマスに近いところ）／新しいグループを作る（相手がアクション: 名前は「グループ」、2 つを中身に）。グループの中ではグループを作らない（入れ替えだけ）。入らないときは何も変えずエラーの触覚。並びの変え方は `GridDrop`（`Shared/Models.swift`、単体テスト `GridDropTests`）、UI テストは `testDragToSwapAndGroup`。2 つ目の案 **トレイ**（`App/AppTray.swift`）: 編集モードの下に「アプリを追加」ボタン、開くとアプリ（この端末で見つかったもの、検索つき）と本体の操作（入力の要らないもの）が並ぶ。マスへドラッグして置く（iOS のドラッグ＆ドロップ。iPad の回したキャンバスにも落とせる。空きマスはそこへ、グループに落とすと中へ、グループの中身の配置ではグループ自身のマスに落とすと近くの空きへ）。タップすると空いているマスに置く（グループの中身を配置中ならその中）。置いた直後はシンボルで、App Store のアイコンを取ってきたら差し替える（`BoardStore.loadTrayIcon` → `Board.setIcon(_:forItem:)`）。開閉とタブは `@AppStorage("trayOpen" / "trayTab")`。3 つ目の案 **行と列**: 編集モード（ホームのとき）のグリッドの右端に列、下端に行の取っ手（`GridSizeHandle`。＋/− で 1 つずつ、引っぱると 1 マス分ごと、列は右・行は下へで増える）と、2 本指のピンチ（`PinchReader`、UIKit のピンチをウィンドウに付けてグリッドの範囲だけ受ける。指の並びが横なら列、縦なら行。広げると数が減ってアイコンが大きく、1.3 倍ごとに 1 段。シートが開いている間は受けない）。どちらも `store.applyLayout`（縦と横の並びの両方を移し、収まらなければ変えずエラーの触覚）。範囲は設定画面と同じ。UI テストは `testTrayPlacesItems` / `testGridSizeHandlesAndPinch`。編集中の完了ボタンは、丸が UI の色で塗られるのでチェックを白で描く（同じ色で見えなかった）
- **保存**: 盤面は App Group の `board.json`。`Board` / `LaunchItem` に必須のフィールドを足すと既存データが読めなくなるので、足すならオプショナルにするか、設定は `@AppStorage` に置く（外観・色・サイズなどの設定はすべて `@AppStorage`）
- **アプリ検出**: iOS はインストール済みアプリを列挙できない。`canOpenURL` で判定できるのは `project.yml` の `LSApplicationQueriesSchemes` に宣言したスキームだけで、上限は 50 件（現在 41 件）。内蔵辞書にサードパーティのスキームを足したら両方に追加する
- **公開リポジトリ**: `Oshabery/Geode` は public。Team ID（`Local.xcconfig`）と実機のアプリ一覧（`App/InstalledApps.json`）は git 管理外のままにし、コミットしない
- **実機で確認済み**: Geode で直接点けたライトは Geode を離れると消える（そのためショートカット経由のライトも用意）。ライトの使用でカメラの許可は求められない。ショートカット実行後は `x-success=geode://` で Geode に戻る
- **スイッチ**: オン / オフの操作は、オンの間アイコンをネガポジ反転して示す（シンボルは記号と下地の色を入れ替え、画像は色を反転。小さなスイッチ表示はユーザーの指定でやめた）。押すと `.rigid` の触覚を返す（`BoardStore.launch` だけで行う）。Geode で直接の操作（`DirectKind.isSwitch`）は URL から判定し、実際の状態を読む（`directActionPerformed` 通知、前面復帰時、ミュージックの再生状態通知で `refreshDirectStates`）。ショートカット経由は `isToggle == true` で、状態を読めないので推定値。`geode://` への成功の戻りで切り替え、設定画面で手動補正できる。推定値は `UserDefaults` の `toggleStates`（盤面とは別）
- **本体の操作**: Geode 自身が実行する操作は `geode://<操作名>` の URL で表し（`DirectKind`: torch / brightness / awake / music-playpause / music-next / music-previous / copy?text=）、知らない操作名はエラーにする。電話・メッセージ・メール・FaceTime・Web・経路は通常の URL（tel: など）を組み立てる。`SystemActions.performIfBuiltIn` を `BoardStore.launch` とテスト起動の両方から通す。消音・Wi-Fi など iOS が公開 API を持たない操作は、ショートカット App のショートカットを `shortcuts://x-callback-url/run-shortcut?name=` で実行する
- **デザイン**: 設定の「デザイン」（`@AppStorage("uiStyle")`）で「標準」と「グロー」を切り替える。標準を選んでいる間はこれまでの見た目を一切変えないこと（ユーザーの条件。グローの描画は `App/GlowStyle.swift` に置き、各所は `if/else` で分岐）。グローの色は `@AppStorage("glowHue")`（色相 0–360、プリセットは `GlowPalette.presets`）で、ベース色を指定したアイテムはその色相を優先する。「グラデ」（`glowGradient`）はアプリアイコンの配色（中心の色相からのずれ `GlowPalette.gradientOffsets`: コーラル・ピンク・パープル・ブルー・シアン）で、背景の下からの光の色を左から右へ 3 色（ピンク → パープル → ブルー）に移り変わらせ、タイルとボタンを上ピンク寄り → 下ブルー寄りにする。色相のスライダーで全体がそろってずれる。「モノトーン」（`glowMono`）は、グローの色から作る背景・タイル・記号・下の光・丸いボタンだけ `.saturation(0)` で色を抜く（ベース色のアイコンと画像は色のまま）。グローの明るさは `glowLight`（既定はダーク）で、グローの各ビューは `colorScheme` を見てライト用の配色に分岐する（ダークの見た目は変えないこと）。グローのライトではグループ階層の背景も明るいすりガラス（中心は透け、離れるほど白い霧）にし、中身もライトの配色で描く。グローは表示時だけ配色を固定し、保存済みの外観・背景色・ガラス風アイコンの設定は書き換えない。グローのタイルではぼかしと影を使わない（グループ表示を重くしないため）。傾き（`GlowMotion`、CoreMotion の重力）で光の向き（`GlowLight`）を動かす。傾き 0 では真下からの光。ライトの強さは `glowIntensity`（1...10、5 が基準）で、背景の色の光の濃さと広がり、タイルの外にこぼれる光、シンボルのタイルと丸いボタンの色の濃さ・明るさ（`GlowPalette.tileScale`、オンの状態は変えない）に効く。地の色は真っ黒ではなく `Color(white: 0.04)`（ユーザーの指定）。タイルの外の光は傾きで動く幅を小さくしてある（`GlowUnderLight.travel`）。グローのライトでは、この光の代わりに同じ形の影を落とす（傾きでは光と反対側へ動く）。視差: 通常モードのグリッド（グループ内を含む）のアイコンは傾きと逆へ最大 `glowParallax` pt ずれる（`GlowParallax`、見た目だけで当たり判定は動かさない。編集中は動かさない）。傾きは重力から角度（左右 asin、前後は y-z 面の角度）に直して縦横同じ感度にし、ベクトルの長さで 1 までに抑える。120 回/秒で読み（`CADisableMinimumFrameDurationOnPhone` で 120Hz 表示を許可）、視差は速い `GlowParallaxMotion`（ほぼ遅れなし）、光・反射・影は `GlowMotion.tilt`（少しなめらか、60 回/秒。全アイコン分の描き直しでタッチへの反応が遅れないよう間引く）と分けている。向きは `GlowMotion.signX/signY` と `GlowLight.direction`。重力は画面の向き（横向き・逆さ）に合わせて画面の座標に直してから使い（`GlowMotion.screenGravity`）、向きが変わったら基準の姿勢を取り直す。傾きは末端の小さなビュー（`GlowEdges` / `GlowSurfaceLight` / `GlowUnderLight` / `GlowBackground`）だけが購読し、`ContentView` や `TileView` では購読しない（毎回グリッド全体が描き直されるため）。アイコンの表面には傾きですべる丸い照明の映り込み（`GlowSpecular`、端がなだらかに消える放射グラデーション）を乗せる（画像・シンボルの両方）。縁の屈折の色は下の色相（グローの色 / ベース色 / 画像の代表色）に合わせ、加算（`.plusLighter`）で重ねる。導入前の状態はコミット `793cda4`
- **ガラス風アイコン**: 標準デザインの「アイコンをガラス風にする」設定はユーザーの指定で削除した（`ItemIcon` の `glass` 引数と `GlassRim` / `GlassVolume` は使われていない）。ボタンなどの UI は標準の Liquid Glass

- **Liquid Glass の共通の決まり**: ガラスの使い方・角・間隔・色・動きは、作者のほかの iOS アプリと共通の決まり（`docs/GLASS_RULES.md`、値は `Shared/GlassRules.swift` の `GlassRules`）に従う。値を変えるときはほかのアプリとも同じに変える。標準の見た目を変えない条件はこちらが優先

## ブランチとマージ

ユーザーが指定した運用。以後のセッションでも必ず守る。

- 作業は 1 本の作業ブランチ（`claude/` で始まる名前。現在は `claude/work`）に積む。`main` へ直接 push しない
- 修正のたびにコミットして作業ブランチへ push する。ユーザーは Mac で作業ブランチをそのまま pull して確認するので、確認のためにマージは不要
- `main` へまとめるのは週 1 回だけ。テストが通るたびにまとめなくてよい
- まとめる時期の声かけはユーザーがする。「マージの準備をして」と言われたら、次の手順で PR を用意する
  1. 作業ブランチと `main` の差を確かめる。差がなければ「まとめるものはありません」と伝える
  2. 作業ブランチ → `main` の PR を作る（すでに開いていれば、説明を最新に更新する）
  3. PR の説明に日本語で書く: 前回のマージからの変更点、テスト結果（分からなければ「未確認」）、実機などで確認が必要な点、マージ方法は「Create a merge commit」
  4. PR のリンクと、マージ前に確認してほしい点を短く伝える
- マージはユーザーが GitHub で「Create a merge commit」で行う。Squash・Rebase は使わない（Mac 側の pull がつながらなくなるため）。**Claude は PR をマージしない**
- ビルドやテストが通っていない状態のときは、PR のリンクを渡す前にそのことを先に伝える
- マージされたら、作業ブランチを同じ名前のまま最新の `main` から作り直して作業を続ける（Mac はブランチを切り替えずに pull を続けられる）
- CI は作業ブランチ（`claude/**`）への push でも動く（`claude/` からの PR では二重に動かさない）。**ただし、ユーザーに頼まれるまで CI は動かさない・結果も待たない**（ユーザーの指定）。作業ブランチへ push するときは、一番新しいコミットのメッセージに `[skip ci]` を入れる。頼まれたら Actions の「Run workflow」か `[skip ci]` の無い push で動かし、結果を伝える。CI を動かしていない変更は「ビルド未確認」と伝える
- push で動くのはビルドとユニットテストだけ。UI テストは GitHub の Actions の「Run workflow」から手動で動かす（ユーザーの指定。非公開にすると Mac の実行時間が無料枠から引かれ、UI テストは 1 回約 35 分かかるため）。お金がかからないようにしたい（ユーザーの指定）ので、CI を増やすときは先に相談する。UI テストの確認は Mac の `./sync.sh test` / `./sync.sh test-ipad` でもできる

## 作業の進め方

- 設定画面（`App/SettingsView.swift`）はユーザーと決めたデザイン（デザインのキャンバス「Geode 設定画面の調整」の「案 3 改」）に合わせる: 一番上にプレビュー（`SettingsPreview`、盤面の左上 8 個をいまの設定で描く）を `.safeAreaInset(edge: .top)` で固定し、一覧をスクロールしても動かさない（ユーザーの指定）。一覧は iOS の設定と同じグループ分けで、各行に今の値を出し、細かい調整は 1 つ下の画面（`SizeSettingsPage` / `LabelGridSettingsPage` / `ColorSettingPage`）へ。グローを選んでいる間は外観モード・背景色・UI の色を出さず、グロー専用の「光の色」（単色 / グラデ / モノトーンの切り替え、プリセット、虹色のバーの色相 `HueSlider`、光の強さ）と「動き」を出す。以前の折りたたみ式（`SettingsGroup`）はやめた

- 署名・証明書・プロビジョニング、Bundle ID、Entitlements・Capabilities、App Store / TestFlight への提出や配信、課金、保存データを消す・作り直す変更は、入れる前に内容を説明してユーザーの承認を得る
- ユーザーは設定で調整できることを好む。見た目の値を決め打ちにする前に、設定項目にするか検討する

## モデルの分担（2026-12-23 ユーザー決定）
- 実行は Opus 5.6、助言は Fable 5.2。Claude Code は v2.1.354 以上で `/model opus`。effort はふだん medium、難しい不具合や設計の見直しは high、30分を超える大きな改修は xhigh
- 2027-01-05 9:00（日本時間）までは、アドバイザー（`/advisor fable`）で Fable 5.2 に相談する。そのあとは `fable-reviewer`（`.claude/agents/fable-reviewer.md`）に、計画を決める前と完了を報告する前の点検を頼む
- 始める前に1〜2文で計画を言い、大きな区切り・計画の変更・時間のかかる処理の前に短く進捗を書く
- 他の AI の警告やメモ、前の計画は確かめる対象として扱う。細かい副作用では止まらず、報告して続ける。このファイルの承認や事前確認の決まりは今まで通り
- テストは必要な分だけ回す。`./sync.sh test` と `./sync.sh test-ipad` を並べて走らせるときは、Mac に負荷をかけすぎない

## 共通ライブラリ
- 作者のプロジェクト共通のルールとトンマナは、別の private リポジトリ claude-library にある。読めるセッションでは、作業を始める前にその `AGENTS.md` から読む。食い違うときは、このファイルの決まりが先
