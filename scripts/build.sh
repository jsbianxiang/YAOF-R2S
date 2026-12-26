#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET="${1:-}"
SUBTARGET="${2:-}"
PROFILE="${3:-}"
PACKAGES_PROFILE="${4:-}"
VERSION="${5:-}"

if [ -z "$TARGET" ] || [ -z "$SUBTARGET" ] || [ -z "$PROFILE" ] || [ -z "$PACKAGES_PROFILE" ]; then
    echo "Usage: $0 <TARGET> <SUBTARGET> <PROFILE> <PACKAGES_PROFILE> [VERSION]" >&2
    exit 1
fi

log() {
    printf '[%s] %s\n' "$(date +'%T')" "$*"
}

die() {
    printf '[%s] ERROR: %s\n' "$(date +'%T')" "$*" >&2
    exit 1
}

VERSION=$(bash "${SCRIPT_DIR}/resolve-version.sh" "$VERSION")
log "Using OpenWrt release: ${VERSION}"

case "$TARGET" in
    rockchip)
        ARCH="aarch64_generic"
        ;;
    *)
        die "Unsupported target: ${TARGET}"
        ;;
esac

WORK_DIR="${ROOT_DIR}/build_${TARGET}_${SUBTARGET}_${PROFILE}"
OUTPUT_DIR="${ROOT_DIR}/artifact"
mkdir -p "$WORK_DIR" "$OUTPUT_DIR"

IB_NAME="openwrt-imagebuilder-${VERSION}-${TARGET}-${SUBTARGET}.Linux-x86_64"
IB_DIR="${WORK_DIR}/${IB_NAME}"

if [ ! -d "$IB_DIR" ]; then
    bash "${SCRIPT_DIR}/download-imagebuilder.sh" "$TARGET" "$SUBTARGET" "$VERSION"
    IB_ARCHIVE="${IB_CACHE_DIR:-${ROOT_DIR}/.cache/imagebuilder}/${IB_NAME}.tar.zst"
    tar --zstd -xf "$IB_ARCHIVE" -C "$WORK_DIR"
fi

patch_imagebuilder_abi_suffix() {
    local makefile="${IB_DIR}/Makefile"
    local old="awk -F= '{print \$\$2; exit}'"
    local new="awk -F= '{split(\$\$2,a,\" \"); print a[1]; exit}'"

    if grep -qF -- "$old" "$makefile"; then
        sed -i "s|$old|$new|" "$makefile"
        log "Patched ImageBuilder Makefile to strip extra apk tags from ABI suffixes"
    fi
}

patch_imagebuilder_abi_suffix

# Trust anchor for the third-party APK feed is vendored in this repo (keys/), not fetched live on each build.
LOCAL_KEY="${ROOT_DIR}/keys/custom-feed.rsa.pub"
[ -s "$LOCAL_KEY" ] || die "Vendored feed signing key missing: ${LOCAL_KEY}"
mkdir -p "${IB_DIR}/keys"
cp -f "$LOCAL_KEY" "${IB_DIR}/keys/custom-feed.rsa.pub"

FEED_URL="https://qiusimons.github.io/OpenWrt-Add/${ARCH}/packages.adb"
if ! grep -qxF "$FEED_URL" "${IB_DIR}/repositories"; then
    sed -i "1i ${FEED_URL}" "${IB_DIR}/repositories"
fi

OVERLAY_DIR="${WORK_DIR}/overlay"
rm -rf "$OVERLAY_DIR"
mkdir -p "$OVERLAY_DIR"

if [ -d "${ROOT_DIR}/files" ]; then
    cp -af "${ROOT_DIR}/files/." "$OVERLAY_DIR/"
fi

# Pin helper script to a reviewed commit instead of tracking a moving master branch.
CLEAN_OVERLAY_REF="${CLEAN_OVERLAY_REF:-7ae3c6b928d8ba6cacd60a5a5f581013bd0662a2}"
mkdir -p "${OVERLAY_DIR}/usr/bin"
FUCK_URL="https://raw.githubusercontent.com/QiuSimons/OpenWrt-Add/${CLEAN_OVERLAY_REF}/core/tools/clean-overlay.sh"
log "Fetching fuck utility (pinned ${CLEAN_OVERLAY_REF}): ${FUCK_URL}"
curl -fsSL --retry 3 --retry-delay 2 "$FUCK_URL" -o "${OVERLAY_DIR}/usr/bin/fuck" || die "Failed to download clean-overlay.sh"
chmod +x "${OVERLAY_DIR}/usr/bin/fuck"

