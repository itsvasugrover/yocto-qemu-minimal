#!/bin/bash
# out.sh — Browse or export build artifacts from tmp/deploy/.
# Usage: ./out.sh [--arch <arch>] [--type <type>] [--export --version <ver>]
#
#   --arch     qemux86-64 | qemuarm | qemuarm64     (default: qemux86-64)
#   --type     images | sdk | licenses | rpm | spdx  (default: images)
#   --export   Pack the deploy directory into a versioned tar.gz archive
#   --version  Version tag for the export (required with --export)
#   --out-dir  Destination directory for the archive  (default: ~/.yocto/exports/)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

ARCH="qemux86-64"
TYPE="images"
DO_EXPORT=0
VERSION=""
OUT_DIR="${HOME}/.yocto/exports"

VALID_TYPES=("images" "sdk" "licenses" "rpm" "spdx")

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Browse or export build artifacts from tmp/deploy/."
    echo ""
    echo "Options:"
    echo "  --arch <arch>       Target architecture            (default: qemux86-64)"
    echo "                      Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  --type <type>       Artifact type                  (default: images)"
    echo "                      Supported: images | sdk | licenses | rpm | spdx"
    echo "  --export            Pack the deploy directory into a versioned tar.gz"
    echo "  --version <ver>     Version tag for the archive    (required with --export)"
    echo "  --out-dir <dir>     Archive destination            (default: ~/.yocto/exports/)"
    echo "  -h, --help          Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./out.sh"
    echo "  ./out.sh --arch qemuarm --type sdk"
    echo "  ./out.sh --export --version 1.0.0"
    echo "  ./out.sh --arch qemux86-64 --type licenses --export --version 1.2.3"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)    ARCH="$2";    shift 2 ;;
        --type)    TYPE="$2";    shift 2 ;;
        --version) VERSION="$2"; shift 2 ;;
        --out-dir) OUT_DIR="$2"; shift 2 ;;
        --export)  DO_EXPORT=1;  shift   ;;
        -h|--help) show_help;    exit 0  ;;
        *)
            log_error "Unknown argument: $1"
            show_help; exit 1 ;;
    esac
done

# Validate type
VALID=0
for t in "${VALID_TYPES[@]}"; do
    [ "$t" = "$TYPE" ] && VALID=1 && break
done
if [ "$VALID" -eq 0 ]; then
    log_error "Unknown type: ${TYPE}"
    log_info  "Valid types: ${VALID_TYPES[*]}"
    exit 1
fi

if [ "$DO_EXPORT" -eq 1 ] && [ -z "$VERSION" ]; then
    log_error "--export requires --version <ver>  e.g. --version 1.0.0"
    exit 1
fi

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_DIR="${HOME}/.yocto/builds/${PROJECT_NAME}/${ARCH}"

# Images are nested under the arch name; all other types are flat.
if [ "${TYPE}" = "images" ]; then
    DEPLOY_DIR="${BUILD_DIR}/tmp/deploy/images/${ARCH}"
else
    DEPLOY_DIR="${BUILD_DIR}/tmp/deploy/${TYPE}"
fi

echo ""
log_info "Project : ${PROJECT_NAME}"
log_info "Arch    : ${ARCH}"
log_info "Type    : ${TYPE}"
log_info "Path    : ${DEPLOY_DIR}"
echo ""

if [ ! -d "${BUILD_DIR}" ]; then
    log_error "Build directory not found: ${BUILD_DIR}"
    log_info  "Run ./build.sh --arch ${ARCH} first."
    exit 1
fi

if [ ! -d "${DEPLOY_DIR}" ]; then
    log_error "Deploy directory not found: ${DEPLOY_DIR}"
    case "$TYPE" in
        images)   log_info "Run ./build.sh --arch ${ARCH} to generate images." ;;
        sdk)      log_info "Run ./sdk.sh --arch ${ARCH} to generate the SDK." ;;
        licenses) log_info "Licenses are produced automatically during a full build." ;;
        rpm)      log_info "Enable RPM packaging in local.conf: PACKAGE_CLASSES = \"package_rpm\"" ;;
        spdx)     log_info "Enable SPDX in local.conf: INHERIT += \"create-spdx\"" ;;
    esac
    exit 1
fi

# List contents
FILE_COUNT=$(find "${DEPLOY_DIR}" -maxdepth 1 -type f | wc -l)
DIR_COUNT=$(find  "${DEPLOY_DIR}" -maxdepth 1 -mindepth 1 -type d | wc -l)
TOTAL_SIZE=$(du -sh "${DEPLOY_DIR}" 2>/dev/null | cut -f1)

log_ok "${FILE_COUNT} file(s), ${DIR_COUNT} subdirectory(ies) — total ${TOTAL_SIZE}"
echo ""
ls -lh --color=auto --group-directories-first "${DEPLOY_DIR}"
echo ""
log_info "Full path: ${DEPLOY_DIR}"

# ── Export ────────────────────────────────────────────────────────────────── #
if [ "$DO_EXPORT" -eq 0 ]; then
    exit 0
fi

SAFE_VERSION="${VERSION//\//-}"   # replace any '/' (e.g. branch names) with '-'
ARCHIVE_NAME="${PROJECT_NAME}-${ARCH}-${TYPE}-${SAFE_VERSION}.tar.gz"
ARCHIVE_PATH="${OUT_DIR}/${ARCHIVE_NAME}"

echo ""
log_info "Exporting → ${ARCHIVE_PATH}"

mkdir -p "${OUT_DIR}"

START_TS=$(date +%s)
tar -czf "${ARCHIVE_PATH}" -C "$(dirname "${DEPLOY_DIR}")" "$(basename "${DEPLOY_DIR}")"
END_TS=$(date +%s)

ARCHIVE_SIZE=$(du -sh "${ARCHIVE_PATH}" | cut -f1)

echo ""
log_ok "Export complete in $(( END_TS - START_TS ))s"
log_ok "  Archive : ${ARCHIVE_PATH}"
log_ok "  Size    : ${ARCHIVE_SIZE}"
