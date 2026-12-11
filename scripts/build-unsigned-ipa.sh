#!/usr/bin/env bash
# 在 macOS 上打 IPA（后续用 Sideloadly / NB全能助手 / ESign 等自签安装）
#
# 每个 target 产出两种包：
#   <名>-v<版本>-b<构建>.ipa 前的 unsigned 变体：完全未签名
#   ...-adhoc.ipa           ：预置 ad-hoc 签名（有 LC_CODE_SIGNATURE + _CodeSignature）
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

pack() { # $1=stage dir  $2=out ipa
  ( cd "$1" && ditto -c -k --keepParent Payload "$2" )
}

build_target() {
  local target="$1"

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

  # 不假设产物名等于 target 名：取 archive 里唯一的 .app
  local app
  app="$(find "build/${target}.xcarchive/Products/Applications" -maxdepth 1 -name '*.app' -type d | head -n 1)"
  if [ -z "${app}" ] || [ ! -d "${app}" ]; then
    echo "archive 里没有 .app，编译失败：${target}" >&2
    ls -la "build/${target}.xcarchive/Products/Applications" 2>/dev/null || true
    exit 1
  fi
  local appname
  appname="$(basename "$app" .app)"

  local raw="$ROOT/build/dist/${target}-v${VERSION}-b${BUILD}-unsigned.ipa"
  local adhoc="$ROOT/build/dist/${target}-v${VERSION}-b${BUILD}-adhoc.ipa"

  # 1) 纯未签名
  local s1
  s1="$(mktemp -d)"
  mkdir -p "$s1/Payload"
  cp -R "$app" "$s1/Payload/"
  rm -rf "$s1/Payload/${appname}.app/_CodeSignature"
  pack "$s1" "$raw"
  rm -rf "$s1"

  # 2) ad-hoc 预签名（无需任何证书）
  local s2 app2
  s2="$(mktemp -d)"
  mkdir -p "$s2/Payload"
  cp -R "$app" "$s2/Payload/"
  app2="$s2/Payload/${appname}.app"
  rm -rf "$app2/_CodeSignature"
  if codesign --force --sign - --timestamp=none "$app2"; then
    echo "==> ad-hoc 签名完成：${appname}.app"
    pack "$s2" "$adhoc"
    echo "==> 生成：$adhoc"
  else
    echo "!! ad-hoc 签名失败，跳过该变体" >&2
  fi
  rm -rf "$s2"

  echo "==> 生成：$raw"
  unzip -l "$raw" | head -n 12
}

build_target ILife798
build_target ILife798Probe
