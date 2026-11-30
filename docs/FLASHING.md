# Amplify image for Raspberry Pi 3: flashing and testing

This package holds a ready-to-flash SD card image of Amplify for a
**Raspberry Pi 3** (64-bit) with the **Waveshare 11.9inch Touch Monitor**.
The Pi boots straight into the Amp app; there is no desktop.

> **This is a test image.** The `root` account has **no password**, and
> root can log in over SSH. Anyone on the same network can take full
> control of the device. Use it on a bench or a trusted network only.

## What's in the package

| File | What it is |
|---|---|
| `amplify-image-raspberrypi3-64.img` | The SD card image. This is the file you flash. |
| `amplify-image-raspberrypi3-64.img.bmap` | Block map. Lets `bmaptool` on Linux flash much faster. Optional. |
| `SHA256SUMS` | Checksums, to confirm the download isn't corrupted. |
| `BUILD-INFO.txt` | Exactly what was built: source commits and build date. Include it in bug reports. |
| `packages.txt` | Every software package in the image, with its version. |
| `README.md` | This guide. |

## What you need

- A Raspberry Pi 3 Model B or B+
- A microSD card, **4GB or larger** (everything on it will be erased)
- A Waveshare 11.9inch Touch Monitor, with its HDMI cable and USB-C cable
- A 5V / 2.5A micro-USB power supply for the Pi
- An Ethernet cable to your network. Wi-Fi is not set up on this image,
  and you need the network to log in.

## 1. Check the download (optional)

From inside the unzipped folder:

- **Linux:** `sha256sum -c SHA256SUMS`
- **macOS:** `shasum -a 256 -c SHA256SUMS`
- **Windows (PowerShell):** `Get-FileHash amplify-image-raspberrypi3-64.img`,
  then compare the result with the matching line in `SHA256SUMS`.

Each file should report `OK`, or show a matching hash on Windows.

## 2. Flash the SD card

Pick the section for your computer. **Raspberry Pi Imager** works the
same way on all three and is the easiest choice. Download it from
<https://www.raspberrypi.com/software/>.

### Any OS: Raspberry Pi Imager

1. Insert the SD card and start Raspberry Pi Imager.
2. **Device:** choose *Raspberry Pi 3*.
3. **Operating System:** scroll to the bottom and choose
   **Use custom**, then select `amplify-image-raspberrypi3-64.img`.
4. **Storage:** choose your SD card. Check the size so you don't pick
   another drive.
5. Click **Next**. When asked about **OS customisation**, choose **No**.
   Its settings only apply to Raspberry Pi OS and do nothing here.
6. Confirm, then wait for writing and verification to finish.

[balenaEtcher](https://etcher.balena.io/) also works: *Flash from file* →
select the `.img` → select the SD card → *Flash!*

### Linux: command line

1. Find the SD card's device name. Run `lsblk` before and after inserting
   the card; the new disk is the card (for example `/dev/sdb` or
   `/dev/mmcblk0`). **Use the whole disk, not a partition like
   `/dev/sdb1`.** Writing to the wrong disk destroys its data.
2. Unmount any partitions the desktop mounted automatically:

   ```sh
   sudo umount /dev/sdX?*    # replace sdX with your device
   ```

3. Flash it with **bmaptool** (fastest; `apt install bmap-tools`, or
   `dnf install bmap-tools`). It uses the `.bmap` file automatically:

   ```sh
   sudo bmaptool copy amplify-image-raspberrypi3-64.img /dev/sdX
   ```

   Or with **dd**, which is available everywhere but slower:

   ```sh
   sudo dd if=amplify-image-raspberrypi3-64.img of=/dev/sdX \
       bs=4M conv=fsync oflag=direct status=progress
   ```

4. Run `sync`, then remove the card.

### macOS: command line

1. Find the SD card with `diskutil list`. Look for the external disk
   matching your card's size, for example `/dev/disk4`. **Writing to the
   wrong disk destroys its data.**
2. Unmount it (unmount, don't eject):

   ```sh
   diskutil unmountDisk /dev/diskN
   ```

3. Write the image. Using `rdiskN` (note the `r`) is much faster than
   `diskN`:

   ```sh
   sudo dd if=amplify-image-raspberrypi3-64.img of=/dev/rdiskN bs=4m
   ```

   `dd` shows nothing while it works. Press **Ctrl+T** to see progress.

4. Eject the card: `diskutil eject /dev/diskN`

### Windows

Use Raspberry Pi Imager or balenaEtcher, as described above. Windows has no
built-in tool for writing raw disk images.

After flashing, Windows may say **"You need to format the disk in drive X:
before you can use it."** Click **Cancel**. Don't format it! The card holds
Linux partitions that Windows can't read; that's expected.

## 3. Connect and boot

1. Insert the SD card into the Pi.
2. Connect the monitor's **HDMI** cable to the Pi.
3. Connect the monitor's **USB-C** cable to one of the Pi's USB ports.
   This carries touch input.
4. Connect **Ethernet**.
5. Connect the Pi's power supply last.

The first boot takes longer than later ones. After about a minute the Amp
interface should fill the screen.

## 4. Test checklist

Work through these and note anything that doesn't match:

- [ ] The Amp UI appears full-screen. Note whether it's the right way up
      and the right way round.
- [ ] Touch works, and touches land where you tap.
- [ ] Navigating the pages works (sidebar → Now Playing, Channel,
      Equalizer, Levels).
- [ ] Audio plays.
- [ ] The UI comes back by itself after a reboot.

## 5. Logging in

The Pi announces itself on the network as **`raspberrypi3-64.local`**.
From a computer on the same network:

```sh
ssh root@raspberrypi3-64.local
```

When asked for a password, just press Enter.

If the name can't be found:

- **Windows:** `.local` names need Bonjour, which comes with iTunes or
  Apple's "Bonjour Print Services". Without it, use the IP address.
- **Any OS:** look up the Pi's IP address in your router's list of
  connected devices (it's listed as `raspberrypi3-64`), then
  `ssh root@<ip-address>`.

Windows 10 and later include `ssh` in PowerShell. PuTTY works too.

### Useful commands on the Pi

```sh
systemctl status amp           # is the app running?
journalctl -u amp -b           # app logs since this boot
systemctl restart amp          # restart the app
aplay -l                       # list sound devices
cat /etc/os-release            # image version
poweroff                       # shut down cleanly before unplugging
```

### If the screen is rotated wrongly

Rotation is set through the app's service. For example, to rotate by 90
degrees (other values: `180`, `270`):

```sh
mkdir -p /etc/systemd/system/amp.service.d
printf '[Service]\nEnvironment=QT_QPA_EGLFS_ROTATION=90\n' \
    > /etc/systemd/system/amp.service.d/rotation.conf
systemctl daemon-reload && systemctl restart amp
```

To undo it, delete that file and run the same last line again. Please
report which value was correct, so it can be built into the image.

## Reporting a problem

Please include:

- `BUILD-INFO.txt` from this package
- What you did, what you expected, and what happened instead
- A photo of the screen, if relevant
- If you can log in, the output of `journalctl -u amp -b --no-pager`
