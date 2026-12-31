# Plan

## Zrobione

- [x] Działki i uprawy (kilka na działce, jedna na kilku działkach), zakończenie uprawy, sezony, motywy, lista przepisów (0.1).
- [x] Automatyczne aktualizacje i uzupełnianie formularzy (0.1).
- [x] Ewidencja oprysków, karencja, eksport z przedziału dat do CSV, kopia zapasowa (0.2).
- [x] Rejestr środków ochrony roślin z odświeżaniem i etykietami (0.3).
- [x] Kalkulator cieczy i karencja z etykiety (0.4), pogoda z IMGW (0.5).

- [x] Płodozmian: zaznaczanie jak w „Zaznacz uprawę” z podpowiedziami (0.68.0)
- [x] Kontrola ewidencji 2027, zwrot akcyzy, kalendarz opłat, ubezpieczenia, teczka na kontrolę, terminy i obowiązki azotowe, lista zdjęć do ekoschematów (0.68.0)

- [x] Pogoda do oprysku, pszczoły, zaraza ziemniaka, sygnalizacja agrofagów, odmiany, notatki z pola, szkody, sprzedaż, ceny (link i własne średnie), zapas na sezon, historia partii, rejestr PIORiN (0.69.0)

## Do zrobienia

### Z długiej listy (21–27)

- [x] 21. Mleko i przyrosty: udój, ważenia, która sztuka się nie opłaca.
- [x] 22. Karencja przed sprzedażą zwierzęcia: blokada z dużym ostrzeżeniem.
- [x] 23. QR przy stanowisku: skan otwiera kartę zwierzęcia.
- [x] 24. Szybki wpis „jak ostatnio”: jeden dotyk i gotowy zabieg.
- [x] 25. Widżet na telefonie: dzisiejsze terminy.
- [x] 26. Próbne odtworzenie kopii raz na kwartał, z komunikatem, że działa.
- [x] 27. Dane przykładowe dla nowych użytkowników z GitHuba.

- [x] Planer: przypinanie roślin do działek, warianty, uczenie z poprzednich lat
- [x] Płodozmian w planerze pól
- [x] Układ działki: przesuwanie granicy palcem z hektarami na żywo
- [x] Układ działki: pasy jako wielokrotność szerokości siewnika i opryskiwacza (siewnik przyciąga granicę, opryskiwacz pokazuje liczbę przejazdów, 0.67.0)
- [x] Układ działki: potrzeby kukurydzy i zbóż z liczby zwierząt (jako podpowiedź) (w Mieszaniu pasz, 0.67.0)
- [x] Układ działki: ilość materiału siewnego i NPK pod każdą rośliną (0.67.0)
- [x] Układ działki: terminy siewu (jako podpowiedź)

- [x] Przypomnienia dla wszystkich ekoschematów: do kiedy trzeba zasiać (np. międzyplon ozimy) i od kiedy wolno już uprawiać lub usunąć; dla każdej praktyki z jej terminami, jako powiadomienie i w terminach. (międzyplon, miododajne, słoma; pozostałe praktyki bez nowych dat, 0.67.0)

- Uprawy z ARiMR: zadeklarowane uprawy z publicznej mapy są pobierane (0.61.0). Powierzchnia uprawna (MKO) i wolne miejsce na mapie w 0.61.3.

Dane z internetu (wybrane 2026-12-30):

- [x] IMGW: ostrzeżenia meteorologiczne dla powiatu gospodarstwa (pogoda już jest). (0.67.0, do sprawdzenia na żywo)
- [x] IUNG: zagrożenie suszą dla gminy i upraw (monitoring suszy). (0.67.0, do sprawdzenia na żywo)
- [x] GUGiK: spadki terenu z numerycznego modelu terenu, na mapie i w płodozmianie. (w liczbach i podpowiedziach, bez warstwy na mapie, 0.67.0)
- [x] Zdjęcia satelitarne Copernicus: kondycja upraw (NDVI) na mapie. Wymaga darmowego konta i klucza, wpisywanych w Integracjach. (klucz wpisywany na ekranie Dane z internetu, 0.67.0, nie sprawdzone z kontem)

W tej kolejności:

1. [x] Serwer w aplikacji: panel, aktualizacje, Proxmox, serwer na komputerze, parowanie QR (0.41.0). Do sprawdzenia na prawdziwym Proxmoxie, komputerze i telefonie.
2. [x] Wygląd z makiet: Plan na dziś, kafle zwierząt, filtry terminów, normy prostym językiem, ekoschematy (0.41.0).
3. [ ] Zwierzęta i integracje razem:
   - [x] kojce, własne liczby dni, owce i kozy, eksport, rozchód leków i paszy (0.42.0),
   - [x] faktury KSeF sprawdzone na przykładach FA(3) (0.44.0),
   - [x] IRZplus: najpierw tylko pobieranie zwierząt i zdarzeń (jest tylko serwer produkcyjny); potrzebny opis logowania i konto,
   - [x] plik GML z eWniosekPlus, sprawdzenie wykazu nawozów.
4. [x] Token w magazynie kluczy na Linuksie i Windows (0.43.0). Do sprawdzenia na Fedorze z KWallet i na Windows.
5. [x] Mapa i powierzchnie (0.45.0; płynność ortofotomapy do sprawdzenia na telefonie):
   - odświeżanie ortofotomapy bez przycinania,
   - po wejściu w mapę widać, gdzie są jakie uprawy,
   - przy zaznaczaniu uprawy powierzchnia w arach lub hektarach, czytelna także dla małych upraw,
   - sprawdzenie, czy uprawy zgadzają się z całą powierzchnią działki.
6. [x] Zasady na 2027, przebudowa, modułowość, wydajność i przegląd testów (0.46.0). Do sprawdzenia, gdy wyjdzie ostateczne rozporządzenie o ekoschematach 2027.
7. [x] (0.47.0) Reszta z makiet serwera: zdjęcia tylko w sieci domowej, VPN, sprawdzanie aktualizacji przy starcie, aktualizacja PocketBase i poprawki w nocy, liczba trzymanych kopii, druga kopia poza serwerem, historia i cofanie operacji, wersja przy urządzeniu, czyszczenie bazy z hasłem.

Poza tą kolejnością: asystent AI.

### Lista szczegółowa

