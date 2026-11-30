# Waveshare 11.9inch Touch Monitor (HDMI, custom panel timing) +
# full KMS graphics for the Qt6 EGLFS backend.
#
# Panel is HDMI with no standard EDID mode, so Raspberry Pi firmware needs
# an explicit CVT timing block (from the Waveshare wiki's Pi instructions).
# Native panel timing is 320x1480 - verify on actual hardware, the wiki's PC
# and Pi sections disagree on the "landscape" size.
#
# Rotation: under the full-KMS driver below, the firmware's DISPLAY_ROTATE /
# display_hdmi_rotate is ignored. Rotate in Qt instead by setting
# QT_QPA_EGLFS_ROTATION (90/180/270) in amp.service.

HDMI_GROUP = "2"
HDMI_MODE = "87"

RPI_EXTRA_CONFIG += " \
\n# Waveshare 11.9inch Touch Monitor custom mode \
\nmax_framebuffer_height=1920 \
\nhdmi_timings=320 0 100 32 230 1480 0 10 10 10 0 0 0 60 0 59400000 0 \
"

# Full KMS driver (vc4-kms-v3d) instead of the RPi3 default fake-KMS
# (vc4-fkms-v3d), required for Qt6's eglfs_kms backend.
MACHINE_FEATURES:append = " vc4graphics"
VC4DTBO = "vc4-kms-v3d"
