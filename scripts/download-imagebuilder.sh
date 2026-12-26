#!/usr/bin/env bash
# Download OpenWrt ImageBuilder and verify it against the official sha256sums file.
# Verifies both freshly downloaded archives and existing local/CI-cached archives.
set -euo pipefail

TARGET="${1:?Usage: download-imagebuilder.sh TARGET SUBTARGET VERSION}"
SUBTARGET="${2:?Missing subtarget}"
VERSION="${3:?Missing resolved version}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE_DIR="${IB_CACHE_DIR:-${ROOT_DIR}/.cache/imagebuilder}"
IB_NAME="openwrt-imagebuilder-${VERSION}-${TARGET}-${SUBTARGET}.Linux-x86_64"
ARCHIVE="${CACHE_DIR}/${IB_NAME}.tar.zst"
ARCHIVE_NAME="${IB_NAME}.tar.zst"
RELEASE_BASE="https://downloads.openwrt.org/releases/${VERSION}/targets/${TARGET}/${SUBTARGET}"

mkdir -p "$CACHE_DIR"

SHA_FILE="$(mktemp "${CACHE_DIR}/.sha256sums.XXXXXX")"
TEMP_ARCHIVE=""
cleanup() {
    rm -f "$SHA_FILE"
    [ -n "$TEMP_ARCHIVE" ] && rm -f "$TEMP_ARCHIVE"
    return 0
}
trap cleanup EXIT

echo "Fetching official sha256sums: ${RELEASE_BASE}/sha256sums"
curl -fsSL --retry 3 --retry-delay 2 "${RELEASE_BASE}/sha256sums" -o "$SHA_FILE"

EXPECTED_SUM="$(grep -E "[ *]${ARCHIVE_NAME}\$" "$SHA_FILE" | awk '{print $1}' | head -n 1 || true)"
if [ -z "$EXPECTED_SUM" ]; then
    echo "ERROR: $ARCHIVE_NAME not found in official sha256sums for $VERSION" >&2
    exit 1
fi

verify_archive() {
    local file="$1"
    [ -f "$file" ] || return 1
    echo "$EXPECTED_SUM  $file" | sha256sum -c - >/dev/null 2>&1
}

if [ -s "$ARCHIVE" ]; then
    if verify_archive "$ARCHIVE"; then
        echo "Using verified cached ImageBuilder: $ARCHIVE"
        exit 0
    fi
    echo "WARNING: Cached ImageBuilder failed sha256 verification, re-downloading..." >&2
    rm -f "$ARCHIVE"
fi

URL="${RELEASE_BASE}/${ARCHIVE_NAME}"
TEMP_ARCHIVE="$(mktemp "${ARCHIVE}.part.XXXXXX")"
echo "Downloading ImageBuilder: $URL"
curl -fsSL --retry 3 --retry-delay 2 "$URL" -o "$TEMP_ARCHIVE"

if ! verify_archive "$TEMP_ARCHIVE"; then
    echo "ERROR: Downloaded ImageBuilder sha256 mismatch! Expected $EXPECTED_SUM" >&2
    exit 1
fi

# Also confirm the archive is readable before publishing to cache.
tar --zstd -tf "$TEMP_ARCHIVE" > /dev/null
mv -f "$TEMP_ARCHIVE" "$ARCHIVE"
TEMP_ARCHIVE=""
echo "ImageBuilder sha256 verified: $EXPECTED_SUM"
