#!/bin/sh
# Serwer synchronizacji Miedzy. Uruchom jako root WEWNĄTRZ kontenera z Debianem
# (nie na hoście Proxmox). Osobny katalog, usługa i port, więc może stać obok
# innych programów z PocketBase. Można uruchamiać wiele razy: kolejne
# uruchomienie zakłada następne konto.
set -eu
DIR=${MIEDZA_DIR:-/opt/miedza}
PORT=${MIEDZA_PORT:-8095}
VER=${VER:-0.43.3}
BASE=https://ganigeorgiev.com/meta/pocketbase/pocketbase/download/v$VER
SOURCE=${MIGRATION_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/server/pb_migrations}
AUTO=${AUTO_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/serwer-auto.sh}
BACKUP=${BACKUP_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/serwer-kopia.sh}
HOOKS=${HOOKS_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/server/pb_hooks}
PANEL=${PANEL_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/serwer-panel.sh}
MIGRATIONS="1798000000_miedza.js 1798100000_first_account.js 1798200000_photos.js 1798300000_files.js 1798400000_changes.js 1798500000_security.js 1798600000_roles.js 1798700000_levels.js 1798800000_herd_rules.js 1798900000_device_version.js 1799000000_presets.js 1799100000_password8.js"

fail() { echo "BŁĄD: $*" >&2; exit 1; }
[ -e /etc/pve ] && fail "to jest host Proxmox. Wejdź do kontenera: pct enter NUMER"
[ "$(id -u)" = 0 ] || fail "uruchom jako root"
command -v curl >/dev/null && command -v unzip >/dev/null ||
  { apt-get update && apt-get install -y curl unzip ca-certificates; }
id miedza >/dev/null 2>&1 ||
  useradd --system --home "$DIR" --shell /usr/sbin/nologin miedza
install -d -o miedza -g miedza -m 750 "$DIR" "$DIR/pb_data" "$DIR/pb_migrations" "$DIR/pb_hooks"

if [ ! -x "$DIR/pocketbase" ]; then
  case "$(uname -m)" in
    x86_64) arch=amd64 ;; aarch64) arch=arm64 ;;
    *) fail "nieobsługiwany procesor: $(uname -m)" ;;
  esac
  zip=pocketbase_${VER}_linux_$arch.zip
  tmp=$(mktemp -d)
  curl -fL -o "$tmp/$zip" "$BASE/$zip"
  curl -fL -o "$tmp/checksums.txt" "$BASE/checksums.txt"
  (cd "$tmp" && grep " $zip\$" checksums.txt | sha256sum -c -)
  unzip -q "$tmp/$zip" pocketbase -d "$tmp"
  install -m 755 "$tmp/pocketbase" "$DIR/pocketbase"
  rm -rf "$tmp"
fi

echo "$VER" >"$DIR/pocketbase.ver"

for m in $MIGRATIONS; do
  curl -fsSL -o "$DIR/pb_migrations/$m" "$SOURCE/$m"
  chmod 644 "$DIR/pb_migrations/$m"
done

curl -fsSL -o "$DIR/pb_hooks/miedza.pb.js" "$HOOKS/miedza.pb.js"
chmod 644 "$DIR/pb_hooks/miedza.pb.js"

cat > /etc/systemd/system/miedza.service <<UNIT
[Unit]
Description=Serwer Miedzy (PocketBase)
After=network-online.target
Wants=network-online.target

[Service]
User=miedza
WorkingDirectory=$DIR
ExecStart=$DIR/pocketbase serve --http=0.0.0.0:$PORT --dir=$DIR/pb_data --migrationsDir=$DIR/pb_migrations --hooksDir=$DIR/pb_hooks
Restart=always
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable miedza
systemctl restart miedza
url=http://127.0.0.1:$PORT
up=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -fsS "$url/api/health" >/dev/null 2>&1 && { up=1; break; }
  sleep 1
done
[ -n "$up" ] || fail "serwer nie wstał. Zobacz: journalctl -u miedza -n 30"

printf 'E-mail konta do aplikacji (sam Enter = bez konta, pierwsze utworzysz w aplikacji): '
read -r email || email=""
if [ -n "$email" ]; then
  printf 'Hasło (minimum 8 znaków, nie będzie widoczne): '
  stty -echo; read -r pass; stty echo; echo
  json() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
  # konto techniczne tylko na czas skryptu: hasło losowane, nigdzie nie zapisane
  admin=skrypt@miedza.local
  secret=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
  runuser -u miedza -- "$DIR/pocketbase" superuser upsert "$admin" "$secret" \
    --dir="$DIR/pb_data" >/dev/null
  token=$(printf '{"identity":"%s","password":"%s"}' "$admin" "$secret" |
    curl -fsS "$url/api/collections/_superusers/auth-with-password" \
      -H 'content-type: application/json' --data-binary @- |
    sed -n 's/.*"token":"\([^"]*\)".*/\1/p')
  [ -n "$token" ] || fail "nie udało się zalogować do serwera"
  e=$(json "$email"); p=$(json "$pass")
  printf '{"email":"%s","password":"%s","passwordConfirm":"%s"}' "$e" "$p" "$p" |
    curl -fsS "$url/api/collections/users/records" -H "authorization: $token" \
      -H 'content-type: application/json' --data-binary @- >/dev/null ||
    echo "UWAGA: konto nie powstało (może już istnieje albo hasło jest za krótkie). Instaluję dalej."
fi

curl -fsSL "$AUTO" | MIEDZA_DIR="$DIR" sh
[ "$PORT" = 8095 ] || sed -i "s/MIEDZA_PORT:-8095/MIEDZA_PORT:-$PORT/" /usr/local/sbin/miedza-update
curl -fsSL "$BACKUP" | MIEDZA_DIR="$DIR" sh
[ "$PORT" = 8095 ] ||
  sed -i "s/MIEDZA_PORT:-8095/MIEDZA_PORT:-$PORT/" /usr/local/sbin/miedza-restore
curl -fsSL "$PANEL" | MIEDZA_DIR="$DIR" sh

ip=$(hostname -I 2>/dev/null | awk '{print $1}')
echo
echo "GOTOWE. W Miedzy: Ustawienia → Synchronizacja z serwerem"
echo "  Adres serwera: ${ip:-ADRES_KONTENERA}:$PORT"
