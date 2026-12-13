# Running Lonter OS in Limbo X86

Limbo PC Emulator is a QEMU port for Android. It uses **software CPU
emulation** (TCG), so everything is slower than on a PC. These settings are
the known-good baseline.

## Create the machine

1. Open Limbo → **Create new machine**.
2. **Architecture:** `x86_64`.
3. **Machine type:** `pc` (i440fx, default).
4. **BIOS:** leave the default legacy BIOS enabled.
   Do **not** choose UEFI — the ISO is BIOS/El Torito only.
5. **CPU:** 1 core is safest; 2 if your phone allows it.
6. **RAM:** 2048 MB minimum, 3072 MB if the phone has 6 GB+.
7. **Hard disk:** none for a pure live session. Add one only for persistence.
8. **CD-ROM:** select the downloaded `lonter-os-*.iso`.
9. **VGA:** `std`.
10. **Network:** user-mode / slirp (optional, needed for internet).
11. **Sound:** AC97 or HDA if you want audio.

## Boot

Start the machine. The menu appears after a few seconds:

- **Lonter OS 1.0 (Live)** — animated splash
- **Lonter OS - Verbose boot log** — full boot log on the text console
- **Lonter OS - Safe graphics** — add this if X fails to start

If you see `No bootable device`, the CD-ROM image is not attached, or the ISO
was not fully downloaded (check the SHA-256).

If boot hangs at the splash for more than ~10 minutes, power off and try the
**Safe graphics** entry.

## Inside the OS

- Autologin as `lonter` (password `lonter`).
- Panel at the bottom: Whisker menu, pinned apps, task list, tray, clock.
- Right-click the desktop → **Desktop Settings** to change the wallpaper.
- Network icon in the tray manages Wi-Fi/ethernet (slirp appears as wired).
- **Boot Log** in the menu shows `journalctl -b` and `dmesg`.
- Terminal: `xfce4-terminal`, or the pinned launcher.

## Persistence

1. Add a second disk in Limbo and boot a Linux ISO or use `gparted` on the live
   system to create one ext4 partition labelled exactly `persistence`.
2. Put a file `/persistence.conf` on it containing:
   ```
   / union
   ```
3. Reboot and add `persistence` to the kernel command line (press Tab at the
   boot menu, or edit the ISO's `isolinux.cfg` before building).

Without persistence, everything you change lives in RAM and vanishes on
power-off.

## Performance tips

- Keep the emulated resolution low (1024×768 or 1280×720).
- Allocate the most RAM Limbo allows without killing Android.
- Disable desktop effects: the build ships `picom` but it is not enabled by
  default. Do not enable compositing on a slow phone.
- Close Firefox before launching Minecraft.
- Give the first boot several minutes; `systemd` + X take a while under TCG.

## Getting the ISO onto the phone

The GitHub Actions artifact is a `.zip`. Download it in a browser, then unzip
with any file manager (or `unzip` in Termux) and point Limbo's CD-ROM picker at
the `.iso`.
