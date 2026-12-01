# amplify-yocto

A Yocto embedded Linux image for Raspberry Pi 3 that boots straight into
[Amp](https://github.com/Rodjowara/Amplify) (the `amp/` Rust workspace from
the Amplify repo), a Qt 6 kiosk UI built with Qt's
[Qt Bridge for Rust](https://doc.qt.io) (`qtbridge` crate), driving a
Waveshare [11.9inch Touch Monitor](https://www.waveshare.com/wiki/11.9inch_Touch_Monitor)
over HDMI.

## License

The original content of this repo (the `meta-amplify` layer: recipes,
`.bbappend`, kas config, systemd unit) is licensed under the
[GNU Lesser General Public License v3.0](COPYING.LESSER) (which in turn
incorporates [GPLv3](COPYING) by reference, per the LGPL's own terms -
both files are included, matching the FSF's and Qt's own convention).

This was checked for compatibility with everything this layer builds
against or depends on, not assumed:

- **Qt 6** itself is dual-licensed commercial/LGPL - consuming it from an
  LGPL-licensed build layer is exactly the use case Qt's LGPL option is
  for.
- **`qtbridge`** (the Qt Bridge for Rust crate Amp uses) is licensed
  `LicenseRef-Qt-Commercial OR LGPL-3.0-only` - the same license, so there's
  no mismatch to reconcile.
- **oe-core / meta-raspberrypi / meta-openembedded / meta-qt6** are
  independent layers under their own licenses (mostly MIT for the recipe
  metadata itself). This repo only depends on them; it doesn't copy their
  code, so their licenses are unaffected by, and don't constrain, this
  layer's license.
- **Amp itself** (the upstream `Rodjowara/Amplify` repo) has no `LICENSE`
  file as of this writing (see `amp_git.bb`'s `LICENSE = "CLOSED"` and the
  gaps section below) - that's a separate, still-open question for that
  repo's own maintainer, not something this build layer's license
  resolves. This layer orchestrates building Amp; it doesn't link against
  or incorporate its code, so the two licenses don't need to match.

## Architecture decisions

- **Standard Yocto build.** `meta-raspberrypi` + `meta-qt6` +
  `meta-openembedded` + a product layer (`meta-amplify`).
- **Yocto 6.0 "wrynose" (LTS, supported to 2030).** Checked directly against
  meta-qt6's own compatibility matrix: wrynose is the release meta-qt6 tests
  Qt 6.12 against, and it ships Rust 1.94 in oe-core, well above Amp's
  "Rust 1.88+ / edition 2024" requirement (older LTS `scarthgap` only ships
  Rust 1.75 - too old for this app).
- **`raspberrypi3-64` (aarch64).**
- **EGLFS.** Amp is a single always-on kiosk app (it starts audio playback +
  a control server on :50051, then blocks showing its QML UI) - there's no
  need for a compositor or window manager. Qt6's `qtbase` in meta-qt6
  already builds the full `eglfs`/`kms`/`gbm`/`gles2`/`linuxfb`/`libinput`
  stack by default once `DISTRO_FEATURES` includes `opengl` (confirmed by
  reading `qtbase_git.bb`'s `PACKAGECONFIG_GRAPHICS` logic) - no manual
  PACKAGECONFIG overrides needed.
- **No `meta-poky`.** Poky's own repo had not branched `wrynose` at the time
  this was written (oe-core, meta-openembedded and meta-raspberrypi all had,
  but the `poky` convenience-wrapper repo hadn't). Rather than depend on
  that, this builds directly from `bitbake` + `openembedded-core` with
  `DISTRO = "nodistro"` (oe-core's own default distro policy), which needs
  no `meta-poky` layer at all. If `poky` has a `wrynose` branch by the time
  you read this, switching is optional, not required.

## Layout

```
kas/amplify-rpi3.yml   - kas project file: pins every layer + branch, sets
                          MACHINE/DISTRO, and the local.conf fragment
meta-amplify/           - this project's own layer
  recipes-amp/amp/       - the amp_git.bb recipe for the Rust/Qt workspace
  recipes-bsp/bootfiles/ - Waveshare display + full-KMS config.txt overrides
  recipes-core/images/   - amplify-image.bb, the flashable SD card image
```

## Building

Requires [`kas`](https://kas.readthedocs.io/) (`pip install kas`). Building
inside kas's container is recommended - it needs only Docker/Podman on the
host and sidesteps Yocto's host-distro/package requirements:

```sh
kas-container build kas/amplify-rpi3.yml   # or: kas build ... on a supported host
```

A from-scratch build takes a few hours and needs **32GB+ RAM**. Without
`rm_work` the build tree grew past 150GB; with it (enabled in the kas
file) a finished build leaves about 40GB (`tmp` 20GB, `downloads` 13GB,
`sstate-cache` 8GB), and peak use is well below the no-`rm_work` figure.
`BB_DISKMON_DIRS` stops the build cleanly if free space drops under 5GB.

The raw SD card image lands under
`build/tmp/deploy/images/raspberrypi3-64/amplify-image-raspberrypi3-64.rootfs.wic.bz2`
(with a matching `.wic.bmap`).

### Packaging for flashing and testing

```sh
scripts/package-image.sh            # -> dist/amplify-image-raspberrypi3-64-<date>-<commit>.zip
```

The zip is what to hand to testers. It contains the decompressed `.img`
(which every flashing tool accepts), its `.bmap`, `SHA256SUMS`,
`BUILD-INFO.txt` (repo, Amplify and layer commits), `packages.txt`, and
[`docs/FLASHING.md`](docs/FLASHING.md) as its `README.md`. That guide
explains how to flash from Linux, macOS and Windows, and how to test and log in.

> The image is currently a **test image**: root has no password and can
> log in over SSH (`EXTRA_IMAGE_FEATURES` in the kas file). Remove that
> line before building anything that leaves the bench.

### Testing on a computer with QEMU

The same image can also be built for QEMU and run in a virtual machine, no
Pi needed. It's the same software (Amp, Qt, systemd), with the app in a
window sized like the panel.

| kas file | Runs on | Notes |
|---|---|---|
| `kas/amplify-qemux86-64.yml` | x86-64 Linux PC | KVM, UI rendered by the host GPU (virgl) |
| `kas/amplify-qemuarm64.yml` | Apple Silicon Mac, arm64 Linux | Hypervisor.framework / KVM, software rendering on macOS. Reuses the Pi's packages (same CPU tuning), so it builds quickly after a Pi build. |

On this Linux PC:

```sh
kas-container build kas/amplify-qemux86-64.yml   # shares build/, downloads and sstate
scripts/run-qemu.sh
```

For a Mac, build and package the Arm image, then copy the zip over:

```sh
kas-container build kas/amplify-qemuarm64.yml
scripts/package-qemu.sh qemuarm64                # -> dist/amplify-qemu-qemuarm64-<date>-<commit>.zip
```

On the Mac: `brew install qemu zstd`, unzip, `bash run-qemu.sh`. The
package's README ([`docs/QEMU.md`](docs/QEMU.md)) covers usage, login
(`ssh -p 2222 root@localhost`, no password), options and troubleshooting.

QEMU-only pieces in the layer: `amp-qemu` and a `virtio-sound` kernel
module for audio. `amp-qemu` reads two kernel options that `run-qemu.sh`
passes:

- `amp.res=WxH` sets the screen size. QEMU's window tells the virtual GPU
  its own size, and the GPU then offers only that size, so Qt sets a custom
  mode instead and the window follows it.
- `amp.software=1` switches Amp to Qt's software renderer when there's no
  GPU passthrough.

What QEMU does **not** test: the Pi's display driver (vc4), the Waveshare
panel timing and rotation, its touch controller, and the Pi's own audio
output. Those still need real hardware.

### CI

[`.github/workflows/build-image.yml`](.github/workflows/build-image.yml)
builds on every push to `main`, on pull requests, and on demand
(**Actions → Build image → Run workflow**). A successful run uploads three
separate downloads, kept for 30 days:

| Artifact | What it is |
|---|---|
| `amplify-image-raspberrypi3-64-…` | SD card image, same as `scripts/package-image.sh` |
| `amplify-qemu-qemuarm64-…` | QEMU VM for Apple Silicon Macs, same as `scripts/package-qemu.sh qemuarm64` |
| `amplify-qemu-qemux86-64-…` | QEMU VM for x86-64 Linux, same as `scripts/package-qemu.sh qemux86-64` |

GitHub wraps every artifact in its own zip, so unzip twice.

It runs on a standard GitHub-hosted runner (4 cores, 6h job limit), so:

- **The three images build one after another in one job**, Pi first,
  sharing one build tree and sstate cache. The QEMU arm64 image reuses most
  of the Pi's packages; x86-64 needs its own toolchain and Qt. Whatever
  finished before the time ran out is still uploaded.
- **A cold build needs several runs.** The build stops itself after ~4h50m
  and saves its progress to the Actions cache (sstate); re-run the workflow
  and it continues from there. The timed-out run shows a warning saying
  so. Once the cache is warm, runs that only touch `meta-amplify` finish
  far faster.
- **Only sstate is cached** (pruned to what the last fully successful run
  used). It holds all three machines, so it may approach GitHub's 10GB
  per-repo cache limit; if the cache gets evicted between runs, drop
  `qemux86-64` from `MACHINES` in the workflow. Sources are re-downloaded
  each run.
- **Pin the layers** (see gap 5) to get reliable cache hits: with
  branch-tracking layers, any upstream commit can invalidate large parts of
  the cache.

## Known gaps to close before this is production-ready

The image builds end to end (verified 2026-11-30). What still needs real
hardware, or a decision, is below.

1. **`amp-crates.inc` must track `SRCREV_amplify`.** It's generated from the pinned
   commit's `Cargo.lock`. When bumping `SRCREV_amplify` in `amp_git.bb`, regenerate
   it with `bitbake -c update_crates amp` and commit both together.
2. **`LICENSE = "CLOSED"` in `amp_git.bb`** - the Amplify repo has no
   `LICENSE` file as of this writing. Fix this once upstream adds one.
3. **Runtime not yet tested on hardware.** The image contains `amp-app`,
   the QML plugins its imports need (`qtdeclarative-qmlplugins`) and the
   eglfs platform plugin (`qtbase-plugins`), but nothing has been booted.
4. **Waveshare HDMI timing/rotation is unverified on hardware.** The
   `hdmi_timings` line in `rpi-config_%.bbappend` comes straight from the
   Waveshare wiki's Raspberry Pi OS instructions; the wiki itself has an
   internal inconsistency about the Pi-specific resolution (480x1280 vs
   400x1280 elsewhere on the page). Verify the picture is full-screen and
   right-side-up. Under the full-KMS driver the firmware's rotation
   setting (`DISPLAY_ROTATE`) has no effect; rotate in Qt instead with
   `QT_QPA_EGLFS_ROTATION` (testers can try values on the device, see
   `docs/FLASHING.md`), then bake the right value into `amp.service`.
5. **Layers track branches, not commits.** kas warns about this on every
   build. Builds aren't reproducible, and in CI an upstream commit can
   invalidate much of the sstate cache. Run `kas lock kas/amplify-rpi3.yml`
   to generate a lock file pinning each layer, and commit it.
6. **`amp.service` runs as root** for simplicity (direct DRM/input access
   without udev rules). Fine for a single-purpose kiosk; tighten with a
   dedicated user + `video`/`input` group membership if that matters to you.
7. **`amp-control` binds `0.0.0.0:50051`** (from `amp-app`'s `main.rs`).
   Decide whether this needs to be reachable from outside the device and
   firewall/restrict accordingly - this image currently does nothing to
   limit it.
