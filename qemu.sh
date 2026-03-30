#!/bin/bash
# qemu.sh — Boot a built Yocto image in QEMU.
# Usage: ./qemu.sh [--arch <arch>] [--serial-log FILE] [--smoke-test]
#
#   --arch         qemux86-64 | qemuarm | qemuarm64  (default: qemux86-64)
#   --serial-log   Write serial output to FILE instead of stdio
#   --smoke-test   Boot, wait for login prompt, exit 0/1 — for CI use

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/check-deps.sh
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/scripts/check-deps.sh"

ARCH="qemux86-64"
SERIAL_LOG=""
SMOKE_TEST=0

show_help() {
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "  Boot a built Yocto image in QEMU."
    echo ""
    echo "Options:"
    echo "  --arch <arch>        Target architecture       (default: qemux86-64)"
    echo "                       Supported: qemux86-64 | qemuarm | qemuarm64"
    echo "  --serial-log <file>  Write serial output to FILE (non-interactive)"
    echo "  --smoke-test         Boot, wait for login prompt, exit 0/1 — for CI"
    echo "                       Env: SMOKE_TEST_TIMEOUT_MINUTES (default: 10)"
    echo "  -h, --help           Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./qemu.sh"
    echo "  ./qemu.sh --arch qemuarm"
    echo "  ./qemu.sh --serial-log /tmp/boot.log"
    echo "  ./qemu.sh --smoke-test"
    echo ""
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)
            ARCH="$2"; shift 2 ;;
        --serial-log)
            if [[ $# -lt 2 || "$2" == --* ]]; then
                log_error "--serial-log requires a FILE argument"
                show_help; exit 1
            fi
            SERIAL_LOG="$2"; shift 2 ;;
        --smoke-test)
            SMOKE_TEST=1; shift ;;
        -h|--help)
            show_help; exit 0 ;;
        *)
            log_error "Unknown argument: $1"
            show_help; exit 1 ;;
    esac
done

PROJECT_NAME="$(basename "${SCRIPT_DIR}")"
BUILD_DIR="${HOME}/.yocto/builds/${PROJECT_NAME}/${ARCH}"
CONAN_ENV="${SCRIPT_DIR}/.conan/yocto-env.sh"

echo ""

if [ ! -f "${CONAN_ENV}" ]; then
    log_error "${CONAN_ENV} not found. Run ./setup.sh first."
    exit 1
fi
# shellcheck source=/dev/null
source "${CONAN_ENV}"

if [ ! -d "${BUILD_DIR}" ]; then
    log_error "Build directory not found: ${BUILD_DIR}"
    log_info  "Run: ./build.sh --arch ${ARCH}"
    exit 1
fi

log_info "Architecture : ${ARCH}"
log_info "Build dir    : ${BUILD_DIR}"

