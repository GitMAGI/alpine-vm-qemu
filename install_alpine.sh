#!/data/data/com.termux/files/usr/bin/bash
#
# install_alpine.sh
# Installs and boots an Alpine Linux aarch64 VM in QEMU inside Termux.
# ARM64 host -> ARM64 guest (no cross-architecture emulation).
#
# What it does:
#   1. installs the required packages (QEMU aarch64, docker, ssh, ...)
#   2. downloads the Alpine aarch64 ISO and verifies its sha256
#   3. creates a 10 GB qcow2 virtual disk
#   4. sets up the shared folder between host and VM
#   5. boots the VM from the ISO for the guided installation
#
# Important: KVM is not available on Android, so the VM runs under TCG
# emulation. Staying on aarch64 (same architecture as the host) is still
# faster than emulating x86.

# --------------------------------------------------------------------------
# Parameters (editable)
# --------------------------------------------------------------------------
ALPINE_BRANCH="v3.20"
ALPINE_VER="3.20.3"
ARCH="aarch64"

RAM="2048M"                 # VM RAM. With highmem=off keep it <= 3G.
SMP="$(nproc)"              # vCPUs = phone's physical cores (do not exceed under TCG).
DISK_SIZE="10G"            # virtual disk size.

QCOW2_IMAGE="alpine.qcow2"
SHARED_FOLDER="$HOME/vm-shared"
DOCKER_HOST_ADD="$HOME/.profile"

ALPINE_ISO="alpine-${ARCH}"
ISO_URL="https://dl-cdn.alpinelinux.org/alpine/${ALPINE_BRANCH}/releases/${ARCH}/alpine-virt-${ALPINE_VER}-${ARCH}.iso"
ISO_SHA256_URL="${ISO_URL}.sha256"

# UEFI firmware: the aarch64 "virt" machine has no legacy BIOS, it boots only via UEFI.
EFI_CODE="$PREFIX/share/qemu/edk2-aarch64-code.fd"
EFI_VARS="$PWD/edk2-aarch64-vars.fd"   # persistent NVRAM (stores the boot entry)

# --------------------------------------------------------------------------
# Minimal colors
# --------------------------------------------------------------------------
G="\033[1;32m"; Y="\033[1;33m"; R="\033[1;31m"; N="\033[0m"
info()  { echo -e "${G}[*]${N} $1"; }
warn()  { echo -e "${Y}[!]${N} $1"; }
error() { echo -e "${R}[x]${N} $1"; }

# --------------------------------------------------------------------------
# 1. Connectivity check
# --------------------------------------------------------------------------
check_internet() {
    info "Checking internet connection..."
    if ! ping -c 2 dl-cdn.alpinelinux.org &>/dev/null; then
        error "No connection. Check your network and try again."
        exit 1
    fi
}

# --------------------------------------------------------------------------
# 2. Package installation
# --------------------------------------------------------------------------
install_packages() {
    info "Installing packages (may take a few minutes)..."
    apt install -y root-repo && apt update
    yes | apt install \
        docker \
        qemu-system-aarch64-headless \
        qemu-common \
        qemu-utils \
        wget curl openssh coreutils termux-api
}

# --------------------------------------------------------------------------
# 3. ISO download + sha256 verification
# --------------------------------------------------------------------------
download_iso() {
    if [ -f "${ALPINE_ISO}.iso" ]; then
        info "ISO already present, verifying integrity..."
    else
        info "Downloading Alpine ${ALPINE_VER} (${ARCH}) ISO..."
        curl --fail --retry 3 --location --output "${ALPINE_ISO}.iso" "$ISO_URL"
    fi

    info "Downloading and comparing sha256..."
    curl --fail --retry 3 --location --silent --output "${ALPINE_ISO}.iso.sha256" "$ISO_SHA256_URL"

    expected="$(awk '{print $1}' "${ALPINE_ISO}.iso.sha256")"
    actual="$(sha256sum "${ALPINE_ISO}.iso" | awk '{print $1}')"

    if [ "$expected" != "$actual" ]; then
        error "Invalid checksum: the ISO is corrupted. Delete it and re-run the script."
        exit 1
    fi
    info "Checksum OK."
}

