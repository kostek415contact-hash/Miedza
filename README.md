<div align="center">

<img src="assets/miedza.svg" alt="Ikona Miedzy" width="120">

# Miedza

**Gospodarstwo w kieszeni: pola, obora, magazyn i papiery na kontrolę.**

Android · Linux · Windows — działa bez internetu, dane zostają u Ciebie.

[![Wydanie](https://img.shields.io/github/v/release/kostek415contact-hash/Miedza?label=wydanie&color=14402A)](https://github.com/kostek415contact-hash/Miedza/releases)
[![Budowanie](https://github.com/kostek415contact-hash/Miedza/actions/workflows/build.yml/badge.svg)](https://github.com/kostek415contact-hash/Miedza/actions)

### [⬇️ Pobierz](https://github.com/kostek415contact-hash/Miedza/releases)

[Instalacja](#-instalacja) · [Pierwsze kroki](#-pierwsze-kroki) · [Serwer](docs/SERWER.md) ·
[Zmiany](CHANGELOG.md) · [Plan prac](ROADMAP.md) · [Wymagania i normy](docs/WYMAGANIA.md) · [Model danych](docs/MODEL_DANYCH.md)

</div>

<p align="center">
<img src="docs/img/start.png" alt="Ekran Start" width="23%">
<img src="docs/img/obora.png" alt="Plan obory" width="23%">
<img src="docs/img/magazyn.png" alt="Magazyn" width="23%">
<img src="docs/img/pomoc.png" alt="Wskazówki na przykładowych danych" width="23%">
</p>

<p align="center"><sub>Wszystkie dane na zrzutach są zmyślone.</sub></p>

> [!WARNING]
> Wersja testowa. Rób kopie zapasowe. Miedza nie jest aplikacją urzędową —
> terminy i wymagania sprawdzaj w ARiMR i przepisach.

## ✨ Co potrafi

| | |
|---|---|
| 🌾 **Pola** | działki z granicami na mapie, kilka upraw na działce, klasy gleb, uprawy z ARiMR, płodozmian z podpowiedziami |
| 🧴 **Prace i ewidencja** | opryski z karencją i rejestrem środków, nawożenie, siew, zaprawianie, PDF i CSV na kontrolę |
| 🐄 **Obora** | plan budynków, przenosiny, karta sztuki, leczenie, mleko i przyrosty, terminy IRZplus |
| 📦 **Magazyn i pieniądze** | zapasy, faktury i paragony ze zdjęcia, koszty i zysk, mieszanie pasz, skaner kodów |
| 🗓️ **Organizacja** | kolejka prac, kontrakty i silosy, plan do wniosku, plan a wykonanie, pliki KML dla ciągnika |
| 📅 **Terminy** | ekoschematy, przeglądy, opłaty, ubezpieczenia, powiadomienia na telefonie |
| 🤖 **Asystent** | co się zbliża i czego brakuje, wpisy ze zdania, model Bielik na komputerze i w telefonie (Android 9+, 64-bit), próbna podpowiedź ze zdjęcia; dane nie wychodzą z urządzenia |
| 📚 **Przepisy** | normy z objaśnieniami, linki do aktów, słownik pojęć |
| 🔁 **Synchronizacja** | własny serwer, konta z rolami, codzienne kopie |

## 📥 Instalacja

<details open>
<summary><b>📱 Android</b></summary>

1. Na telefonie otwórz [Releases](https://github.com/kostek415contact-hash/Miedza/releases) i pobierz plik `.apk`.
2. Otwórz go i pozwól przeglądarce instalować aplikacje.
3. Zainstaluj.

Plik z dopiskiem `TESTOWY` jest tylko do wypróbowania. Kolejnej wersji nie da się na
nim zainstalować bez odinstalowania, co **usuwa dane**. Najpierw ustaw
[klucz podpisu](#klucz-podpisu-androida).
</details>

<details>
<summary><b>🐧 Linux</b></summary>

Pobierz `miedza-WERSJA-linux.tar.gz` i w folderze z plikiem wpisz (podstaw numer wersji):

```sh
tar xzf miedza-WERSJA-linux.tar.gz
sh bundle/install.sh
```

Program pojawi się w menu jako **Miedza**. Aktualizacja to te same dwa polecenia, dane zostają.

Żeby hasło do serwera było szyfrowane, potrzebny jest `secret-tool`
(Fedora `sudo dnf install libsecret`, Debian `sudo apt install libsecret-tools`)
oraz KWallet albo GNOME Keyring.
</details>

<details>
<summary><b>🪟 Windows</b></summary>

Pobierz `miedza-WERSJA-windows-setup.exe` i uruchom. Instalator nie jest podpisany,
więc Windows może pokazać ostrzeżenie SmartScreen: **Więcej informacji → Uruchom mimo to**.
Rób tak tylko dla pliku z Releases tego repozytorium.
</details>

### Aktualizacje
Aplikacja przy starcie sprawdza, czy jest nowsza wersja, i pyta o instalację.
Ręcznie: **Więcej → Aktualizacje**. Przed instalacją zapisuje kopię `before-update.db`.
Na Androidzie wymaga [klucza podpisu](#klucz-podpisu-androida).

## 🚀 Pierwsze kroki

Chcesz najpierw zobaczyć? Na ekranie **Start** w pustej aplikacji naciśnij
**Wypróbuj na przykładowym gospodarstwie** (usuwa się jednym przyciskiem).

1. **Pola → Dodaj działkę** — numer, hektary, obręb. Po wpisaniu identyfikatora
   (np. `123456_2.0001.236`) **Pobierz dane z GUGiK** uzupełni resztę.
2. **Dodaj uprawę** — albo zaznacz ją na mapie działki.
3. **Start** — dotknij pracę (Siew, Nawóz, Oprysk…) i zapisz.
4. **Obora** — nazwij budynek, dodaj zwierzęta, przenoś je na planie.
5. **Więcej → Ustawienia** — motyw (Łąka, Noc, Słońce, OLED, Miedź) i kopia zapasowa.

> [!TIP]
> Przycisk **?** oprowadza po ekranie na zmyślonych danych i wchodzi po drodze na kolejne
> (np. z pól na mapę i z powrotem). **Więcej → Oprowadź po aplikacji** pokazuje całość.

### Menu
| Start | Pola | Obora | Magazyn | Więcej |
|:---:|:---:|:---:|:---:|:---:|
| praca na dziś | działki i mapa | zwierzęta | zapasy i faktury | cała reszta |

<p align="center"><img src="docs/img/komputer.png" alt="Miedza na komputerze" width="85%"></p>

## 🔁 Telefon i komputer

<p align="center"><img src="docs/img/sync.png" alt="Telefon i komputer synchronizują się przez Twój serwer, który robi kopie" width="85%"></p>

Bez sieci aplikacja działa normalnie i wyśle zmiany później. Ustawienie serwera:
[docs/SERWER.md](docs/SERWER.md).

## 💾 Gdzie są dane

| System | Miejsce |
|---|---|
| Android | pamięć aplikacji (odinstalowanie ją kasuje) |
| Linux | `~/.local/share/pl.miedza.miedza/` |
| Windows | `%APPDATA%\pl.miedza\miedza\` |

Kopia: **Więcej → Ustawienia → Zrób kopię zapasową**. Trzymaj ją poza urządzeniem.

Niektóre funkcje łączą się z usługami w internecie (GUGiK, ARiMR, IMGW, IUNG,
Copernicus, rejestry ministerstw). Identyfikator lub położenie działki trafia wtedy
do danej usługi.

## 🛠️ Dla budujących

<details>
<summary><b>Klucz podpisu Androida</b></summary>

<a id="klucz-podpisu-androida"></a>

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
</details>

<details>
<summary><b>Nowe wydanie</b></summary>

GitHub buduje program po każdym wysłaniu zmian do `main`. Wydanie powstaje, gdy wersja
w `pubspec.yaml` jest nowa. Dopisz ją też w `CHANGELOG.md`. Przebieg widać w **Actions**.
</details>

<details>
<summary><b>Budowanie u siebie</b></summary>

Flutter 3.50.4. Na Linuksie dodatkowo `clang cmake ninja-build pkgconf gtk3-devel`.

```sh
flutter pub get
flutter test
flutter run                      # uruchomienie podczas pracy
flutter build linux --release
sh tools/android_engine.sh       # silnik AI do APK (pobiera llama.cpp)
flutter build apk --release      # wymaga Android SDK i Javy 21
flutter build windows --release  # tylko na Windowsie
```
</details>

<details>
<summary><b>Kod i rejestr środków</b></summary>

`lib/domain` modele i reguły, `lib/data` baza i stan, `lib/ui` ekrany i motywy,
`lib/l10n` teksty, `test/` testy, `tools/` instalacja i serwer. Podział na moduły:
[docs/ARCHITEKTURA.md](docs/ARCHITEKTURA.md).

Rejestr środków pochodzi z plików MRiRW (gov.pl) i w aplikacji odświeża go
**Więcej → Ustawienia → Odśwież bazę środków**. Kopię wbudowaną w instalator odświeża
`python3 tools/register.py rejestr_sor_….xlsx Rejestr_zastosowanie.xlsx` (wymaga `openpyxl`).

Karencje leków podpowiada Rejestr Produktów Leczniczych Centrum e-Zdrowia (CC BY 4.0).
Zawsze sprawdź je w ulotce.
</details>

## ⚖️ Licencja

Wszelkie prawa zastrzeżone, szczegóły w [LICENSE](LICENSE): gotowych wydań można używać, także w pracy;
kopiowanie i zmienianie kodu wymaga zgody autora. Asystent korzysta z
[llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) oraz modeli
[Bielik](https://huggingface.co/speakleash) i [Qwen3-VL](https://huggingface.co/Qwen/Qwen3-VL-2B-Instruct-GGUF) (Apache 2.0).
