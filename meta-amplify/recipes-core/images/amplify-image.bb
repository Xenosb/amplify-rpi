SUMMARY = "Amplify kiosk image: boots straight into the amp Qt/Rust app"
LICENSE = "LGPL-3.0-only"

inherit core-image

IMAGE_FEATURES += "ssh-server-openssh"

CORE_IMAGE_EXTRA_INSTALL += " \
    amp \
    alsa-utils \
    packagegroup-core-boot \
"

# amp-control listens on :50051 for its control protocol; adjust/firewall
# once the network topology (and whether this needs to reach the open
# internet at all) is decided.
#
# meta-raspberrypi's defaults (IMAGE_FSTYPES = wic.bz2, WKS_FILE =
# sdimage-raspberrypi.wks) already produce a flashable SD card image.
