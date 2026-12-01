# QEMU test images: build the virtio-sound driver, so the VM has audio on
# every host (scripts/run-qemu.sh adds -device virtio-sound-pci). The stock
# qemuarm64 kernel has no sound support at all, and qemux86-64's HDA driver
# is a module that isn't installed in the image.
#
# Built as a module (installed by amplify-image.bb, loaded by udev when the
# device appears): qemux86-64's kernel already has CONFIG_SOUND=m, which
# would silently turn a built-in (=y) request into =m anyway.
# linux-yocto is only used for the QEMU machines; the Pi uses
# linux-raspberrypi.
FILESEXTRAPATHS:prepend:qemuall := "${THISDIR}/files:"
SRC_URI:append:qemuall = " file://virtio-sound.cfg"
