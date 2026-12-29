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
