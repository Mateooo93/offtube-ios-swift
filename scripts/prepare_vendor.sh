#!/usr/bin/env bash
# Fetch embedded CPython 3.13 iOS support, yt-dlp zipapp, and certifi into Vendor/.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p Vendor/support Vendor/deps

SUPPORT_ARCHIVE="Python-3.13-iOS-support.b20.tar.gz"
SUPPORT_URL="https://github.com/beeware/Python-Apple-support/releases/download/3.13-b20/${SUPPORT_ARCHIVE}"
SUPPORT_SHA256="817b564fc4cc89be39ae1b165c8e1840efcbbfa3dfdd4e66dc2937319ce229a5"

if [ ! -d "Vendor/support/Python.xcframework" ]; then
  echo "Downloading ${SUPPORT_ARCHIVE}..."
  curl -fLSs --retry 3 -o "Vendor/${SUPPORT_ARCHIVE}" "${SUPPORT_URL}"
  if command -v shasum >/dev/null 2>&1; then
    echo "${SUPPORT_SHA256}  Vendor/${SUPPORT_ARCHIVE}" | shasum -a 256 --check
  else
    echo "${SUPPORT_SHA256}  Vendor/${SUPPORT_ARCHIVE}" | sha256sum --check
  fi
  tar -xzf "Vendor/${SUPPORT_ARCHIVE}" -C Vendor/support
fi

# Symlink Vendor/Python.xcframework -> support/Python.xcframework for XcodeGen.
if [ ! -e "Vendor/Python.xcframework" ]; then
  ln -s "support/Python.xcframework" "Vendor/Python.xcframework"
fi

# Download pure-Python yt-dlp zipapp (contains yt_dlp/ and yt_dlp_ejs/ when present).
if [ ! -f "Vendor/yt-dlp" ]; then
  echo "Downloading latest yt-dlp zipapp..."
  curl -fLSs --retry 3 -o "Vendor/yt-dlp" "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp"
  python3 -m zipfile -t Vendor/yt-dlp >/dev/null
fi

# Install pure-Python certifi CA bundle into Vendor/deps.
if [ ! -d "Vendor/deps/certifi" ]; then
  echo "Installing certifi..."
  python3 -m pip install --quiet --upgrade --no-compile --target Vendor/deps certifi
fi

echo "Vendor dependencies ready."
