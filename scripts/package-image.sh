#!/usr/bin/env bash
# Package a built amplify-image into a zip that testers can flash from
# Linux, macOS or Windows: the raw .img (works with every flashing tool),
# its .bmap, checksums, build info, the package list and docs/FLASHING.md
# as README.md.
#
# Usage: scripts/package-image.sh [BUILD_DIR] [OUTPUT_DIR]
#   BUILD_DIR   bitbake build dir   (default: $KAS_WORK_DIR/build, else ./build)
#   OUTPUT_DIR  where to write .zip (default: ./dist)
#
# Prints the path of the created zip on its last line.

set -euo pipefail

MACHINE=raspberrypi3-64
IMAGE=amplify-image

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work_dir=${KAS_WORK_DIR:-$repo_root}
build_dir=$(realpath "${1:-$work_dir/build}")
out_dir=${2:-$repo_root/dist}

die() { echo "error: $*" >&2; exit 1; }

for tool in bunzip2 zip sha256sum git; do
    command -v "$tool" > /dev/null || die "'$tool' is required but not installed"
done

deploy=$build_dir/tmp/deploy/images/$MACHINE
base=$IMAGE-$MACHINE
wic=$deploy/$base.rootfs.wic.bz2
bmap=$deploy/$base.rootfs.wic.bmap
manifest=$deploy/$base.rootfs.manifest
for f in "$wic" "$bmap" "$manifest"; do
    [ -e "$f" ] || die "missing $f - build the image first (kas build kas/amplify-rpi3.yml)"
done

# Name the package after the image's own build timestamp and this repo's
# commit, e.g. amplify-image-raspberrypi3-64-20261130-1412-dcf7b56.
image_stamp=$(basename "$(readlink -f "$wic")" | grep -oE '[0-9]{14}' || true)
[ -n "$image_stamp" ] || image_stamp=$(date -u +%Y%m%d%H%M%S)
stamp="${image_stamp:0:8}-${image_stamp:8:4}"
commit=$(git -C "$repo_root" rev-parse --short HEAD)
if [ -n "$(git -C "$repo_root" status --porcelain --untracked-files=no)" ]; then
    commit="$commit-dirty"
fi
name=$base-$stamp-$commit

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
pkg=$staging/$name
mkdir -p "$pkg"

echo "Decompressing image..."
bunzip2 -c "$wic" > "$pkg/$base.img"
cp "$bmap" "$pkg/$base.img.bmap"

# Sanity check: the image must be as large as its block map says.
bmap_size=$(sed -nE 's|.*<ImageSize>[[:space:]]*([0-9]+).*|\1|p' "$bmap")
img_size=$(stat -c %s "$pkg/$base.img")
[ "$bmap_size" = "$img_size" ] \
    || die "image is $img_size bytes but bmap expects $bmap_size - corrupt build output?"

cp "$repo_root/docs/FLASHING.md" "$pkg/README.md"
awk '{ print $1, $3 }' "$manifest" | column -t > "$pkg/packages.txt"

# Record exactly what went into this image.
KAS_WORK_DIR=$work_dir "$repo_root/scripts/build-info.sh" "$wic" "$base" > "$pkg/BUILD-INFO.txt"

echo "Computing checksums..."
(cd "$pkg" && sha256sum "$base.img" "$base.img.bmap" > SHA256SUMS)

mkdir -p "$out_dir"
zip_path=$(realpath "$out_dir")/$name.zip
rm -f "$zip_path"
echo "Creating $zip_path..."
(cd "$staging" && zip -q -r -9 "$zip_path" "$name")

echo "Done: $(du -h "$zip_path" | cut -f1) ($(numfmt --to=iec "$img_size") image)"
echo "$zip_path"
