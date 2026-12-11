#!/usr/bin/env bash
# 在 macOS 上打未签名 IPA（后续用 Sideloadly / AltStore / ESign 自签安装）
# 一次产出两个包：
#   ILife798-v<版本>-b<构建号>-unsigned.ipa        正式包
#   ILife798Probe-v<版本>-b<构建号>-unsigned.ipa   诊断探针（只有一个 Text，bundle id 与正式包相同）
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

build_target() {
  local target="$1"
  local stem="$2"

  xcodebuild \
    -project ILife798.xcodeproj \
    -scheme "$target" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "build/${target}.xcarchive" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    archive

  local app="build/${target}.xcarchive/Products/Applications/${target}.app"
  if [ ! -d "$app" ]; then
    echo "archive 里没有 ${target}.app，编译失败" >&2
    exit 1
  fi

  local stage out
  stage="$(mktemp -d)"
  mkdir -p "$stage/Payload"
  cp -R "$app" "$stage/Payload/"
  rm -rf "$stage/Payload/${target}.app/_CodeSignature"
  out="$ROOT/build/dist/${stem}-v${VERSION}-b${BUILD}-unsigned.ipa"
  ( cd "$stage" && ditto -c -k --keepParent Payload "$out" )
  rm -rf "$stage"

  echo "==> 生成：$out"
  unzip -l "$out" | head -n 12
}

build_target ILife798 ILife798
build_target ILife798Probe ILife798Probe
