#!/usr/bin/env bash
# Package a QEMU build of amplify-image into a zip that runs on another
# computer: kernel, root filesystem, run-qemu.sh, checksums, build info and
# docs/QEMU.md as README.md.
#
# Usage: scripts/package-qemu.sh [MACHINE] [BUILD_DIR] [OUTPUT_DIR]
#   MACHINE     qemuarm64 (Apple Silicon Macs, default) or qemux86-64
#   BUILD_DIR   bitbake build dir   (default: $KAS_WORK_DIR/build, else ./build)
#   OUTPUT_DIR  where to write .zip (default: ./dist)
#
# Prints the path of the created zip on its last line.

set -euo pipefail

IMAGE=amplify-image
MACHINE=${1:-qemuarm64}

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work_dir=${KAS_WORK_DIR:-$repo_root}
build_dir=$(realpath "${2:-$work_dir/build}")
out_dir=${3:-$repo_root/dist}

die() { echo "error: $*" >&2; exit 1; }

case $MACHINE in
    qemux86-64) kernel_name=bzImage ;;
    qemuarm64)  kernel_name=Image ;;
    *) die "MACHINE must be qemuarm64 or qemux86-64, got '$MACHINE'" ;;
esac
for tool in zip sha256sum git; do
    command -v "$tool" > /dev/null || die "'$tool' is required but not installed"
done

deploy=$build_dir/tmp/deploy/images/$MACHINE
base=$IMAGE-$MACHINE
rootfs=$deploy/$base.rootfs.ext4.zst
kernel=$deploy/$kernel_name
for f in "$rootfs" "$kernel"; do
    [ -e "$f" ] || die "missing $f - build it first (kas-container build kas/amplify-$MACHINE.yml)"
done

image_stamp=$(basename "$(readlink -f "$rootfs")" | grep -oE '[0-9]{14}' || true)
[ -n "$image_stamp" ] || image_stamp=$(date -u +%Y%m%d%H%M%S)
commit=$(git -C "$repo_root" rev-parse --short HEAD)
if [ -n "$(git -C "$repo_root" status --porcelain --untracked-files=no)" ]; then
    commit="$commit-dirty"
fi
name=amplify-qemu-$MACHINE-${image_stamp:0:8}-${image_stamp:8:4}-$commit

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
pkg=$staging/$name
mkdir -p "$pkg"

cp -L "$kernel" "$pkg/$kernel_name"
cp -L "$rootfs" "$pkg/$base.rootfs.ext4.zst"
cp "$repo_root/scripts/run-qemu.sh" "$pkg/run-qemu.sh"
chmod +x "$pkg/run-qemu.sh"
cp "$repo_root/docs/QEMU.md" "$pkg/README.md"
KAS_WORK_DIR=$work_dir "$repo_root/scripts/build-info.sh" "$rootfs" "$base (QEMU)" \
    > "$pkg/BUILD-INFO.txt"
(cd "$pkg" && sha256sum "$kernel_name" "$base.rootfs.ext4.zst" run-qemu.sh > SHA256SUMS)

mkdir -p "$out_dir"
zip_path=$(realpath "$out_dir")/$name.zip
rm -f "$zip_path"
echo "Creating $zip_path..."
# The root filesystem is already zstd-compressed; store everything as is.
(cd "$staging" && zip -q -r -0 "$zip_path" "$name")

echo "Done: $(du -h "$zip_path" | cut -f1)"
echo "$zip_path"
