# スキームの台帳

強さの意味は [SKILL.md](SKILL.md) の「証拠の強さ」。ここに無い辞書のアプリは、記憶をもとに書いたもので、証拠はまだ調べていない。

| アプリ | スキーム | Bundle ID（App Store で確認） | 強さ | 証拠 | 調べた日 |
|---|---|---|---|---|---|
| LINE | `line://` | `jp.naver.line`（未照合） | 確定 | 実機で開けた（2026-12-27） | 2026-12-27 |
| YouTube | `youtube://` | `com.google.ios.youtube`（未照合） | 確定 | 実機で開けた（2026-12-27） | 2026-12-27 |
| Claude Duet | `aibo://` | `com.anthropic.aibo` | 確定 | 実機で開けた（2026-12-27）。[Mac 版 1.261214 の本体を調べた記録（2026-12-15）](https://github.com/asafofer/perch/blob/HEAD/docs/spikes/claude-duet.md)。予備のリンク（未確認） `https://claude.ai/messages`（ほかに `/duet`）は [claude.ai の公式の設定](https://claude.ai/.well-known/apple-app-site-association) でこのアプリに結び付いている。`claude://` は別のアプリ（Claude） | 2026-12-27 |
| アークナイツ（日本版） | `arknightsjp://` | `com.YoStarJP.Arknights` | 確定 | 実機で開けた（2026-12-27）。[2021 年 12 月に追加（v6.0.01）](https://blog.thetheorier.com/entry/shortcuts-usl211231)。その後 2025 年 8 月までの更新記事に削除の記録は無い。以前は `yostarjparknights://`、2021 年 7 月に一度削除。`arknights://` の記録は見つからない | 2026-12-26 |
| エンドフィールド | `endfieldjp://` ＋ `link` | `com.gryphline.endfield.ios` | 確定（スキーム単独では未確認） | URL が `endfieldjp://` のアイコンで実機で開けた（2026-12-27、`link` の `https://endfield.gryphline.com/u-link/` が入った版）。`link` が入る前の版では `endfieldjp://` も `endfield://` も開かなかったので、開いたのは `link` の可能性が高い。`link` は外さない。公式サイトの設定で、iPhone でゲームを開く先がこのリンク。[結び付けの設定](https://endfield.gryphline.com/.well-known/apple-app-site-association) にもある。開発元のアプリ「森空島」の [ゲーム一覧](https://assets.skland.com/common-config/json/game-config.json) も、中国版を同じ形（`iosDeeplink` = `https://endfield.hypergryph.com/u-link/`）で開く。スキームの記録は見つからない | 2026-12-27 |
| ポケポケ | `pokemontcgp://` | `jp.pokemon.pokemontcgp` | 確定 | 実機で開けた（2026-12-27）。[Discord からアプリを開く道具の説明に、開けるリンクの例として載っている（2025-08-05）](https://github.com/Dan1elTheMan1el/redirect-me)。版は不明 | 2026-12-26 |
| Sound Quartz | `soundquartz://` | `com.oshabery.SoundQuartz`（App Store には無い） | 確定 | 作者のアプリの設定（`CFBundleURLSchemes`）。後ろに `library` / `playlists` / `nowplaying` / `play` / `pause` / `next` を付けられる | 2026-12-26 |
| Galplay（旧 RenGo） | なし | `com.rengo.player` | なし | App Store の説明にも公開コードにも記録なし | 2026-12-26 |
| Leica FOTOS | `leicafotos://` | `com.leica-camera.leicaCamera` | 推定 | 記録なし | 2026-12-26 |
| VOX | `vox://` | `com.coppertino.VoxMobile` | 推定 | スキームの記録なし。公式サイトの設定に「アプリを開くだけのリンク」として `https://vox.rocks/explore-in-vox` がある（公式。実機では未確認） | 2026-12-26 |
