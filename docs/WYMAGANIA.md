# 📋 Wymagania, normy i integracje

[← Miedza](../README.md)

Stan na 29.12.2026. [U] = strona urzędowa, [P] = portal lub prasa (potwierdzić przed kodowaniem), [?] = nie sprawdzone.
"Normy" oznaczają tu akty prawne, nie normy PN. To nie jest porada prawna.

## 1. Ewidencja środków ochrony roślin

Podstawa: rozp. (WE) 1107/2009 art. 67, rozp. (UE) 2023/564 i 2025/2203, ustawa o środkach ochrony roślin.

- [U] Pola dla pola i sadu: rodzaj zastosowania, nazwa środka i nr zezwolenia, data (godzina, gdy ma znaczenie), dawka na ha, działka z wniosku o płatności, powierzchnia, uprawa z kodem EPPO, faza BBCH w stosownych przypadkach. Ustawa dodaje przyczynę zabiegu.
  https://www.gov.pl/attachment/dbab5312-3063-4b45-ab21-33655bd85b03
- [U] Pomieszczenia zamknięte (magazyn, silos, szklarnia): nr obiektu, m3 lub m2, dawka na m3 lub m2.
- [U] Zaprawianie nasion i sadzeniaków: ilość środka na kg, t lub liczbę nasion, ilość zaprawiona, nr partii.
- Od 1.01.2027 forma elektroniczna do odczytu maszynowego. Za lata 2027-2029 zapisy z papieru przenosi się do 31 stycznia roku następnego.
  https://www.gov.pl/attachment/49999f1b-edfa-495f-97ca-63bfd8e9c1b2
- [U] Wiatr przy oprysku naziemnym do 4 m/s, do 5 m/s z techniką ograniczającą znoszenie o co najmniej 75% (Dz.U. 2026 poz. 353). https://eli.gov.pl/api/acts/DU/2026/353/text/O/D20260353.pdf
- [P] Przechowywanie: 3 lata. https://zpe.gov.pl/a/Dp50I1H2b

## 2. Sprzęt i uprawnienia

- [U] Opryskiwacz: kolejne badania nie rzadziej niż co 3 lata. https://www.gov.pl/web/piorin/badanie-opryskiwaczy
- [P] Nowy opryskiwacz: pierwsze badanie najpóźniej 5 lat od nabycia.
- [P] Szkolenie z ŚOR ważne 5 lat. https://www.inhort.pl/files/sor/technika-ochrony-roslin/dobra-praktyka/TEKST-Temat-1-PODSTAWOWE.pdf

## 3. Azot

Podstawa: program azotanowy, Dz.U. 2023 poz. 244.

- [U] Ewidencja nawożenia od 10 ha UR lub 10 DJP. Plan nawożenia azotem m.in. od 100 ha, 50 ha upraw intensywnych lub 60 DJP. https://www.schr.gov.pl/index.php/program-azotanowy
- [U] Ewidencję przechowuje się 3 lata od zakończenia nawożenia. https://www.gov.pl/web/arimr/program-ograniczajacy-stosowanie-azotanow2
- [P] Od 1.01.2027 wyższe opłaty, np. 787,94 zł za dokumentację. https://www.tygodnik-rolniczy.pl/pieniadze/pieniadze-dla-rolnika/od-1-stycznia-rolnikom-groza-wyzsze-kary-za-nawozy-moga-tez-stracic-doplaty-2697196
- Program podlega przeglądowi co 4 lata. Nowego projektu nie znalazłem. Progi i limity trzymać jako dane z datą obowiązywania.

## 4. Ekoschematy i rejestr zabiegów

Podstawa: rozp. MRiRW, tekst jednolity Dz.U. 2026 poz. 1570 (pierwotnie 2023 poz. 493)