mkdir -p "${OVERLAY_DIR}/etc/apk/keys"
cp -f "$LOCAL_KEY" "${OVERLAY_DIR}/etc/apk/keys/custom-feed.rsa.pub"

mkdir -p "${OVERLAY_DIR}/etc/apk/repositories.d"
echo "https://qiusimons.github.io/OpenWrt-Add/${ARCH}/packages.adb" > "${OVERLAY_DIR}/etc/apk/repositories.d/customfeeds.list"

if [ "$TARGET" = "rockchip" ]; then
    mkdir -p "${OVERLAY_DIR}/etc/apk"
    echo "aarch64_generic" >> "${OVERLAY_DIR}/etc/apk/arch"
fi

load_packages() {
    local file="$1"
    [ -f "$file" ] || die "Package profile not found: $file"
    grep -v '^[[:space:]]*#' "$file" | grep -v '^[[:space:]]*$' | tr '\n' ' '
}

PACKAGES="$(load_packages "${ROOT_DIR}/profiles/packages.common") $(load_packages "${ROOT_DIR}/profiles/${PACKAGES_PROFILE}")"
BUILD_LOG="${WORK_DIR}/build.log"
SKIPPED_PACKAGES=""
# Packages that MUST never be silently dropped from the firmware.
# Override/extend via environment variable REQUIRED_PACKAGES.
REQUIRED_PACKAGES="${REQUIRED_PACKAGES:-luci-app-nikki mihomo-meta dnsmasq-full}"
ROOTFS_PARTSIZE="${ROOTFS_PARTSIZE:-1024}"
MAX_SKIP_ROUNDS=5

is_required_pkg() {
    local name="$1" req
    for req in $REQUIRED_PACKAGES; do
        [ "$name" = "$req" ] && return 0
    done
    return 1
}

build_firmware() {
    local packages="$1"
    make -C "$IB_DIR" image \
        PROFILE="$PROFILE" \
        PACKAGES="$packages" \
        FILES="$OVERLAY_DIR" \
        ROOTFS_PARTSIZE="$ROOTFS_PARTSIZE" 2>&1 | tee "$BUILD_LOG"
}

missing_packages_from_log() {
    local log_file="$1"
    # apk (OpenWrt 25.x): "<pkg> (no such package):"
    sed -nE 's/^[[:space:]]*([^ ]+) \(no such package\):[[:space:]]*$/\1/p' "$log_file"
    # opkg (OpenWrt 24.x and older): "opkg_install_cmd: Cannot install package <pkg>."
    sed -nE 's/.*opkg_install_cmd: Cannot install package ([^ ]+)\.$/\1/p' "$log_file"
}

log "Assembling firmware for ${PROFILE} (${VERSION})..."
skip_round=0
while :; do
    if build_firmware "$PACKAGES"; then
        break
    fi

    missing="$(missing_packages_from_log "$BUILD_LOG" | sort -u)"
    kept=""
    skipped=""
    removed_any=0
    for pkg in $PACKAGES; do
        bare="${pkg#-}"
        if printf '%s\n' "$missing" | grep -qxF -- "$bare" || printf '%s\n' "$missing" | grep -qxF -- "$pkg"; then
            removed_any=1
            # Negative entries (-pkg) are exclusions: if the feed no longer ships that package,
            # simply drop the exclusion entry and retry, do not count it as missing from firmware.
            case "$pkg" in
                -*) log "Exclusion entry -${bare} is absent from repositories; removing the redundant exclusion." ;;
                *) skipped="${skipped}${skipped:+ }${bare}" ;;
            esac
        else
            kept="${kept}${kept:+ }${pkg}"
        fi
    done

    if [ "$removed_any" -eq 0 ]; then
        die "Firmware build failed (unavailable package in log is not in PACKAGES, likely a missing dependency). See ${BUILD_LOG}"
    fi

    if [ -n "$skipped" ]; then
        required_missing=""
        for pkg in $skipped; do
            if is_required_pkg "$pkg"; then
                required_missing="${required_missing}${required_missing:+ }${pkg}"
            fi
        done
        if [ -n "$required_missing" ]; then
            die "REQUIRED package(s) missing from repositories, refusing to build a broken image: ${required_missing}. See ${BUILD_LOG}"
        fi
    fi

    skip_round=$((skip_round + 1))
    if [ "$skip_round" -gt "$MAX_SKIP_ROUNDS" ]; then
        die "Too many unavailable packages; last skipped: ${skipped:-none}. See ${BUILD_LOG}"
    fi

    if [ -n "$skipped" ]; then
        log "WARNING: Optional package(s) not available in repositories, skipping: ${skipped}"
        SKIPPED_PACKAGES="${SKIPPED_PACKAGES}${SKIPPED_PACKAGES:+ }${skipped}"
    fi
    PACKAGES="$kept"
