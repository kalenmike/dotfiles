#!/usr/bin/env bash
set -euo pipefail

for cmd in unzip curl fc-cache fc-list; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: $cmd is not installed. Install $cmd and try again." >&2
        exit 1
    fi
done

MATCHES="$(fc-list : family | grep -i "jetbrains" | sort -u || true)"

if [ -n "$MATCHES" ]; then
    echo "JetBrains font already installed. Skipping installation."
    exit 0
fi

URL="https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip"
FONT_DIR="$HOME/.local/share/fonts/JetBrainsMono"
TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$FONT_DIR"
curl -fsSL "$URL" -o "$TMP_DIR/JetBrainsMono.zip"
unzip -q -j "$TMP_DIR/JetBrainsMono.zip" '*.ttf' '*.otf' -d "$FONT_DIR"

fc-cache -fv "$FONT_DIR"
fc-list : family | grep -i "jetbrains" | sort -u | head -n 10
