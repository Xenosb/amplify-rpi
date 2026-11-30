SUMMARY = "Amp - Qt/Rust kiosk audio player (part of the Amplify project)"
HOMEPAGE = "https://github.com/Rodjowara/Amplify"

# TODO: Amplify has no LICENSE file at the time this recipe was written.
# Confirm the intended license with upstream and replace this with the
# correct LICENSE + LIC_FILES_CHKSUM once one exists.
LICENSE = "CLOSED"

FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI = "git://github.com/Rodjowara/Amplify.git;protocol=https;branch=dev \
           file://amp.service \
          "

# Pinned (dev branch head as of 2026-11-30): amp-crates.inc is generated from
# this exact commit's Cargo.lock, so bump both together
# (change SRCREV, then `bitbake -c update_crates amp`).
SRCREV = "5eb515b2c9ed406e98b88ee1506ce976290683aa"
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
