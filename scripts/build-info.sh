#!/usr/bin/env bash
# Print a BUILD-INFO.txt describing exactly what went into an image:
# build time, this repo's commit, the pinned Amplify commit and every
# layer's commit. Used by package-image.sh and package-qemu.sh.
#
# Usage: build-info.sh IMAGE_FILE TITLE
#   IMAGE_FILE  a deploy-dir image file (its timestamped name gives the build time)
#   TITLE       e.g. amplify-image-raspberrypi3-64

set -euo pipefail

image_file=$1
title=$2
repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work_dir=${KAS_WORK_DIR:-$repo_root}

stamp=$(basename "$(readlink -f "$image_file")" | grep -oE '[0-9]{14}' || true)
if [ -n "$stamp" ]; then
    built=$(date -u -d "${stamp:0:8} ${stamp:8:2}:${stamp:10:2}:${stamp:12:2}" \
        '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || echo "$stamp")
else
    built=unknown
fi

commit=$(git -C "$repo_root" rev-parse HEAD)
if [ -n "$(git -C "$repo_root" status --porcelain --untracked-files=no)" ]; then
    commit="$commit (with uncommitted changes)"
fi
amp_srcrev=$(sed -nE 's/^SRCREV_amplify[[:space:]]*=[[:space:]]*"([0-9a-f]+)".*/\1/p' \
    "$repo_root/meta-amplify/recipes-amp/amp/amp_git.bb")

echo "Image:         $title"
echo "Built:         $built"
echo "Packaged:      $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo
echo "amplify-rpi:   $commit"
echo "Amplify (amp): ${amp_srcrev:-unknown}"
echo
echo "Layers:"
for layer in bitbake oe-core meta-openembedded meta-raspberrypi meta-qt6; do
    dir=$work_dir/$layer
    if [ -d "$dir/.git" ]; then
        printf '  %-18s %s (%s)\n' "$layer" \
            "$(git -C "$dir" rev-parse HEAD)" \
            "$(git -C "$dir" rev-parse --abbrev-ref HEAD)"
    fi
done
