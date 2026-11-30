SUMMARY = "Additions for running Amp in a QEMU test VM"
DESCRIPTION = "Lets amp switch to Qt Quick's software renderer when the \
kernel is booted with amp.software=1. scripts/run-qemu.sh does that when \
the host can't pass the GPU through to the VM (e.g. QEMU on macOS). \
Without that option amp starts exactly as on the Pi. Installed only in \
QEMU images (see amplify-image.bb)."
LICENSE = "LGPL-3.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/LGPL-3.0-only;md5=bfccfe952269fff2b407dd11f2f3083b"

SRC_URI = " \
    file://amp-launch \
    file://10-qemu.conf \
"
S = "${UNPACKDIR}"

inherit allarch

do_install() {
    install -D -m 0755 ${S}/amp-launch ${D}${libexecdir}/amp-launch
    install -D -m 0644 ${S}/10-qemu.conf \
        ${D}${systemd_system_unitdir}/amp.service.d/10-qemu.conf
}

FILES:${PN} = " \
    ${libexecdir}/amp-launch \
    ${systemd_system_unitdir}/amp.service.d \
"
RDEPENDS:${PN} = "amp"
