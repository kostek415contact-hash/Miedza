# Miedza

<img src="assets/miedza.svg" width="96" alt="Ikona Miedzy">

Aplikacja do prowadzenia gospodarstwa: działki, uprawy i ewidencje. Android, Linux, Windows.

**Wersja 0.1 jest testowa.** Nie ma jeszcze kopii zapasowej, synchronizacji ani ewidencji oprysków. Nie trzymaj w niej jedynej kopii danych.

Kod jest publiczny, dane zostają u użytkownika.

## Budowanie

Flutter 3.50.4.

```sh
flutter pub get
flutter test
flutter build apk --release      # Android
flutter build linux --release
flutter build windows --release
```

GitHub buduje te pliki przy każdym wypchnięciu i publikuje je w Releases. Nowe wydanie powstaje po podniesieniu wersji w `pubspec.yaml` (opis zmian w `CHANGELOG.md`).

## Klucz Androida

Stały klucz tworzy i dodaje do sekretów GitHuba skrypt `sh tools/klucz-androida.sh` (dodaje sam, jeśli `gh` jest zalogowane).

Bez własnego klucza APK jest podpisane kluczem testowym, a każde budowanie na GitHubie ma inny. Aktualizacja wymaga wtedy odinstalowania, co **kasuje dane**. Przed prawdziwym użyciem dodaj sekrety `ANDROID_KEYSTORE_B64` i `ANDROID_KEYSTORE_PASSWORD` (klucz PKCS12, alias `miedza`).

## Dokumenty

- [Plan](ROADMAP.md)
- [Model danych](docs/MODEL_DANYCH.md)
- [Wymagania, normy i integracje](docs/WYMAGANIA.md)
