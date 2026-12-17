#!/usr/bin/env bash
# =============================================================================
#  Lonter OS ISO builder
#  Stripped Debian live ISO, BIOS-only (Limbo X86 friendly), XFCE Win11 theme,
#  Wine, Java 21, custom Plymouth boot animation.
#
#  Run as root on Debian/Ubuntu with internet:
#      sudo ./build.sh
#  Output: dist/lonter-os-YYYYMMDD-amd64.iso
# =============================================================================
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD="${BUILD_DIR:-$ROOT/.build}"
CHROOT="$BUILD/chroot"
ISODIR="$BUILD/iso"
STAGE="$BUILD/stage"
DIST="$ROOT/dist"
SUITE="${SUITE:-trixie}"
ARCH="amd64"
MIRROR="${MIRROR:-http://deb.debian.org/debian}"
SECURITY="${SECURITY:-http://security.debian.org/debian-security}"
ISO_LABEL="LONTER_OS"
ISO_NAME="lonter-os-$(date -u +%Y%m%d)-amd64.iso"

export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C
umask 022

log()  { printf '\033[1;34m[lonter]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[lonter]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[lonter]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run me as root: sudo ./build.sh"
chmod +x "$ROOT/build.sh"

# ---------------------------------------------------------------- host tools
need_install=""
for t in debootstrap mksquashfs xorriso rsync curl git; do
  command -v "$t" >/dev/null 2>&1 || need_install="yes"
done
if [ ! -e /usr/lib/ISOLINUX/isolinux.bin ] && [ ! -e /usr/lib/isolinux/isolinux.bin ]; then
  need_install="yes"
fi
if [ -n "$need_install" ]; then
  log "installing host build dependencies"
  apt-get update
  apt-get install -y --no-install-recommends \
    debootstrap squashfs-tools xorriso isolinux syslinux-common syslinux-utils \
    rsync curl git ca-certificates
fi

# ---------------------------------------------------------------- mount trap
cleanup() {
  for m in dev/pts dev proc sys; do
    mountpoint -q "$CHROOT/$m" 2>/dev/null && umount -lf "$CHROOT/$m" || true
  done
}
trap cleanup EXIT INT TERM

# ---------------------------------------------------------------- debootstrap
if [ ! -x "$CHROOT/bin/bash" ]; then
  log "debootstrap $SUITE/$ARCH (first run, takes a few minutes)"
  mkdir -p "$BUILD"
  if ! debootstrap --arch="$ARCH" --variant=minbase \
        --include=ca-certificates "$SUITE" "$CHROOT" "$MIRROR"; then
    # Older hosts (e.g. Ubuntu 24.04) ship a debootstrap that predates trixie.
    warn "system debootstrap failed; fetching upstream debootstrap"
    rm -rf "$CHROOT"
    git clone --depth 1 https://salsa.debian.org/installer-team/debootstrap.git \
      "$BUILD/debootstrap-src" || die "cannot fetch upstream debootstrap"
    "$BUILD/debootstrap-src/debootstrap" --arch="$ARCH" --variant=minbase \
      --include=ca-certificates "$SUITE" "$CHROOT" "$MIRROR" \
      || die "debootstrap failed"
  fi
fi

log "mounting pseudo filesystems"
mkdir -p "$CHROOT/proc" "$CHROOT/sys" "$CHROOT/dev/pts"
mountpoint -q "$CHROOT/proc"    || mount -t proc  proc "$CHROOT/proc"
mountpoint -q "$CHROOT/sys"     || mount -t sysfs sys  "$CHROOT/sys"
mountpoint -q "$CHROOT/dev"     || mount --bind /dev     "$CHROOT/dev"
mountpoint -q "$CHROOT/dev/pts" || mount --bind /dev/pts "$CHROOT/dev/pts"

if [ -s /etc/resolv.conf ]; then
  cp -L /etc/resolv.conf "$CHROOT/etc/resolv.conf"
else
  echo 'nameserver 1.1.1.1' > "$CHROOT/etc/resolv.conf"
fi

# ---------------------------------------------------------------- apt config
cat > "$CHROOT/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR $SUITE-updates main contrib non-free non-free-firmware
deb $SECURITY $SUITE-security main contrib non-free non-free-firmware
EOF

cat > "$CHROOT/etc/apt/apt.conf.d/99lonter" <<'EOF'
APT::Install-Recommends "false";
APT::Install-Suggests "false";
Acquire::Languages "none";
EOF

mkdir -p "$CHROOT/etc/dpkg/dpkg.cfg.d"
cat > "$CHROOT/etc/dpkg/dpkg.cfg.d/01-lonter" <<'EOF'
path-exclude=/usr/share/doc/*
path-exclude=/usr/share/man/*
path-exclude=/usr/share/info/*
path-exclude=/usr/share/groff/*
path-exclude=/usr/share/locale/*
path-include=/usr/share/locale/en*
path-include=/usr/share/locale/locale.alias
EOF

printf '#!/bin/sh\nexit 101\n' > "$CHROOT/usr/sbin/policy-rc.d"
chmod +x "$CHROOT/usr/sbin/policy-rc.d"

# ---------------------------------------------------------------- packages
log "enabling i386 for 32-bit Windows apps (Wine)"
chroot "$CHROOT" dpkg --add-architecture i386
chroot "$CHROOT" apt-get update

mapfile -t PKGS < <(grep -vE '^[[:space:]]*(#|$)' "$ROOT/config/packages.list")
log "installing ${#PKGS[@]} required packages (this is the long part)"
if ! chroot "$CHROOT" apt-get -y --no-install-recommends \
      -o Dpkg::Options::=--force-confold install "${PKGS[@]}"; then
  warn "bulk install failed, retrying package by package"
  for p in "${PKGS[@]}"; do
    chroot "$CHROOT" apt-get -y --no-install-recommends \
      -o Dpkg::Options::=--force-confold install "$p" \
      || warn "required package failed: $p"
  done
fi

if [ -f "$ROOT/config/optional.list" ]; then
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    case "$p" in \#*) continue ;; esac
    log "optional: $p"
    chroot "$CHROOT" apt-get -y --no-install-recommends \
      -o Dpkg::Options::=--force-confold install "$p" || warn "optional skipped: $p"
  done < "$ROOT/config/optional.list"
fi
chroot "$CHROOT" apt-get -f -y install || true

# ---------------------------------------------------------------- overlay
log "applying Lonter OS overlay"
cp -a "$ROOT/overlay/." "$CHROOT/"
chown -Rh root:root "$CHROOT/etc" "$CHROOT/usr"

# ---------------------------------------------------------------- themes
stage_theme() { # url dest
  local url="$1" dest="$2" tmp
  tmp="$(mktemp -d)"
  if git clone --depth 1 "$url" "$tmp" >/dev/null 2>&1; then
    local gtk
    gtk="$(find "$tmp" -type d -name gtk-3.0 -printf '%h\n' 2>/dev/null | head -n1)"
    if [ -n "$gtk" ]; then
      mkdir -p "$dest"
      cp -a "$gtk"/. "$dest"/
      log "theme OK: $url"
    fi
  else
    warn "theme clone failed: $url"
  fi
  rm -rf "$tmp"
}
mkdir -p "$STAGE"
if [ ! -d "$CHROOT/usr/share/themes/Win11/gtk-3.0" ]; then
  stage_theme "https://github.com/yeyushengfan258/Win11-gtk-theme" \
              "$CHROOT/usr/share/themes/Win11"
  [ -d "$CHROOT/usr/share/themes/Win11/gtk-3.0" ] || \
    stage_theme "https://github.com/B00merang-Project/Windows-11" \
                "$CHROOT/usr/share/themes/Win11"
fi
if [ ! -f "$CHROOT/usr/share/icons/Win11/index.theme" ]; then
  tmp="$(mktemp -d)"
  if git clone --depth 1 https://github.com/yeyushengfan258/Win11-icon-theme "$tmp" >/dev/null 2>&1; then
    icon_dir=""
    while IFS= read -r it; do
      d="$(dirname "$it")"
      if [ -d "$d/scalable" ] || [ -d "$d/48x48" ] || [ -d "$d/16x16" ]; then
        icon_dir="$d"; break
      fi
    done < <(find "$tmp" -name index.theme 2>/dev/null)
    if [ -n "$icon_dir" ]; then
      mkdir -p "$CHROOT/usr/share/icons/Win11"
      cp -a "$icon_dir"/. "$CHROOT/usr/share/icons/Win11"/
      log "icon theme OK"
    fi
  else
    warn "icon theme clone failed, using Papirus"
  fi
  rm -rf "$tmp"
fi

# ---------------------------------------------------------------- chroot config
log "configuring Lonter OS"
chroot "$CHROOT" env DEBIAN_FRONTEND=noninteractive HOME=/root bash -euo pipefail <<'CHROOT_EOF'
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen || true
locale-gen
update-locale LANG=en_US.UTF-8

ln -snf /usr/share/zoneinfo/UTC /etc/localtime
echo UTC > /etc/timezone

cat > /etc/default/keyboard <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="us"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

echo lonter > /etc/hostname
cat > /etc/hosts <<'EOF'
127.0.0.1 localhost lonter
::1       localhost ip6-localhost ip6-loopback
EOF

groupadd -f sudo
groupadd -f audio
groupadd -f video
groupadd -f plugdev
groupadd -f netdev
groupadd -f autologin
groupadd -f nopasswdlogin
id lonter >/dev/null 2>&1 || useradd -m -s /bin/bash \
  -G sudo,audio,video,plugdev,netdev,autologin,nopasswdlogin lonter
echo 'lonter:lonter' | chpasswd
echo 'root:lonter'   | chpasswd
echo 'lonter ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-lonter
chmod 440 /etc/sudoers.d/90-lonter
chown -R lonter:lonter /home/lonter

systemctl enable lightdm.service       >/dev/null 2>&1 || true
systemctl enable NetworkManager.service >/dev/null 2>&1 || true
systemctl set-default graphical.target  >/dev/null 2>&1 || true

if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  plymouth-set-default-theme -R lonter || update-initramfs -u -k all
else
  update-initramfs -u -k all
fi

gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true

rm -f /usr/sbin/policy-rc.d
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /tmp/* /var/tmp/*
: > /etc/machine-id
rm -f /var/lib/dbus/machine-id
CHROOT_EOF

# ---------------------------------------------------------------- squashfs
cleanup
trap - EXIT INT TERM

# Public resolvers for the live system (host resolv.conf may be a local stub).
printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$CHROOT/etc/resolv.conf"

log "building squashfs (zstd, this can take a while)"
rm -rf "$ISODIR"
mkdir -p "$ISODIR/live" "$ISODIR/isolinux" "$DIST"
mksquashfs "$CHROOT" "$ISODIR/live/filesystem.squashfs" \
  -noappend -comp zstd -Xcompression-level 19 -b 1M -no-progress -e boot

KERNEL="$(ls -1 "$CHROOT"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -n1)"
INITRD="$(ls -1 "$CHROOT"/boot/initrd.img-* 2>/dev/null | sort -V | tail -n1)"
[ -n "$KERNEL" ] || die "no kernel found in chroot"
[ -n "$INITRD" ] || die "no initrd found in chroot"
cp -L "$KERNEL" "$ISODIR/live/vmlinuz"
cp -L "$INITRD" "$ISODIR/live/initrd.img"

# ---------------------------------------------------------------- isolinux
ISOBIN="$(find /usr/lib -name isolinux.bin 2>/dev/null | head -n1)"
[ -n "$ISOBIN" ] || die "isolinux.bin not found (install isolinux)"
cp "$ISOBIN" "$ISODIR/isolinux/"
MBR="$(find /usr/lib -name isohdpfx.bin 2>/dev/null | head -n1)"
[ -n "$MBR" ] || die "isohdpfx.bin not found (install isolinux)"

MODDIR=""
for d in /usr/lib/syslinux/modules/bios /usr/lib/syslinux/modules/bios64 \
         /usr/lib/ISOLINUX /usr/lib/syslinux; do
  if [ -f "$d/vesamenu.c32" ] && [ -f "$d/ldlinux.c32" ]; then
    MODDIR="$d"
    break
  fi
done
if [ -z "$MODDIR" ]; then
  MODDIR="$(dirname "$(find /usr/lib -path '*/bios/*' -name vesamenu.c32 2>/dev/null | head -n1)")"
fi
[ -n "$MODDIR" ] && [ -f "$MODDIR/ldlinux.c32" ] || die "syslinux BIOS modules not found"
# vesamenu.c32 has DT_NEEDED on libutil.c32 and libcom32.c32; missing any of
# them makes isolinux print "Failed to load libcom32.c32" and drop to boot:.
for m in ldlinux.c32 libcom32.c32 libutil.c32 vesamenu.c32; do
  [ -f "$MODDIR/$m" ] || die "required syslinux BIOS module missing: $m (in $MODDIR)"
  cp "$MODDIR/$m" "$ISODIR/isolinux/"
done
for m in menu.c32 reboot.c32 poweroff.c32; do
  [ -f "$MODDIR/$m" ] && cp "$MODDIR/$m" "$ISODIR/isolinux/" || warn "optional syslinux module missing: $m"
done
for m in ldlinux.c32 libcom32.c32 libutil.c32 vesamenu.c32; do
  [ -f "$ISODIR/isolinux/$m" ] || die "$m missing from ISO"
done

cp "$ROOT/iso/isolinux.cfg" "$ISODIR/isolinux/isolinux.cfg"
cp "$ROOT/iso/README.txt"   "$ISODIR/README.txt" 2>/dev/null || true

# ---------------------------------------------------------------- ISO
log "creating hybrid BIOS ISO"
OUT="$DIST/$ISO_NAME"
rm -f "$OUT"
xorriso -as mkisofs \
  -iso-level 3 -r -J -joliet-long -V "$ISO_LABEL" \
  -isohybrid-mbr "$MBR" \
  -c isolinux/boot.cat \
  -b isolinux/isolinux.bin -no-emul-boot \
  -boot-load-size 4 -boot-info-table \
  -o "$OUT" "$ISODIR"

[ -s "$OUT" ] || die "ISO was not created"
( cd "$DIST" && sha256sum "$ISO_NAME" > "$ISO_NAME.sha256" )
log "done: $OUT ($(du -h "$OUT" | cut -f1))"
log "you can now boot it in Limbo X86 (BIOS, CD-ROM, x86_64)"
