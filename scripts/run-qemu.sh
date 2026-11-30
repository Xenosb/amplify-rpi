#!/usr/bin/env bash
# Boot the QEMU build of amplify-image (kas/amplify-qemux86-64.yml) on this
# PC with the host's qemu-system-x86_64: KVM acceleration, GPU rendering
# through the host (virtio-gpu + virgl), host audio, and SSH forwarded to
# localhost.
#
# Usage: scripts/run-qemu.sh [extra qemu args...]
#
# Environment overrides:
#   BUILD_DIR   bitbake build dir           (default: $KAS_WORK_DIR/build, else ./build)
#   RES         display size WxH            (default: 1480x320, the panel in landscape)
#   SSH_PORT    host port for guest SSH     (default: 2222)
#   CTRL_PORT   host port for amp-control   (default: 50051)
#   MEM, SMP    guest RAM in MB / CPUs      (default: 2048 / 4)
#   GL          1 = host GPU via virgl, 0 = software rendering (default: 1)
#   AUDIO       qemu audio driver: auto, pipewire, pa, alsa, none (default: auto)
#   RESET       1 = discard the guest's changes, start from the built image
#
# The guest writes to a working copy of the root filesystem, so changes
# made inside it (e.g. config tweaks) persist across runs until RESET=1 or a
# newer image is built.

set -euo pipefail

MACHINE=qemux86-64
IMAGE=amplify-image

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
build_dir=${BUILD_DIR:-${KAS_WORK_DIR:-$repo_root}/build}
deploy=$build_dir/tmp/deploy/images/$MACHINE
kernel=$deploy/bzImage
rootfs=$deploy/$IMAGE-$MACHINE.rootfs.ext4.zst
state_dir=$build_dir/qemu-state
disk=$state_dir/$IMAGE-$MACHINE.ext4

RES=${RES:-1480x320}
SSH_PORT=${SSH_PORT:-2222}
CTRL_PORT=${CTRL_PORT:-50051}
MEM=${MEM:-2048}
SMP=${SMP:-4}
GL=${GL:-1}
AUDIO=${AUDIO:-auto}

die() { echo "error: $*" >&2; exit 1; }

command -v qemu-system-x86_64 > /dev/null \
    || die "qemu-system-x86_64 not found (Debian/Ubuntu: sudo apt install qemu-system-x86)"
command -v zstd > /dev/null || die "zstd not found (sudo apt install zstd)"
if [ ! -e "$kernel" ] || [ ! -e "$rootfs" ]; then
    die "no QEMU image in $deploy - build it first: kas-container build kas/amplify-qemux86-64.yml"
fi
[[ $RES =~ ^([0-9]+)x([0-9]+)$ ]] || die "RES must look like 1480x320, got '$RES'"
xres=${BASH_REMATCH[1]} yres=${BASH_REMATCH[2]}

# Fresh working copy when asked, when there is none, or when the build
# produced a newer image than the one the copy was made from.
mkdir -p "$state_dir"
if [ "${RESET:-0}" = 1 ] || [ ! -e "$disk" ] || [ "$rootfs" -nt "$disk" ]; then
    echo "Preparing root filesystem from $(basename "$(readlink -f "$rootfs")")..."
    zstd -q -d -f "$rootfs" -o "$disk"
    # Room for logs and changes made inside the guest.
    truncate -s +512M "$disk"
    if command -v resize2fs > /dev/null; then
        e2fsck -p -f "$disk" > /dev/null 2>&1 || true
        resize2fs "$disk" > /dev/null 2>&1 || true
    fi
fi

accel=(-machine "q35,accel=kvm" -cpu host)
if [ ! -w /dev/kvm ]; then
    echo "warning: /dev/kvm not usable - running without KVM, this will be very slow." >&2
    echo "         (add yourself to the 'kvm' group: sudo usermod -aG kvm \$USER, then log in again)" >&2
    accel=(-machine "q35,accel=tcg" -cpu max)
fi

if [ "$GL" = 1 ]; then
    display=(-device "virtio-vga-gl,xres=$xres,yres=$yres" -display "gtk,gl=on")
else
    display=(-device "virtio-vga,xres=$xres,yres=$yres" -display gtk)
fi

if [ "$AUDIO" = auto ]; then
    AUDIO=none
    for drv in pipewire pa alsa; do
        if qemu-system-x86_64 -audio help 2>/dev/null | grep -qx "$drv"; then
            case $drv in
                pipewire) command -v pw-cli > /dev/null && { AUDIO=$drv; break; } ;;
                pa)       command -v pactl  > /dev/null && { AUDIO=$drv; break; } ;;
                alsa)     AUDIO=$drv; break ;;
            esac
        fi
    done
fi
if [ "$AUDIO" = none ]; then
    audio=()
else
    audio=(-audiodev "$AUDIO,id=snd0" -device "AC97,audiodev=snd0")
fi

cat <<EOF
Starting amplify-image in QEMU (close the window or press Ctrl-A X here to quit)
  display:  ${xres}x${yres}, $( [ "$GL" = 1 ] && echo "host GPU (virgl)" || echo "software rendering")
  audio:    $AUDIO
  ssh:      ssh -p $SSH_PORT root@localhost      (no password)
  control:  localhost:$CTRL_PORT -> amp-control
  console:  this terminal (login: root)
EOF

exec qemu-system-x86_64 \
    "${accel[@]}" -smp "$SMP" -m "$MEM" \
    -kernel "$kernel" \
    -append "root=/dev/vda rw console=ttyS0 oprofile.timer=1 tsc=reliable no_timer_check rcupdate.rcu_expedited=1" \
    -drive "file=$disk,if=virtio,format=raw" \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22,hostfwd=tcp:127.0.0.1:$CTRL_PORT-:50051" \
    -device virtio-net-pci,netdev=net0 \
    "${display[@]}" \
    -device qemu-xhci -device usb-tablet -device usb-kbd \
    "${audio[@]}" \
    -serial mon:stdio \
    "$@"
