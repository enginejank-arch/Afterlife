#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN_DIR="$ROOT/.tools/bin"
TMP_DIR="$(mktemp -d)"
mkdir -p "$BIN_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "x86_64" ]]; then
  echo "This bootstrap targets Linux x86_64 (the GitHub Actions runner)." >&2
  echo "For other platforms use the pinned binaries in rokit.toml and see QA/README.md." >&2
  exit 2
fi

download_zip() {
  local name="$1" url="$2" digest="$3" binary="$4"
  local archive="$TMP_DIR/$name.zip"
  local extract="$TMP_DIR/$name"
  mkdir -p "$extract"
  curl --fail --location --retry 3 --retry-all-errors "$url" --output "$archive"
  printf '%s  %s\n' "$digest" "$archive" | sha256sum --check -
  unzip -q "$archive" -d "$extract"
  local candidate
  candidate="$(find "$extract" -type f -name "$binary" -print -quit)"
  if [[ -z "$candidate" ]]; then
    echo "Expected binary $binary was not found in $name archive" >&2
    exit 1
  fi
  install -m 0755 "$candidate" "$BIN_DIR/$binary"
}

download_zip "rojo-7.8.1" \
  "https://github.com/rojo-rbx/rojo/releases/download/v7.8.1/rojo-7.8.1-linux-x86_64.zip" \
  "4d451aa970f3c5f2bd28382fab7998c4e4e15c2090ba5dbd59b807d6eeacd863" "rojo"

download_zip "lune-0.11.2" \
  "https://github.com/lune-org/lune/releases/download/v0.11.2/lune-0.11.2-linux-x86_64.zip" \
  "319d7ffaca3a0c18ce3bea918f05a9c4d92baec66b9dde4b497d528bdead6b7e" "lune"

download_zip "selene-0.33.0" \
  "https://github.com/Kampfkarren/selene/releases/download/0.33.0/selene-0.33.0-linux.zip" \
  "713a9c35758e51ca008a00f6fdc2bdfe36504a04212f06e63013fa5a6fe41168" "selene"

download_zip "stylua-2.7.0" \
  "https://github.com/JohnnyMorganz/StyLua/releases/download/v2.7.0/stylua-linux-x86_64.zip" \
  "0614b17b21f02f8ac6f39723c5a2f1920c3421ecefa4e5a79e0e7a871d821849" "stylua"

download_zip "luau-0.751" \
  "https://github.com/luau-lang/luau/releases/download/0.751/luau-ubuntu.zip" \
  "5078ded062b0fbc9a9250974b4bcaa6cd10886c24ca4cefa75ef6ab6bd4af1e9" "luau-compile"

candidate="$(find "$TMP_DIR/luau-0.751" -type f -name "luau-analyze" -print -quit || true)"
if [[ -n "$candidate" ]]; then install -m 0755 "$candidate" "$BIN_DIR/luau-analyze"; fi

curl --fail --location --retry 3 --retry-all-errors \
  "https://github.com/pigxity-games/lune-test/releases/download/0.3.2/lune-test.luau" \
  --output "$BIN_DIR/lune-test.luau"
printf '%s  %s\n' \
  "4f5fc186d63dffe749cf59f8cc15c790c6ab102f47fe264d2c027cd509105b45" \
  "$BIN_DIR/lune-test.luau" | sha256sum --check -

if [[ -v GITHUB_PATH ]]; then echo "$BIN_DIR" >> "$GITHUB_PATH"; fi

"$BIN_DIR/rojo" --version
"$BIN_DIR/lune" --version
"$BIN_DIR/selene" --version
"$BIN_DIR/stylua" --version
echo "Pinned QA toolchain installed under $BIN_DIR"
