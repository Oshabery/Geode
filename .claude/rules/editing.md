---
paths:
  - "App/EditGridView.swift"
  - "App/AppTray.swift"
  - "App/ItemEditor.swift"
  - "App/BoardStore.swift"
  - "App/CompactStrip.swift"
  - "App/SettingsView.swift"
  - "App/ContentView.swift"
  - "Shared/Models.swift"
  - "Tests/**/*.swift"
---

# 編集モード

- **編集前に戻す**（ユーザーの指定）: 編集モードでは、入ったときの盤面とページを `BoardStore.beginEditing` で控え、上のバーの「↩︎」（`geode-edit-revert`、変えたときだけ押せる）で確かめてから戻して編集を終える。設定画面では、開いたときの UserDefaults（`toggleStates`・`currentPage`・`trayOpen`・`trayTab` を除く）と盤面を `SettingsSnapshot` で控え、左上の「編集前に戻す」で確かめてから戻す（キーごとに書き戻すので @AppStorage の表示も変わる）
- **編集モードのドラッグ**（ユーザーの指定: グリッドの操作を GUI で直感的に。提案した 3 案のうち 1 つ目）: 持ち上げると触覚とともにアイコンが少し大きくなり影が付く。指の下のマスを枠で示し、入れ替わる相手のアイコンは持ち上げたアイコンの元の場所へ先に動いて結果を見せる。アクションを別のアイテムの上で 0.45 秒止めると（iPhone のフォルダと同じ考え方）枠が太くなり相手が大きくなって、離すとグループに入れる（相手がグループ: 中の空きマスのうちグループのマスに近いところ）／新しいグループを作る（相手がアクション: 名前は「グループ」、2 つを中身に）。グループの中ではグループを作らない（入れ替えだけ）。入らないときは何も変えずエラーの触覚。並びの変え方は `GridDrop`（`Shared/Models.swift`、単体テスト `GridDropTests`）、UI テストは `testDragToSwapAndGroup`。2 つ目の案 **トレイ**（`App/AppTray.swift`）: 編集モードの下に「アプリを追加」ボタン、開くとアプリ（この端末で見つかったもの、検索つき）と本体の操作（入力の要らないもの）が並ぶ。マスへドラッグして置く（iOS のドラッグ＆ドロップ。iPad の回したキャンバスにも落とせる。空きマスはそこへ、グループに落とすと中へ、グループの中身の配置ではグループ自身のマスに落とすと近くの空きへ）。タップすると空いているマスに置く（グループの中身を配置中ならその中）。置いた直後はシンボルで、App Store のアイコンを取ってきたら差し替える（`BoardStore.loadTrayIcon` → `Board.setIcon(_:forItem:)`）。開閉とタブは `@AppStorage("trayOpen" / "trayTab")`。3 つ目の案 **行と列**: 編集モード（ホームのとき）のグリッドの右端に列、下端に行の取っ手（`GridSizeHandle`。＋/− で 1 つずつ、引っぱると 1 マス分ごと、列は右・行は下へで増える）と、2 本指のピンチ（`PinchReader`、UIKit のピンチをウィンドウに付けてグリッドの範囲だけ受ける。指の並びが横なら列、縦なら行。広げると数が減ってアイコンが大きく、1.3 倍ごとに 1 段。シートが開いている間は受けない）。どちらも `store.applyLayout`（縦と横の並びの両方を移し、収まらなければ変えずエラーの触覚）。範囲は設定画面と同じ。**小さなウィンドウ（iPad の全画面でないウィンドウ）**では、取っ手がマスに重なって操作しづらいというユーザーの指摘で、取っ手を出さず、下の帯に「− 列 4 ＋」「− 行 6 ＋」（`GridSizeBar`。右へ引いても増える）を「アプリを追加」と並べる。幅が足りなければ、追加を記号だけに、次に列と行を 1 つのメニューにまとめる（機能は減らさない）。列・行の名前は見えている向きのとおり（端末を横に持つとキャンバスの行が見た目の列になる。設定の表示も同じ）。グリッドは上のボタンと下の帯・トレイ（`trayHeight`）に重ならない分だけ空け（`ContentView.windowEditInsets` → `CanvasRotation.canvasInsets`）、マスが `CompactStrip.threshold` より小さくなるときは、左右の余白を減らし、名前を隠し、× を小さくする（押せる範囲は 26pt のまま。アイコンが 30pt 未満では × を出さず、編集画面の「削除」で消す）。端末が横で、名前が隣のアイコンに重なる間隔のときも名前を隠す。トレイは切り替えと検索を 1 段にして低くする。上のページの操作は幅に合わせて ‹ 点 › → 点 → 「1/2」のメニューになる。UI テストは `testPadSmallWindowEditing`（起動引数 `-GeodeWindow 幅x高さ` と `-GeodeGrid 列x行`。重なりを調べて画面を撮る）。UI テストは `testTrayPlacesItems` / `testGridSizeHandlesAndPinch`。編集中の完了ボタンは、丸が UI の色で塗られるのでチェックを白で描く（同じ色で見えなかった）
