#!/usr/bin/env bash
# Install Hack Nerd Font Mono per-user on Windows (git-bash / MSYS).
set -euo pipefail

RELEASE_TAG="${HACK_NERD_FONT_VERSION:-v3.5.1}"
EXPECTED_SHA256="${HACK_NERD_FONT_SHA256:-fa24da7de7cefe7766614d27762570b20453c852fc1d5b657111666df9a5e449}"
DOWNLOAD_DIR="${TMPDIR:-${TEMP:-.}}"
ZIP="${HACK_NERD_FONT_ZIP:-$DOWNLOAD_DIR/hack-nerd-font-$RELEASE_TAG.zip}"
STAGING=""
if [ -z "${FONT_DIR:-}" ]; then
  if [ -z "${LOCALAPPDATA:-}" ]; then
    echo "FONT_DIR or LOCALAPPDATA must be set" >&2
    exit 1
  fi
  FONT_DIR="$LOCALAPPDATA/Microsoft/Windows/Fonts"
fi

cleanup() {
  [ -n "$STAGING" ] && rm -rf "$STAGING"
  [ -n "${HACK_NERD_FONT_ZIP:-}" ] || rm -f "$ZIP"
}
trap cleanup EXIT

if [ -z "${HACK_NERD_FONT_ZIP:-}" ]; then
  echo ">> Downloading Hack Nerd Font $RELEASE_TAG ..."
  curl -fsSL -o "$ZIP" "https://github.com/ryanoasis/nerd-fonts/releases/download/${RELEASE_TAG}/Hack.zip"
fi

actual_sha256="$(sha256sum "$ZIP" | cut -d' ' -f1 | tr -d '\\r')"
if [ "$actual_sha256" != "$EXPECTED_SHA256" ]; then
  echo "font archive checksum mismatch: expected $EXPECTED_SHA256, got $actual_sha256" >&2
  exit 1
fi

STAGING="$(mktemp -d)"
if command -v unzip >/dev/null 2>&1; then
  unzip -qo "$ZIP" -d "$STAGING"
else
  # Some Git for Windows installations omit unzip.
  archive="$ZIP"
  target="$STAGING"
  if command -v cygpath >/dev/null 2>&1; then
    archive="$(cygpath -w "$ZIP")"
    target="$(cygpath -w "$STAGING")"
  fi
  python_bin=""
  if command -v python3 >/dev/null 2>&1; then
    python_bin="python3"
  elif command -v python >/dev/null 2>&1; then
    python_bin="python"
  fi
  if [ -z "$python_bin" ]; then
    echo "unzip is missing and neither python3 nor python is on PATH; cannot extract $ZIP" >&2
    exit 1
  fi
  "$python_bin" -I -m zipfile -e "$archive" "$target"
fi

# The registry entry below points at HackNerdFontMono-Regular.ttf, so refuse to
# copy or register anything unless that exact file was extracted.
if [ ! -e "$STAGING/HackNerdFontMono-Regular.ttf" ]; then
  if compgen -G "$STAGING/HackNerdFontMono-*.ttf" >/dev/null; then
    echo "archive is missing HackNerdFontMono-Regular.ttf, the file the registry entry points at" >&2
  else
    echo "no HackNerdFontMono TTF files found in archive" >&2
  fi
  exit 1
fi
mkdir -p "$FONT_DIR"

count=0
for font in "$STAGING"/HackNerdFontMono-*.ttf; do
  [ -e "$font" ] || continue
  cp -f "$font" "$FONT_DIR/"
  count=$((count + 1))
done
echo ">> Copied $count HackNerdFontMono TTF file(s) into $FONT_DIR"

registry_status=0
if command -v reg >/dev/null 2>&1; then
  reg add "HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
    /v "Hack Nerd Font Mono (TrueType)" /t REG_SZ \
    /d "HackNerdFontMono-Regular.ttf" /f >/dev/null 2>&1 || registry_status=$?
else
  registry_status=127
fi
if [ "$registry_status" -eq 0 ]; then
  echo ">> registry: success"
else
  echo ">> registry: failed (status $registry_status)" >&2
  exit "$registry_status"
fi

echo ">> Done. Restart terminal apps to pick up the font."
