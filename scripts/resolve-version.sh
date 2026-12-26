#!/usr/bin/env bash
# Resolve an OpenWrt version input (exact version, series like 25.12, or latest) to an official release tag.
# Usage: resolve-version.sh [requested_version]
set -euo pipefail

req="${1:-25.12}"
default_major="25.12"
if [ -z "$req" ] || [ "$req" = "latest" ]; then
    req="$default_major"
fi

versions=$(curl -fsSL --retry 3 https://downloads.openwrt.org/releases/ 2>/dev/null | \
    grep -oE 'href="[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?/"' | \
    sed 's/href="//;s/\///;s/"//' | sort -V || true)

if [ -z "$versions" ]; then
    versions=$(git ls-remote --tags --refs https://github.com/openwrt/openwrt.git 2>/dev/null | awk -F'/' '{print $NF}' | sed 's/^v//' || true)
fi

# Exact version listed on official releases (or rc explicitly requested and present)
if printf '%s\n' "$versions" | grep -qx "$req"; then
    printf '%s\n' "$req"
    exit 0
fi

# Series prefix, e.g. 25.12 -> highest non-rc 25.12.x
escaped_req="${req//./\\.}"
matched=$(printf '%s\n' "$versions" | grep -E "^${escaped_req}\.[0-9]+" | grep -v 'rc' | sort -V | tail -n 1 || true)
if [ -z "$matched" ] && [ -n "$versions" ]; then
    matched=$(printf '%s\n' "$versions" | grep -E "^${escaped_req}" | grep -v 'rc' | sort -V | tail -n 1 || true)
fi

if [ -n "$matched" ]; then
    printf '%s\n' "$matched"
    exit 0
fi

# Fallback: only trust a strict x.y.z version if version list could not be fetched at all.
if [ -z "$versions" ] && printf '%s' "$req" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "WARNING: Could not fetch release index; using exact version $req unverified." >&2
    printf '%s\n' "$req"
    exit 0
fi

echo "ERROR: Unable to resolve OpenWrt version '$1' from official releases." >&2
exit 1
