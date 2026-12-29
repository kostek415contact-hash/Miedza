#!/bin/sh
# Panel serwera w aplikacji: stan, kopia na żądanie, ponowne uruchomienie,
# aktualizacja. Uruchamia go tools/serwer.sh WEWNĄTRZ kontenera.
# Wyłączenie: systemctl disable --now miedza-panel.path miedza-panel.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
DIR=${MIEDZA_DIR:-/opt/miedza}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "$DIR/pocketbase" ] || { echo "Najpierw zainstaluj serwer (serwer.sh)."; exit 1; }

# katalog należy do roota (tu pisze root), prośby wpadają do do/
install -d -o root -g miedza -m 750 "$DIR/panel"
install -d -o miedza -g miedza -m 700 "$DIR/panel/do"

cat > "$BIN/miedza-panel" <<'PANEL'
#!/bin/sh
# Wykonuje prośby z aplikacji i zapisuje stan serwera.
set -u
DIR=${MIEDZA_DIR:-/opt/miedza}
BIN=$(dirname "$0")
P=$DIR/panel
last=""

# tylko znane nazwy; z pliku czytamy wyłącznie nazwę kopii, sprawdzoną wzorcem
for name in restore backup update system restart status; do
  f=$P/do/$name
  [ -f "$f" ] && [ ! -L "$f" ] || { [ -e "$f" ] || [ -L "$f" ] && rm -f "$f"; continue; }
  arg=$(head -c 100 "$f")
  rm -f "$f"
  case "$name" in
    backup) "$BIN/miedza-backup" >/dev/null 2>&1 && last="backup ok" || last="backup failed" ;;
    update) "$BIN/miedza-update" teraz >/dev/null 2>&1 && last="update ok" || last="update failed" ;;
    system)
      apt-get update >/dev/null 2>&1 && DEBIAN_FRONTEND=noninteractive apt-get -y upgrade >/dev/null 2>&1 &&
        last="system ok" || last="system failed" ;;
    restart) systemctl restart miedza && last="restart ok" || last="restart failed" ;;
    restore)
      if printf '%s\n' "$arg" | grep -qxE '(daily|weekly|monthly)/miedza-[0-9W-]+\.tar\.gz' &&
        [ -f "$DIR/backups/$arg" ]; then
        YES=1 "$BIN/miedza-restore" "$DIR/backups/$arg" >/dev/null 2>&1 &&
          last="restore ok" || last="restore failed"
      else
        last="restore failed"
      fi ;;
  esac
done

json() { sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\000-\010\013-\037' | tr '\t' ' '; }
size() { du -sk "$1" 2>/dev/null | awk '{print $1 * 1024}'; }
[ -n "$last" ] && printf '%s %s\n' "$(date +%s)" "$last" > "$P/last"
{
  printf '{"at":%s,' "$(date +%s)"
  since=$(systemctl show miedza -p ActiveEnterTimestamp --value 2>/dev/null)
  printf '"since":%s,' "$(date -d "$since" +%s 2>/dev/null || echo 0)"
  printf '"pocketbase":"%s",' "$("$DIR/pocketbase" --version 2>/dev/null | awk '{print $NF}' | json)"
  printf '"data":%s,' "$(size "$DIR/pb_data" || echo 0)"
  printf '"files":%s,' "$(size "$DIR/pb_data/storage" | grep . || echo 0)"
  df -Pk "$DIR" | awk 'NR==2 {printf "\"disk\":%.0f,\"diskFree\":%.0f,", $2*1024, $4*1024}'
  printf '"packages":%s,' "$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst ')"
  printf '"last":"%s",' "$(cat "$P/last" 2>/dev/null | json)"
  printf '"backups":['
  sep=""
  for f in $(ls -t "$DIR"/backups/*/miedza-*.tar.gz 2>/dev/null); do
    printf '%s{"file":"%s","size":%s,"time":%s}' "$sep" "${f#"$DIR/backups/"}" \
      "$(stat -c %s "$f")" "$(stat -c %Y "$f")"
    sep=,
  done
  printf '],"log":['
  sep=""
  journalctl -u miedza -n 20 --no-pager -o short 2>/dev/null | json | while IFS= read -r line; do
    printf '%s"%s"' "$sep" "$line"
    sep=,
  done
  printf ']}\n'
} > "$P/status.tmp"
chmod 640 "$P/status.tmp"
chgrp miedza "$P/status.tmp" 2>/dev/null || true
mv "$P/status.tmp" "$P/status.json"
PANEL
chmod 755 "$BIN/miedza-panel"

cat > "$UNITS/miedza-panel.service" <<UNIT
[Unit]
Description=Panel serwera Miedzy

[Service]
Type=oneshot
ExecStart=$BIN/miedza-panel
UNIT
cat > "$UNITS/miedza-panel.path" <<UNIT
[Unit]
Description=Prośby z aplikacji Miedza

[Path]
DirectoryNotEmpty=$DIR/panel/do

[Install]
WantedBy=multi-user.target
UNIT
cat > "$UNITS/miedza-panel.timer" <<'UNIT'
[Unit]
Description=Stan serwera Miedzy

[Timer]
OnBootSec=1min
OnUnitActiveSec=15min

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now miedza-panel.path miedza-panel.timer
"$BIN/miedza-panel" || echo "UWAGA: nie zapisałem stanu serwera."
echo "Panel serwera w aplikacji włączony."
