FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    # Core utilities
    git \
    curl \
    ca-certificates \
    sudo \
    xz-utils \
    file \
    locales \
    # Yocto Scarthgap build dependencies
    gawk \
    wget \
    diffstat \
    unzip \
    texinfo \
    gcc \
    build-essential \
    chrpath \
    socat \
    cpio \
    libacl1 \
    # Python tooling (required by BitBake and Yocto)
    python3 \
    python3-pip \
    python3-pexpect \
    python3-git \
    python3-jinja2 \
    python3-subunit \
    # Compression tools used by Yocto fetchers
    zstd \
    liblz4-tool \
    lz4 \
    # Network tools
    iputils-ping \
    debianutils \
    # Conan dependency manager
    pipx \
    # Script linting (development)
    shellcheck \
    && locale-gen en_US.UTF-8 \
    && update-locale LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

# GitHub CLI
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        -o /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) \
        signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] \
        https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update && apt-get install -y gh \
    && rm -rf /var/lib/apt/lists/*

# Give the pre-existing 'ubuntu' user (UID 1000) passwordless sudo and
# add it to the kvm group so QEMU can use /dev/kvm when exposed.
RUN echo 'ubuntu ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/ubuntu \
    && chmod 0440 /etc/sudoers.d/ubuntu \
    && (getent group kvm || groupadd kvm) \
    && usermod -aG kvm ubuntu

USER ubuntu

# Install Conan 2.x via pipx — avoids PEP 668 externally-managed-environment error
RUN pipx install "conan>=2.0"
ENV PATH="/home/ubuntu/.local/bin:${PATH}"

# Pre-create .yocto structure; shadowed by the bind mount at runtime
RUN mkdir -p /home/ubuntu/.yocto/{deps,builds,cache/downloads,cache/sstate-cache,sdks,exports}

WORKDIR /workspace
