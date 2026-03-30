# Yocto QEMU Minimal

A minimal Yocto Linux image with CAN bus support, built for QEMU emulation across x86-64, ARM, and AArch64. Designed for embedded systems development and CI-friendly testing.

## Features

- Minimal image based on `core-image-minimal`
- CAN bus support — kernel modules (`vcan`, `can-raw`, `can-bcm`, `can-dev`) + `can-utils`
- SSH server (`dropbear`) with passwordless root for development access
- QEMU targets: `qemux86-64`, `qemuarm`, `qemuarm64`
- Conan-managed Yocto layer dependencies — `poky` and `meta-openembedded` cached outside the project in `~/.yocto/deps/`
- All build output written to `~/.yocto/builds/` — nothing generated inside the repo
- Shared sstate and download cache at `~/.yocto/cache/` for fast incremental rebuilds
- Dev container for VS Code with all Yocto dependencies pre-installed
- GitHub Actions CI: QEMU smoke test on every push + versioned release artifacts on tag push
- Local CI testing via `gh act`

## Architecture

```
~/.yocto/
├── deps/
│   └── scarthgap/
│       ├── poky/                        # Yocto reference distro (managed by Conan)
│       └── meta-openembedded/           # OpenEmbedded layer collection
├── builds/
│   └── yocto-qemu-minimal/
│       ├── qemux86-64/                  # Build tree per architecture
│       ├── qemuarm/
│       └── qemuarm64/
├── cache/
│   ├── downloads/                       # Source tarballs (shared across builds)
│   └── sstate-cache/                    # Compiled binary cache
├── sdks/
│   └── qemux86-64/5.0.16/              # Installed SDK per arch + version
└── exports/
    └── *.tar.gz                         # Versioned artifact archives
```

The project directory stays lean — only the custom layer, scripts, and configuration live here.

## Prerequisites

