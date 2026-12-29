#!/bin/sh
# Uruchom na HOŚCIE Proxmox jako root. Zakłada kontener z Debianem i instaluje
# w nim serwer Miedzy. Niczego nie usuwa. Ustawienia można zmienić:
#   CTID=120 STORAGE=local-lvm DISK=8 MEMORY=512 sh proxmox-miedza.sh
set -eu
fail() { echo "BŁĄD: $*" >&2; exit 1; }
command -v pct >/dev/null && command -v pveam >/dev/null ||
  fail "to nie jest host Proxmox"
[ "$(id -u)" = 0 ] || fail "uruchom jako root"
CTID=${CTID:-$(pvesh get /cluster/nextid)}
STORAGE=${STORAGE:-$(pvesm status -content rootdir | awk 'NR==2 {print $1}')}
TEMPLATES=${TEMPLATES:-$(pvesm status -content vztmpl | awk 'NR==2 {print $1}')}
BRIDGE=${BRIDGE:-vmbr0}
SCRIPT=${SCRIPT_URL:-https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/serwer.sh}
[ -n "$STORAGE" ] && [ -n "$TEMPLATES" ] || fail "nie znalazłem magazynu na kontener lub szablon"
pct status "$CTID" >/dev/null 2>&1 && fail "kontener $CTID już istnieje"

pveam update >/dev/null
template=$(pveam available --section system | awk '{print $2}' | grep '^debian-1[0-9]-standard' | sort -V | tail -n 1)
[ -n "$template" ] || fail "nie znalazłem szablonu Debiana"
pveam list "$TEMPLATES" | grep -q "$template" || pveam download "$TEMPLATES" "$template"

pct create "$CTID" "$TEMPLATES:vztmpl/$template" \
  --hostname miedza --unprivileged 1 --features nesting=1 --onboot 1 \
  --cores 1 --memory "${MEMORY:-512}" --rootfs "$STORAGE:${DISK:-8}" \
  --net0 "name=eth0,bridge=$BRIDGE,ip=dhcp"
pct start "$CTID"
for _ in $(seq 30); do
  pct exec "$CTID" -- getent hosts deb.debian.org >/dev/null 2>&1 && break
  sleep 2
done
pct exec "$CTID" -- sh -c 'apt-get update && apt-get install -y curl unzip ca-certificates'
# bez konta: pierwsze utworzysz w aplikacji
pct exec "$CTID" -- sh -c "curl -fsSL '$SCRIPT' -o /root/serwer.sh && sh /root/serwer.sh </dev/null"
echo "Kontener $CTID gotowy. Hasło roota ustawisz: pct exec $CTID -- passwd"
