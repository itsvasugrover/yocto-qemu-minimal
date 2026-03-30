#!/bin/bash
# clean.sh — Remove external build directories.
# Usage: ./clean.sh [--arch <arch>] [--all] [--force]
#        Default (no flags): prompts to remove all architectures.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_ROOT="${HOME}/.yocto/builds/${PROJECT_NAME}"

ARCH=""
CLEAN_ALL=0
FORCE=0

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Remove external build directories from ~/.yocto/builds/<project>/."
    echo "  Default (no flags): prompts to remove all architectures."
    echo ""
    echo "Options:"
    echo "  --arch <arch>   Remove build dir for a specific architecture"
    echo "                  Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  --all           Remove build dirs for all architectures"
    echo "  --force         Skip confirmation prompt"
    echo "  -h, --help      Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./clean.sh                          # prompt to remove all"
    echo "  ./clean.sh --arch qemux86-64        # remove one arch"
    echo "  ./clean.sh --all --force            # remove all without prompt"
    echo ""
}

if [ $# -eq 0 ]; then
    CLEAN_ALL=1
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)    ARCH="$2"; shift 2 ;;
        --all)     CLEAN_ALL=1 ;;
        --force)   FORCE=1 ;;
        -h|--help) show_help; exit 0 ;;
        *)
            log_error "Unknown argument: $1"
            show_help
            exit 1
            ;;
    esac
done

if [ -n "$ARCH" ] && [ "$CLEAN_ALL" -eq 1 ]; then
    log_error "--arch and --all are mutually exclusive."
    exit 1
fi

if [ -n "$ARCH" ]; then
    TARGET="${BUILD_ROOT}/${ARCH}"
else
    TARGET="${BUILD_ROOT}"
fi

echo ""
log_warn "Will delete: ${TARGET}"

if [ "$FORCE" -eq 0 ]; then
    read -rp "  Continue? [y/N] " ans
    if [[ "${ans,,}" != "y" ]]; then
        log_info "Aborted."
        exit 0
    fi
fi

if [ -e "${TARGET}" ]; then
    rm -rf "${TARGET}"
    log_ok "Removed: ${TARGET}"
else
    log_info "Already clean: ${TARGET}"
fi

echo ""
log_ok "Clean complete."