- Linux host (Ubuntu 22.04 or 24.04 recommended)
- Git
- Python 3.8+
- [Conan 2.x](https://docs.conan.io/2/) — `pipx install "conan>=2.0"`
- Yocto host dependencies:

```bash
sudo apt-get install -y \
  gawk wget git diffstat unzip texinfo gcc build-essential \
  chrpath socat cpio python3 python3-pip python3-pexpect \
  python3-git python3-jinja2 python3-subunit \
  xz-utils debianutils iputils-ping \
  zstd liblz4-tool lz4 file locales libacl1
```

- At least 100 GB free disk space (build tree + sstate cache)

> **Dev container alternative:** open the repo in VS Code with the Dev Containers extension — all dependencies are pre-installed automatically. See [Dev Container](#dev-container).

## Quick Start

```bash
git clone https://github.com/itsvasugrover/yocto-qemu-minimal.git
cd yocto-qemu-minimal

./setup.sh                   # fetch Yocto layers into ~/.yocto/deps/
./build.sh                   # build qemux86-64 image (~1–3 h first time, minutes after)
./qemu.sh                    # boot the image in QEMU
```

## Scripts

Every script accepts `-h` / `--help` for a full reference. Common pattern:

```
./script.sh --help
```

### `setup.sh` — Fetch Yocto layers

Clones `poky` and `meta-openembedded` into `~/.yocto/deps/<version>/` via Conan. Safe to re-run; already-cloned layers are skipped.

```bash
./setup.sh                          # use default branch (scarthgap)
./setup.sh --version scarthgap      # explicit branch
```

### `build.sh` — Build image

Initialises the Yocto environment, writes `bblayers.conf` with absolute layer paths, configures `local.conf`, and runs `bitbake minimal-can-image`.

```bash
./build.sh                          # default: qemux86-64
./build.sh --arch qemuarm
./build.sh --arch qemuarm64
```

### `source.sh` — Source build environment

Sources `oe-init-build-env` into your current shell for manual `bitbake` use. Must be **sourced**, not executed.

```bash
source ./source.sh                  # default: qemux86-64
source ./source.sh --arch qemuarm
```

### `qemu.sh` — Run image in QEMU

Boots the built image in QEMU with nographic mode and SLIRP networking.

```bash
./qemu.sh                                        # interactive stdio
./qemu.sh --arch qemuarm
./qemu.sh --serial-log /tmp/boot.log             # write serial to file
./qemu.sh --smoke-test                           # boot, detect login prompt, exit 0/1 (CI)
```

The `--smoke-test` mode invokes `qemu-system-*` directly (bypassing `runqemu`) so it works inside containers without `/dev/kvm` and without Yocto's native QEMU sysroot binary. It locates the kernel and rootfs from `tmp/deploy/images/<arch>/` and forces software emulation (`-accel tcg`). Timeout is controlled by `SMOKE_TEST_TIMEOUT_MINUTES` (default: 10).

### `sdk.sh` — Generate and install SDK

Generates a Yocto SDK installer, then optionally installs it. `LD_LIBRARY_PATH` is automatically unset for the installer to avoid the Yocto relocation error.

```bash
./sdk.sh                                         # generate only
./sdk.sh --arch qemuarm
./sdk.sh --install                               # generate + install
./sdk.sh --install --install-dir ~/my-sdk        # custom install path
```

Default install path: `~/.yocto/sdks/<arch>/<version>` (version parsed from the installer filename).

Activate the SDK:

```bash
source ~/.yocto/sdks/qemux86-64/5.0.16/environment-setup-*
```

### `out.sh` — Browse and export artifacts

Lists build artifacts from `tmp/deploy/` and optionally packages them into a versioned `tar.gz`.

```bash
./out.sh                                               # list images/ (default)
./out.sh --arch qemuarm --type sdk                     # browse SDK artifacts
./out.sh --type licenses                               # browse license manifest
./out.sh --export --version 1.0.0                      # export images as tar.gz
./out.sh --type sdk --export --version 1.0.0           # export SDK
./out.sh --export --version 1.0.0 --out-dir ~/release  # custom output directory
```

Supported types: `images` · `sdk` · `licenses` · `rpm` · `spdx`

Archives are named `<project>-<arch>-<type>-<version>.tar.gz` and land in `~/.yocto/exports/` by default.

### `clean.sh` — Remove build directories

Removes build trees from `~/.yocto/builds/`. Does not touch the layer cache or sstate.

```bash
./clean.sh                          # prompt to remove all architectures
./clean.sh --arch qemux86-64        # remove one architecture
./clean.sh --all --force            # remove all without prompt
```

## Dependency Management (Conan)

`conanfile.py` at the project root manages the Yocto layer lifecycle. It is not a C++ package — Conan is used here purely as a versioned dependency fetcher and path resolver.

On `conan install .` (called by `setup.sh`), it:

1. Clones `poky` and `meta-openembedded` at `YOCTO_VERSION` branch into `~/.yocto/deps/<version>/`
2. Writes `.conan/yocto-env.sh` exporting `POKY_DIR` and `META_OE_DIR`

All scripts source `.conan/yocto-env.sh` to resolve layer paths at runtime.

**To switch Yocto releases**, change `YOCTO_VERSION` in `conanfile.py` and re-run `./setup.sh`:

```python
YOCTO_VERSION = "styhead"   # was: scarthgap
```

Old builds remain intact under their versioned path.

## CAN Interface Setup

Once booted in QEMU, configure a virtual CAN interface:

```bash
modprobe vcan
ip link add dev vcan0 type vcan
ip link set up vcan0
```

Send and receive CAN frames:

```bash
candump vcan0 &
cansend vcan0 123#DEADBEEF
# output: vcan0  123  [4]  DE AD BE EF
```

## Dev Container

The `.devcontainer/` provides a reproducible Ubuntu 24.04 environment with all Yocto build dependencies, Conan 2.x, `gh` CLI, and ShellCheck pre-installed.

**Host `~/.yocto` is bind-mounted into the container** so layer downloads, sstate, and build output are shared between container and host — no re-downloading when you reopen the container.

Open in VS Code:

1. Install the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension
2. Open the repository folder
3. When prompted, click **Reopen in Container** (or run `Dev Containers: Reopen in Container` from the command palette)
4. Run `./setup.sh` once inside the container

The container user is `ubuntu` (UID 1000) with passwordless sudo and KVM group membership for hardware-accelerated QEMU when `/dev/kvm` is available.

## CI / GitHub Actions

### QEMU Smoke Test (`qemu-smoke-test.yml`)

Runs on every pull request to `develop` and `main`:

1. Installs Yocto dependencies and Conan
2. Restores `~/.yocto` sstate + layer cache (`actions/cache`)
3. Runs `./setup.sh` → `./build.sh` → `./qemu.sh --smoke-test`
4. Exports the images directory as a `tar.gz`
5. Uploads it as a workflow artifact (7-day retention)

On self-hosted runners the `~/.yocto` cache persists across runs on disk, making incremental builds near-instant.

### Release (`release.yml`)

Triggers on version tags (`v*.*.*`):

1. Same build + smoke test pipeline
2. Exports `images` and `licenses` with the tag version
3. Creates a GitHub release and attaches all `*.tar.gz` archives as release assets

```bash
git tag v1.0.0
git push origin v1.0.0
```

### Local CI Testing with `gh act`

Test workflows locally before pushing using [nektos/act](https://github.com/nektos/act) via the `gh` CLI extension:

```bash
gh extension install https://github.com/nektos/gh-act

# Basic run — platform mapping is read from .actrc automatically
gh act push -W .github/workflows/qemu-smoke-test.yml

# With local .yocto cache mounted (faster — reuses sstate and layer downloads)
gh act push -W .github/workflows/qemu-smoke-test.yml \
  --container-options "-v ${HOME}/.yocto:/root/.yocto"
```

`.actrc` at the project root pre-configures the platform mapping (`ubuntu-24.04 → ghcr.io/catthehacker/ubuntu:act-24.04`). Note: `act` does not support `#` comments in `.actrc` — every line is passed as a raw CLI token. The `--container-options` volume mount cannot go in `.actrc` because it requires shell expansion of `$HOME`; pass it on the command line when you want the local cache.

## Project Structure

```
yocto-qemu-minimal/
├── meta-minimal-can/               # Custom Yocto layer
│   ├── conf/layer.conf
│   ├── recipes-core/images/
│   │   └── minimal-can-image.bb   # Image recipe (extends core-image-minimal)
│   └── recipes-kernel/linux/
│       ├── linux-yocto_%.bbappend
│       └── linux-yocto/can-support.cfg   # Kernel CAN config fragment
├── scripts/
│   └── check-deps.sh              # Shared logging helpers (sourced by all scripts)
├── .devcontainer/
│   ├── Dockerfile                 # Ubuntu 24.04 + Yocto deps + Conan + gh CLI
│   └── devcontainer.json          # VS Code dev container config
├── .github/
│   ├── workflows/
│   │   ├── qemu-smoke-test.yml    # CI: build + QEMU boot check + artifact upload
│   │   └── release.yml            # Release: build + export + GitHub release assets
│   └── ISSUE_TEMPLATE/
├── conanfile.py                   # Yocto layer dependency manager
├── build.sh                       # Build image
├── clean.sh                       # Remove build directories
├── out.sh                         # Browse / export deploy artifacts
├── qemu.sh                        # Run image in QEMU (interactive or smoke test)
├── sdk.sh                         # Generate and install SDK
├── setup.sh                       # Fetch Yocto layers via Conan
├── source.sh                      # Source Yocto env into current shell
├── .actrc                         # gh act defaults (platform + .yocto bind mount)
├── yocto.code-workspace           # VS Code workspace settings
└── .gitignore
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for branch strategy, commit signing requirements, and pull request guidelines.

## License

MIT — see [LICENSE](LICENSE).
