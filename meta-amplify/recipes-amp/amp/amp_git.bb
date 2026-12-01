SUMMARY = "Amp - Qt/Rust kiosk audio player (part of the Amplify project)"
HOMEPAGE = "https://github.com/Rodjowara/Amplify"

# TODO: Amplify has no LICENSE file at the time this recipe was written.
# Confirm the intended license with upstream and replace this with the
# correct LICENSE + LIC_FILES_CHKSUM once one exists.
LICENSE = "CLOSED"

FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI = "git://github.com/Rodjowara/Amplify.git;protocol=https;branch=dev;name=amplify \
           git://github.com/matej-jurisic/snapcast-rs.git;protocol=https;nobranch=1;rev=${SNAPCAST_RS_REV};destsuffix=snapcast-rs \
           file://amp.service \
          "

# Git-sourced crates. amp/Cargo.toml replaces the crates.io snapcast-* crates
# with a fork via [patch.crates-io]; `update_crates` only handles crates.io
# sources, so the fork is fetched here and patched in by
# amp_patch_git_crates below. Keep SNAPCAST_RS_REV equal to the rev in
# amp/Cargo.toml (and its Cargo.lock) whenever SRCREV_amplify is bumped.
#
# The fork is fetched whole: its crates inherit version/deps from the repo's
# own [workspace], so they only build inside the full checkout. No `name=`
# on the URL, so oe-core's cargo_common_do_patch_paths leaves it alone (it
# would point the patch at the repo root, not the crate directories).
SNAPCAST_RS_REV = "cc5e0e4ada1b31e8f67c3e1024ec7fba900a9e38"
SNAPCAST_RS_CRATES = "snapcast-client snapcast-proto snapcast-server"

# Pinned (dev branch head as of 2026-12-01): amp-crates.inc is generated from
# this exact commit's Cargo.lock, so bump both together
# (change SRCREV_amplify, then `bitbake -c update_crates amp`).
SRCREV_amplify = "c3989cdeb67874c58b862ea3bdd7c932dfd8415e"
SRCREV_FORMAT = "amplify"
PV = "0.1.0+git"

# The amp/ Rust workspace lives inside the Amplify monorepo, not at its root.
# Git sources unpack to ${UNPACKDIR}/${BB_GIT_DEFAULT_DESTSUFFIX} (= ${BP}).
S = "${UNPACKDIR}/${BP}/amp"

# qt6-qmake is inherited only for its do_generate_qt_config_file task and
# OE_QMAKE_* path variables (see the qt.conf handling below); its own
# qmake-based do_configure/do_install are overridden back to cargo's below.
# pkgconfig: alsa-sys's build script locates ALSA via pkg-config.
inherit qt6-qmake cargo cargo-update-recipe-crates pkgconfig

# qt6-qmake defines do_configure/do_install directly, which beats cargo's
# EXPORT_FUNCTIONS defaults regardless of inherit order - route them back.
do_configure() {
    cargo_common_do_configure
}
do_install() {
    cargo_do_install
}

# Not a qmake project: drop qt6-qmake's configure pre/postfuncs (build-dir
# wipe + stamp). Varflags don't support :remove, so strip them here.
python () {
    for flag, fn in (("prefuncs", "qmake5_base_preconfigure"),
                     ("postfuncs", "qmake5_base_postconfigure")):
        funcs = (d.getVarFlag("do_configure", flag) or "").split()
        d.setVarFlag("do_configure", flag, " ".join(f for f in funcs if f != fn))
}

# Generated from amp/Cargo.lock - see amp-crates.inc for how to (re)create it.
require amp-crates.inc

DEPENDS += " \
    qtbase \
    qtbase-native \
    qtdeclarative \
    protobuf-native \
    alsa-lib \
"

# The Rust build scripts find Qt by running the native qmake (qt-build-utils)
# and qtpaths (qtbridge-build-utils) with `-query`. On their own those report
# the *host* Qt. qt6-qmake's generated qt.conf maps headers/libs to the target
# sysroot and HOST_BINS/HOST_LIBEXECS (moc, rcc, qmlcachegen) to native tools.
#
# Both crates run the tools with env_clear(), so the OE_QMAKE_QTCONF_PATH
# export never reaches them. Instead, place qt.conf next to the native tools
# in this recipe's own sysroot - Qt reads <bindir>/qt.conf with no env at all.
# (Same approach meta-qt6's populate_sdk_qt6_base uses for the SDK.)
export QMAKE = "${OE_QMAKE_QMAKE}"

do_configure:append() {
    install -m 0644 ${OE_QMAKE_QTCONF_PATH} ${OE_QMAKE_PATH_HOST_BINS}/qt.conf
    install -m 0644 ${OE_QMAKE_QTCONF_PATH} ${OE_QMAKE_PATH_HOST_LIBEXECS}/qt.conf
}
# Point cargo at the fetched snapcast-rs checkout. A [patch.crates-io] in
# cargo's config overrides the same entries in amp/Cargo.toml. The crates
# become path dependencies, so their git `source` lines must leave
# Cargo.lock, or --frozen rejects it (same as cargo_common_do_patch_paths).
python amp_patch_git_crates() {
    import os, shutil
    config = os.path.join(d.getVar("CARGO_HOME"), "config.toml")
    repo = os.path.join(d.getVar("UNPACKDIR"), "snapcast-rs")
    with open(config, "a") as f:
        f.write('\n[patch.crates-io]\n')
        for crate in d.getVar("SNAPCAST_RS_CRATES").split():
            f.write('%s = { path = "%s" }\n' % (crate, os.path.join(repo, "crates", crate)))

    lockfile = d.getVar("CARGO_LOCK_PATH")
    orig = lockfile + ".orig"
    if not os.path.exists(orig):
        shutil.copy(lockfile, orig)
    with open(orig) as f:
        lines = [l for l in f if not l.startswith('source = "git+https://github.com/matej-jurisic/snapcast-rs')]
    with open(lockfile, "w") as f:
        f.writelines(lines)
}
do_configure[postfuncs] += "amp_patch_git_crates"

# prost-build (via tonic-prost-build) for amp-control's gRPC definitions.
export PROTOC = "${STAGING_BINDIR_NATIVE}/protoc"

# QML is embedded in the binary (amp-ui/build.rs include_bytes!), but the Qt
# modules it imports are runtime plugins: QtQuick, QtQuick.Controls.Basic,
# QtQuick.Controls.impl and QtQuick.Layouts all ship in
# qtdeclarative-qmlplugins. qtbase-plugins carries the eglfs platform plugin.
# Both are only RRECOMMENDS of their base packages, so require them here.
RDEPENDS:${PN} += " \
    qtbase \
    qtbase-plugins \
    qtdeclarative \
    qtdeclarative-qmlplugins \
    alsa-lib \
"

SYSTEMD_SERVICE:${PN} = "amp.service"
SYSTEMD_AUTO_ENABLE:${PN} = "enable"
inherit systemd

FILES:${PN} += "${systemd_unitdir}/system/amp.service"

do_install:append() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/amp.service ${D}${systemd_unitdir}/system/amp.service
}
