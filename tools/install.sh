#!/bin/sh
# Installs for the current user. Run it from the unpacked "bundle" folder.
set -e
src=$(cd "$(dirname "$0")" && pwd)
[ -x "$src/miedza" ] || { echo "Brak programu w $src"; exit 1; }
dst="$HOME/.local/opt/miedza"
mkdir -p "$(dirname "$dst")" "$HOME/.local/share/applications"
rm -rf "$dst.new" "$dst.old"
cp -r "$src" "$dst.new"
# swap only after the copy succeeded
if [ -e "$dst" ]; then mv "$dst" "$dst.old"; fi
mv "$dst.new" "$dst"
rm -rf "$dst.old"
cat > "$HOME/.local/share/applications/pl.miedza.miedza.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Miedza
Comment=Ewidencja gospodarstwa
Exec="$dst/miedza"
Icon=$dst/miedza.svg
Categories=Office;
StartupWMClass=pl.miedza.miedza
DESKTOP
echo "Zainstalowano. Program jest w menu jako Miedza."
