#!/bin/zsh
# GitHubの最新を取り込み、Xcodeプロジェクトを作り直して、目的に応じた処理を行う（作者のほかのアプリの sync.sh と同じ使い方）。
#   ./sync.sh             pull → 署名の Team ID を用意 → プロジェクト再生成 → Xcodeで開く
#   ./sync.sh build       pull → 再生成 → シミュレータ向けにビルド（署名なし）
#   ./sync.sh test        pull → 再生成 → iPhoneシミュレータでユニットテストとUIテスト（CI と同じ）
#   ./sync.sh test-ipad   pull → 再生成 → iPadシミュレータでユニットテストと、iPad の回転のUIテスト（録画つき）
#   ./sync.sh testflight  pull → 再生成 → TestFlight（内部テスト専用）へアップロード
# 取り込み・Team ID・再生成は tools/update.sh、ビルドとテストは tools/test.sh（CI と同じ手順）をそのまま使う。
# 結果（ログ、.xcresult、UIテストの画面、iPad の録画）は build/ に保存する。
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-open}"
case "$MODE" in
    open|build|test|test-ipad|testflight) ;;
    *)
        echo "使い方: ./sync.sh [build|test|test-ipad|testflight]" >&2
        exit 2
        ;;
esac

command -v xcodegen >/dev/null || { echo "xcodegen が必要です: brew install xcodegen" >&2; exit 1; }

# GitHubから最新を取得 → Team ID を Local.xcconfig に用意 → Xcodeプロジェクトを再生成
# （.xcodeproj は Git 管理外なので、pull のたびに project.yml から作り直す）
./tools/update.sh

case "$MODE" in
    open)
        echo "==> Xcodeで開く"
        open Geode.xcodeproj
        ;;
    build)
        echo "==> ビルド（シミュレータ向け、署名なし）"
        ./tools/test.sh build
        ;;
    test)
        echo "==> テスト（iPhone）"
        ./tools/test.sh unit
        ./tools/test.sh ui
        echo "==> テスト成功（iPhone）。結果: build/"
        ;;
    test-ipad)
        echo "==> テスト（iPad）"
        GEODE_DEVICE=ipad ./tools/test.sh unit
        GEODE_DEVICE=ipad ./tools/test.sh ui
        echo "==> テスト成功（iPad）。録画: build/ui-ipad.mp4"
        ;;
    testflight)
        ./tools/testflight.sh
        ;;
esac
