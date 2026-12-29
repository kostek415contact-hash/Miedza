# Miedza

<img src="assets/miedza.svg" alt="Ikona Miedzy" width="128">

Aplikacja do prowadzenia gospodarstwa rolnego na Androida, Linuksa i Windowsa.
Kod jest publiczny, dane zostają na Twoim urządzeniu.

**[Pobierz z Releases](https://github.com/kostek415contact-hash/Miedza/releases)** ·
[Zmiany](CHANGELOG.md) · [Plan prac](ROADMAP.md) · [Model danych](docs/MODEL_DANYCH.md) ·
[Wymagania i normy](docs/WYMAGANIA.md) ·
[Serwer synchronizacji](docs/SERWER.md)

> **Wersja testowa.** Są działki, uprawy, ewidencja oprysków, eksport, kopia zapasowa
> i synchronizacja. Nie ma jeszcze nawożenia, zwierząt ani AI. Rób kopie zapasowe.

## Instalacja na telefonie (Android)
1. Na telefonie otwórz Releases i pobierz plik `.apk` z najnowszego wydania.
2. Otwórz go. Android poprosi o zgodę na instalowanie z przeglądarki.
3. Zainstaluj.

Plik z dopiskiem `TESTOWY` jest tylko do wypróbowania. Kolejnej wersji nie da się na
nim zainstalować bez odinstalowania, co **usuwa dane**. Najpierw ustaw
[klucz podpisu](#klucz-podpisu-androida).

## Instalacja na Linuksie
Pobierz `miedza-WERSJA-linux.tar.gz` i w folderze z plikiem wpisz (podstaw numer wersji):

```sh
tar xzf miedza-WERSJA-linux.tar.gz
sh bundle/install.sh
```

Program pojawi się w menu jako **Miedza**. Aktualizacja to te same dwa polecenia dla
nowego pliku, dane zostają.

## Instalacja na Windowsie
Pobierz `miedza-WERSJA-windows-setup.exe` i uruchom. Instalator nie jest podpisany,
więc Windows może pokazać ostrzeżenie SmartScreen: **Więcej informacji → Uruchom mimo to**.
Rób tak tylko dla pliku z Releases tego repozytorium.

## Aktualizacje
Program przy starcie sprawdza, czy w Releases jest nowsza wersja, i pyta o instalację
(wyłącznik i przycisk ręczny są w **Więcej → Ustawienia**). Przed instalacją zapisuje kopię bazy
`before-update.db` obok bazy.

- Wersje 0.1.0 i 0.1.1 trzeba raz zaktualizować ręcznie.
- Android: wymaga [klucza podpisu](#klucz-podpisu-androida). System poprosi o zgodę na
  instalowanie z aplikacji Miedza.
- Linux: działa po instalacji przez `install.sh`.
- Token logowania na Linuksie: `secret-tool` (Fedora `sudo dnf install libsecret`, Debian `sudo apt install libsecret-tools`) i KWallet albo GNOME Keyring. Bez tego token zostaje w bazie bez szyfrowania.
- Windows: działa dla wersji z instalatora.

## Pierwsze kroki
**Budynki i zwierzęta** (w „Zwierzęta”): plan obory i chlewni, karta sztuki, leczenie
z karencją. Karencje podpowiada Rejestr Produktów Leczniczych Centrum e-Zdrowia
(CC BY 4.0), pobierany w formularzu leczenia; zawsze sprawdź je w ulotce.

Menu na telefonie (na dole): **Dziennik**, **Pola**, **+**, **Zwierzęta**, **Więcej**. Na
komputerze jest z boku i ma też **Mapę**. Przycisk **+** dodaje oprysk, nawożenie, pracę w
polu, zdarzenie w stadzie lub zdjęcie.

1. **Pola → Dodaj działkę:** numer działki ewidencyjnej, powierzchnia w hektarach,
   obręb i gmina. Po wpisaniu identyfikatora (np. `302807_2.0026.236`) przycisk
   **Pobierz dane z GUGiK** uzupełni resztę. Identyfikator trafia wtedy do publicznej
   usługi ULDK. Powierzchnię z mapy porównaj z ewidencją.
2. **Dodaj uprawę:** nazwa, rodzaj plonu, data siewu. Na działce może być kilka upraw,
   a jedna uprawa może leżeć na kilku działkach.
3. **Zakończ uprawę:** zbiór, przyoranie albo likwidacja. Uprawa trafia do **Więcej → Zakończone uprawy**.
4. **Sezon** zmieniasz strzałkami nad listą działek.
5. **Więcej → Ustawienia:** motywy Łąka, Noc, Słońce, OLED i Miedź.

Telefon i komputer mają na razie osobne dane.

## Opryski i kopia zapasowa

- **+** → **Oprysk**. Numer zezwolenia, dawkę i karencję aplikacja pamięta po nazwie środka.
- Karencję wpisujesz z etykiety. Aplikacja pokazuje, od kiedy wolno zbierać.
- **Więcej → Eksport z przedziału dat** zapisuje plik CSV.
- **Więcej → Ustawienia** → **Zrób kopię zapasową**. Kopię trzymaj poza urządzeniem.

Rejestr środków pochodzi z plików MRiRW (gov.pl). W aplikacji odświeża go **Więcej → Ustawienia** →
**Odśwież bazę środków**. Aby odświeżyć kopię wbudowaną w instalator, pobierz oba pliki
i uruchom `python3 tools/register.py rejestr_sor_….xlsx Rejestr_zastosowanie.xlsx`
(wymaga `openpyxl`).

## Gdzie są dane
| System | Miejsce |
|---|---|
| Android | pamięć aplikacji (odinstalowanie ją kasuje) |
| Linux | `~/.local/share/pl.miedza.miedza/` |
| Windows | `%APPDATA%\pl.miedza\miedza\` |

Na komputerze kopię zrobisz, zamykając program i kopiując cały ten folder.

## Klucz podpisu Androida
Klucz tworzy się raz, na komputerze z Linuksem, w folderze projektu:

```sh
sudo dnf install gh openssl
gh auth login
sh tools/klucz-androida.sh
```

Skrypt zapisze klucz w `~/miedza-klucz` i wpisze sekrety `ANDROID_KEYSTORE_B64` oraz
`ANDROID_KEYSTORE_PASSWORD` na GitHubie. Bez `gh` pokaże, co wkleić w
**Settings → Secrets and variables → Actions**. Drugie uruchomienie używa tego samego
klucza. **Zrób kopię folderu i nie dodawaj go do repozytorium.** Klucz działa od
następnego budowania.

## Nowe wydanie
GitHub buduje program po każdym wysłaniu zmian do `main`. Wydanie w Releases powstaje,
gdy wersja w `pubspec.yaml` jest nowa. Przy nowej wersji dopisz ją w `CHANGELOG.md`.
Przebieg widać w zakładce **Actions**.

## Budowanie u siebie
Flutter 3.50.4. Na Linuksie dodatkowo `clang cmake ninja-build pkgconf gtk3-devel`.

```sh
flutter pub get
flutter test
flutter run                      # uruchomienie podczas pracy
flutter build linux --release
flutter build apk --release      # wymaga Android SDK i Javy 21
flutter build windows --release  # tylko na Windowsie
```

## Kod
`lib/domain` to modele i reguły, `lib/data` baza i stan, `lib/ui` ekrany i motywy,
`lib/l10n` teksty. Testy są w `test/`.
