# 🗂️ Model danych

[← Miedza](../README.md)

> Szkic projektowy z początku prac. Aktualne pola są w kodzie, w `lib/domain`.

```mermaid
flowchart LR
  P["parcel"] --- C["crop"]
  C --> Z["treatment · fertilisation · work"]
  B["building"] --- A["animal"]
  A --> L["animal_event · vet_treatment"]
  F["document"] --> M["magazyn i koszty"]
```

Nazwy tabel i pól po angielsku (publiczne repozytorium), interfejs po polsku z katalogu tłumaczeń.

## Synchronizacja (CRDT)

- Lokalnie SQLite na każdym urządzeniu, serwer PocketBase. Praca bez sieci jest normalna.
- Każdy zapis to zestaw zmian pojedynczych pól (`cid`, `kind`, `rid`, `hlc`, `device`, `ops`) w kolekcji `changes`, do której można tylko dopisywać.
- Czas to hybrydowy zegar logiczny (HLC). Każda zmiana pamięta, które wartości zastępuje (`base`).
- Te same zestawy zmian dają ten sam wpis na każdym urządzeniu, bez względu na kolejność (`lib/domain/crdt.dart`).
- Dwie wartości, z których żadna nie widziała drugiej: obowiązuje nowsza, pole trafia do „Do sprawdzenia”.
- Listy części uprawy i środków w zabiegu łączą się po pozycjach.
- Usunięcie to pole `_deleted`; nie obowiązuje, jeśli ktoś w tym czasie poprawił wpis.
- Dawna kolekcja `records` jest tylko do odczytu i jest przenoszona raz.

## Etap 1: gospodarstwo i pola

| Tabela | Pola |
|---|---|
| `farm` | name, producer_no (numer producenta ARiMR), address |
| `user` | farm_id, name, role (owner / worker / advisor) |
| `season` | farm_id, name, date_from, date_to |
| `parcel` | farm_id, parcel_no (nr działki ewidencyjnej), precinct (obręb), cadastral_id (identyfikator TERYT), commune, area_ha |
| `field` | farm_id, name (opcjonalna nazwa zwyczajowa), note |
| `crop` | field_id, season_id, plot_label (działka rolna), name, eppo_code, variety, kind (main / catch / undersown), area_ha, sown_on, ended_on, end_kind (harvest / ploughed_in / liquidated), yield_t_ha, residue |
| `crop_parcel` | crop_id, parcel_id, area_ha |

- Na jednej działce ewidencyjnej może być kilka upraw obok siebie, każda z własną powierzchnią.
- Jedna uprawa może leżeć na kilku działkach (`crop_parcel`).
- W jednym sezonie na tym samym miejscu mogą być kolejne uprawy (plon główny, potem międzyplon).
- Podział jest osobny dla każdego sezonu. Aplikacja ostrzega, gdy uprawy równoczesne przekraczają powierzchnię działki.
- Oprysk i nawożenie przypisuje się do uprawy, nie do całej działki.

W wersji 0.1: `parcel` i `crop` są rekordami w `records`. Części uprawy (`crop_parcel`) siedzą w rekordzie uprawy jako lista `parts`, powierzchnie w arach (liczby całkowite), sezon to rok. `farm`, `user` i `field` dojdą z synchronizacją.

## Etap 2: opryski

| Tabela | Pola |
|---|---|
| `ppp_product` | name, permit_no, active_substances, valid_until, pre_harvest_days (karencja), source_updated_at |
| `treatment` | crop_id, date, start_time, area_ha, bbch, reason, use_type, operator_id, note |
| `treatment_product` | treatment_id, product_id, product_name, permit_no, dose, dose_unit, pre_harvest_days |

- `treatment_product` przechowuje kopię nazwy i numeru zezwolenia, żeby aktualizacja bazy środków nie zmieniała historii.
- Jeden zabieg może mieć kilka środków (mieszanina zbiornikowa).
- Eksport do CSV i JSON (odczyt maszynowy) oraz PDF do kontroli.

