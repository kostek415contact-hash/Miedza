#!/bin/sh
# Run by GitHub Actions after the builds: publishes a release for the version in pubspec.yaml.
set -eu
ver=$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' pubspec.yaml)
[ -n "$ver" ] || { echo "No version in pubspec.yaml"; exit 1; }
tag="v$ver"

if gh release view "$tag" >/dev/null 2>&1; then
  echo "::notice::Release $tag already exists. Raise the version in pubspec.yaml to publish a new one."
  exit 0
fi

# server collections and rules: tools/serwer-auto.sh takes them from here
extra=$(mktemp -d)
sed -n 's/^VER=${VER:-\(.*\)}$/\1/p' tools/serwer.sh >"$extra/pocketbase.ver"
tar -czf dist/miedza-serwer.tar.gz -C server/pb_migrations . -C ../pb_hooks miedza.pb.js -C "$extra" pocketbase.ver
rm -rf "$extra"
# Linux can update file by file: a list of the files and every file packed
# under its checksum, so that the app fetches only what it does not have
work=$(mktemp -d)
tar -xzf "dist/miedza-$ver-linux.tar.gz" -C "$work"
(cd "$work/bundle" && find . -type f | sed 's|^\./||' | sort) | while IFS= read -r f; do
  sum=$(sha256sum "$work/bundle/$f" | cut -d' ' -f1)
  x=-
  [ -x "$work/bundle/$f" ] && x=x
  gzip -9nc "$work/bundle/$f" > "dist/part-$sum.gz"
  echo "$sum $x $f"
done > "dist/miedza-$ver-linux.files"
rm -rf "$work"
(cd dist && sha256sum miedza-* > SHA256SUMS)
# the app shows from it what an update brings
cp CHANGELOG.md dist/
awk -v h="## $ver" '$0==h{on=1;next} /^## /{on=0} on' CHANGELOG.md > notes.md
for f in dist/*-TESTOWY.apk; do
  [ -e "$f" ] || continue
  printf '\n**APK testowe (bez stałego klucza): nie wpisuj w nim prawdziwych danych.** Zobacz README.\n' >> notes.md
done

gh release create "$tag" dist/* --target "$GITHUB_SHA" --title "Miedza $ver" --notes-file notes.md --latest
