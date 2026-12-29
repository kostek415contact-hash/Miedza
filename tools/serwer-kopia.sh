#!/bin/sh
# Włącza codzienną kopię serwera Miedzy. Uruchamia go tools/serwer.sh; można też
# uruchomić ręcznie WEWNĄTRZ kontenera.
# Wyłączenie: systemctl disable --now miedza-backup.timer
set -eu
BIN=${BIN_DIR:-/usr/local/sbin}
UNITS=${UNIT_DIR:-/etc/systemd/system}
DIR=${MIEDZA_DIR:-/opt/miedza}
[ -e /etc/pve ] && { echo "To jest host Proxmox. Wejdź do kontenera: pct enter NUMER"; exit 1; }
[ -x "$DIR/pocketbase" ] || { echo "Najpierw zainstaluj serwer (serwer.sh)."; exit 1; }

# ustawienia właściciela zostają przy kolejnej instalacji
[ -f "$DIR/kopia.conf" ] || cat > "$DIR/kopia.conf" <<'CONF'
# Druga kopia poza tym serwerem. Puste = tylko kopia tutaj.
# Folder (np. udział sieciowy), w którym leży pusty plik .miedza-kopie:
#   SECOND=/mnt/kopie
# albo inny komputer przez SSH z kluczem bez hasła:
#   SECOND=uzytkownik@192.168.1.50:kopie/miedza
SECOND=
# Ile codziennych kopii trzymać (ustawiane też z aplikacji).
KEEP_DAILY=7
CONF

cat > "$BIN/miedza-backup" <<'BACKUP'
#!/bin/sh
# miedza-backup               robi kopię, sprawdza ją i wysyła drugą
# miedza-backup before        kopia przed operacją, żeby dało się ją cofnąć
# miedza-backup check [PLIK]  sprawdza, czy z kopii wstaje serwer
set -eu
DIR=${MIEDZA_DIR:-/opt/miedza}
CHECK_PORT=${MIEDZA_CHECK_PORT:-8096}
B=$DIR/backups
umask 077
SECOND=""
KEEP_DAILY=7
[ -f "$DIR/kopia.conf" ] && . "$DIR/kopia.conf"

latest() { ls "$B"/daily/miedza-*.tar.gz 2>/dev/null | sort | tail -n 1; }

# rozpakowuje kopię obok i uruchamia z niej drugi serwer na innym porcie
check() {
  t=$(mktemp -d)
  ok=""
  if tar -xzf "$1" -C "$t" && [ -s "$t/pb_data/data.db" ]; then
    "$DIR/pocketbase" serve --http=127.0.0.1:"$CHECK_PORT" --dir="$t/pb_data" \
      --migrationsDir="$t/pb_migrations" >"$t/log" 2>&1 &
    pid=$!
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
      sleep 1
      kill -0 "$pid" 2>/dev/null || break
      curl -fsS --noproxy 127.0.0.1 "http://127.0.0.1:$CHECK_PORT/api/health" \
        >/dev/null 2>&1 && { ok=1; break; }
    done
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -rf "$t"
  [ -n "$ok" ]
}

if [ "${1:-}" = check ]; then
  f=${2:-$(latest)}
  [ -n "$f" ] || { echo "Nie ma jeszcze żadnej kopii."; exit 1; }
  check "$f" || { echo "ZŁA KOPIA: $f" >&2; exit 1; }
  echo "Kopia dobra, serwer z niej wstaje: $f"
  exit 0
fi

mkdir -p "$B/daily" "$B/weekly" "$B/monthly" "$B/before"
day=$(date +%F)
out=$B/daily/miedza-$day.tar.gz
[ "${1:-}" != before ] || out=$B/before/miedza-$(date +%Y-%m-%d-%H%M%S).tar.gz

# na chwilę zatrzymujemy serwer, żeby baza była spójna
stopped=""
trap '[ -z "$stopped" ] || systemctl start miedza; rm -f "$out.tmp"' EXIT
stopped=1
systemctl stop miedza
tar -czf "$out.tmp" -C "$DIR" --exclude=pb_data/backups pb_data pb_migrations
systemctl start miedza
stopped=""

check "$out.tmp" || { echo "BŁĄD: z kopii nie wstaje serwer" >&2; exit 1; }
mv "$out.tmp" "$out"

prune() { ls "$1"/miedza-*.tar.gz 2>/dev/null | sort -r | tail -n +"$(($2 + 1))" | while read -r old; do rm -f -- "$old"; done; }
if [ "${1:-}" = before ]; then
  prune "$B/before" 3
  echo "Kopia: $out"
  exit 0
