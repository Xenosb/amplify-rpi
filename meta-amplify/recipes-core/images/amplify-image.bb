SUMMARY = "Amplify kiosk image: boots straight into the amp Qt/Rust app"
LICENSE = "LGPL-3.0-only"

inherit core-image

IMAGE_FEATURES += "ssh-server-openssh"

CORE_IMAGE_EXTRA_INSTALL += " \
    amp \
    alsa-utils \
    avahi-daemon \
    packagegroup-core-boot \
    ttf-dejavu-sans \
"
# ttf-dejavu-sans: Amp's QML uses the system's default sans-serif font and
# ships none of its own; without a font package all text renders as boxes.
# QEMU test images only: software-rendering switch for VMs without GPU
# passthrough (see amp-qemu.bb and scripts/run-qemu.sh), and the
# virtio-sound driver (see linux-yocto_%.bbappend).
CORE_IMAGE_EXTRA_INSTALL:append:qemuall = " amp-qemu kernel-module-virtio-snd"

# Bluetooth is disabled (see DISTRO_FEATURES in the kas file), but
# meta-raspberrypi's raspberrypi3-64.conf still recommends its firmware via
# MACHINE_EXTRA_RRECOMMENDS. The WiFi firmware next to it stays.
BAD_RECOMMENDATIONS += " \
    bluez-firmware-rpidistro-bcm43430a1-hcd \
    bluez-firmware-rpidistro-bcm4345c0-hcd \
"

# avahi-daemon: announces the device over mDNS as <hostname>.local
# (raspberrypi3-64.local by default), so it can be reached without knowing
# its IP address. See docs/FLASHING.md.

# amp-control listens on :50051 for its control protocol; adjust/firewall
# once the network topology (and whether this needs to reach the open
# internet at all) is decided.
#
# meta-raspberrypi's defaults (IMAGE_FSTYPES = wic.bz2, WKS_FILE =
# sdimage-raspberrypi.wks) already produce a flashable SD card image.
