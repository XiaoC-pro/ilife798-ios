#!/usr/bin/env bash
# 在 macOS 上打未签名 IPA（后续用 Sideloadly / AltStore / ESign 自签安装）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)"
VERSION="${IPA_VERSION:-${VERSION:-1.0.0}}"
BUILD="$(sed -n 's/.*CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' project.yml | head -1)"
BUILD="${BUILD:-1}"

command -v xcodebuild >/dev/null 2>&1 || {
  echo "需要 macOS + Xcode 16 或更高版本（xcodebuild 不存在）" >&2
  exit 1
}

if [ ! -d ILife798.xcodeproj ]; then
  command -v xcodegen >/dev/null 2>&1 || {
    echo "缺少 xcodegen，先执行：brew install xcodegen" >&2
    exit 1
  }
  xcodegen generate
fi

rm -rf build
mkdir -p build/dist

xcodebuild \
  -project ILife798.xcodeproj \
  -scheme ILife798 \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/ILife798.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  archive

APP="build/ILife798.xcarchive/Products/Applications/ILife798.app"
if [ ! -d "$APP" ]; then
  echo "archive 里没有 ILife798.app，编译失败" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
OUT="$ROOT/build/dist/ILife798-v${VERSION}-b${BUILD}-unsigned.ipa"
( cd "$STAGE" && ditto -c -k --keepParent Payload "$OUT" )
rm -rf "$STAGE"

echo "==> 生成：$OUT"
unzip -l "$OUT" | head -n 8
