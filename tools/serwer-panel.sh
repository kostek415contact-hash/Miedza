#!/bin/sh
# Panel serwera w aplikacji: stan, kopie, ponowne uruchomienie, aktualizacje,
# nocne poprawki i cofanie. Uruchamia go tools/serwer.sh WEWNĄTRZ kontenera.
# Wyłączenie: systemctl disable --now miedza-panel.path miedza-panel.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
DIR=${MIEDZA_DIR:-/opt/miedza}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "$DIR/pocketbase" ] || { echo "Najpierw zainstaluj serwer (serwer.sh)."; exit 1; }

# katalog należy do roota (tu pisze root), prośby wpadają do do/
if id miedza >/dev/null 2>&1; then
  install -d -o root -g miedza -m 750 "$DIR/panel"
  install -d -o miedza -g miedza -m 700 "$DIR/panel/do"
else
  install -d -m 700 "$DIR/panel" "$DIR/panel/do"
fi

# zapis operacji dla aplikacji; wspólny dla panelu i nocnych poprawek
cat > "$BIN/miedza-note" <<'NOTE'
#!/bin/sh
# miedza-note NAZWA ok|failed [KOPIA_SPRZED]
P=${MIEDZA_DIR:-/opt/miedza}/panel
printf '%s %s %s %s\n' "$(date +%s)" "$1" "$2" "${3:--}" >>"$P/history"
tail -n 20 "$P/history" >"$P/history.tmp" && mv "$P/history.tmp" "$P/history"
NOTE

# nowsza wersja PocketBase, tylko ta wskazana w wydaniu Miedzy
cat > "$BIN/miedza-pocketbase" <<'POCKETBASE'
#!/bin/sh
set -eu
DIR=${MIEDZA_DIR:-/opt/miedza}
PORT=${MIEDZA_PORT:-8095}
want=$(head -c 20 "$DIR/pocketbase.ver" 2>/dev/null | tr -d ' \n' || true)
printf '%s\n' "$want" | grep -qxE '[0-9]+\.[0-9]+\.[0-9]+' || { echo "Nie znam nowej wersji." >&2; exit 1; }
BASE=${POCKETBASE_URL:-https://ganigeorgiev.com/meta/pocketbase/pocketbase/download/v$want}
case "$(uname -m)" in
  x86_64) arch=amd64 ;; aarch64) arch=arm64 ;;
  *) echo "Nieobsługiwany procesor." >&2; exit 1 ;;
esac
zip=pocketbase_${want}_linux_$arch.zip
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/$zip" "$BASE/$zip"
curl -fsSL -o "$tmp/checksums.txt" "$BASE/checksums.txt"
(cd "$tmp" && grep " $zip\$" checksums.txt | sha256sum -c - >/dev/null)
unzip -q "$tmp/$zip" pocketbase -d "$tmp"
healthy() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    curl -fsS --noproxy 127.0.0.1 "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && return 0
    sleep 1
  done
  return 1
}
systemctl stop miedza
cp -p "$DIR/pocketbase" "$DIR/pocketbase.old"
install -m 755 "$tmp/pocketbase" "$DIR/pocketbase"
if systemctl start miedza && healthy; then
  echo "PocketBase $want"
else
  echo "Serwer nie wstał, wracam do poprzedniej wersji." >&2
  systemctl stop miedza
  mv "$DIR/pocketbase.old" "$DIR/pocketbase"
  systemctl start miedza
  exit 1
fi
POCKETBASE

# poprawki systemu w nocy, zawsze po kopii
cat > "$BIN/miedza-nocne" <<'NIGHT'
#!/bin/sh
BIN=$(dirname "$0")
if "$BIN/miedza-backup" before >/dev/null 2>&1 && apt-get update >/dev/null 2>&1 &&
  DEBIAN_FRONTEND=noninteractive apt-get -y upgrade >/dev/null 2>&1; then
  "$BIN/miedza-note" nightly ok
else
  "$BIN/miedza-note" nightly failed
fi
NIGHT
chmod 755 "$BIN/miedza-note" "$BIN/miedza-pocketbase" "$BIN/miedza-nocne"

cat > "$BIN/miedza-panel" <<'PANEL'
#!/bin/sh
# Wykonuje prośby z aplikacji i zapisuje stan serwera.
set -u
DIR=${MIEDZA_DIR:-/opt/miedza}
BIN=$(dirname "$0")
P=$DIR/panel
last=""

# kopia sprzed operacji; bez niej operacji nie robimy
before() {
  saved=$("$BIN/miedza-backup" before 2>/dev/null | sed -n 's|^Kopia: .*/backups/||p')
  [ -n "$saved" ]
}
# wynik ostatniej operacji i wpis do historii
done_as() {
  last="$1 $2"
  "$BIN/miedza-note" "$1" "$2" "${3:--}"
}
known_copy() {
  printf '%s\n' "$1" | grep -qxE '(daily|weekly|monthly|before|wipe)/miedza-[0-9W-]+\.tar\.gz' &&
    [ -f "$DIR/backups/$1" ]
}
restore() { YES=1 "$BIN/miedza-restore" "$DIR/backups/$1" >/dev/null 2>&1; }

