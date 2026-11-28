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

# TODO: pin this to a real commit before any production build - AUTOREV
# makes builds non-reproducible and will refetch on every parse.
SRCREV = "${AUTOREV}"
PV = "0.1.0+git"

# The amp/ Rust workspace lives inside the Amplify monorepo, not at its root.
S = "${WORKDIR}/git/amp"

inherit cargo

# Generated from amp/Cargo.lock - see amp-crates.inc for how to (re)create it.
require amp-crates.inc

DEPENDS += " \
    qtbase \
    qtbase-native \
    qtdeclarative \
    protobuf-native \
    alsa-lib \
"

# qtbridge (via qt-build-utils) looks for a qmake6/qmake on PATH, or honors
# an explicit QMAKE env var - we set QMAKE explicitly rather than relying on
# PATH search order, since qtbase-native's bindir should already be on PATH
# for every recipe's build environment but the binary name/location in
# meta-qt6 was not independently confirmed against a real build.
QMAKE_NATIVE_PATH = "${STAGING_BINDIR_NATIVE}/qmake6"
do_compile:prepend() {
    export QMAKE="${QMAKE_NATIVE_PATH}"
    export PATH="${STAGING_BINDIR_NATIVE}:$PATH"
}

RDEPENDS:${PN} += "qtbase qtdeclarative alsa-lib"

# TODO: once amp-ui/qml's actual QML imports are known (QtQuick,
# QtQuick.Controls, etc.), add the matching qtdeclarative*/qt6-* QML plugin
# packages here - otherwise the app will fail at runtime with "module not
# found" even though it links and starts.

SYSTEMD_SERVICE:${PN} = "amp.service"
SYSTEMD_AUTO_ENABLE:${PN} = "enable"
inherit systemd

FILES:${PN} += "${systemd_unitdir}/system/amp.service"

do_install:append() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/amp.service ${D}${systemd_unitdir}/system/amp.service
}
