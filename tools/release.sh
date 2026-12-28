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
tar -czf dist/miedza-serwer.tar.gz -C server/pb_migrations .
(cd dist && sha256sum miedza-* > SHA256SUMS)
awk -v h="## $ver" '$0==h{on=1;next} /^## /{on=0} on' CHANGELOG.md > notes.md
for f in dist/*-TESTOWY.apk; do
  [ -e "$f" ] || continue
  printf '\n**APK testowe (bez stałego klucza): nie wpisuj w nim prawdziwych danych.** Zobacz README.\n' >> notes.md
done

gh release create "$tag" dist/* --target "$GITHUB_SHA" --title "Miedza $ver" --notes-file notes.md --latest