- [P] Projekt zmian na 2027 był 11.12.2026 w konsultacjach, planowane wejście w życie 15.03.2027. https://www.tygodnik-rolniczy.pl/pieniadze/doplaty-bezposrednie/zmiany-w-ekoschematach-od-15-marca-2027-roku-ministerstwo-przedstawilo-projekt-2697249
- [P] Kolumny formularza ARiMR: oznaczenie działki, nr działki ewidencyjnej, data, powierzchnia, plon główny lub poplon, czynność, środek lub nawóz, ilość, symbol praktyki, uwagi. https://ewidencjarolnika.pl/poradniki-rolnicze/zabiegi-agrotechniczne/wzor-rejestru-zabiegow-agrotechnicznych/
- [?] Oficjalny formularz i terminy przekazania na kampanię 2027.

- [U] Materiał siewny elitarny lub kwalifikowany: co najmniej 25% gruntów ornych, faktura lub wydanie z magazynu od 15 lipca roku poprzedniego, dokumenty do ARiMR w 25 dni po terminie wniosku (stan 2026). https://www.gov.pl/attachment/9b35bc38-f7f4-4e84-b7fa-10f884595b80
- Rozporządzenie o ekoschematach na 2027 było w grudniu 2026 projektem. Po publikacji sprawdzić warunki i terminy.

## 5. Zwierzęta

- Ustawa o IRZ, Dz.U. 2026 poz. 591. Bydło: zdarzenia w 7 dni. Prosięta: 37 dni. Spis świń na 30.06 i 31.12, zgłoszenie w 7 dni. Owce i kozy: urodzenie w 180 dni, ale przed opuszczeniem gospodarstwa urodzenia (30 dni przy dobrostanie i pomocy), pozostałe zdarzenia w 7 dni.

## 6. Integracje

| Źródło | Co daje | Jak | Uwagi |
|---|---|---|---|
| IRZplus API | zgłoszenia zdarzeń, podgląd zwierząt i stada | [U] Open API dla producentów | konto IRZplus; testowe API do potwierdzenia w dokumentacji |
| ULDK (GUGiK) | granice działki po identyfikatorze TERYT | [U] zapytanie HTTP, geometria WKB | darmowość i warunki użycia do sprawdzenia |
| Rejestr ŚOR (MRiRW) | nazwy, numery zezwoleń, etykiety | [U] pliki xlsx i zip, import | aktualizowany często; karencja z etykiety do sprawdzenia w plikach |
| Wykaz nawozów (MRiRW) | nazwy nawozów | [U] xlsx | |
| Kody EPPO | kody upraw | [U] pobranie po rejestracji | Open Data Licence, sprawdzić przed dodaniem do repozytorium |
| IMGW | pogoda przy oprysku (opcjonalnie) | darmowe API bez klucza | dane ze stacji, nie z pola; regulamin |
| eWniosekPlus | działki i uprawy | [U] eksport i import plików GML | układ pliku sprawdzić na prawdziwym przykładzie; API nie znalazłem |
| eDWIN | dane ze stacji pogodowych | [U] otwarte API, niesprawdzone | API do zapisu zabiegów nie znalazłem |
| Mobilna ARiMR | zdjęcia | nie znalazłem API | zostaje ręcznie |

Linki:
- https://www.gov.pl/web/arimr/api--portal-irzplus
- https://www.gov.pl/web/arimr/komunikat-z-dn-25052026-r
- https://uldk.gugik.gov.pl
- https://www.gov.pl/web/rolnictwo/rejestr-rodkow-ochrony-roslin
- https://www.gov.pl/web/rolnictwo/wykaz-nawozow-i-srodkow-wspomagajacych-uprawe-roslin
- https://data.eppo.int
- https://danepubliczne.imgw.pl

## 7. Co z tego wynika dla aplikacji

1. Trzy rodzaje zastosowań środka (powierzchnia, pomieszczenie, zaprawianie).
2. Przypomnienia o badaniu opryskiwacza i ważności szkolenia.
3. Brak trwałego kasowania wpisów młodszych niż okres przechowywania.
4. Ekoschematy, progi i terminy jako dane na dany rok, nie na sztywno w kodzie.
5. Kolejność: działki i uprawy, potem opryski z importem rejestru ŚOR, ULDK, nawożenie, ekoschematy, IRZplus.