- [ ] Integracje, które nie wymagają konta: działki i uprawy z pliku GML z eWniosekPlus (import napisany w 0.22.0, do sprawdzenia na prawdziwym pliku: nazwa rośliny i kody ekoschematów).
- [x] Synchronizacja telefon–komputer przez własny serwer (PocketBase), do sprawdzenia na prawdziwych urządzeniach.
- [x] Synchronizacja po polach (CRDT), historia zmian i przywracanie, limit prób logowania (0.36.0). Do sprawdzenia na prawdziwych urządzeniach.
- [x] Bezpieczeństwo: blokada PIN-em i odciskiem, token w magazynie kluczy (Android), hasła 15 znaków, lista urządzeń, Tailscale (0.38.0). Do sprawdzenia na telefonie.
- [x] Token w magazynie kluczy także na Linuksie i Windows. (0.43.0)
- [x] Konta pracowników i własne role (0.39.0). Do sprawdzenia na prawdziwych urządzeniach.
- [x] Role: poziomy dostępu na dział i ukryte przyciski (0.40.0).
- [x] Codzienna kopia na serwerze i druga w innym miejscu, przywracanie, bez kopii systemowej Androida (0.37.0). Do sprawdzenia na serwerze.
- [x] Opryski: eksport PDF, zaprawianie nasion, pomieszczenia zamknięte (0.11).
- [x] Ewidencja wszystkich prac na polach w jednym miejscu: filtr po działce, uprawie i datach, eksport do PDF (0.13).
- [x] Siew: ilość wysiewu w kg/ha i na całe pole, wyliczana z obsady, MTZ i zdolności kiełkowania (0.14).
- [x] Kolejność prac i nawożenie (0.8.0). Plan, badania gleby, stoki i wody (0.14). Do zrobienia: pełny wykaz nawozów MRiRW (potrzebny przykładowy plik).
- [x] Zdjęcia geotagowane, granice działek na mapie (0.15), do sprawdzenia na telefonie.
- [x] Ekoschematy i terminy, badanie opryskiwacza, ważność szkoleń (0.15, zasady z 2026). Do zrobienia: powiadomienia w telefonie, aktualizacja zasad na 2027.
- [x] Zwierzęta: rejestr bydła i świń, terminy zgłoszeń IRZplus (bez wysyłania).
- [x] Zwierzęta: plan budynków, karta sztuki, leczenie z karencją z rejestru leków, sprzedaż i padnięcie.
- [x] Płodozmian: historia działek, propozycje następnej uprawy i sprawdzenie GAEC 7 (0.23.0), dobór z danych gospodarstwa i terminy siewu (0.25.0). Do zrobienia: terminy poplonów i wyłączenia dla gospodarstw z przewagą traw.
- [x] Zwierzęta: własne liczby dni (ruja, ciąża, zasuszenie, odsadzenie), stanowisko i kojec o różnej wielkości. (0.42.0)
- [x] Eksport księgi zwierząt, owce i kozy. (0.42.0)
- [x] Płodozmian: pH z badań gleby: omijanie wrażliwych roślin, przypomnienie o wapnowaniu (0.27.0).
- [x] Płodozmian: grupowanie sąsiednich działek (0.27.0).
- [x] Płodozmian: poplony po wczesnych zbiorach (GAEC 7, ekoschematy) (0.27.0).
- [x] Płodozmian: opłacalność: ceny, plony i koszty, porównanie wariantów (0.27.0).
- [x] Płodozmian: park maszyn: bez roślin, których nie ma czym zebrać (0.27.0).
- [x] Płodozmian: 2–3 warianty planu do porównania (0.27.0).
- [x] Płodozmian: następstwo po herbicydach z etykiety (tylko przypomnienie, bez czytania ograniczeń z etykiety) (0.27.0).
- [x] Płodozmian: choroby na polu: dłuższa przerwa na działce (0.27.0).
- [x] Płodozmian: nawożenie pod plan: NPK i kolejka pól pod obornik (0.27.0).
- [x] Płodozmian: lista zakupów nasion i nawozów (0.27.0).
- [x] Płodozmian: ostrzeżenie o spiętrzeniu zbiorów i siewów (0.27.0).
- [x] Płodozmian: ekoschematy pasujące do planu i szacowane dopłaty (podpowiedź; dopłaty wpisywane ręcznie) (0.27.0).
- [x] Płodozmian: wydruk planu do PDF (0.27.0).
- [x] Płodozmian: mapa płodozmianu w kolorach upraw (0.27.0).
- [x] Płodozmian: korekta planu po zmianach, np. przesiew po wymarznięciu (plan liczy się od nowa po każdej zmianie upraw) (0.27.0).
- [x] Płodozmian: odmiany i ich plony na polach (historia na działce, bez porównania odmian) (0.27.0).
- [x] Płodozmian: bilans próchnicy (orientacyjny) (0.27.0).
- [x] Płodozmian: obornik i gnojowica z własnej hodowli (ilość wpisywana ręcznie) (0.27.0).
- [x] Płodozmian: końce dzierżaw (0.27.0).
- [x] Podział i łączenie działek (0.28.0).
- [x] Faktury i paragony: zdjęcie lub PDF, data, kwota, sprzedawca, wyszukiwanie (0.32.0).
- [x] Magazyn, koszty i zysk, maszyny, notatki głosowe (0.32.0). Do zrobienia: rozchód leków i paszy z rejestru zwierząt.
- [x] Odczyt faktury ze zdjęcia i PDF, faktura z KSeF (XML), eksport kosztów i wyników do CSV (0.34.0). Do sprawdzenia na prawdziwych fakturach.
- [x] Skanowanie paragonów i faktur jak w Obwodzie: na żywo, rabaty, netto, wklejanie tekstu, duplikaty (0.35.0). Do sprawdzenia na telefonie.
- [ ] Asystent AI (niżej).

### Więcej z wniosku i gleba

- [x] Powierzchnia gruntów rolnych działek z wniosku zamiast liczonej z mapy.
- [x] Skład międzyplonu z wniosku: od razu zakłada międzyplon.
- [x] Położenie działek z wniosku: województwo, powiat, gmina, obręb.
- [x] Płatności z wniosku (podstawowa, UPP, ONW) i sumy hektarów, także dla ekoschematów.
- [x] Status i numer dokumentu wniosku.
- [x] Numer producenta do danych gospodarstwa (tylko we własnej bazie).
- [x] Dobrostan zwierząt i płatności do zwierząt z wniosku, jeśli je zawiera.
- [x] Klasa ziemi z rejestru gruntów (GUGiK) przy działce i warstwa „Klasy gleb” na mapie.
- [x] Zastępowanie wcześniejszych rysunków także przy imporcie z GML.
- [x] Tereny bez płatności (szare pasy z mapek wniosku) na mapie działki.
- [ ] Drzewa, oczka, rowy i miedze z mapek (NEK, OP): potrzebny wniosek, na którego mapkach występują.