fi

# pierwsza kopia tygodnia i miesiąca zostaje dłużej
for f in "$B/weekly/miedza-$(date +%G-W%V).tar.gz" "$B/monthly/miedza-$(date +%Y-%m).tar.gz"; do
  [ -e "$f" ] || cp "$out" "$f"
done
prune "$B/daily" "$KEEP_DAILY"
prune "$B/weekly" 4
prune "$B/monthly" 3
echo "Kopia: $out"

# aplikacja pokazuje, czy druga kopia działa
rm -f "$DIR/druga.ok"
case "$SECOND" in
  "")
    echo "UWAGA: kopia jest tylko na tym serwerze. Ustaw SECOND w $DIR/kopia.conf" ;;
  *:*)
    host=${SECOND%%:*} path=${SECOND#*:}
    scp -q -o BatchMode=yes "$out" "$SECOND/" ||
      { echo "BŁĄD: druga kopia się nie udała ($SECOND)" >&2; exit 1; }
    ssh -o BatchMode=yes "$host" "cd '$path' && ls miedza-*.tar.gz | sort -r | tail -n +15 | xargs -r rm -f --" ||
      echo "UWAGA: nie usunięto starych kopii na $host" >&2
    : >"$DIR/druga.ok"
    echo "Druga kopia: $SECOND" ;;
  *)
    # bez znacznika udział może być odmontowany, a kopia trafiłaby na ten dysk
    [ -e "$SECOND/.miedza-kopie" ] && cp "$out" "$SECOND/" ||
      { echo "BŁĄD: druga kopia się nie udała. Czy jest plik $SECOND/.miedza-kopie?" >&2; exit 1; }
    prune "$SECOND" 14
    : >"$DIR/druga.ok"
    echo "Druga kopia: $SECOND" ;;
esac
BACKUP

cat > "$BIN/miedza-restore" <<'RESTORE'
#!/bin/sh
# miedza-restore PLIK — przywraca kopię. Obecne dane zostają obok.
set -eu
DIR=${MIEDZA_DIR:-/opt/miedza}
PORT=${MIEDZA_PORT:-8095}
f=${1:-}
if [ ! -f "$f" ]; then
  echo "Użycie: miedza-restore PLIK. Kopie:"
  ls "$DIR"/backups/*/miedza-*.tar.gz 2>/dev/null || echo "  brak"
  exit 1
fi
"$(dirname "$0")/miedza-backup" check "$f"
if [ "${YES:-}" != 1 ]; then
  printf 'Dane na serwerze zostaną zastąpione kopią. Wpisz "tak": '
  read -r answer
  [ "$answer" = tak ] || { echo "Nic nie zmieniłem."; exit 1; }
fi

healthy() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    curl -fsS --noproxy 127.0.0.1 "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && return 0
    sleep 1
  done
  return 1
}

t=$(mktemp -d "$DIR/restore.XXXXXX")
tar -xzf "$f" -C "$t"
old=$DIR/pb_data.before-restore-$(date +%Y%m%d-%H%M%S)
systemctl stop miedza
mv "$DIR/pb_data" "$old"
mv "$t/pb_data" "$DIR/pb_data"
rm -rf "$t"
id miedza >/dev/null 2>&1 && chown -R miedza:miedza "$DIR/pb_data"
if systemctl start miedza && healthy; then
  echo "Przywrócono. Poprzednie dane: $old"
else
  echo "Serwer nie wstał, wracam do poprzednich danych." >&2
  systemctl stop miedza
  mv "$DIR/pb_data" "$old.nieudane"
  mv "$old" "$DIR/pb_data"
  systemctl start miedza
  exit 1
fi
RESTORE
chmod 755 "$BIN/miedza-backup" "$BIN/miedza-restore"

cat > "$UNITS/miedza-backup.service" <<UNIT
[Unit]
Description=Kopia serwera Miedzy

[Service]
Type=oneshot
ExecStart=$BIN/miedza-backup
UNIT
cat > "$UNITS/miedza-backup.timer" <<'UNIT'
[Unit]
Description=Codzienna kopia serwera Miedzy

[Timer]
OnCalendar=*-*-* 02:40
RandomizedDelaySec=10min
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now miedza-backup.timer
echo "Codzienna kopia włączona. Teraz: miedza-backup   Sprawdzenie: miedza-backup check"
