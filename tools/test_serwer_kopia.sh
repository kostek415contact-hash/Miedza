#!/bin/sh
# Test of backup and restore on a real PocketBase, in a temporary directory.
# Usage: sh tools/test_serwer_kopia.sh PATH_TO_POCKETBASE
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
root=$(mktemp -d)
port=8195
url=http://127.0.0.1:$port
export MIEDZA_DIR=$root/miedza MIEDZA_PORT=$port MIEDZA_CHECK_PORT=8196
export BIN_DIR=$root/bin UNIT_DIR=$root/units
mkdir -p "$MIEDZA_DIR/pb_data" "$BIN_DIR" "$UNIT_DIR" "$root/fake" "$root/second"
cp "$1" "$MIEDZA_DIR/pocketbase"
chmod +x "$MIEDZA_DIR/pocketbase"
cp -r "$here/server/pb_migrations" "$MIEDZA_DIR/pb_migrations"

# stands in for systemd: starts and stops only the server of this test
cat > "$root/fake/systemctl" <<FAKE
#!/bin/sh
case "\$1 \${2:-}" in
  "start miedza")
    "$MIEDZA_DIR/pocketbase" serve --http=127.0.0.1:$port --dir="$MIEDZA_DIR/pb_data" \\
      --migrationsDir="$MIEDZA_DIR/pb_migrations" >>"$root/log" 2>&1 &
    echo \$! >"$root/pid" ;;
  "stop miedza")
    [ -f "$root/pid" ] || exit 0
    pid=\$(cat "$root/pid"); rm "$root/pid"; kill "\$pid" 2>/dev/null || true
    while kill -0 "\$pid" 2>/dev/null; do sleep 0.2; done ;;
esac
FAKE
chmod +x "$root/fake/systemctl"
PATH=$root/fake:$PATH
trap 'systemctl stop miedza; rm -rf "$root"' EXIT

wait_up() { for _ in $(seq 1 20); do curl -fsS --noproxy 127.0.0.1 $url/api/health >/dev/null 2>&1 && return; sleep 0.5; done; return 1; }
account() {
  curl -s -o /dev/null -w '%{http_code}' --noproxy 127.0.0.1 $url/api/collections/users/auth-with-password \
    -H 'content-type: application/json' -d '{"identity":"a@example.com","password":"long test password"}'
}
fail() { echo "FAILED: $*" >&2; exit 1; }

systemctl start miedza; wait_up
curl -fsS -o /dev/null --noproxy 127.0.0.1 $url/api/collections/users/records -H 'content-type: application/json' \
  -d '{"email":"a@example.com","password":"long test password","passwordConfirm":"long test password"}'
sh "$here/tools/serwer-kopia.sh" >/dev/null
[ -f "$UNIT_DIR/miedza-backup.timer" ] || fail "no timer"

"$BIN_DIR/miedza-backup" | grep -q UWAGA || fail "no warning without a second copy"
f=$(ls "$MIEDZA_DIR"/backups/daily/*.tar.gz)
"$BIN_DIR/miedza-backup" check >/dev/null || fail "good copy rejected"
echo broken >"$root/broken.tar.gz"
"$BIN_DIR/miedza-backup" check "$root/broken.tar.gz" >/dev/null 2>&1 && fail "broken copy accepted"
wait_up || fail "server not running after backup"

echo "SECOND=$root/second" >"$MIEDZA_DIR/kopia.conf"
"$BIN_DIR/miedza-backup" >/dev/null 2>&1 && fail "second copy without the marker"
touch "$root/second/.miedza-kopie"
"$BIN_DIR/miedza-backup" >/dev/null || fail "second copy"
ls "$root"/second/miedza-*.tar.gz >/dev/null || fail "no second copy"

# old copies go, the newest seven stay
for d in 01 02 03 04 05 06 07 08 09 10; do cp "$f" "$MIEDZA_DIR/backups/daily/miedza-2000-01-$d.tar.gz"; done
"$BIN_DIR/miedza-backup" >/dev/null
[ "$(ls "$MIEDZA_DIR"/backups/daily | wc -l)" = 7 ] || fail "retention"

# lose the data, then bring it back
f=$(ls "$MIEDZA_DIR"/backups/weekly/*.tar.gz)
systemctl stop miedza; rm -rf "$MIEDZA_DIR/pb_data"; mkdir "$MIEDZA_DIR/pb_data"
systemctl start miedza; wait_up
[ "$(account)" = 400 ] || fail "account still there"
YES=1 "$BIN_DIR/miedza-restore" "$f" >/dev/null || fail "restore"
[ "$(account)" = 200 ] || fail "account not restored"
echo "backup and restore: OK"

# the panel: kept copies, a new PocketBase, undo and the history
sh "$here/tools/serwer-panel.sh" >/dev/null 2>&1
ask() { printf '%s' "${2:-}" >"$MIEDZA_DIR/panel/do/$1"; "$BIN_DIR/miedza-panel"; }
last() { tail -n 1 "$MIEDZA_DIR/panel/history" | cut -d' ' -f2,3; }
status() { cat "$MIEDZA_DIR/panel/status.json"; }

ask keep 14; status | grep -q '"keep":14' || fail "keep"
ask keep '7; rm -rf /'; status | grep -q '"keep":14' || fail "keep took anything"
status | grep -q '"second":"ok"' || fail "second copy not reported"
status | python3 -I -c 'import json,sys; json.load(sys.stdin)' || fail "status is not JSON"

ask restore "weekly/$(basename "$f")"; [ "$(last)" = "restore ok" ] || fail "panel restore"
ask undo; [ "$(last)" = "undo ok" ] || fail "undo of a restore"
ask restore '../../etc/passwd'; [ "$(last)" = "restore failed" ] || fail "path accepted"

case "$(uname -m)" in x86_64) arch=amd64 ;; *) arch=arm64 ;; esac
mkdir "$root/pb"
(cd "$root/pb" && cp "$MIEDZA_DIR/pocketbase" . &&
  python3 -I -m zipfile -c "pocketbase_9.9.9_linux_$arch.zip" pocketbase && rm pocketbase &&
  sha256sum "pocketbase_9.9.9_linux_$arch.zip" >checksums.txt)
echo 9.9.9 >"$MIEDZA_DIR/pocketbase.ver"
export POCKETBASE_URL="file://$root/pb"
ask pocketbase; [ "$(last)" = "pocketbase ok" ] || fail "new PocketBase"
[ -f "$MIEDZA_DIR/pocketbase.old" ] || fail "old PocketBase not kept"
ask undo; [ "$(last)" = "undo ok" ] || fail "undo of PocketBase"
wait_up || fail "server not running after undo"
[ "$(account)" = 200 ] || fail "account lost"
status | python3 -I -c 'import json,sys; assert len(json.load(sys.stdin)["history"]) >= 5' || fail "history"
ask snapshot; [ "$(last)" = "snapshot ok" ] || fail "snapshot"
ls "$MIEDZA_DIR"/backups/wipe/miedza-*.tar.gz >/dev/null || fail "no copy before a wipe"
status | grep -q '"file":"wipe/' || fail "copy before a wipe not listed"
echo x >"$MIEDZA_DIR/panel/do/unknown"; "$BIN_DIR/miedza-panel"
[ ! -e "$MIEDZA_DIR/panel/do/unknown" ] || fail "unknown request stays"
echo "panel: OK"