### Ręczny układ działki i podpowiedzi

Automatyczne rozkładanie usunięte w 0.66.0: układ jest ręczny, aplikacja tylko podpowiada.

- [x] Płodozmian dobierany do klasy ziemi.
- [x] Klasy w obrębie działki: powierzchnia każdej klasy i dobór roślin do kawałków (granice klas z mapy rejestru gruntów).
- [x] Szerokość maszyn: podpowiedź dla hedera (siewnik i opryskiwacz są od 0.67.0). (0.78.0)
- [x] Proste podziały: pasy wzdłuż dłuższego boku z miejscem na uwrocia.
- [x] Scalanie: podpowiedź, gdy ta sama roślina może leżeć obok siebie na sąsiednich działkach. (0.78.0)
- [x] Odległość od gospodarstwa: kiszonka i buraki bliżej, dojazd pod pryzmę i odbiór. (0.78.0)
- [x] Miejsca w polu: mokre, kamieniste, zacienione, zaznaczane raz. (0.78.0)
- [x] Skarpy i woda: strefy buforowe i ostrzeżenia przed erozją. (0.78.0)
- [x] Ugór i pasy kwietne na najsłabszych kawałkach. (0.78.0)
- [x] Ręczne przesuwanie granicy na mapie.
- [x] Kolejka prac: orka, siew i zbiór z jak najmniejszą liczbą przejazdów. (0.78.0)
- [x] Zapotrzebowanie na paszę z liczby zwierząt: ile hektarów kukurydzy, zboża i traw potrzeba. (0.67.0)
- [x] Kontraktacje i magazyn: ile trzeba zebrać i czy zmieści się w silosach. (0.78.0)
- [x] Eksport granic i linii do AgOpenWeb albo odbiornika RTK. (0.78.0)
- [x] Plan do wniosku: nowe uprawy z powierzchniami i ekoschematami do przepisania do eWniosekPlus. (0.78.0)
- [x] Plan a wykonanie: co miało być, co zasiano i zebrano. (0.78.0)

### Mieszanie pasz

- [x] Receptury dla grup zwierząt (krowy, opasy, tuczniki, warchlaki): składniki i udział procentowy. (0.67.0)
- [x] Kalkulator partii: wpisuję kilogramy, aplikacja liczy składniki i dzieli na porcje mieszalnika (jak przy zaprawianiu nasion). (0.67.0)
- [x] Rozchód z magazynu po wymieszaniu i ostrzeżenie, na ile dni starczy zapasu. (0.67.0)
- [x] Koszt tony mieszanki. (0.67.0)
- [x] Białko i energia mieszanki z własnych wartości składników, bez wbudowanych norm. (0.67.0)

## Integracje

| System | Co daje | Stan |
|---|---|---|
| Rejestr środków (MRiRW) | środki, dawki, etykiety | działa |
| ULDK (GUGiK) | dane i granice działek | pobieranie danych działa, granice na mapie działają (0.15) |
| IMGW | pogoda przy oprysku | działa |
| eWniosekPlus (ARiMR) | działki i uprawy z pliku GML, później eksport GML | import napisany, do sprawdzenia na prawdziwym pliku GML; eksport do zrobienia |
| eDWIN | dane ze stacji pogodowych | do zrobienia |
| EPPO | kody upraw | do zrobienia, najpierw licencja |
| Wykaz nawozów (MRiRW) | nazwy nawozów | zrobione (0.34.0), do sprawdzenia na prawdziwym pliku |
| KSeF | faktura z pliku XML | zrobione (0.34.0); pobieranie z konta później |
| IRZplus (ARiMR) | zwierzęta i zdarzenia | razem z modułem zwierząt, potrzebne konto |
| Mobilna ARiMR | zdjęcia | nie znaleziono API |

Przed każdą wysyłką lub zmianą danych w urzędowym systemie aplikacja pokazuje ostrzeżenie (co i gdzie się zmieni, Miedza nie jest aplikacją urzędową) i czeka na zgodę.

## Asystent AI

Zrobione (0.79.0):

- [x] Szybkie odpowiedzi bez modelu (co się zbliża, czego brakuje) i wpisy ze zdania do zatwierdzenia.
- [x] Komputer: pytania do modelu Bielik przez llama.cpp, pobierane w aplikacji (do sprawdzenia na prawdziwym modelu).
- [x] Wyłącznik na każdym urządzeniu i usuwanie modelu.

