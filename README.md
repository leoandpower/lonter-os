# Lonter OS 1.0 "Aurora"

A stripped, BIOS-bootable Debian live ISO with an XFCE desktop themed to feel
like Windows 11, built for **Limbo X86 on Android**. It includes:

- Custom **Lonter OS** branding, Plymouth boot animation and boot menu
- A **"Verbose boot log"** boot entry, plus a **Boot Log** app in the menu
- **XFCE** with a dark, centered, Windows 11-ish panel + custom bloom wallpaper
- **Full Linux terminal** (`bash`, `sudo`, `apt`, `curl`, `wget`, `git`, ...)
- **Firefox ESR** and NetworkManager for internet access
- **Wine** (32- and 64-bit) for many Windows `.exe` programs
- **Java 21** and a Minecraft launcher helper
- BIOS **and** hybrid-USB boot (no UEFI needed)

> This is a **Linux distribution**, not a kernel written from scratch. That is
> deliberate: it is the only realistic way to run Linux programs, Wine and
> Minecraft together.

## Build it (GitHub Actions — works from a phone)

1. Create a new **public or private** GitHub repository.
2. Push this folder to it (branch `main`).
3. Open **Actions → Build Lonter OS ISO → Run workflow**.
4. Wait ~30–60 minutes. Download the **lonter-os-iso** artifact, unzip it.
5. You get `lonter-os-YYYYMMDD-amd64.iso` and its `.sha256`.

Pushing a tag like `v1.0` also creates a GitHub Release with the ISO attached.

## Build it locally (needs root + internet)

Debian or Ubuntu host:

```bash
sudo ./build.sh
# -> dist/lonter-os-YYYYMMDD-amd64.iso
```

Requirements: `debootstrap`, `squashfs-tools`, `xorriso`, `isolinux`,
`syslinux-utils`, `rsync`, `git`, ~8 GB free disk.

## Boot it in Limbo X86

| Setting | Value |
|---|---|
| Architecture | **x86_64** |
| Machine | pc (default) |
| BIOS | **on** (legacy BIOS, not UEFI) |
| CD-ROM | attach the `.iso` |
| Hard disk | optional (only for persistence) |
| RAM | **2048 MB+** (3072 recommended) |
| VGA | std |
| Network | user / slirp |
| CPU | 1–2 cores |

Boot menu:

- **Lonter OS 1.0 (Live)** — splash animation
- **Lonter OS - Verbose boot log** — watch the real boot log
- **Lonter OS - Safe graphics** — if you get a black screen (`nomodeset`)

First boot under software emulation can take **several minutes**. Be patient.

## Login

| | |
|---|---|
| User | `lonter` |
| Password | `lonter` |
| root | `lonter` |
| sudo | passwordless for `lonter` |

Autologin is enabled, so you land on the desktop directly.

## Minecraft Java Edition

Java 21 is preinstalled. Lonter OS does **not** bundle TLauncher (third-party,
not redistributable). Download it inside the OS and save the `.jar` to
`~/Downloads`, then launch **Minecraft** from the menu — the helper finds and
runs it, or simply:

```bash
java -jar ~/Downloads/TLauncher*.jar
```

**Performance warning:** Limbo emulates x86 in software. Minecraft will launch
but will be very slow, possibly unplayable. A native Android Java launcher will
always beat an x86 emulator for this.

## Windows programs

```bash
wine /path/to/setup.exe
wine ~/Downloads/app.exe
```

Many programs work; some don't. That's Wine, not a full Windows.

## Add software / internet

NetworkManager runs the network. Once online:

```bash
sudo apt update
sudo apt install vlc gimp python3 neofetch
```

`~/.config` changes are kept in RAM only. To keep files between reboots, use a
live-boot **persistence** partition labelled `persistence` and add
`persistence` to the kernel `APPEND` line.

## What's in the box

```
build.sh                  one-command ISO build
config/packages.list      exact package set (required)
config/optional.list      best-effort extras (Wine, picom, Inter font)
overlay/                  every Lonter file baked into the image
  etc/os-release          branding
  etc/lightdm/            autologin
  etc/skel/.config/xfce4/ panel + theme defaults
  usr/share/plymouth/     boot animation
  usr/share/backgrounds/  wallpaper
  usr/local/bin/          lonter-* helpers
iso/isolinux.cfg          BIOS boot menu
.github/workflows/        GitHub Actions ISO build + release
```

## Honest limitations

- Not every `.exe` runs; Wine compatibility varies.
- "Runs every kind of code" is not a thing: no Android, macOS or iOS binaries.
- Software CPU emulation in Limbo is slow; expect a usable-but-sluggish desktop.
- The Win11 GTK theme is fetched at build time. If GitHub is unreachable the
  build still succeeds, falling back to Papirus icons and the default theme.
