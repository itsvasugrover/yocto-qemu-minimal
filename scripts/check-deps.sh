#!/bin/bash
# check-deps.sh — Shared helper: colored logging and dependency checker.
# Source this file from other scripts; do not execute it directly.
#
#   From root-level scripts: source "${SCRIPT_DIR}/scripts/check-deps.sh"

# Color codes (disabled automatically when not writing to a terminal)
if [ -t 1 ]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    CYAN='\033[0;36m'
    NC='\033[0m'
else
    RED='' GREEN='' YELLOW='' CYAN='' NC=''
fi

log_info()  { echo -e "${CYAN}[INFO]${NC}  $*"; }
log_ok()    { echo -e "${GREEN}[ OK ]${NC}  $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
log_error() { echo -e "${RED}[ERR ]${NC}  $*" >&2; }

# check_deps <tool> [tool ...]
# Prints a status line for each tool. Returns 1 if any are missing.
check_deps() {
    local missing=0
    for tool in "$@"; do
        if command -v "$tool" > /dev/null 2>&1; then
            log_ok  "${tool} — $(command -v "$tool")"
        else
            log_error "Missing: ${tool}"
            missing=$((missing + 1))
        fi
    done
    if [ "$missing" -ne 0 ]; then
        log_error "$missing required tool(s) not found. Install them and retry."
        return 1
    fi
    return 0
}

# check_conan_version
# Verifies Conan 2.x is installed and active.
check_conan_version() {
    if ! command -v conan > /dev/null 2>&1; then
        log_error "conan not found.  Install with: pip install conan"
        return 1
    fi
    local ver
    ver=$(conan --version 2>/dev/null | grep -oP '\d+\.\d+\.\d+' | head -1)
    local major
    major=$(echo "$ver" | cut -d. -f1)
    if [ "${major}" -lt 2 ]; then
        log_error "Conan 2.x required, found: ${ver}"
        return 1
    fi
    log_ok "conan ${ver} — $(command -v conan)"
    return 0
}
