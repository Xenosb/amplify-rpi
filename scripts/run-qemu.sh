#!/usr/bin/env bash
# Boot the QEMU build of amplify-image on this computer.
#
#   Linux x86-64        -> qemux86-64 image, KVM, UI rendered by the host GPU
#   macOS Apple Silicon -> qemuarm64 image, Hypervisor.framework (hvf),
#                          software rendering (Homebrew's qemu has no virgl)
#
# Runs either from this repository after a kas build, or from an unpacked
# package made by scripts/package-qemu.sh (image files next to this script).
#
# Usage: run-qemu.sh [extra qemu args...]
#
# Environment overrides:
#   MACHINE     qemux86-64 or qemuarm64   (default: matches this computer's CPU)
#   BUILD_DIR   bitbake build dir         (repo mode; default: $KAS_WORK_DIR/build, else ./build)
#   RES         display size WxH          (default: 1480x320, the panel in landscape)
#   SSH_PORT    host port for guest SSH   (default: 2222, or the next free)
#   CTRL_PORT   host port for amp-control (default: 50051, or the next free)
#   MEM, SMP    guest RAM in MB / CPUs    (default: 2048 / 4)
#   GL          1 = render on the host GPU (virgl), 0 = software rendering
#               (default: 1 on Linux, 0 on macOS)
#   AUDIO       qemu audio driver, or none (default: coreaudio on macOS,
#               pipewire / pa / alsa on Linux, whichever is available)
#   RESET       1 = discard the guest's changes, start from the built image
#   DISPLAY_BACKEND  qemu display: gtk (Linux default), cocoa (macOS
#               default), or none = no window, e.g. for automated tests or a
#               qemu built without GTK (implies GL=0)
#
# The guest writes to a working copy of the root filesystem, so changes made
# inside it persist across runs until RESET=1 or a newer image is used.
#
# Written for bash 3.2 (macOS's /bin/bash) as well as current bash.

set -euo pipefail

IMAGE=amplify-image
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
host_os=$(uname -s)
host_arch=$(uname -m)

die() { echo "error: $*" >&2; exit 1; }

