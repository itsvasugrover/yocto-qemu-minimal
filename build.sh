#!/bin/bash
# build.sh — Configure and build a Yocto image for a target architecture.
# Build output: ~/.yocto/builds/<project>/<arch>/
# Usage: ./build.sh [--arch <arch>]   (default: qemux86-64)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

ARCH="qemux86-64"

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Configure and build a Yocto image for a target architecture."
    echo "  Build output lands in ~/.yocto/builds/<project>/<arch>/."
    echo ""
    echo "Options:"
    echo "  --arch <arch>   Target architecture  (default: qemux86-64)"
    echo "                  Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  -h, --help      Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./build.sh"
    echo "  ./build.sh --arch qemuarm64"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)    ARCH="$2"; shift 2 ;;
        -h|--help) show_help; exit 0 ;;
        *) log_error "Unknown argument: $1"; show_help; exit 1 ;;
    esac
done

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_DIR="${HOME}/.yocto/builds/${PROJECT_NAME}/${ARCH}"
CACHE_ROOT="${HOME}/.yocto/cache"
DL_DIR="${CACHE_ROOT}/downloads"
SSTATE_DIR="${CACHE_ROOT}/sstate-cache"
CONAN_ENV="${SCRIPT_DIR}/.conan/yocto-env.sh"

echo ""
log_info "Checking dependencies..."
check_conan_version || exit 1
check_deps git || exit 1

echo ""
log_info "Build configuration"
log_info "  Architecture : ${ARCH}"
log_info "  Build dir    : ${BUILD_DIR}"
log_info "  DL cache     : ${DL_DIR}"
log_info "  SState cache : ${SSTATE_DIR}"

# 1. Resolve Conan-managed layer paths
echo ""
log_info "[1/4] Resolving Yocto layer paths..."
if [ ! -f "${CONAN_ENV}" ]; then
    log_error "${CONAN_ENV} not found. Run ./setup.sh first."
    exit 1
fi
# shellcheck source=/dev/null
source "${CONAN_ENV}"
log_ok  "POKY_DIR    = ${POKY_DIR}"
log_ok  "META_OE_DIR = ${META_OE_DIR}"

# 2. Initialize Yocto environment (changes CWD to BUILD_DIR)
echo ""
log_info "[2/4] Initializing Yocto build environment..."
mkdir -p "${BUILD_DIR}"
set +u
# shellcheck source=/dev/null
source "${POKY_DIR}/oe-init-build-env" "${BUILD_DIR}"
set -u

# 3. Write bblayers.conf with absolute paths
# Done explicitly rather than via bitbake-layers to avoid chicken-and-egg:
# bitbake-layers reads bblayers.conf before it can modify it, so stale paths
# cause it to abort before any fix is applied.
echo ""
log_info "[3/4] Writing bblayers.conf..."
cat > conf/bblayers.conf << EOF
# POKY_BBLAYERS_CONF_VERSION is increased each time build/conf/bblayers.conf
# changes incompatibly
POKY_BBLAYERS_CONF_VERSION = "2"

BBPATH = "\${TOPDIR}"
BBFILES ?= ""

BBLAYERS ?= " \\
  ${POKY_DIR}/meta \\
  ${POKY_DIR}/meta-poky \\
  ${POKY_DIR}/meta-yocto-bsp \\
  ${META_OE_DIR}/meta-oe \\
  ${SCRIPT_DIR}/meta-minimal-can \\
"
EOF
log_ok "bblayers.conf written with correct absolute paths."

# 4. Configure local.conf
echo ""
log_info "[4/4] Configuring local.conf..."
CONF_FILE="conf/local.conf"

if ! grep -q "^MACHINE.*\"${ARCH}\"" "${CONF_FILE}"; then
    sed -i 's/^MACHINE.*=/# &/' "${CONF_FILE}"
    echo "MACHINE = \"${ARCH}\"" >> "${CONF_FILE}"
    log_ok "MACHINE set to ${ARCH}"
fi

if ! grep -q "ssh-server-dropbear" "${CONF_FILE}"; then
    echo 'EXTRA_IMAGE_FEATURES += "ssh-server-dropbear"' >> "${CONF_FILE}"
    log_ok "SSH server enabled"
fi

# BitBake refuses to run as root; suppress the sanity check in CI/container envs
if [ "$(id -u)" -eq 0 ]; then
    if ! grep -q "INHERIT:remove.*sanity" "${CONF_FILE}"; then
        echo 'INHERIT:remove = "sanity"' >> "${CONF_FILE}"
    fi
    log_warn "Running as root — BitBake sanity checks disabled."
fi

sed -i 's/^DL_DIR.*=/# &/' "${CONF_FILE}"
echo "DL_DIR ?= \"${DL_DIR}\"" >> "${CONF_FILE}"
log_ok "DL_DIR    → ${DL_DIR}"

sed -i 's/^SSTATE_DIR.*=/# &/' "${CONF_FILE}"
echo "SSTATE_DIR ?= \"${SSTATE_DIR}\"" >> "${CONF_FILE}"
log_ok "SSTATE_DIR → ${SSTATE_DIR}"

# Build
echo ""
log_info "Starting bitbake build for ${ARCH}..."
echo ""
START_TS=$(date +%s)

bitbake minimal-can-image

END_TS=$(date +%s)
ELAPSED=$(( END_TS - START_TS ))

echo ""
log_ok "Build SUCCESS in ${ELAPSED}s — output: ${BUILD_DIR}/tmp/deploy/images/${ARCH}/"
log_info "Run ./out.sh --arch ${ARCH} to browse build artifacts."
