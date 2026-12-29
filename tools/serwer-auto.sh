#!/bin/sh
# Włącza aktualizację serwera Miedzy co 10 minut. Uruchamia go tools/serwer.sh;
# można też uruchomić ręcznie WEWNĄTRZ kontenera.
# Wyłączenie: systemctl disable --now miedza-update.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "${MIEDZA_DIR:-/opt/miedza}/pocketbase" ] || { echo "Najpierw zainstaluj serwer (serwer.sh)."; exit 1; }

cat > "$BIN/miedza-update" <<'UPDATE'
#!/bin/sh
# Pobiera uprawnienia i kolekcje z ostatniego wydania. Nie aktualizuje
# samego PocketBase ani systemu.
set -eu
DIR=${MIEDZA_DIR:-/opt/miedza}
DATA=$DIR/pb_data
PORT=${MIEDZA_PORT:-8095}
BASE=${RELEASE_URL:-https://github.com/kostek415contact-hash/Miedza/releases/latest/download}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL -o "$tmp/SHA256SUMS" "$BASE/SHA256SUMS"
curl -fsSL -o "$tmp/miedza-serwer.tar.gz" "$BASE/miedza-serwer.tar.gz"
(cd "$tmp" && grep ' [ *]*miedza-serwer.tar.gz$' SHA256SUMS | sha256sum -c - >/dev/null)
mkdir "$tmp/new"
tar -xzf "$tmp/miedza-serwer.tar.gz" -C "$tmp/new"

# którą wersję PocketBase sprawdziło wydanie; instaluje ją dopiero przycisk
[ ! -f "$tmp/new/pocketbase.ver" ] || cp "$tmp/new/pocketbase.ver" "$DIR/pocketbase.ver"

# tylko nowe pliki; już wykonanych nie zmieniamy
new=""
for f in "$tmp"/new/*.js; do
  name=$(basename "$f")
  [ "$name" = miedza.pb.js ] && continue
  [ -e "$DIR/pb_migrations/$name" ] || new="$new $name"
done
hook=""
if [ -f "$tmp/new/miedza.pb.js" ] && [ -d "$DIR/pb_hooks" ] &&
  ! cmp -s "$tmp/new/miedza.pb.js" "$DIR/pb_hooks/miedza.pb.js"; then
  hook=1
  cp "$tmp/new/miedza.pb.js" "$DIR/pb_hooks/miedza.pb.js"
  chmod 644 "$DIR/pb_hooks/miedza.pb.js"
fi
rm -f "$tmp/new/miedza.pb.js"
if [ -z "$new" ]; then
  [ -z "$hook" ] || systemctl restart miedza
  echo "Serwer jest aktualny."
  exit 0
fi
# nieudanej aktualizacji nie powtarzamy co 10 minut: każda próba zatrzymuje serwer
failed="$DIR/nieudana-aktualizacja"
sum=$(sha256sum "$tmp/miedza-serwer.tar.gz" | cut -d' ' -f1)
if [ -z "${1:-}" ] && [ "$(cat "$failed" 2>/dev/null)" = "$sum" ]; then
  echo "To wydanie już się nie przyjęło. Ponowna próba: miedza-update teraz"
  exit 0
fi

healthy() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && return 0
    sleep 1
  done
  return 1
}

# kopia bazy sprzed zmiany
systemctl stop miedza
rm -rf "$DIR/kopia-przed-aktualizacja"
mkdir "$DIR/kopia-przed-aktualizacja"
cp -p "$DATA"/data.db* "$DIR/kopia-przed-aktualizacja/"
for name in $new; do
  cp "$tmp/new/$name" "$DIR/pb_migrations/$name"
  chmod 644 "$DIR/pb_migrations/$name"
done

if systemctl start miedza && healthy; then
  rm -f "$failed"
  echo "Zaktualizowano:$new"
else
  echo "Serwer nie wstał, cofam zmiany." >&2
  echo "$sum" >"$failed"
  systemctl stop miedza
  for name in $new; do rm -f "$DIR/pb_migrations/$name"; done
  rm -f "$DATA"/data.db*
  cp -p "$DIR"/kopia-przed-aktualizacja/data.db* "$DATA"/
  systemctl start miedza
  exit 1
fi
UPDATE
chmod 755 "$BIN/miedza-update"

cat > "$UNITS/miedza-update.service" <<EOF
[Unit]
Description=Aktualizacja serwera Miedzy
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=$BIN/miedza-update
EOF
cat > "$UNITS/miedza-update.timer" <<'EOF'
[Unit]
Description=Częsta aktualizacja serwera Miedzy

[Timer]
OnCalendar=*:0/10
RandomizedDelaySec=1min
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable miedza-update.timer
systemctl restart miedza-update.timer
echo "Automatyczna aktualizacja serwera włączona (co 10 minut)."
# przed pierwszym wydaniem z plikiem serwera nie ma jeszcze czego pobrać
"$BIN/miedza-update" || echo "Na razie nie ma czego pobrać. Zegar spróbuje ponownie."
