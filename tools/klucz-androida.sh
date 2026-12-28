#!/bin/sh
# Tworzy stały klucz podpisu Androida (raz) i wpisuje go do sekretów GitHuba.
# Uruchom na swoim komputerze. Klucz zostaje w ~/miedza-klucz, poza repozytorium.
set -eu
DIR=${KEY_DIR:-$HOME/miedza-klucz}
REPO=kostek415contact-hash/Miedza
command -v openssl >/dev/null || { echo "Brak openssl: sudo dnf install openssl"; exit 1; }
umask 077
mkdir -p "$DIR"

if [ ! -f "$DIR/miedza.p12" ]; then
  openssl rand -hex 24 > "$DIR/haslo.txt"
  openssl req -x509 -newkey rsa:4096 -nodes -days 10000 -subj /CN=Miedza \
    -keyout "$DIR/tmp.key" -out "$DIR/tmp.crt" 2>/dev/null
  openssl pkcs12 -export -name miedza -inkey "$DIR/tmp.key" -in "$DIR/tmp.crt" \
    -out "$DIR/miedza.p12" -passout "file:$DIR/haslo.txt"
  rm "$DIR/tmp.key" "$DIR/tmp.crt"
  echo "Utworzony nowy klucz w $DIR"
else
  echo "Używam istniejącego klucza z $DIR"
fi
base64 -w0 "$DIR/miedza.p12" > "$DIR/klucz-base64.txt"

if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh secret set ANDROID_KEYSTORE_B64 -R "$REPO" < "$DIR/klucz-base64.txt"
  tr -d '\n' < "$DIR/haslo.txt" | gh secret set ANDROID_KEYSTORE_PASSWORD -R "$REPO"
  echo "GOTOWE: oba sekrety ustawione na GitHubie."
else
  echo
  echo "Dodaj dwa sekrety: https://github.com/$REPO/settings/secrets/actions/new"
  echo "  ANDROID_KEYSTORE_B64      = zawartość $DIR/klucz-base64.txt"
  echo "  ANDROID_KEYSTORE_PASSWORD = zawartość $DIR/haslo.txt"
fi
echo "WAŻNE: zrób kopię folderu $DIR. Bez niego nie wydasz aktualizacji na telefon."
