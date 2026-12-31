#!/bin/bash
# いまの内容を App Store Connect へアップロードする（TestFlight の内部テスト専用。審査への提出や一般公開はしない）。
# 使い方: ./sync.sh testflight（取り込みと xcodegen のあとに、このスクリプトを呼ぶ）
# 先に project.yml の CURRENT_PROJECT_VERSION を上げておくこと（同じ番号は 2 回上げられない）。
# 配信用の証明書とプロファイルは Xcode が自動で用意する（Xcode に開発者アカウントでサインインしておく）。
# ログは build/testflight/、アーカイブは Xcode の Organizer に残る。
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "❌ $*" >&2; exit 1; }

# 手元だけの変更や、取り込めていない変更があるまま上げない
[ -z "$(git status --porcelain --untracked-files=no)" ] || fail "コミットしていない変更があります。git status で確かめてください。"
git fetch -q
[ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || fail "GitHub の作業ブランチと内容が違います。git pull を確かめてください。"

team=$(sed -n 's/^DEVELOPMENT_TEAM *= *\([A-Z0-9]\{10\}\).*/\1/p' Local.xcconfig 2>/dev/null | head -1)
[ -n "$team" ] || fail "Local.xcconfig に Team ID がありません。"
version=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)".*/\1/p' project.yml | head -1)
build=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *"\(.*\)".*/\1/p' project.yml | head -1)
[ -n "$version" ] && [ -n "$build" ] || fail "project.yml から版を読めませんでした。"

out="build/testflight"
archive="$HOME/Library/Developer/Xcode/Archives/$(date +%F)/Geode $version ($build).xcarchive"
mkdir -p "$out" "$(dirname "$archive")"

echo "==> Geode $version ($build) をアーカイブ（$(git log -1 --format='%h %s')）"
if ! xcodebuild -project Geode.xcodeproj -scheme Geode -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$out/DerivedData" \
    -archivePath "$archive" -allowProvisioningUpdates archive > "$out/archive.log" 2>&1; then
  grep -E "error:" "$out/archive.log" | sort -u | head -20 >&2 || tail -20 "$out/archive.log" >&2
  fail "アーカイブに失敗しました。ログ: $out/archive.log"
fi

# アプリとウィジェットの版がそろっているか（ずれているとアップロードで断られる）
app="$archive/Products/Applications/Geode.app"
for bundle in "$app" "$app"/PlugIns/*.appex; do
  got=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$bundle/Info.plist")
  [ "$got" = "$build" ] || fail "$(basename "$bundle") のビルド番号が $got です（$build のはず）。"
done

cat > "$out/upload.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$team</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>testFlightInternalTestingOnly</key><true/>
<key>uploadSymbols</key><true/>
</dict></plist>
PLIST

echo "==> アップロード（内部テスト専用）"
if ! xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$out/upload.plist" \
    -exportPath "$out/export" -allowProvisioningUpdates > "$out/upload.log" 2>&1; then
  grep -E "error:" "$out/upload.log" | sort -u | head -20 >&2 || tail -20 "$out/upload.log" >&2
  fail "アップロードに失敗しました。ログ: $out/upload.log"
fi
echo "✅ Geode $version ($build) をアップロードしました。Apple の処理が終わると TestFlight に出ます。"