# Started from a snap app's terminal (e.g. VS Code installed as a snap)?
# Those export their own GTK/GIO module and schema paths, which crash the
# host's QEMU when it opens its GTK window. Drop every such variable that
# points into a snap, and restore the desktop's XDG dirs.
for v in GTK_PATH GTK_EXE_PREFIX GTK_IM_MODULE_FILE GDK_PIXBUF_MODULE_FILE \
         GDK_PIXBUF_MODULEDIR GSETTINGS_SCHEMA_DIR GIO_MODULE_DIR LOCPATH; do
    case ${!v:-} in */snap/*) unset "$v" ;; esac
done
for v in XDG_DATA_DIRS XDG_CONFIG_DIRS; do
    orig="${v}_VSCODE_SNAP_ORIG"
    if [ -n "${!orig:-}" ]; then
        export "$v=${!orig}"
    elif [ -n "${!v:-}" ]; then
        # No saved original: keep only the entries outside snaps.
        kept=""
        IFS=: read -r -a dirs <<< "${!v}"
        for dir in "${dirs[@]}"; do
            case $dir in */snap/*) ;; *) kept="${kept:+$kept:}$dir" ;; esac
        done
        export "$v=$kept"
    fi
done

case $host_arch in
    x86_64)        default_machine=qemux86-64 ;;
    arm64|aarch64) default_machine=qemuarm64 ;;
    *)             die "unsupported host CPU '$host_arch'" ;;
esac
MACHINE=${MACHINE:-$default_machine}

case $MACHINE in
    qemux86-64)
        qemu="qemu-system-x86_64"
        kernel_name=bzImage
        machine_opt=q35
        console=ttyS0
        gpu=virtio-gpu-pci
        gpu_gl=virtio-gpu-gl-pci
        native_arch=x86_64
        ;;
    qemuarm64)
        qemu="qemu-system-aarch64"
        kernel_name=Image
        machine_opt=virt
        console=ttyAMA0
        gpu=virtio-gpu-pci
        gpu_gl=virtio-gpu-gl-pci
        native_arch=arm64
        ;;
    *) die "MACHINE must be qemux86-64 or qemuarm64, got '$MACHINE'" ;;
esac

# Package mode: image files sit next to this script. Repo mode: the kas
# build's deploy directory.
rootfs_name=$IMAGE-$MACHINE.rootfs.ext4.zst
if [ -e "$script_dir/$rootfs_name" ]; then
    deploy=$script_dir
    state_dir=$script_dir/.qemu-state
    build_hint="this package doesn't contain the $MACHINE image"
else
    repo_root=$(cd "$script_dir/.." && pwd)
    build_dir=${BUILD_DIR:-${KAS_WORK_DIR:-$repo_root}/build}
    deploy=$build_dir/tmp/deploy/images/$MACHINE
    state_dir=$build_dir/qemu-state
    build_hint="build it first: kas-container build kas/amplify-$MACHINE.yml"
fi
kernel=$deploy/$kernel_name
rootfs=$deploy/$rootfs_name
disk=$state_dir/$IMAGE-$MACHINE.ext4

RES=${RES:-1480x320}
# Default ports move up to the next free one if something on this computer
# already listens there; ports set explicitly are used as given.
port_busy() { (exec 3<> "/dev/tcp/127.0.0.1/$1") 2> /dev/null; }
free_port() {
    local port=$1
    while port_busy "$port"; do port=$((port + 1)); done
    echo "$port"
}
SSH_PORT=${SSH_PORT:-$(free_port 2222)}
CTRL_PORT=${CTRL_PORT:-$(free_port 50051)}
MEM=${MEM:-2048}
SMP=${SMP:-4}
if [ "$host_os" = Darwin ]; then
    GL=${GL:-0}
    AUDIO=${AUDIO:-coreaudio}
    display_backend=${DISPLAY_BACKEND:-cocoa}
    install_hint="brew install qemu zstd"
else
    GL=${GL:-1}
    AUDIO=${AUDIO:-auto}
    display_backend=${DISPLAY_BACKEND:-gtk}
    install_hint="sudo apt install qemu-system-x86 qemu-system-arm zstd"
fi

command -v "$qemu" > /dev/null || die "$qemu not found ($install_hint)"
command -v zstd > /dev/null || die "zstd not found ($install_hint)"
if [ ! -e "$kernel" ] || [ ! -e "$rootfs" ]; then
    die "no $MACHINE image in $deploy - $build_hint"
fi
case $RES in
    *[!0-9x]*|x*|*x|*x*x*|"") die "RES must look like 1480x320, got '$RES'" ;;
esac
xres=${RES%x*}
yres=${RES#*x}

# Fresh working copy when asked, when there is none, or when the image is
# newer than the copy.
mkdir -p "$state_dir"
if [ "${RESET:-0}" = 1 ] || [ ! -e "$disk" ] || [ "$rootfs" -nt "$disk" ]; then
    echo "Preparing root filesystem..."
    zstd -q -d -f "$rootfs" -o "$disk"
fi

# Hardware acceleration when the guest CPU matches the host's.
host_native=$host_arch
[ "$host_native" = aarch64 ] && host_native=arm64
accel_name=none
if [ "$host_native" = "$native_arch" ]; then
    if [ "$host_os" = Darwin ]; then
        accel_name=hvf
    elif [ -w /dev/kvm ]; then
        accel_name=kvm
    fi
fi
if [ "$accel_name" = none ]; then
    echo "warning: no hardware acceleration for $MACHINE on this computer - it will be very slow." >&2
    if [ "$host_os" = Linux ] && [ "$host_native" = "$native_arch" ]; then
        echo "         (add yourself to the 'kvm' group: sudo usermod -aG kvm \$USER, then log in again)" >&2
    fi
    accel=(-machine "$machine_opt,accel=tcg" -cpu max)
else
    accel=(-machine "$machine_opt,accel=$accel_name" -cpu host)
fi

# GL=1: the guest renders through the host GPU with virgl (eglfs as on the
# Pi). GL=0: plain framebuffer; the kernel option amp.software=1 makes amp
# use Qt Quick's software renderer (see meta-amplify amp-qemu recipe).
# amp.res: QEMU's window reports its own size to the virtual GPU, which
# then offers only that size to the guest; amp-launch (meta-amplify
# amp-qemu) sets this size as a custom mode instead, and the window follows.
# -vga none: x86 q35 otherwise adds a standard VGA card next to virtio-gpu.
kernel_extra="amp.res=${xres}x${yres}"
[ "$display_backend" = none ] && GL=0   # no window to render GL into
if [ "$GL" = 1 ]; then
    display=(-vga none -device "$gpu_gl,xres=$xres,yres=$yres" -display "$display_backend,gl=on")
else
    display=(-vga none -device "$gpu,xres=$xres,yres=$yres" -display "$display_backend")
    kernel_extra="$kernel_extra amp.software=1"
fi

if [ "$AUDIO" = auto ]; then
    AUDIO=none
    drivers=$("$qemu" -audio help 2>/dev/null || true)
    if echo "$drivers" | grep -qx pipewire && command -v pw-cli > /dev/null; then
        AUDIO=pipewire
    elif echo "$drivers" | grep -qx pa && command -v pactl > /dev/null; then
        AUDIO=pa
    elif echo "$drivers" | grep -qx alsa; then
        AUDIO=alsa
    fi
fi
audio=()
if [ "$AUDIO" != none ]; then
    audio=(-audiodev "$AUDIO,id=snd0" -device "virtio-sound-pci,audiodev=snd0")
fi

cat <<EOF
Starting amplify-image ($MACHINE) in QEMU
  acceleration: $accel_name
  display:      ${xres}x${yres}, $( [ "$GL" = 1 ] && echo "host GPU (virgl)" || echo "software rendering")
  audio:        $AUDIO
  ssh:          ssh -p $SSH_PORT root@localhost      (no password)
  amp-control:  localhost:$CTRL_PORT
  console:      this terminal (login: root). Quit: close the window, or Ctrl-A then X here.
EOF

exec "$qemu" \
    "${accel[@]}" -smp "$SMP" -m "$MEM" \
    -kernel "$kernel" \
    -append "root=/dev/vda rw console=$console $kernel_extra" \
    -drive "file=$disk,if=none,id=disk0,format=raw" \
    -device virtio-blk-pci,drive=disk0 \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22,hostfwd=tcp:127.0.0.1:$CTRL_PORT-:50051" \
    -device virtio-net-pci,netdev=net0 \
    "${display[@]}" \
    -device qemu-xhci -device usb-tablet -device usb-kbd \
    ${audio[@]+"${audio[@]}"} \
    -serial mon:stdio \
    "$@"