done

if [ -n "$SKIPPED_PACKAGES" ]; then
    log "WARNING: Firmware built without unavailable optional package(s): ${SKIPPED_PACKAGES}"
    echo "::warning::Firmware built without unavailable optional packages: ${SKIPPED_PACKAGES}"
    printf '%s\n' $SKIPPED_PACKAGES | sort -u > "${OUTPUT_DIR}/skipped-packages.txt"
else
    printf '无\n' > "${OUTPUT_DIR}/skipped-packages.txt"
fi

IB_BIN_DIR="${IB_DIR}/bin/targets/${TARGET}/${SUBTARGET}"
[ -d "$IB_BIN_DIR" ] || die "Output directory not found: $IB_BIN_DIR"

# Post-build verification against the actual installed-package manifest produced by ImageBuilder.
MANIFEST_FILE="$(ls "$IB_BIN_DIR"/*${PROFILE}*.manifest 2>/dev/null | head -n 1 || true)"
if [ -z "$MANIFEST_FILE" ]; then
    MANIFEST_FILE="$(ls "$IB_BIN_DIR"/*.manifest 2>/dev/null | head -n 1 || true)"
fi
if [ -n "$MANIFEST_FILE" ] && [ -f "$MANIFEST_FILE" ]; then
    log "Verifying package manifest: ${MANIFEST_FILE}"
    manifest_pkgs=$(awk '{print $1}' "$MANIFEST_FILE")
    for req in $REQUIRED_PACKAGES; do
        if ! printf '%s\n' "$manifest_pkgs" | grep -qxF "$req"; then
            die "Post-build check failed: required package '$req' is NOT in the built image manifest! See ${MANIFEST_FILE}"
        fi
    done
    if printf '%s\n' "$manifest_pkgs" | grep -qxF "mihomo-alpha"; then
        die "Post-build check failed: mihomo-alpha was pulled into the image despite -mihomo-alpha exclusion!"
    fi
    log "Manifest check passed (required packages present, mihomo-alpha excluded)."
else
    log "WARNING: No .manifest file found in ${IB_BIN_DIR}, skipping manifest verification."
    echo "::warning::No manifest file found to verify required packages."
fi

DATE_STR="${BUILD_DATE:-$(date -u +%Y-%m-%d)}"
PLATFORM_LABEL=$(echo "$PROFILE" | sed 's/^friendlyarm_nanopi-/nanopi-/')

MATCH_PATTERN="*sysupgrade.img.gz"

# Clean stale images from previous runs so sha256sums.txt only covers this build.
rm -f "${OUTPUT_DIR}"/YAOF-*.img.gz "${OUTPUT_DIR}/sha256sums.txt"

found_images=0
while IFS= read -r img; do
    fname=$(basename "$img")
    clean_suffix=$(echo "$fname" | sed -E "s/^openwrt-.*-${TARGET}-${SUBTARGET}-${PROFILE}-//")
    out_name="YAOF-${PLATFORM_LABEL}-${VERSION}-${DATE_STR}-${clean_suffix}"
    cp -f "$img" "${OUTPUT_DIR}/${out_name}"
    log "Saved: ${out_name}"
    found_images=$((found_images + 1))
done < <(find "$IB_BIN_DIR" -type f -name "$MATCH_PATTERN")

[ "$found_images" -gt 0 ] || die "No sysupgrade images produced in ${IB_BIN_DIR}"

(cd "$OUTPUT_DIR" && sha256sum ./*.img.gz > sha256sums.txt)
log "Generated checksums: ${OUTPUT_DIR}/sha256sums.txt"
log "Build completed successfully for ${PROFILE}."
