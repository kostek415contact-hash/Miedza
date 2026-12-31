# 🔁 Serwer synchronizacji

[← Miedza](../README.md) · [Instalacja](#1-wejdź-do-kontenera) · [Logowanie](#3-zaloguj-się-w-aplikacji) · [Kopie](#kopie-zapasowe) · [Zabezpieczenia](#zabezpieczenia)

```mermaid
flowchart LR
  T["📱 Telefon"] <-->|"dom lub VPN"| S[("Kontener miedza<br>port 8095")]
  K["💻 Komputer"] <--> S
  S --> B["Kopie codzienne"] --> D["Druga kopia"]
```

Od 0.41.0 panel serwera jest w aplikacji. Na serwerze zainstalowanym wcześniej
uruchom raz jeszcze polecenie z punktu 2 i przy pytaniu o e-mail naciśnij Enter.

Telefon i komputer wymieniają dane przez Twój własny serwer (PocketBase).
Może stać w tym samym kontenerze co serwer Obwodu: ma osobny katalog
(`/opt/miedza`), usługę (`miedza`) i port **8095**, więc go nie rusza.

## 1. Wejdź do kontenera
W Proxmoxie **Shell** serwera, numer kontenera pokaże `pct list`:

```
pct enter NUMER
```

## 2. Zainstaluj

```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/serwer.sh)"
```

Skrypt zapyta o e-mail konta. Możesz nacisnąć sam Enter i utworzyć pierwsze konto
w aplikacji. Na koniec pokaże adres.

### Nowy kontener jednym poleceniem
Zamiast punktów 1 i 2, na **hoście** Proxmox jako root:

```
curl -fsSL https://raw.githubusercontent.com/kostek415contact-hash/Miedza/main/tools/proxmox-miedza.sh -o proxmox-miedza.sh && sh proxmox-miedza.sh
```

To samo polecenie pokazuje aplikacja w **Nowy serwer**. Na komputerze z Linuksem
serwer można też postawić prosto z aplikacji, bez Proxmoxa.

## 3. Zaloguj się w aplikacji
**Więcej → Synchronizacja z serwerem**: adres (np. `192.168.1.101:8095`),
e-mail, hasło. Na nowym serwerze bez konta naciśnij **Utwórz pierwsze konto**
(działa tylko raz). Zacznij od urządzenia, na którym masz dane, potem zaloguj drugie.
Nie wpisuj tych samych działek osobno na obu przed pierwszą synchronizacją, bo
pojawią się dwa razy.

Poza domem użyj VPN (np. Back To Home). Nie przekierowuj portu na routerze.

Telefon można sparować kodem QR: **Serwer → Sparuj telefon kodem QR**. Kod
przenosi adres i e-mail, hasło wpisujesz sam.

## Panel w aplikacji
W **Więcej → Synchronizacja** właściciel ma karty **Serwer** (stan, dysk, kopie,
przywracanie, dziennik, ponowne uruchomienie) i **Wersje** (aplikacja, pliki
serwera, poprawki systemu). Aplikacja wysyła tylko prośbę, a wykonuje ją osobna
usługa `miedza-panel` na serwerze.

Karta **Proxmox** wymaga tokenu API (Centrum danych → Uprawnienia → Tokeny API).
Daj mu prawa tylko do kontenera Miedzy (`/vms/NUMER`): `VM.Audit`,
`VM.PowerMgmt`, `VM.Snapshot`, `VM.Snapshot.Rollback`, `VM.Config.CPU`,
`VM.Config.Memory`. Przy
pierwszym połączeniu porównaj odcisk certyfikatu z tym w Proxmoxie.

Od 0.47.0 w panelu są też: liczba codziennych kopii (7, 14 lub 30), stan
drugiej kopii, aktualizacja PocketBase do wersji sprawdzonej w wydaniu,
poprawki systemu w nocy (domyślnie wyłączone), historia operacji i cofanie
przywrócenia kopii lub aktualizacji PocketBase. Po przejściu na 0.47.0 uruchom
jeszcze raz `serwer.sh`.

**Czyszczenie bazy** (Ustawienia → Wyczyść bazę) wymaga hasła właściciela.
Serwer robi najpierw kopię (`backups/wipe`, trzy ostatnie), potem usuwa wpisy,
zdjęcia i faktury. Urządzenia usuwają swoje dane przy następnej synchronizacji.
Po przywróceniu tej kopii pobiorą je z powrotem.

**Poza domem**: w **Synchronizacji** dodaj adres przez VPN (np. z Tailscale).
Aplikacja używa go, gdy nie widzi serwera pod adresem domowym.

## Zabezpieczenia
- **Więcej → Więcej narzędzi → Zabezpieczenia:** PIN (i odcisk na Androidzie) przy otwieraniu i po
  minucie w tle. PIN nie szyfruje bazy. Zapomniany PIN usuwa hasło do serwera.
- Nowe hasło ma co najmniej 15 znaków. Zmiana hasła wylogowuje pozostałe
  urządzenia, więc zrób ją po zgubieniu telefonu.
- Na Androidzie sesja jest zaszyfrowana kluczem systemu; na komputerze leży w bazie.

## Konta i role
Właściciel dodaje konta w **Zabezpieczenia → Konta** i ustawia role w
**Role**. Dla każdego działu rola ma: Brak, Podgląd, Edycja albo Edycja
i usuwanie. Faktury, magazyn i koszty są domyślnie ukryte (Brak). Serwer nie
wysyła kontu tego, czego nie może ono widzieć, i cofa niedozwolone zmiany.

Ograniczenie: pliki zdjęć i nagrań z działów ustawionych na „Brak” aplikacja
ukrywa, ale serwer chroni w ten sposób tylko skany faktur.

## Aktualizacje serwera
Skrypt instalacyjny włącza je sam: co 10 minut serwer sprawdza ostatnie wydanie i
pobiera nowe uprawnienia i kolekcje. Jeśli po zmianie nie wstanie, cofa ją.
Sprawdzenie od ręki: `miedza-update`. Wyłączenie:
`systemctl disable --now miedza-update.timer`. PocketBase nie jest aktualizowany.
System aktualizujesz przyciskiem w karcie **Wersje**.

Uwaga: kto przejmie Twoje konto GitHub, może w ten sposób uruchomić swój kod na
serwerze. Włącz logowanie dwuskładnikowe.

## Co się synchronizuje
- Wpisy gospodarstwa: pola, prace, zwierzęta, magazyn, faktury i pozostałe (w granicach roli).
  Ustawienia urządzenia (np. motyw) zostają na urządzeniu.
- Po zmianie, od razu po zmianie na drugim urządzeniu (stałe połączenie), przy
  starcie, po powrocie do aplikacji i co minutę. Gdy masz otwarty
  formularz, synchronizacja czeka.
- Wysyłane są pojedyncze zmienione pola. Różne pola tego samego wpisu z dwóch
  urządzeń łączą się same.
- To samo pole zmienione na dwóch urządzeniach: obowiązuje nowsza wartość, a
  **Synchronizacja → Historia zmian** pozwala przywrócić drugą.
- Poprawka wygrywa z usunięciem tego samego wpisu na drugim urządzeniu.
- Po 10 nieudanych próbach logowania na minutę serwer przez chwilę odmawia.

## Kopie zapasowe
Serwer robi kopię codziennie około 2:40 (zatrzymuje się na kilka sekund) i
sprawdza, czy z niej wstaje. Zostaje 7 dziennych, 4 tygodniowe i 3 miesięczne w
`/opt/miedza/backups`. Na serwerze zainstalowanym przed 0.37.0 uruchom jeszcze raz
polecenie z punktu 2 i przy pytaniu o e-mail naciśnij Enter.

```
miedza-backup            # kopia od ręki
miedza-backup check      # czy z ostatniej kopii wstaje serwer
miedza-restore PLIK      # przywrócenie, obecne dane zostają obok
journalctl -u miedza-backup -n 20
```

**Druga kopia** poza serwerem: wpisz `SECOND=` w `/opt/miedza/kopia.conf`.

- Folder (udział sieciowy zamontowany w kontenerze): utwórz w nim pusty plik
  `.miedza-kopie`. Bez niego kopia się nie zapisze, żeby nie trafiła na dysk
  serwera, gdy udział jest odmontowany.
- Inny komputer: `SECOND=uzytkownik@adres:folder`. Potrzebny `openssh-client`
  i klucz bez hasła dla roota (`ssh-keygen`, `ssh-copy-id`). Zaloguj się raz
  ręcznie, żeby zapisać komputer jako znany.

Na urządzeniu aplikacja raz dziennie przed przyjęciem zmian zapisuje `sync-DATA.db` obok bazy
i trzyma 7 ostatnich.
Kopiuj katalog `/opt/miedza/pb_data` (albo cały kontener w Proxmoxie).
Synchronizacja nie zastępuje kopii.
