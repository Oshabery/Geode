#!/usr/bin/env python3
"""Geode のアプリ辞書（URL スキーム）の点検と調べもの。リポジトリのどこから実行してもよい。

  schemes.py check                 辞書（App/AppCatalog.swift）と宣言（project.yml）を突き合わせる
  schemes.py lookup <名前|Bundle ID>  App Store（日本）で正式名と Bundle ID を調べる
  schemes.py plist <.ipa|.app|Info.plist>  アプリ本体に書かれた URL スキームを読む（一番確かな証拠）
"""
import json
import pathlib
import plistlib
import re
import sys
import urllib.parse
import urllib.request
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[4]
LIMIT = 25  # iOS 27 の SDK でビルドしたアプリの上限（iOS 26 までの SDK は 50）
# ログインや広告の戻り先に使うもの。版ごとに変わりやすいので、アプリを開く用途には選ばない
NOISE = re.compile(r"^(fb\d+|com\.googleusercontent\.|twitterkit-|wx[0-9a-f]{16}|tencent\d+|amzn-|msauth)", re.I)


def catalog():
    text = (ROOT / "App/AppCatalog.swift").read_text(encoding="utf-8")
    rows = re.findall(r'\.init\(name: "([^"]+)", scheme: "([^"]*)"(.*)\),?\s*$', text, re.M)
    return [(n, s.split(":")[0], "system: true" in rest, "confirmed: true" in rest) for n, s, rest in rows]


def declared():
    text = (ROOT / "project.yml").read_text(encoding="utf-8")
    block = re.search(r"^( *)LSApplicationQueriesSchemes:\n((?:\1 +.*\n|\s*#.*\n)+)", text, re.M)
    return re.findall(r"^\s*- ([^\s#]+)", block.group(2), re.M) if block else []


def check():
    apps, names = catalog(), declared()
    third = {s: n for n, s, system, _ in apps if not system and s}
    confirmed = {s for _, s, _, ok in apps if ok}
    errors = []
    if not apps or not names:
        errors.append("辞書か宣言を読み取れません（書き方が変わった？）")
    if len(names) > LIMIT:
        errors.append(f"宣言が {len(names)} 件あります（上限 {LIMIT} 件）")
    errors += [f"宣言が重複: {s}" for s in sorted({s for s in names if names.count(s) > 1})]
    schemes = [s for _, s, _, _ in apps if s]
    errors += [f"辞書のスキームが重複: {s}" for s in sorted({s for s in schemes if schemes.count(s) > 1})]
    errors += [f"宣言だけにあり辞書に無い: {s}" for s in names if s not in third]
    errors += [f"スキームに使えない文字: {s}" for s in schemes if not re.fullmatch(r"[A-Za-z][A-Za-z0-9+.-]*", s)]
    print(f"宣言 {len(names)} / {LIMIT} 件、辞書のサードパーティ {len(third)} 件")
    print("実機で開けた（宣言なしで一覧に出る）: " + "、".join(third[s] for s in third if s in confirmed))
    if waste := [third[s] for s in names if s in confirmed and s in third]:
        print("枠を空けられる（実機で開けたのに宣言している）: " + "、".join(waste))
    rest = [f"{n}（{s}）" for s, n in third.items() if s not in names and s not in confirmed]
    if rest:
        print("宣言していない（自動では見つからないが、選べば開ける）: " + "、".join(rest))
    if blank := [n for n, s, _, _ in apps if not s]:
        print("スキーム未登録: " + "、".join(blank))
    for e in errors:
        print("× " + e)
    if not errors:
        print("○ 問題なし")
    return 1 if errors else 0


def lookup(term):
    bundle = re.fullmatch(r"[\w-]+(\.[\w-]+)+", term)
    query = {"country": "jp", ("bundleId" if bundle else "term"): term}
    if not bundle:
        query.update(entity="software", limit="5")
    url = f"https://itunes.apple.com/{'lookup' if bundle else 'search'}?" + urllib.parse.urlencode(query)
    try:
        with urllib.request.urlopen(url, timeout=20) as res:
            results = json.loads(res.read())["results"]
    except (OSError, ValueError) as e:
        print(f"App Store を調べられませんでした（続けて呼ぶと断られることがある。少し待ってやり直す）: {e}")
        return 1
    for r in results:
        print(" | ".join([r["trackName"], r["bundleId"], r["sellerName"], r.get("version", "")]))
    if not results:
        print("見つかりません")
    return 0 if results else 1


def read_plists(path):
    path = pathlib.Path(path).expanduser()
    if path.is_dir():
        # 普通の .app、Apple シリコンの Mac に入れた iPhone 用アプリ（Wrapper の中）、Mac 用アプリの順に探す
        for pattern in ("Info.plist", "Wrapper/*.app/Info.plist", "Contents/Info.plist"):
            if found := sorted(path.glob(pattern)):
                return [plistlib.loads(p.read_bytes()) for p in found]
        return []
    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path) as z:
            return [plistlib.loads(z.read(n)) for n in z.namelist()
                    if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n)]
    return [plistlib.loads(path.read_bytes())]


def plist(path):
    infos = read_plists(path)
    for info in infos:
        print(info.get("CFBundleDisplayName") or info.get("CFBundleName"), "|", info.get("CFBundleIdentifier"),
              "|", info.get("CFBundleShortVersionString"))
        schemes = [s for t in info.get("CFBundleURLTypes", []) for s in t.get("CFBundleURLSchemes", [])]
        for s in schemes:
            print(f"  {s}://" + ("  （ログインなどの戻り先。使わない）" if NOISE.match(s) else ""))
        if not schemes:
            print("  URL スキームなし（スキームでは開けない）")
    if not infos:
        print("Info.plist が見つかりません")
    return 0 if infos else 1


if __name__ == "__main__":
    args = sys.argv[1:]
    if args == ["check"]:
        sys.exit(check())
    if len(args) == 2 and args[0] in ("lookup", "plist"):
        sys.exit({"lookup": lookup, "plist": plist}[args[0]](args[1]))
    sys.exit(__doc__)
