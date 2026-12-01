# Amplify in QEMU: testing on a computer

This package runs the Amplify image in a virtual machine, with no Raspberry
Pi needed. You get the same software as on the Pi: the Amp app starts on
its own in a window sized like the real 11.9" panel.

| Package | Runs on | Speed |
|---|---|---|
| `amplify-qemu-qemuarm64-…` | **Mac with Apple Silicon** (M1 or later), arm64 Linux | Near-native (hardware virtualization) |
| `amplify-qemu-qemux86-64-…` | x86-64 Linux PC | Near-native (KVM), UI rendered by the host GPU |

> **This is a test image.** The `root` account has **no password**. The
> virtual machine is only reachable from your own computer
> (`localhost`), so this is safe on a normal desktop.

## 1. Install QEMU (once)

**macOS:** install [Homebrew](https://brew.sh), then in Terminal:

```sh
brew install qemu zstd
```

**Linux (Debian/Ubuntu):**

```sh
sudo apt install qemu-system-x86 zstd    # qemux86-64 package
sudo apt install qemu-system-arm zstd    # qemuarm64 package
```

On Linux you also need permission to use KVM. If the script warns about
it, run `sudo usermod -aG kvm $USER`, then log out and back in.

## 2. Start it

Unzip the package, then in a terminal, inside the unzipped folder:

```sh
bash run-qemu.sh
```

The first start takes a few extra seconds to prepare the disk. A window
opens and the Amp interface appears after the system boots, in about 10–30
seconds.

- **Mouse clicks act as touch input.**
- The terminal you started it from shows the system console.
- **To quit:** close the window, or press **Ctrl-A**, then **X** in the
  terminal.

Changes you make inside the virtual machine are kept between runs. To
start again from the original image, run `RESET=1 bash run-qemu.sh`.

## 3. Log in

While it's running, from another terminal on the same computer:

```sh
ssh -p 2222 root@localhost
```

When asked for a password, just press Enter. You can also log in as `root`
on the console in the terminal that started QEMU.

Useful commands inside:

```sh
systemctl status amp           # is the app running?
journalctl -u amp -b           # app logs since this boot
systemctl restart amp          # restart the app
poweroff                       # shut down the virtual machine
```

`ssh` may warn that the host key changed after `RESET=1` or a new
package. That's expected: run `ssh-keygen -R "[localhost]:2222"` and
connect again.

## Options

Put these in front of the command, for example `RES=1280x800 bash run-qemu.sh`:

| Option | Default | What it does |
|---|---|---|
| `RES` | `1480x320` | Window/screen size, `WIDTHxHEIGHT` |
| `SSH_PORT` | `2222` (or the next free port) | Port for `ssh -p … root@localhost`. The script prints the one it uses |
| `CTRL_PORT` | `50051` (or the next free port) | Port where Amp's control service is reachable |
| `MEM`, `SMP` | `2048`, `4` | Memory (MB) and CPU cores for the VM |
| `GL` | Linux `1`, Mac `0` | `1`: render with your graphics card; `0`: software rendering |
| `AUDIO` | automatic | Sound output (`coreaudio`, `pipewire`, `pa`, `alsa`), or `none` |
| `RESET` | `0` | `1`: throw away changes made inside the VM |
| `DISPLAY_BACKEND` | Linux `gtk`, Mac `cocoa` | `none`: no window (headless; reach it over SSH) |

## What this does and doesn't test

The app, its UI, audio playback, the control service and the system
around them run here exactly as built for the Pi.

What it **can't** test, because it needs the real hardware: the Pi's
graphics driver, the Waveshare panel's resolution and rotation, its touch
controller, and the Pi's audio output.

On a **Mac**, QEMU can't use the graphics card for the virtual machine, so
the UI is drawn by Qt's software renderer instead of the GPU path used on
the Pi. It looks the same for normal UI, but graphical effects (shaders)
won't appear. On Linux with `GL=1`, the UI uses the same GPU rendering path
as the Pi.

## Troubleshooting

| Problem | Fix |
|---|---|
| `qemu-system-… not found` | Install QEMU (step 1). |
| `port is already in use` / `Could not set up host forwarding` | Another VM is running, or the port is taken: `SSH_PORT=2223 CTRL_PORT=50052 bash run-qemu.sh` |
| Very slow, script warns "no hardware acceleration" | Wrong package for this computer (see the table at the top), or on Linux: KVM permission (step 1). |
| No sound | Check your computer's volume and output device, or try another `AUDIO=` driver. Sound comes out wherever your computer plays sound. |
| Black window, app never appears | Log in (step 3) and check `journalctl -u amp -b`. On Linux, try `GL=0`. |

When reporting a problem, include `BUILD-INFO.txt` from this package and
the output of `journalctl -u amp -b --no-pager`.
