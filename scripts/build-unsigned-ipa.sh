#!/usr/bin/env bash
# 在 macOS 上打 IPA（后续用 Sideloadly / NB全能助手 / ESign 等自签安装）
#
# 每个 target 产出两种包：
#   ILife798-v<版本>-b<构建>-unsigned.ipa  完全未签名（Mach-O 里连签名槽都没有）
#   ILife798-v<版本>-b<构建>-adhoc.ipa     已经做过 ad-hoc 签名（有 LC_CODE_SIGNATURE + _CodeSignature）
#
# 为什么要第二种：部分 Windows 自签工具是「替换已有签名字段」而不是「新增」，遇到纯未签名包
# 只会签 Info.plist 和 bundle，Mach-O 依旧无签名 -> 装得上但一启动就被系统杀掉（闪退）。
# 预置一个 ad-hoc 签名槽，这类工具就能正确覆盖重签。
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

  local raw="$ROOT/build/dist/${stem}-v${VERSION}-b${BUILD}-unsigned.ipa"
  local adhoc="$ROOT/build/dist/${stem}-v${VERSION}-b${BUILD}-adhoc.ipa"

  # 1) 纯未签名
  local s1
  s1="$(mktemp -d)"
  mkdir -p "$s1/Payload"
  cp -R "$app" "$s1/Payload/"
  rm -rf "$s1/Payload/${target}.app/_CodeSignature"
  pack "$s1" "$raw"
  rm -rf "$s1"

  # 2) ad-hoc 预签名（无需任何证书）
  local s2 app2
  s2="$(mktemp -d)"
  mkdir -p "$s2/Payload"
  cp -R "$app" "$s2/Payload/"
  app2="$s2/Payload/${target}.app"
  rm -rf "$app2/_CodeSignature"
  if codesign --force --sign - --timestamp=none "$app2"; then
    echo "==> ad-hoc 签名完成：${target}.app"
  else
    echo "!! ad-hoc 签名失败，跳过该变体" >&2
    rm -rf "$s2"
    echo "==> 生成：$raw"
    return 0
  fi
  pack "$s2" "$adhoc"
  rm -rf "$s2"

  echo "==> 生成：$raw"
  echo "==> 生成：$adhoc"
  unzip -l "$adhoc" | head -n 14
}

build_target ILife798 ILife798
build_target ILife798Probe ILife798Probe
build_target ILife798StageA ILife798StageA
build_target ILife798StageB ILife798StageB
