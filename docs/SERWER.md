# Serwer synchronizacji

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

## 3. Zaloguj się w aplikacji
**Więcej → Synchronizacja z serwerem**: adres (np. `192.168.1.101:8095`),
e-mail, hasło. Na nowym serwerze bez konta naciśnij **Utwórz pierwsze konto**
(działa tylko raz). Zacznij od urządzenia, na którym masz dane, potem zaloguj drugie.
Nie wpisuj tych samych działek osobno na obu przed pierwszą synchronizacją, bo
pojawią się dwa razy.

Poza domem użyj VPN (np. Back To Home). Nie przekierowuj portu na routerze.

## Aktualizacje serwera
Skrypt instalacyjny włącza je sam: co 10 minut serwer sprawdza ostatnie wydanie i
pobiera nowe uprawnienia i kolekcje. Jeśli po zmianie nie wstanie, cofa ją.
Sprawdzenie od ręki: `miedza-update`. Wyłączenie:
`systemctl disable --now miedza-update.timer`. PocketBase i system nie są
aktualizowane.

Uwaga: kto przejmie Twoje konto GitHub, może w ten sposób uruchomić swój kod na
serwerze. Włącz logowanie dwuskładnikowe.

## Co się synchronizuje
- Działki, uprawy i zabiegi. Ustawienia (motyw, sezon, opryskiwacz) zostają na urządzeniu.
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
Aplikacja raz dziennie przed przyjęciem zmian zapisuje `sync-DATA.db` obok bazy
i trzyma 7 ostatnich.
Kopiuj katalog `/opt/miedza/pb_data` (albo cały kontener w Proxmoxie).
Synchronizacja nie zastępuje kopii.
