#!/bin/bash
# setup.sh — Clone and cache Yocto layer dependencies via Conan.
# Layers land in ~/.yocto/deps/<version>/ — never inside the project.
# Usage: ./setup.sh [--version <branch>]   (default: scarthgap)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

YOCTO_VERSION=""   # empty = use default from conanfile.py

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Clone and cache Yocto layer dependencies via Conan."
    echo "  Layers are stored in ~/.yocto/deps/<version>/ — never inside the project."
    echo "  Safe to re-run; already-cloned layers are skipped."
    echo ""
    echo "Options:"
    echo "  --version <branch>   Yocto branch to clone  (default: scarthgap)"
    echo "  -h, --help           Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./setup.sh"
    echo "  ./setup.sh --version scarthgap"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)  YOCTO_VERSION="$2"; shift 2 ;;
        -h|--help)  show_help; exit 0 ;;
        *) log_error "Unknown argument: $1"; show_help; exit 1 ;;
    esac
done

echo ""
log_info "Checking dependencies..."
check_deps git || exit 1
check_conan_version || exit 1

echo ""
log_info "Setting up Yocto layer dependencies..."

# Ensure a default Conan profile exists
if ! conan profile show > /dev/null 2>&1; then
    log_info "No Conan profile found — detecting defaults..."
    conan profile detect
fi

# Patch YOCTO_VERSION in conanfile.py if --version was supplied
if [ -n "$YOCTO_VERSION" ]; then
    log_info "Overriding YOCTO_VERSION → ${YOCTO_VERSION}"
    sed -i "s/YOCTO_VERSION = \"[^\"]*\"/YOCTO_VERSION = \"${YOCTO_VERSION}\"/" \
        "${SCRIPT_DIR}/conanfile.py"
fi

echo ""
log_info "Running conan install (clones missing layers, generates .conan/yocto-env.sh)..."
conan install "${SCRIPT_DIR}" --build=missing

echo ""
log_ok "Setup complete. Run ./build.sh to build."
