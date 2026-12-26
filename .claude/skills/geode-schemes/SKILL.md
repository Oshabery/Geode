---
name: geode-schemes
description: アプリの URL スキームを調べて Geode の辞書に足し、自動検出の宣言を 25 件に収めるまでの手順。「このアプリを Geode に足して」「スキームを調べて」「推定値を確かめて」「アプリが見つからない・開けない」と言われたとき、App/AppCatalog.swift や project.yml の LSApplicationQueriesSchemes を変えるときに使う。
---

# URL スキームを調べて Geode に足す

道具は `python3 .claude/skills/geode-schemes/scripts/schemes.py`（`check` / `lookup` / `plist`）。調べた結果と証拠は [ledger.md](ledger.md) に残す。

## 先に知っておくこと

- **宣言は 25 件まで**。iOS 27 の SDK（Xcode 27）でビルドしたアプリは `LSApplicationQueriesSchemes` が最大 25 件（iOS 26 までの SDK は 50 件）。出典は Apple の `canOpenURL(_:)` の説明。26 件目からがどうなるかは書かれていないが、見つからなくなったという報告がある
- **宣言が要るのは自動検出だけ**。宣言していないアプリも、選んで置けば開ける（開くときは `open` を使うため）。ただし「この iPhone で見つからないアプリ」に並び、トレイと一括配置には出ない
- `canOpenURL` は iOS 27 で非推奨と報告されている。使う場所を増やさない

## 手順

1. **台帳を見る**。[ledger.md](ledger.md) に、もう調べた記録がないか確かめる
2. **アプリを特定する**。`schemes.py lookup "アプリ名"` で正式名と Bundle ID を調べる。日本版と海外版で Bundle ID もスキームも違うことがある（アークナイツなど）
3. **スキームを調べる**。下の「証拠の強さ」の上から順に当たる。名前から当てずっぽうで作らない
4. **辞書に足す**。`App/AppCatalog.swift` の `AppCatalog.all` に 1 行。推定値のものは「推定値」のコメントの下に置く
5. **25 件に収める**。自動検出したいものだけ `project.yml` の `LSApplicationQueriesSchemes` に入れる。いっぱいなら、下の「外す順」で 1 件外す。外したアプリも辞書には残す
   - 辞書のスキームを直しても、置いてあるアイコンの URL は古いまま残る（`LaunchItem.urlString` に保存しているため）。直すときは `BoardStore.fixSavedSchemes` に足す（項目ごとに別のキーで一度だけ）
6. **点検する**。`schemes.py check` が「○ 問題なし」になるまで直す
7. **記録する**。[ledger.md](ledger.md) に、スキーム・証拠・日付を書く
8. **確かめてもらう**。コミットと push は CLAUDE.md の決まりどおり。ユーザーには、証拠の強さ、宣言から外したアプリ、実機で試すことを伝える

## 証拠の強さ

| 強さ | 証拠 | 辞書での扱い |
|---|---|---|
| 確定 | アプリ本体の `Info.plist`（`schemes.py plist`）、または実機で開けた | そのまま使う |
| 公式 | 開発元の説明ページ・ヘルプ | そのまま使う |
| 記録あり | 日付と版の分かる第三者の記録 | 使い、実機で確かめてもらう |
| 推定 | 名前からの推測、日付の無い一覧 | 推定値と書く。**25 件の枠には入れない**（ユーザーが名前を挙げて頼んだときは入れ、外れていれば見つからないことを伝える） |
| なし | 手がかりが何も無い | `scheme: ""` と Bundle ID で足す。アプリ選択の「スキーム未登録のアプリ」に出て、右スワイプで登録できる |

- **作者のアプリ**（Sound Quartz など）: そのリポジトリの `project.yml` の `CFBundleURLSchemes` を読む。非公開のリポジトリなので、スキームと Bundle ID のほかは写さない
- **本体を読む**: ユーザーの Mac にある `.ipa` か、Apple シリコンの Mac に入れた iPhone 用アプリ（`/Applications/名前.app`）を `schemes.py plist` に渡す。ユーザーが自分で入手したものだけを使い、改造アプリの配布サイトは使わない
- **実機で試す**: Geode の編集モード → アクションの編集画面 → URL 欄に入れて「テスト起動」。開けば確定。宣言の有無に関係なく試せる
- **Web の記録**: 「もう一人のY君」（blog.thetheorier.com）の USLauncher の更新記事は、版と日付ごとに追加・削除が載っている。**一番新しい記録まで追う**（削除されたスキームがある）
- `fb` + 数字、`com.googleusercontent.…`、`twitterkit-…` などはログインの戻り先で、変わりやすいので使わない
- 見つからなければ「見つからなかった」と書く。確かめていないものを「確認済み」にしない

## スキームが無いアプリ

- 開発元のサイトの `/.well-known/apple-app-site-association` にアプリの Bundle ID があれば、載っているパスの https のリンクで開けることがある。ただし `https` は `canOpenURL` がいつも true になるので**辞書には入れず**、ユーザーに URL 欄へ入れてもらう
- それも無ければ、ショートカット App の「App を開く」を `shortcuts://run-shortcut?name=…` で呼ぶ

## 外す順（25 件を超えるとき）

1. 推定のもの（ユーザーが頼んだものは除く）
2. ユーザーが使っていないと言ったもの
3. 日本であまり使われていないもの

ユーザーがどのアプリを使っているかは推測なので、入れ替えたら必ず一覧で伝える。実機のアプリ一覧（`App/InstalledApps.json`）は公開しない。台帳にも、ユーザーの端末に入っているかどうかは書かない。