# tylko znane nazwy; z pliku czytamy wyłącznie wartość sprawdzoną wzorcem
for name in restore undo keep nightly snapshot backup update pocketbase system restart status; do
  f=$P/do/$name
  [ -f "$f" ] && [ ! -L "$f" ] || { [ -e "$f" ] || [ -L "$f" ] && rm -f "$f"; continue; }
  arg=$(head -c 100 "$f")
  rm -f "$f"
  saved=""
  case "$name" in
    backup) "$BIN/miedza-backup" >/dev/null 2>&1 && done_as backup ok || done_as backup failed ;;
    snapshot)
      # kopia przed czyszczeniem bazy, trzymana osobno, żeby szybko nie znikła
      if before && mkdir -p "$DIR/backups/wipe" && cp "$DIR/backups/$saved" "$DIR/backups/wipe/"; then
        ls "$DIR"/backups/wipe/miedza-*.tar.gz | sort -r | tail -n +4 | while read -r old; do rm -f -- "$old"; done
        done_as snapshot ok
      else
        done_as snapshot failed
      fi ;;
    update)
      before && "$BIN/miedza-update" teraz >/dev/null 2>&1 &&
        done_as update ok "$saved" || done_as update failed ;;
    pocketbase)
      before && "$BIN/miedza-pocketbase" >/dev/null 2>&1 &&
        done_as pocketbase ok "$saved" || done_as pocketbase failed ;;
    system)
      before && apt-get update >/dev/null 2>&1 &&
        DEBIAN_FRONTEND=noninteractive apt-get -y upgrade >/dev/null 2>&1 &&
        done_as system ok || done_as system failed ;;
    restart) systemctl restart miedza && done_as restart ok || done_as restart failed ;;
    restore)
      known_copy "$arg" && before && restore "$arg" &&
        done_as restore ok "$saved" || done_as restore failed ;;
    undo)
      # cofa tylko to, co da się cofnąć: przywrócenie i nową wersję PocketBase
      set -- $(awk '$3 == "ok" && ($2 == "restore" || $2 == "pocketbase" || $2 == "undo")' "$P/history" 2>/dev/null | tail -n 1)
      case "${2:-}" in
        restore)
          known_copy "${4:-}" && restore "$4" && done_as undo ok || done_as undo failed ;;
        pocketbase)
          if [ -f "$DIR/pocketbase.old" ] && systemctl stop miedza &&
            mv "$DIR/pocketbase.old" "$DIR/pocketbase" && systemctl start miedza; then
            sleep 2
            # starsza wersja może nie czytać nowszej bazy: wtedy wraca też kopia
            curl -fsS --noproxy 127.0.0.1 "http://127.0.0.1:${MIEDZA_PORT:-8095}/api/health" >/dev/null 2>&1 ||
              { known_copy "${4:-}" && restore "$4"; }
            done_as undo ok
          else
            done_as undo failed
          fi ;;
        *) done_as undo failed ;;
      esac ;;
    keep)
      case "$arg" in
        7|14|30)
          if grep -q '^KEEP_DAILY=' "$DIR/kopia.conf" 2>/dev/null; then
            sed -i "s/^KEEP_DAILY=.*/KEEP_DAILY=$arg/" "$DIR/kopia.conf"
          else
            echo "KEEP_DAILY=$arg" >>"$DIR/kopia.conf"
          fi ;;
      esac ;;
    nightly)
      case "$arg" in
        on) systemctl enable --now miedza-nocne.timer >/dev/null 2>&1 && : >"$P/nightly" ;;
        off) systemctl disable --now miedza-nocne.timer >/dev/null 2>&1; rm -f "$P/nightly" ;;
      esac ;;
  esac
done

# nieznane prośby usuwamy, inaczej systemd uruchamiałby panel bez końca
for f in "$P"/do/*; do
  case "${f##*/}" in
    restore|undo|keep|nightly|snapshot|backup|update|pocketbase|system|restart|status) ;;
    *) rm -f -- "$f" ;;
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
  keep=$(sed -n 's/^KEEP_DAILY=\([0-9]\{1,3\}\)$/\1/p' "$DIR/kopia.conf" 2>/dev/null | tail -n 1)
  printf '"keep":%s,' "${keep:-7}"
  printf '"nightly":%s,' "$([ -e "$P/nightly" ] && echo true || echo false)"
  second=none
  grep -qE '^SECOND=.+' "$DIR/kopia.conf" 2>/dev/null && second=failed
  [ -e "$DIR/druga.ok" ] && second=ok
  printf '"second":"%s",' "$second"
  printf '"pocketbaseWanted":"%s",' "$(head -c 20 "$DIR/pocketbase.ver" 2>/dev/null | tr -cd '0-9.')"
  printf '"history":['
  sep=""
  while read -r when what result saved; do
    printf '%s{"time":%s,"name":"%s","ok":%s}' "$sep" "$when" "$what" \
      "$([ "$result" = ok ] && echo true || echo false)"
    sep=,
  done 2>/dev/null <"$P/history" || true
  printf '],'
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
cat > "$UNITS/miedza-nocne.service" <<UNIT
[Unit]
Description=Nocne poprawki systemu serwera Miedzy

[Service]
Type=oneshot
ExecStart=$BIN/miedza-nocne
UNIT
cat > "$UNITS/miedza-nocne.timer" <<'UNIT'
[Unit]
Description=Nocne poprawki systemu serwera Miedzy

[Timer]
OnCalendar=*-*-* 03:30
RandomizedDelaySec=15min

[Install]
WantedBy=timers.target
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
