#!/data/data/com.termux/files/usr/bin/bash
#
# start_alpine.sh
# Boots the already-installed Alpine aarch64 VM (boots from disk, no ISO).
# Run this after completing install_alpine.sh.

# --------------------------------------------------------------------------
# Parameters (must match install_alpine.sh)
# --------------------------------------------------------------------------
RAM="2048M"
SMP="$(nproc)"

QCOW2_IMAGE="alpine.qcow2"
SHARED_FOLDER="$HOME/vm-shared"

EFI_CODE="$PREFIX/share/qemu/edk2-aarch64-code.fd"
EFI_VARS="$PWD/edk2-aarch64-vars.fd"

G="\033[1;32m"; Y="\033[1;33m"; R="\033[1;31m"; N="\033[0m"
info()  { echo -e "${G}[*]${N} $1"; }
warn()  { echo -e "${Y}[!]${N} $1"; }
error() { echo -e "${R}[x]${N} $1"; }

# --------------------------------------------------------------------------
# Checks
# --------------------------------------------------------------------------
if [ ! -f "$QCOW2_IMAGE" ]; then
    error "Disk '$QCOW2_IMAGE' not found. Run install_alpine.sh first."
    exit 1
fi
if [ ! -f "$EFI_VARS" ]; then
    error "NVRAM '$EFI_VARS' not found. Run install_alpine.sh first."
    exit 1
fi

# Command ready on the clipboard to configure Docker inside the VM (first boot)
if command -v termux-clipboard-set >/dev/null 2>&1; then
    termux-clipboard-set "chmod +x /vm-shared/docker_conf.sh && ./../vm-shared/docker_conf.sh"
    info "Docker configuration command copied to the clipboard."
fi

echo
info "Booting the Alpine aarch64 VM."
warn "Login: ${Y}root${N}  |  password: the one you chose during installation."
warn "On the first boot, paste the command to configure Docker (already on the clipboard)."
warn "From another Termux session you can connect with:  ${Y}ssh root@localhost -p 2222${N}"
echo

# --------------------------------------------------------------------------
# Boot VM (boot from disk: no -cdrom / -boot d)
# --------------------------------------------------------------------------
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
    -nographic \
    -accel tcg,thread=multi,tb-size=512
