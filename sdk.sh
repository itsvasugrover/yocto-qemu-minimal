#!/bin/bash
# sdk.sh — Generate and/or install a Yocto SDK for a target architecture.
# Usage: ./sdk.sh [--arch <arch>] [--install] [--install-dir <dir>]
#
#   --arch        qemux86-64 | qemuarm | qemuarm64  (default: qemux86-64)
#   --install     Install the generated SDK after building
#   --install-dir Target install prefix               (default: ~/.yocto/sdks/)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

ARCH="qemux86-64"
DO_INSTALL=0
INSTALL_DIR=""   # resolved from installer filename unless overridden by --install-dir

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Generate (and optionally install) a Yocto SDK for a target architecture."
    echo ""
    echo "Options:"
    echo "  --arch <arch>          Target architecture          (default: qemux86-64)"
    echo "                         Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  --install              Install the SDK after generating it"
    echo "  --install-dir <dir>    SDK install prefix"
    echo "                         (default: ~/.yocto/sdks/<arch>/<version>)"
    echo "  -h, --help             Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./sdk.sh"
    echo "  ./sdk.sh --arch qemuarm --install"
    echo "  ./sdk.sh --install --install-dir ~/my-sdk"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)        ARCH="$2";        shift 2 ;;
        --install-dir) INSTALL_DIR="$2"; shift 2 ;;
        --install)     DO_INSTALL=1;     shift   ;;
        -h|--help)     show_help;        exit 0  ;;
        *) log_error "Unknown argument: $1"
           show_help; exit 1 ;;
    esac
done

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_DIR="${HOME}/.yocto/builds/${PROJECT_NAME}/${ARCH}"
SDK_DEPLOY_DIR="${BUILD_DIR}/tmp/deploy/sdk"
CONAN_ENV="${SCRIPT_DIR}/.conan/yocto-env.sh"

echo ""
log_info "Checking dependencies..."
check_conan_version || exit 1

echo ""
log_info "SDK configuration"
log_info "  Arch        : ${ARCH}"
log_info "  Build dir   : ${BUILD_DIR}"
[ "$DO_INSTALL" -eq 1 ] && [ -n "${INSTALL_DIR}" ] && log_info "  Install dir : ${INSTALL_DIR}"
[ "$DO_INSTALL" -eq 1 ] && [ -z "${INSTALL_DIR}" ] && log_info "  Install dir : ~/.yocto/sdks/${ARCH}/<version> (resolved from installer)"

if [ ! -f "${CONAN_ENV}" ]; then
    log_error "${CONAN_ENV} not found. Run ./setup.sh first."
    exit 1
fi
# shellcheck source=/dev/null
source "${CONAN_ENV}"

if [ ! -d "${BUILD_DIR}" ]; then
    log_error "Build directory not found: ${BUILD_DIR}"
    log_info  "Run ./build.sh --arch ${ARCH} first."
    exit 1
fi

echo ""
log_info "Sourcing Yocto environment..."
set +u
# shellcheck source=/dev/null
source "${POKY_DIR}/oe-init-build-env" "${BUILD_DIR}"
set -u

echo ""
log_info "Starting SDK generation (bitbake populate_sdk)..."
echo ""
START_TS=$(date +%s)

bitbake -c populate_sdk minimal-can-image

END_TS=$(date +%s)
ELAPSED=$(( END_TS - START_TS ))

echo ""
log_ok "SDK generated in ${ELAPSED}s — output: ${SDK_DEPLOY_DIR}/"
log_info "Run ./out.sh --arch ${ARCH} --type sdk to browse SDK artifacts."

# ── Install ───────────────────────────────────────────────────────────────── #
if [ "$DO_INSTALL" -eq 0 ]; then
    exit 0
fi

echo ""
log_info "Locating SDK installer in ${SDK_DEPLOY_DIR}..."
INSTALLER=$(find "${SDK_DEPLOY_DIR}" -maxdepth 1 -name "*.sh" | sort | tail -1)

if [ -z "${INSTALLER}" ]; then
    log_error "No SDK installer (.sh) found in ${SDK_DEPLOY_DIR}"
    exit 1
fi

# Extract version from installer filename: ...-toolchain-5.0.16.sh → 5.0.16
SDK_VERSION=$(basename "${INSTALLER}" | grep -oP '(?<=toolchain-)[^.]+\.[^.]+\.[^.]+(?=\.sh)')

# Default install dir: ~/.yocto/sdks/<arch>/<version>
if [ -z "${INSTALL_DIR}" ]; then
    INSTALL_DIR="${HOME}/.yocto/sdks/${ARCH}/${SDK_VERSION}"
fi

log_ok "Installer : $(basename "${INSTALLER}")"
log_info "Version   : ${SDK_VERSION}"
log_info "Install → ${INSTALL_DIR}"

# LD_LIBRARY_PATH breaks the SDK relocator — unset for this subprocess only
echo ""
log_warn "Unsetting LD_LIBRARY_PATH for the SDK installer (Yocto requirement)."
mkdir -p "${INSTALL_DIR}"

INSTALL_START=$(date +%s)
env -u LD_LIBRARY_PATH bash "${INSTALLER}" -y -d "${INSTALL_DIR}"
INSTALL_END=$(date +%s)

echo ""
log_ok "SDK installed in $(( INSTALL_END - INSTALL_START ))s → ${INSTALL_DIR}"
log_info "Activate with: source ${INSTALL_DIR}/environment-setup-*"
