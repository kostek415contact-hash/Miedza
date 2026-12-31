# Układ kodu

Trzy warstwy, w każdej podział na moduły tematyczne.

| Warstwa | Co robi | Czego nie wolno |
|---|---|---|
| `lib/domain` | modele i reguły, czysty Dart | znać ekranu, dysku ani Fluttera |
| `lib/data` | baza, stan, pliki, sieć, urządzenie | sięgać do ekranów |
| `lib/ui` | ekrany i motywy | |
| `lib/l10n` | teksty, po jednym pliku na moduł w `pl/` | |

## Moduły

| Moduł | `domain` | `data` | `ui` |
|---|---|---|---|
| pola, mapa, gleba | `fields` | `maps` | `fields` |
| ewidencje i wydruki | `records` | `registers` | `records` |
| płodozmian | `rotation` | | `rotation` |
| zwierzęta i pasze | `animals` | | `animals` |
| terminy, przepisy, wniosek | `office` | `imports` | `office` |
| dokumenty i pieniądze | | | `money` |
| asystent | `assistant` | `ai` | `assistant` |
| konta i synchronizacja | `system` | `sync` | `settings`, `server` |
| baza i stan gospodarstwa | | `core` | `home`, `common` |
| telefon i system | | `device` | |
| przewodnik | | | `guide` |

## Zasady

- Nowy plik trafia do modułu, nie bezpośrednio do warstwy (pilnuje tego `test/architecture_test.dart`).
- Teksty na ekranie tylko przez `t('klucz')`; ten sam klucz w dwóch plikach nie przejdzie kompilacji.
- Długie listy pokazuje `Paged`, żeby lata wpisów nie spowalniały ekranu.
- Zapytania „dla uprawy” (`worksOf`, `treatmentsOf`) korzystają z pogrupowanych list w `Farm`.
