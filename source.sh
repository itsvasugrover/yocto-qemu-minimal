#!/bin/bash
# source.sh — Source the Yocto build environment for manual bitbake use.
# Usage: source ./source.sh [--arch <arch>]   (default: qemux86-64)
# Must be sourced (not executed) so the environment persists in your shell.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

_ARCH="qemux86-64"

_show_help() {
    echo ""
    echo "Usage: source $0 [OPTIONS]"
    echo ""
    echo "  Source the Yocto build environment for manual bitbake use."
    echo "  Must be sourced (not executed) so the environment persists in your shell."
    echo ""
    echo "Options:"
    echo "  --arch <arch>   Target architecture  (default: qemux86-64)"
    echo "                  Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  -h, --help      Show this help message"
    echo ""
    echo "Examples:"
    echo "  source ./source.sh"
    echo "  source ./source.sh --arch qemuarm"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)    _ARCH="$2"; shift 2 ;;
        -h|--help) _show_help; return 0 ;;
        *)
            log_error "Unknown argument: $1"
            _show_help
            return 1
            ;;
    esac
done

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_DIR="${HOME}/.yocto/builds/${PROJECT_NAME}/${_ARCH}"
CONAN_ENV="${SCRIPT_DIR}/.conan/yocto-env.sh"

if [ ! -f "${CONAN_ENV}" ]; then
    log_error "${CONAN_ENV} not found. Run ./setup.sh first."
    return 1
fi
# shellcheck source=/dev/null
source "${CONAN_ENV}"

if [ ! -d "${BUILD_DIR}" ]; then
    log_error "Build directory not found: ${BUILD_DIR}"
    log_info  "Run ./build.sh --arch ${_ARCH} first."
    return 1
fi

log_info "Sourcing Yocto environment for: ${_ARCH}"
# shellcheck source=/dev/null
source "${POKY_DIR}/oe-init-build-env" "${BUILD_DIR}"

echo ""
log_ok "Environment ready — you can now run bitbake commands manually."

unset _ARCH
