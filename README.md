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

The resulting SD card image lands under
`build/tmp/deploy/images/raspberrypi3-64/amplify-image-raspberrypi3-64.rootfs.wic.bz2`
(with a matching `.wic.bmap`).
Flash it with `bmaptool` or `dd`, boot the Pi with the Waveshare monitor's
HDMI + USB-C (power/touch) cables connected, and `amp.service` should start
automatically.

## Known gaps to close before this is production-ready

The image builds end to end (verified 2026-11-30). What still needs real
hardware, or a decision, is below.

1. **`amp-crates.inc` must track `SRCREV`.** It's generated from the pinned
   commit's `Cargo.lock`. When bumping `SRCREV` in `amp_git.bb`, regenerate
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
   right-side-up, and set `DISPLAY_ROTATE` if not.
5. **Image size.** oe-core's `nodistro` defaults enable `ptest` and `x11`
   in `DISTRO_FEATURES`, so Qt also builds its test suites and xcb backend.
   Neither ends up in the image, but they cost hours of build time and tens
   of GB of disk. Removing them (`DISTRO_FEATURES:remove = "ptest x11"`) is
   worthwhile, but invalidates every cached result: expect a full rebuild.
6. **`amp.service` runs as root** for simplicity (direct DRM/input access
   without udev rules). Fine for a single-purpose kiosk; tighten with a
   dedicated user + `video`/`input` group membership if that matters to you.
7. **`amp-control` binds `0.0.0.0:50051`** (from `amp-app`'s `main.rs`).
   Decide whether this needs to be reachable from outside the device and
   firewall/restrict accordingly - this image currently does nothing to
   limit it.
