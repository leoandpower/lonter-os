Lonter OS 1.0 "Aurora"
========================

This ISO is a stripped Debian live system with an XFCE desktop themed to
feel like Windows 11.

Default login
-------------
  user:     lonter
  password: lonter
  (autologin is enabled, so you normally go straight to the desktop)
  sudo is passwordless for the lonter user.

Boot menu entries
-----------------
  Lonter OS 1.0 (Live)          normal boot, splash animation
  Lonter OS - Verbose boot log  shows the real boot log on screen
  Lonter OS - Safe graphics     use if the screen stays black (nomodeset)

Running it in Limbo X86 (Android)
---------------------------------
  Architecture : x86_64
  Machine      : pc / default
  BIOS         : yes (do NOT use UEFI)
  CD-ROM       : attach this ISO
  RAM          : 2048 MB or more (3072 recommended)
  VGA          : std
  Network      : user / slirp (optional)
  Disk         : optional, only needed for persistence

Limbo emulates the CPU in software. First boot can take several minutes.
Minecraft Java inside Limbo will be very slow; it is included so it can be
launched and tested, not for comfortable gameplay.

Persistence (optional)
----------------------
  live-boot supports a writable partition labelled "persistence".
  Add "persistence" to the APPEND line and create a matching partition.

Everything in this ISO is Debian underneath. Add software with:
  sudo apt update && sudo apt install <package>