# ── Smoke test (CI) ───────────────────────────────────────────────────────── #
# Runs BEFORE sourcing oe-init-build-env: that script calls exit() internally
# in some code paths and would terminate this script before we get here.
# Smoke test invokes qemu-system-* directly so it never needs runqemu or the
# Yocto shell environment — just the deploy artifacts and a system QEMU binary.
if [ "${SMOKE_TEST}" -eq 1 ]; then
    DEPLOY_DIR="${BUILD_DIR}/tmp/deploy/images/${ARCH}"

    # Resolve architecture-specific QEMU binary and boot parameters
    case "${ARCH}" in
        qemux86-64)
            QEMU_BIN="qemu-system-x86_64"
            QEMU_MACHINE="-machine q35 -cpu qemu64"
            KERNEL_PATTERN="bzImage"
            ROOTFS_PATTERN="*.rootfs.ext4"
            KERNEL_APPEND="root=/dev/vda rw console=ttyS0 quiet"
            DRIVE_IF="virtio"
            ;;
        qemuarm)
            QEMU_BIN="qemu-system-arm"
            QEMU_MACHINE="-machine virt -cpu cortex-a15"
            KERNEL_PATTERN="zImage"
            ROOTFS_PATTERN="*.rootfs.ext4"
            KERNEL_APPEND="root=/dev/vda rw console=ttyAMA0 quiet"
            DRIVE_IF="virtio"
            ;;
        qemuarm64)
            QEMU_BIN="qemu-system-aarch64"
            QEMU_MACHINE="-machine virt -cpu cortex-a57"
            KERNEL_PATTERN="Image"
            ROOTFS_PATTERN="*.rootfs.ext4"
            KERNEL_APPEND="root=/dev/vda rw console=ttyAMA0 quiet"
            DRIVE_IF="virtio"
            ;;
        *)
            log_error "Smoke test not supported for arch: ${ARCH}"
            exit 1 ;;
    esac

    # Locate system QEMU binary
    QEMU_SYS=$(command -v "${QEMU_BIN}" 2>/dev/null || true)
    if [ -z "${QEMU_SYS}" ]; then
        log_error "${QEMU_BIN} not found in PATH. Install qemu-system-* and retry."
        exit 1
    fi

    if [ ! -d "${DEPLOY_DIR}" ]; then
        log_error "Deploy directory not found: ${DEPLOY_DIR}"
        log_info  "Run: ./build.sh --arch ${ARCH}"
        exit 1
    fi

    # Locate kernel image (-print -quit avoids SIGPIPE with pipefail)
    KERNEL=$(find "${DEPLOY_DIR}" -name "${KERNEL_PATTERN}" -print -quit 2>/dev/null)
    if [ -z "${KERNEL}" ]; then
        log_error "Kernel (${KERNEL_PATTERN}) not found in ${DEPLOY_DIR}"
        exit 1
    fi

    # Locate rootfs (prefer timestamped file over symlink; || true guards pipefail)
    ROOTFS=$(find "${DEPLOY_DIR}" -name "${ROOTFS_PATTERN}" 2>/dev/null | sort | tail -1 || true)
    if [ -z "${ROOTFS}" ]; then
        log_error "Rootfs (${ROOTFS_PATTERN}) not found in ${DEPLOY_DIR}"
        exit 1
    fi

    SMOKE_LOG=$(mktemp /tmp/qemu-smoke-XXXXX.log)
    TIMEOUT_MINS="${SMOKE_TEST_TIMEOUT_MINUTES:-10}"
    POLLS=$(( TIMEOUT_MINS * 4 ))   # poll every 15 s

    log_info "Smoke test    : enabled (timeout: ${TIMEOUT_MINS} min)"
    log_info "QEMU binary   : ${QEMU_SYS}"
    log_info "Kernel        : ${KERNEL}"
    log_info "Rootfs        : ${ROOTFS}"
    log_info "Serial log    : ${SMOKE_LOG}"
    echo ""
    log_info "Launching QEMU for ${ARCH} (software emulation, TCG)..."
    echo ""

    # shellcheck disable=SC2086
    "${QEMU_SYS}" \
        ${QEMU_MACHINE} \
        -m 256 \
        -accel tcg \
        -nographic \
        -no-reboot \
        -kernel "${KERNEL}" \
        -drive "file=${ROOTFS},if=${DRIVE_IF},format=raw" \
        -append "${KERNEL_APPEND}" \
        > "${SMOKE_LOG}" 2>&1 &
    QEMU_PID=$!

    BOOTED=0
    for i in $(seq 1 "${POLLS}"); do
        sleep 15
        log_info "Waiting for boot... (${i}/${POLLS})"
        if grep -q "login:" "${SMOKE_LOG}" 2>/dev/null; then
            BOOTED=1
            break
        fi
        if ! kill -0 "${QEMU_PID}" 2>/dev/null; then
            log_warn "QEMU exited unexpectedly."
            break
        fi
    done

    kill "${QEMU_PID}" 2>/dev/null || true
    wait "${QEMU_PID}" 2>/dev/null || true

    echo ""
    log_info "--- Serial output ---"
    cat "${SMOKE_LOG}"
    log_info "---------------------"
    echo ""

    if [ "${BOOTED}" -eq 0 ]; then
        log_error "Smoke test FAILED: login prompt not detected within ${TIMEOUT_MINS} min."
        exit 1
    fi
    log_ok "Smoke test PASSED: login prompt detected."
    exit 0
fi

# ── Interactive / serial-log mode ─────────────────────────────────────────── #
echo ""
log_info "Sourcing Yocto environment..."
set +u
# shellcheck source=/dev/null
source "${POKY_DIR}/oe-init-build-env" "${BUILD_DIR}" > /dev/null
set -u

if [ -n "${SERIAL_LOG}" ]; then
    log_info "Serial log   : ${SERIAL_LOG} (non-interactive)"
else
    log_info "Serial       : stdio (interactive / nographic)"
fi

echo ""
log_info "Launching QEMU for ${ARCH}..."
echo ""

if [ -n "${SERIAL_LOG}" ]; then
    runqemu "${ARCH}" nographic slirp serialstdio "qemuparams=-serial file:${SERIAL_LOG}"
else
    runqemu "${ARCH}" nographic slirp
fi

echo ""
log_ok "QEMU exited."
