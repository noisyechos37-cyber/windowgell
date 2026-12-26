#!/bin/bash
# Builds the windowgell live/installer ISO. Run on Debian 13 "trixie" (64-bit PC):
#   bash build-windowgell.sh
set -euo pipefail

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
