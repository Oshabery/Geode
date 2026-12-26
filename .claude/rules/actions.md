---
paths:
  - "App/SystemActions.swift"
  - "App/AppCatalog.swift"
  - "App/CatalogStore.swift"
  - "App/AppPicker.swift"
  - "App/BoardStore.swift"
  - "project.yml"
  - "Tests/**/*.swift"
---

# アプリの検出と本体の操作

- **アプリ検出**: iOS はインストール済みアプリを列挙できない。`canOpenURL` で判定できるのは `project.yml` の `LSApplicationQueriesSchemes` に宣言したスキームだけで、上限は 25 件（iOS 27 の SDK から。以前は 50 件。今は 25 件でいっぱい）。宣言していないアプリも辞書から選べば開けるが、自動では見つからない。実機で開けたアプリは辞書に `confirmed: true` を付けて宣言から外す（宣言なしで一覧とトレイに出る。ユーザーの指定）。足す・入れ替えるときはスキル `geode-schemes` の手順で行う
- **実機で確認済み**: Geode で直接点けたライトは Geode を離れると消える（そのためショートカット経由のライトも用意）。ライトの使用でカメラの許可は求められない。ショートカット実行後は `x-success=geode://` で Geode に戻る
- **本体の操作**: Geode 自身が実行する操作は `geode://<操作名>` の URL で表し（`DirectKind`: torch / brightness / awake / music-playpause / music-next / music-previous / copy?text=）、知らない操作名はエラーにする。電話・メッセージ・メール・FaceTime・Web・経路は通常の URL（tel: など）を組み立てる。`SystemActions.performIfBuiltIn` を `BoardStore.launch` とテスト起動の両方から通す。消音・Wi-Fi など iOS が公開 API を持たない操作は、ショートカット App のショートカットを `shortcuts://x-callback-url/run-shortcut?name=` で実行する
