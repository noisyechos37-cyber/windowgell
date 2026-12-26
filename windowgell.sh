#!/bin/bash
# windowgell - everything in one file.
#   bash windowgell.sh            shows a menu
#   bash windowgell.sh build      makes the ISO (on Linux Mint or Debian 13, 64-bit PC)
#   bash windowgell.sh install    adds windowgell to a Linux startup menu (no USB)
#   bash windowgell.sh share      makes a folder to upload or give to family
set -euo pipefail

do_build() (
# Not on Debian 13 (for example Linux Mint)? Build inside a Debian 13 container.
if ! grep -q '^VERSION_CODENAME=trixie$' /etc/os-release; then
  DIR="$HOME/windowgell-build"
  if [ -e "$DIR" ]; then
    echo "$DIR already exists. Remove it first:  sudo rm -rf $DIR"
    exit 1
  fi
  if ! command -v docker >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y docker.io
  fi
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  mkdir -p "$DIR"
  if sudo docker run --rm --privileged \
      -v "$SELF":/windowgell.sh:ro -v "$DIR":/out debian:trixie bash -c '
        apt-get update && apt-get install -y sudo || exit 1
        bash /windowgell.sh build
        rc=$?
        cp /root/windowgell-build/build.log /root/windowgell-build/*.iso /out/ 2>/dev/null
        exit $rc'; then
    sudo chown -R "$(id -u):$(id -g)" "$DIR"
    echo "DONE! Your ISO is in: $DIR"
    exit 0
  fi
  echo "Build failed. Check the messages above and $DIR/build.log"
  exit 1
fi

DIR="$HOME/windowgell-build"
if [ -e "$DIR" ]; then
  echo "$DIR already exists. Remove it first:  sudo rm -rf $DIR"
  exit 1
fi

sudo apt-get update
sudo apt-get install -y live-build

mkdir -p "$DIR"
cd "$DIR"

lb config \
  --distribution trixie \
  --architectures amd64 \
  --archive-areas "main contrib non-free-firmware" \
  --debian-installer none \
  --image-name windowgell \
  --iso-volume windowgell \
  --iso-application windowgell \
  --bootappend-live "boot=live components hostname=windowgell username=family"

# ---- Apps that come with windowgell (add or remove names here) ----
cat > config/package-lists/windowgell.list.chroot <<'LIST'
kde-plasma-desktop
sddm
plasma-nm
plasma-pa
powerdevil
bluedevil
dolphin
konsole
kate
ark
okular
gwenview
firefox-esr
libreoffice
vlc
calamares
calamares-settings-debian
firmware-linux
firmware-iwlwifi
firmware-realtek
firmware-atheros
sudo
papirus-icon-theme
kdialog
plasma-discover
plasma-discover-backend-flatpak
flatpak
timeshift
LIST

INC=config/includes.chroot
mkdir -p $INC/etc/xdg/autostart $INC/usr/local/bin $INC/usr/share/windowgell config/hooks/normal

# ---- Mac-style window buttons (top left) ----
cat > $INC/etc/xdg/kwinrc <<'CONF'
[org.kde.kdecoration2]
ButtonsOnLeft=XIA
ButtonsOnRight=
CONF

# ---- Desktop layout: top menu bar + centered dock with Start button ----
cat > $INC/usr/share/windowgell/layout.js <<'JS'
panels().forEach(function (p) { p.remove(); });

var bar = new Panel;
bar.location = "top";
bar.height = 30;
bar.addWidget("org.kde.plasma.appmenu");
bar.addWidget("org.kde.plasma.panelspacer");
bar.addWidget("org.kde.plasma.systemtray");
bar.addWidget("org.kde.plasma.digitalclock");

var dock = new Panel;
dock.location = "bottom";
dock.height = 52;
dock.alignment = "center";
dock.lengthMode = "fit";
dock.floating = true;
dock.addWidget("org.kde.plasma.kickoff");
var tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
  "applications:org.kde.dolphin.desktop",
  "applications:firefox-esr.desktop",
  "applications:systemsettings.desktop"
]);
JS

# Applies the layout once, the first time each person logs in
cat > $INC/usr/local/bin/windowgell-layout <<'SH'
#!/bin/sh
DONE="$HOME/.config/windowgell-layout-done"
[ -e "$DONE" ] && exit 0
for i in $(seq 1 30); do
  sleep 2
  if dbus-send --session --print-reply --dest=org.kde.plasmashell /PlasmaShell \
       org.kde.PlasmaShell.evaluateScript \
       string:"$(cat /usr/share/windowgell/layout.js)" >/dev/null 2>&1; then
    mkdir -p "$HOME/.config" && touch "$DONE"
    exit 0
  fi
done
SH
chmod 755 $INC/usr/local/bin/windowgell-layout

cat > $INC/etc/xdg/autostart/windowgell-layout.desktop <<'DESK'
[Desktop Entry]
Type=Application
Name=windowgell layout
Exec=/usr/local/bin/windowgell-layout
OnlyShowIn=KDE;
DESK

# ---- Look: icons, wallpaper, and a Windows/Mac button switch ----
cat > $INC/etc/xdg/kdeglobals <<'CONF'
[Icons]
Theme=Papirus
CONF

cat > $INC/usr/share/windowgell/wallpaper.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
  <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#0b2a5b"/><stop offset="0.55" stop-color="#2563a8"/><stop offset="1" stop-color="#7b5cc4"/>
  </linearGradient></defs>
  <rect width="1920" height="1080" fill="url(#g)"/>
  <path d="M0 800 C480 640 960 960 1920 700 V1080 H0 Z" fill="#ffffff" opacity="0.10"/>
</svg>
SVG

cat >> $INC/usr/share/windowgell/layout.js <<'JS'

desktops().forEach(function (d) {
  d.wallpaperPlugin = "org.kde.image";
  d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
  d.writeConfig("Image", "file:///usr/share/windowgell/wallpaper.svg");
});
JS

cat > $INC/usr/local/bin/windowgell-buttons <<'SH'
#!/bin/sh
choice=$(kdialog --title windowgell --menu "Where should window buttons go?" \
  mac "Left, like a Mac" win "Right, like Windows") || exit 0
if [ "$choice" = mac ]; then left=XIA; right=; else left=; right=IAX; fi
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft "$left"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight "$right"
dbus-send --session --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure
SH
chmod 755 $INC/usr/local/bin/windowgell-buttons

mkdir -p $INC/usr/share/applications
cat > $INC/usr/share/applications/windowgell-buttons.desktop <<'DESK'
[Desktop Entry]
Type=Application
Name=Windows or Mac buttons
Exec=/usr/local/bin/windowgell-buttons
Icon=preferences-system-windows
Categories=Settings;
DESK

# ---- Windows programs (Wine) and more apps in the app store (Flathub) ----
cat > config/hooks/normal/0200-windowgell-extras.hook.chroot <<'HOOK'
#!/bin/sh
set -e
dpkg --add-architecture i386
apt-get update
apt-get install -y wine wine64 wine32:i386
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
HOOK
chmod 755 config/hooks/normal/0200-windowgell-extras.hook.chroot

# ---- Name the system windowgell ----
cat > config/hooks/normal/0100-windowgell.hook.chroot <<'HOOK'
#!/bin/sh
set -e
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="windowgell 1.0"/' /usr/lib/os-release
HOOK
chmod 755 config/hooks/normal/0100-windowgell.hook.chroot

sudo lb build 2>&1 | tee build.log

ISO=$(ls "$DIR"/windowgell*.iso 2>/dev/null | head -n 1 || true)
if [ -n "$ISO" ]; then
  echo "DONE! Your ISO is: $ISO"
else
  echo "Build failed. Check the end of $DIR/build.log"
  exit 1
fi
)

do_install() (
command -v update-grub >/dev/null || [ -x /usr/sbin/update-grub ] || {
  echo "This computer doesn't have update-grub, so this script can't be used."; exit 1; }

# Look for the ISO next to this script, then in Downloads, then in the build folder
HERE=$(cd "$(dirname "$0")" && pwd)
ISO=${1:-}
if [ -z "$ISO" ]; then
  for f in "$HERE"/windowgell*.iso "$HOME"/Downloads/windowgell*.iso "$HOME"/windowgell-build/windowgell*.iso; do
    if [ -f "$f" ]; then ISO=$f; break; fi
  done
fi
[ -f "$ISO" ] || { echo "windowgell ISO not found. Put it in the same folder as this script."; exit 1; }

sudo cp "$ISO" /windowgell.iso

# Find the kernel files inside the ISO
MNT=$(mktemp -d)
sudo mount -o loop,ro /windowgell.iso "$MNT"
KERNEL=$(cd "$MNT" && ls live/vmlinuz* | head -n 1)
INITRD=$(cd "$MNT" && ls live/initrd* | head -n 1)
sudo umount "$MNT"
rmdir "$MNT"

UUID=$(sudo grub-probe --target=fs_uuid /windowgell.iso)
P=$(sudo grub-mkrelpath /windowgell.iso)

sudo tee /etc/grub.d/41_windowgell >/dev/null <<ENTRY
#!/bin/sh
exec tail -n +3 \$0
menuentry "windowgell" {
  search --no-floppy --fs-uuid --set=root $UUID
  loopback loop $P
  linux (loop)/$KERNEL boot=live components findiso=$P hostname=windowgell username=family
  initrd (loop)/$INITRD
}
ENTRY
sudo chmod 755 /etc/grub.d/41_windowgell
sudo update-grub

echo "Done. Restart and pick 'windowgell' in the startup menu (hold Shift or tap Esc if it's hidden)."
echo "To undo:  sudo rm /etc/grub.d/41_windowgell /windowgell.iso && sudo update-grub"
)

do_share() (
HERE=$(cd "$(dirname "$0")" && pwd)
ISO=$(ls "$HOME"/windowgell-build/windowgell*.iso 2>/dev/null | head -n 1 || true)
[ -f "$ISO" ] || { echo "Build the ISO first."; exit 1; }

OUT="$HOME/windowgell-download"
mkdir -p "$OUT"
cp "$ISO" "$OUT/windowgell.iso"
cp "$HERE/$(basename "$0")" "$OUT/windowgell.sh"

cat > "$OUT/README.txt" <<'TXT'
windowgell - how to set it up

Easiest way to try it (Windows, Mac or Linux PC):
  Open windowgell.iso in VirtualBox. Give it 4 GB of memory.
  (Apple Silicon Macs: this ISO is for ordinary 64-bit PCs and won't run well.)

Already using Linux, no USB stick:
  1. Put windowgell.iso and windowgell.sh in the same folder.
  2. Open a terminal there and type:   bash windowgell.sh install
  3. Restart and pick "windowgell".

If asked to log in:  name family, password live
Back up your files before installing. Don't erase the disk that holds the ISO.
TXT

(cd "$OUT" && sha256sum windowgell.iso windowgell.sh > SHA256SUMS)
echo "Ready to share: $OUT"
ls -lh "$OUT"
)

CHOICE=${1:-}
if [ -z "$CHOICE" ]; then
  echo "windowgell"
  echo "  1) Build the ISO"
  echo "  2) Add to this computer's startup menu (no USB)"
  echo "  3) Make a folder to share"
  read -rp "Type 1, 2 or 3 and press Enter: " CHOICE
fi

case "$CHOICE" in
  1|build)   do_build ;;
  2|install) do_install "${2:-}" ;;
  3|share)   do_share ;;
  *) echo "Unknown choice: $CHOICE"; exit 1 ;;
esac