Przed 1.0.0, w tej kolejności:

- [x] 1. Wpisy przygotowane przez model z dłuższej wypowiedzi, zawsze do zatwierdzenia (do sprawdzenia na prawdziwym modelu).
- [x] 2. Model w telefonie: silnik w aplikacji, pobieranie i usuwanie modelu (do sprawdzenia na Samsungu A16).
- [x] 3. Podpowiedź ze zdjęcia (choroby, szkodniki, chwasty, niedobory) jako funkcja próbna (trafność do sprawdzenia na zdjęciach z pola).
- [x] 4. Przegląd kodu i testów, podział na moduły, wydajność, dokumentacja i wydanie 1.0.0.
- [ ] Testy na urządzeniach i poprawki po nich (po wydaniu, w wersjach 1.0.x).

Docelowo działa w całej aplikacji:

- odpowiada na pytania o dane gospodarstwa,
- przygotowuje wpisy z tekstu lub głosu,
- wskazuje braki i zbliżające się terminy,
- podpowiada, jaka choroba, szkodnik lub chwast może być na zdjęciu.

Modele działają w aplikacji, bez serwera, i pobiera się je osobno:

- telefon: bardzo mały model tekstowy; rozpoznawanie chorób, jeśli się da, osobnym małym modelem do zdjęć,
- komputer: mały, ale większy model, także do zdjęć.

Zasady:

- AI można wyłączyć w ustawieniach, osobno na telefonie i na komputerze. Po wyłączeniu model się nie uruchamia, przyciski AI znikają, a model można usunąć, żeby zwolnić miejsce.
- Każdy zapis przygotowany przez AI czeka na zatwierdzenie.
- Rozpoznanie ze zdjęcia to podpowiedź, nie diagnoza. Środek i dawkę wybiera człowiek według etykiety.
- Terminy i limity liczy kod aplikacji, nie model.
- Aplikacja działa w całości także bez AI.
- Przed wysłaniem danych poza własny serwer aplikacja pyta o zgodę.

- [x] Prostokąt wycięty z jednej lub kilku działek (0.30.0).

## Zgodność z makietami (przegląd 0.29.0)

- [x] Płodozmian: tabela, warianty, wybór roślin.
- [x] Normy: karty prostym językiem i wyjaśnienie normy (treść do sprawdzenia w ARiMR). (0.41.0, treść nadal do potwierdzenia w przepisach)
- [x] Podział i scalanie upraw linią na mapie jak w eWniosekPlus (0.31.0). Do zrobienia: podgląd linii przy geodezyjnym podziale działki.
- [x] Zwierzęta: duże kafle z liczbą sztuk. (0.41.0)
- [x] Terminy: filtry Dopłaty, Zwierzęta, Sprzęt. (0.41.0)
- [x] Ekoschematy: zestawienie według praktyk z tym, co trzeba zrobić. (0.41.0)
- [x] Dziennik: „Plan na dziś”. (0.41.0)

## Pomysły

- [x] Skaner kodów kreskowych i etykiet: skan opakowania środka, nawozu lub nasion rozpoznaje produkt, dodaje go do magazynu i podpowiada w opryskach i nawożeniu. (0.67.0, do sprawdzenia aparatem)
- [x] Kilka stad w jednym budynku, różni właściciele: każde zwierzę należy do stada, plan budynku pokazuje, czyje jest, a rejestry i zgłoszenia są osobne dla każdego właściciela. (właściciel na karcie i w zdarzeniach, szukanie po właścicielu, eksport, 0.67.0)
- [x] Lista przenosin: plan, które zwierzę ma trafić na które stanowisko; po przeprowadzeniu odhacza się i plan budynku sam się zmienia. (0.67.0)

## Ekrany w starym układzie (przegląd 0.74.0)

- [x] Mapa, płodozmian, dziennik.
- [x] Faktury, nowy dokument, koszty, sprzedaż, skaner.
- [x] Pogoda, zdjęcia, maszyny, dokumenty na kontrolę.
- [x] Ustawienia, aktualizacje (synchronizacja miała już układ z kartami).
- [x] Mleko, pasze, prace polowe, nawożenie.
- [x] Ekran „Dane z internetu”.
- [x] Z makiet: pulsujące stanowisko z karencją, animowane ikony, mapa obok listy pól, upuszczanie plików (Linux).
- [x] Upuszczanie plików na Windows. (0.78.0)