# --------------------------------------------------------------------------
# 4. Disk, firmware and shared folder setup
# --------------------------------------------------------------------------
prepare_vm() {
    # Virtual disk (start clean on every install)
    [ -f "$QCOW2_IMAGE" ] && rm -f "$QCOW2_IMAGE"
    info "Creating virtual disk ${QCOW2_IMAGE} (${DISK_SIZE})..."
    qemu-img create -f qcow2 "$QCOW2_IMAGE" "$DISK_SIZE" >/dev/null

    # UEFI firmware
    if [ ! -f "$EFI_CODE" ]; then
        error "UEFI firmware not found: $EFI_CODE"
        error "Make sure 'qemu-system-aarch64-headless' is installed."
        exit 1
    fi
    # Persistent NVRAM: created only once, so the boot entry survives reboots.
    [ -f "$EFI_VARS" ] || truncate -s 64M "$EFI_VARS"

    # Shared folder host <-> VM
    [ -d "$SHARED_FOLDER" ] && rm -rf "$SHARED_FOLDER"
    mkdir -p "$SHARED_FOLDER"
    cp answers.txt docker_conf.sh "$SHARED_FOLDER/"

    # Command ready on the clipboard for the setup phase inside the VM
    if command -v termux-clipboard-set >/dev/null 2>&1; then
        termux-clipboard-set "mkdir -p /mnt/vm-shared && mount -t 9p -o trans=virtio vm-shared /mnt/vm-shared && setup-alpine -f /mnt/vm-shared/answers.txt"
        info "Setup command copied to the clipboard."
    else
        warn "termux-api not active: you will need to type the setup command manually."
    fi

    # Variable to use Docker from Termux (not only inside the VM)
    if ! grep -q "DOCKER_HOST" "$DOCKER_HOST_ADD" 2>/dev/null; then
        echo 'export DOCKER_HOST="tcp://localhost:2375"' >> "$DOCKER_HOST_ADD"
    fi
    case "$SHELL" in
        *bash) grep -q 'source "$HOME/.profile"' ~/.bashrc 2>/dev/null || echo 'source "$HOME/.profile"' >> ~/.bashrc ;;
        *zsh)  grep -q 'source "$HOME/.profile"' ~/.zshrc  2>/dev/null || echo 'source "$HOME/.profile"' >> ~/.zshrc ;;
    esac
}

# --------------------------------------------------------------------------
# 5. Boot the VM for installation (boot from ISO)
# --------------------------------------------------------------------------
boot_installer() {
    echo
    info "Booting the VM for installation."
    warn "At the 'login:' prompt type ${Y}root${N}, then paste the setup command (already on the clipboard)."
    warn "When the install finishes, type ${Y}poweroff${N} and open a new Termux session with start_alpine.sh"
    echo

    qemu-system-aarch64 \
        -machine virt,highmem=off \
        -cpu cortex-a72 \
        -smp "$SMP" \
        -m "$RAM" \
        -drive if=pflash,format=raw,readonly=on,file="$EFI_CODE" \
        -drive if=pflash,format=raw,file="$EFI_VARS" \
        -drive file="$QCOW2_IMAGE",if=virtio,format=qcow2 \
        -netdev user,id=n1,hostfwd=tcp::2222-:22,hostfwd=tcp::2375-:2375 \
        -device virtio-net,netdev=n1 \
        -virtfs local,path="$SHARED_FOLDER",mount_tag=vm-shared,security_model=mapped \
        -cdrom "${ALPINE_ISO}.iso" \
        -boot d \
        -nographic \
        -accel tcg,thread=multi,tb-size=512
}

# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------
check_internet
install_packages
download_iso
prepare_vm
boot_installer