Dodatkowe pola `treatment` według rodzaju zastosowania (`use_type` = area / enclosed / seed): object_no i volume_m3 (pomieszczenia), seed_quantity, seed_unit i lot_no (zaprawianie). Dla tych dwóch `crop_id` może być puste.

| Tabela | Pola |
|---|---|
| `sprayer` | farm_id, name, bought_on, inspection_valid_until |
| `training` | user_id, kind, valid_until |

`treatment` ma też `sprayer_id`. Wpisów w okresie przechowywania nie da się trwale usunąć.

## Etap 3: nawożenie

| Tabela | Pola |
|---|---|
| `fertilizer` | name, kind (mineral / natural / organic), n_pct, p_pct, k_pct |
| `fertilization` | crop_id, date, fertilizer_id, dose, dose_unit, area_ha |
| `soil_test` | field_id, date, ph, p, k, mg, lab |
| `fertilization_plan` | crop_id, expected_yield, n_demand, n_from_soil, n_planned |

## Etap 4: ekoschematy i terminy

| Tabela | Pola |
|---|---|
| `scheme` | code, name, campaign_year |
| `crop_scheme` | crop_id, scheme_id |
| `field_operation` | crop_id, date, kind (sowing / tillage / harvest / other), description |
| `deadline` | farm_id, title, due_date, done_at |

Rejestr zabiegów agrotechnicznych powstaje jako widok z `field_operation`, `treatment` i `fertilization`, bez podwójnego wpisywania.

## Kolejność prac i zakończenie uprawy

| Tabela | Pola |
|---|---|
| `crop_step` | crop_id, seq, kind (tillage / sowing / fertilization / spray / harvest / other), planned_on, done_on, treatment_id, fertilization_id, operation_id |

- Kroki można przestawiać (`seq`). Zapisany oprysk, nawożenie lub zabieg oznacza krok jako wykonany.
- Zakończenie uprawy ustawia `ended_on`, sposób, plon i resztki, zwalnia powierzchnię i przenosi uprawę do historii.
- Aplikacja ostrzega, gdy data zbioru wypada przed końcem karencji.

## Eksport z przedziału dat

- Od-do, wybór zakresu (opryski, nawożenie, zabiegi, zakończone uprawy, zwierzęta), filtr działki lub uprawy.
- Format: PDF, CSV, JSON. Braki w obowiązkowych polach są pokazane przed eksportem.

## Zdjęcia geotagowane

| Tabela | Pola |
|---|---|
| `photo` | crop_id, parcel_id, step_id, taken_at, lat, lon, accuracy_m, heading, description, file_name, sha256, arimr_sent_at |

- Oryginał zostaje bez przeróbek, z danymi EXIF (WGS-84). Docelowo minimum 1600×1200.
- Aplikacja ostrzega o braku lokalizacji lub słabej dokładności.
- Zdjęcia do ARiMR wysyła się przez Mobilną ARiMR. Tu zostaje własna dokumentacja i ręczne oznaczenie "wysłane".
- Pliki nie mieszczą się w `records.data`, więc potrzebna jest osobna kolekcja PocketBase z polem plikowym (np. `photos`).
- Zdjęcia i współrzędne zostają na prywatnym serwerze, nigdy w repozytorium.

## Etap 5: zwierzęta

| Tabela | Pola |
|---|---|
| `herd` | farm_id, herd_no, species |
| `animal` | herd_id, ear_tag, sex, breed, born_on, mother_tag (bydło) |
| `animal_group` | herd_id, name, head_count (świnie) |
| `animal_event` | herd_id, animal_id, group_id, kind, date, head_count, counterparty_herd_no, irz_status, irz_document_no |

Hasło do IRZplus nie trafia do bazy ani na serwer synchronizacji. Zostaje w bezpiecznym magazynie urządzenia.

## Do sprawdzenia przed kodowaniem danego etapu

- Pola ewidencji oprysków: załącznik do rozporządzenia (UE) 2023/564 i polska ustawa.
- Ewidencja i plan nawożenia: aktualny program azotanowy.
- Rejestr zabiegów: formularz ARiMR na bieżącą kampanię.
- Zwierzęta: dokumentacja Open API IRZplus.
