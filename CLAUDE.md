# Geode

URL スキームでアプリを起動する iPhone / iPad 用ランチャー（Launch Center Pro 風）。SwiftUI + WidgetKit、iOS 17 以上、Liquid Glass の API を使うため Xcode 26 以降でビルドする。ユーザーとのやり取りは日本語で行う。

## ビルド

Xcode プロジェクトは XcodeGen で生成する。`Geode.xcodeproj` と `Config/` は生成物で git 管理外なので、直接編集しない。設定は `project.yml` を変える。

Mac の作業コピーでは、作者のほかのアプリと同じく `./sync.sh` を入口にする（作業ブランチを開いたまま pull → Team ID の用意 → `xcodegen` → 目的の処理。中身は `tools/update.sh` と `tools/test.sh` を呼ぶだけで、両方とも残す）。

- `./sync.sh`: 取り込んで Xcode で開く
- `./sync.sh build`: シミュレータ向けにビルド（署名なし）
- `./sync.sh test`: iPhone のシミュレータでユニットテストと UI テスト（CI と同じ手順）
- `./sync.sh test-ipad`: iPad のシミュレータでユニットテストと iPad の回転の UI テスト（録画つき）
- `./sync.sh testflight`: TestFlight の内部テスト専用としてアップロード（`tools/testflight.sh`）。先に `project.yml` の `CURRENT_PROJECT_VERSION` を上げて push しておく。上げるのはユーザーに頼まれたときだけ。審査への提出・外部テスター・一般公開はしない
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
- 対応端末は iPhone と iPad（`TARGETED_DEVICE_FAMILY: "1,2"`）。iPhone は縦向きのみ、iPad は 4 方向すべてと Split View / Stage Manager に対応する（iPadOS 26 では縦に固定しても無視され、縮小・黒帯つきで表示されたため。CI の iPadOS 26.5 シミュレータで確認）。iPad を回したときの見せ方は`.claude/rules/canvas-rotation.md` の「iPad の縦と横」。iPad では設定の列を 8、行を 10 まで増やせる（iPhone は 5 と 8）。下限はどれも 1（ユーザーの指定。`Board.padColumns` / `padRows` / `phoneColumns` / `phoneRows`）
- 2026-12-28 から有料の開発者アカウントのチームで TestFlight に上げている（1.0 (1) = `8687c22`）。それより前は無料の Apple ID で署名していた

## 経緯と注意

このコードは当初、Swift ツールチェーンの無い環境で、ビルドせずに書かれた。ユーザーが Xcode でビルドと実機確認を行い、動作は確認済みだが、次は未検証のまま残っている。

- `App/AppCatalog.swift` の URL スキームと Bundle ID は記憶ベース。特に Leica FOTOS、VOX のスキームは推定値。エンドフィールドは `endfieldjp://` で登録しているが、実際に開いているのは公式のリンク（`CatalogApp.link`）の可能性が高いので、リンクを外さない。実機で開けたもの（Claude Duet、アークナイツ、エンドフィールド、ポケポケ、LINE、YouTube）は辞書に `confirmed: true` を付けてある。Galplay はスキームが分からず空にしてある。調べた証拠はスキル `geode-schemes` の `ledger.md`
- `tools/import_installed_apps.py` は `xcrun devicectl` の JSON 出力形式を記憶で書いており、実行確認していない
- ウィジェット（`Widget/LaunchWidget.swift`）の実機での見た目と動作
- 本体の操作（`App/SystemActions.swift`）: ショートカット App のアクション名（日本語）と消音モードのアクションの有無は記憶ベース。ショートカット経由のライトが点いたままになるか。Geode で上げた画面の明るさが Geode を離れても保たれるか。ミュージックの操作で許可を求められるか、再生状態の通知が届くか
- グローのライト（`glowLight`）: 文字・記号・縁・下のボタンの見やすさ、オン / オフの分かりやすさ、明るい画面の上でグループ階層の背景が暗く見えるか（初回の配色）
- iPad: 実機での回転の見え方（グリッドが動かないか、黒い部分が出ないか、逆さ向き）、横向きでのグリッドのタッチ位置と編集のドラッグ、Split View / Stage Manager の小さなウィンドウ、ボタン（上の角）とグリッドの重なり
- ページ: 実機でのスワイプの手ざわり（指への付き方、切り替わる距離と速さ）、iPad の横向きでスワイプの向きが持った向きの左右になっているか、編集モードで端に運んで隣のページへ移す操作
- iPad のウィンドウ: 最小の大きさ（幅 160 × 高さ 60）がどこまで守られるか、設定ボタンが左上のウィンドウのボタンと重ならないか（シミュレータの撮影では確かめられない）、スライドで選ぶ表示に切り替わる大きさと使い心地（横のスワイプでのページの切り替え、スライド・グリッドのそれぞれ、列の増え方、切り替えボタン）、横に細長いウィンドウでの見え方（上のボタンがグリッドに重なる、アイコンが小さくなる）
- グローのガラスの厚み（`glowGlass`）: 実機での見え方（縁の帯の段が見えないか、文字の入ったアイコンの縁が読みにくくならないか）、アイコンが多いページの最初の表示と傾けたときの滑らかさ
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

- 細かい決まりは `.claude/rules/` に分けてある。関係するファイルを開くと自動で読み込まれる。`sed` などで開かずに変えるときや、計画だけを立てるときは、先に自分で読む
  - `canvas-rotation.md`: iPad の回転、縦と横の並び、ウィンドウの大きさ、スライドで選ぶ表示
  - `grid-and-pages.md`: グリッド、ページ、グループ、当たり判定、ドックと通知バッジ（どちらもユーザーの指定で外している）
  - `editing.md`: 編集モードのドラッグ、トレイ、行と列、編集前に戻す
  - `design.md`: 標準とグロー（標準の見た目は変えない）、スイッチ、設定画面
  - `actions.md`: アプリの検出、本体の操作、実機で確認済みのこと
- 新しい決まりは、毎回必要なものだけこのファイルに書き、特定の画面だけのものは `.claude/rules/` に足す
- **保存**: 盤面は App Group の `board.json`。`Board` / `LaunchItem` に必須のフィールドを足すと既存データが読めなくなるので、足すならオプショナルにするか、設定は `@AppStorage` に置く（外観・色・サイズなどの設定はすべて `@AppStorage`）
- **公開リポジトリ**: `Oshabery/Geode` は public。Team ID（`Local.xcconfig`）と実機のアプリ一覧（`App/InstalledApps.json`）は git 管理外のままにし、コミットしない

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
