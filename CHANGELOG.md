# Zmiany

## 1.0.3

- Usunięte rozpoznawanie chorób ze zdjęcia: odpowiedzi były zbyt niedokładne. Pobrany wcześniej model zdjęć kasuje się po otwarciu asystenta.
- Kod QR loguje od razu: po zeskanowaniu potwierdzasz na urządzeniu, które pokazuje kod, i telefon jest zalogowany. Wymaga zaktualizowanego serwera.

## 1.0.2

- Na wydrukach w stopce został tylko numer strony.
- Podpowiedź ze zdjęcia: cofnięta zmiana polecenia dla modelu z 1.0.1, po której odpowiadał gorzej.

## 1.0.1

Poprawki po testach.

- Wykaz działań z xlsx nie zakrywa narysowanych upraw i nie tworzy drugiej uprawy, gdy różni się tylko litera albo dłuższa nazwa.
- Wydruki nie mają już dopisku o sprawdzeniu.
- Kody z opakowań, kolczyków i parowanie QR czytają się z podglądu aparatu, bez robienia zdjęcia.
- Terminy: dwa rzędy filtrów (kiedy i czego dotyczy) z liczbami, przy każdym terminie ikona i rodzaj.
- Widżet: terminy oddzielone, z wyróżnionym czasem.
- Hasło od 8 znaków (serwer dostaje nową migrację).
- Asystent: pytanie bez znaku zapytania nie otwiera już zbioru; nie dodaje prac, których nie było w zdaniu; przy zdjęciu odpowiada konkretniej.

## 1.0.0

Pierwsze pełne wydanie.

- Ewidencja, historia prac i nawożenie przy wielu wpisach otwierają się dużo szybciej; starsze wpisy są pod „Pokaż starsze”.
- Pobierany model nie uszkodzi się, gdy wyjdziesz z ekranu i zaczniesz pobieranie drugi raz.
- Ekran może się wygasić po wyjściu z Asystenta w trakcie odpowiedzi.
- Porządki w kodzie: moduły tematyczne, teksty w osobnych plikach, usunięte nieużywane.

## 0.81.0

- Dłuższa wypowiedź („wczoraj zaorałem…, a dziś opryskałem…”) daje osobne wpisy do sprawdzenia i zapisania (z modelem AI).
- Model AI działa też w telefonie (Android, 64-bit, Android 9 lub nowszy): silnik llama.cpp jest w aplikacji, model Bielik 1,5B pobiera się w Asystencie.
- „Co to za choroba?”: podpowiedź ze zdjęcia (model Qwen3-VL 2B, pobierany osobno). Funkcja próbna – często się myli.

## 0.80.2

- Asystent sam szuka llama-server: w PATH i w typowych folderach (llama.cpp i .unsloth w katalogu domowym, ~/.local/bin), i pokazuje, który znalazł.

## 0.80.1

- Warunki mówią wprost o błędach i o dokumentach wysyłanych z aplikacji; przy akceptacji trzeba zaznaczyć, że dane sprawdza się przed wysłaniem. Warunki pokażą się jeszcze raz.

## 0.80.0

- Warunki korzystania przy pierwszym uruchomieniu i informacja o prywatności („O programie”).
- Zastrzeżenia na wydrukach PDF, przy wyliczeniu cieczy i przy odpowiedziach AI.
- Asystent: można wskazać własny plik modelu (.gguf); llama-server zainstalowany w systemie jest znajdowany sam.

## 0.79.0

- Asystent: „Co się zbliża?”, „Czego brakuje?” i wpisy ze zdania (do zatwierdzenia); na komputerze także pytania do modelu Bielik działającego na tym komputerze. Można go wyłączyć.
- Normy i przepisy: hasła z objaśnieniami, linki do aktów, słownik pojęć i szukanie.
- „O programie”, licencja i licencje bibliotek.

## 0.78.0

- Organizacja prac: kolejka orki, siewu i zbioru, kontrakty i silosy, plan do wniosku (PDF, CSV), plan a wykonanie.
- Eksport granic i linii A–B do plików KML dla AgOpenWeb albo odbiornika RTK.
- Podpowiedzi przy uprawach: mokre, kamieniste i zacienione miejsca, pasy przy wodzie, skarpy, słabe kawałki, sąsiednie działki z tą samą rośliną, ciężkie zbiory daleko od gospodarstwa.
- Szerokość hedera obok siewnika i opryskiwacza.
- NDVI: ostatnie czyste zdjęcie z 90 dni, z datą, przycięte do działki.
- Windows: pliki można upuszczać na okno.

## 0.77.2

- Wskazówki pod „?” zawsze działają na przykładowych danych i po zakończeniu wracają do Twoich.
- Wskazówki wchodzą na kolejne ekrany i wracają (np. Moje pola → Mapa → Płodozmian).
- „Więcej → Oprowadź po aplikacji” zamiast osobnego ekranu „Gdzie co jest”.
- „Zaplanuj na planie” zostaje włączone, aż je zakończysz.
- Schematy w dokumentacji są zwykłymi obrazkami.

## 0.77.1

- Nowa ikona aplikacji: kłos.
- Odświeżona dokumentacja ze zrzutami ekranów na zmyślonych danych.

## 0.77.0

- Obora: planowane przenosiny widać na planie (numery i strzałki); „Zaplanuj na planie” — zwierzę, potem stanowisko.
- NDVI: instrukcja w 5 krokach, skąd wziąć „Client ID” i „Client secret”, z przyciskiem „Zapisz i sprawdź”.
- Integracje: co aplikacja pobiera sama, strony urzędów i własne linki.
- „Gdzie co jest”: 20 tematów z wyszukiwarką; „Pokaż na przykładzie” otwiera prawdziwy ekran na zmyślonych danych.
- Przycisk „?”: więcej wskazówek, „Na przykładzie” (ekran ze zmyślonymi danymi) i „Inne ekrany”; także w Moich polach i przy mleku.
- Mleko i ważenie: imię i ikona przy każdym polu, na komputerze wyniki obok.

## 0.76.0

- „Dane z internetu” jako karty.
- Animacje: stanowisko z karencją pulsuje, ikony na kaflach poruszają się przy otwarciu (wyłącza je „Ruchome obrazki”).
- Komputer: „Zaznacz uprawę” pod mapą w „Moje pola”.
- Linux: zdjęcie lub PDF można upuścić na okno nowego dokumentu.
- Budowa na GitHubie ponawia pobieranie NDK, gdy się urwie.

## 0.75.0

Pozostałe ekrany w nowym układzie:

- Mapa: warstwy jako przyciski, „Zaznacz uprawę” na dole.
- Płodozmian na telefonie: jedna działka, lata jeden pod drugim.
- Mleko: pole na każdą sztukę i jeden przycisk „Zapisz udój”.
- Praca w polu: rodzaje i pola do dotknięcia zamiast list.
- Faktury, nowy dokument, koszty, sprzedaż, skaner, pasze, maszyny, zdjęcia.
- Pogoda: „Więcej → Pogoda” pokazuje, do której godziny można pryskać; dane z internetu pod osobnym przyciskiem.
- Dokumenty na kontrolę i ustawienia jako karty; dziennik z przyciskiem „Eksport”.
- Komputer: dwie kolumny w płodozmianie, mleku, kosztach, nowym dokumencie, kontroli, ustawieniach i pogodzie; dziennik jako tabela.

## 0.74.0

- Naprawiony szary ekran po „Użyj zaznaczenia”, gdy zaznaczenie zajmowało całą działkę (układ działki w płodozmianie).
- Grunt nieuprawiany wg agencji nie liczy się do uprawy: jest szary na mapie, zaznaczenie go omija, to co się liczy jest zielone. Dotyczy też wycinania prostokąta i przycisku „Cała działka”.
- Ostrzeżenie, gdy uprawy przekraczają powierzchnię uprawną.
- Płynniejsze zaznaczanie; kolejne duże ekrany podzielone na mniejsze pliki.

## 0.73.0

Ekrany według makiet:

- Start: sześć kafli prac i przycisk „Powiedz, co zrobiłeś” zamiast koła.
- Pola: sezon jako trzy przyciski, „Zobacz” i „Dodaj”, działki zwinięte.
- Obora: zwierzęta z ikoną i imieniem, żółte = karencja, skróty pod planem.
- Magazyn: „Kupiłem” na górze, skróty, filtry i lista pozycji.
- Więcej: trzy grupy, reszta pod „Więcej narzędzi”. Nowa „Pomoc” z przewodnikiem.
- Dodawanie jako osobny ekran; Terminy, karta zwierzęcia i rejestr w nowym układzie.

## 0.72.0

Porządki w kodzie, bez nowych funkcji.

- Szybsze przypomnienia o terminach i odczyt danych przy większej liczbie wpisów.
- Duże pliki podzielone na mniejsze (dane: pola, obora, terminy; ekrany: budynki, karta zwierzęcia, Start, oprysk).
- Usunięte nieużywane napisy.

## 0.71.0

- Dolny pasek i menu boczne: Start, Pola, Obora, Magazyn, Więcej. Jeden przycisk „Wróć” na dole.
- „Więcej” w wyraźnie oddzielonych grupach, na komputerze w kolumnach.
- Przewodnik „Gdzie co jest” (znak zapytania) na ekranach Start, nowa działka, oprysk, obora, karta zwierzęcia i magazyn.
- Nowa działka i nowy oprysk na telefonie w trzech krokach.
- Dłuższe wyjaśnienia schowane pod „Więcej wyjaśnień”. Płynne wejście ekranów.
- Na szerokim ekranie mapa pól obok listy.
- Poprawiony napis kafelka „Mieszanie pasz”.

## 0.70.0

- Mleko i przyrosty: udój i ważenia, najsłabsze sztuki na górze, zarobek po paszy przy podanej cenie mleka.
- Karencja przed sprzedażą i ubojem: ostrzeżenie, które trzeba potwierdzić. Także przy wpisie mleka.
- Kody QR przy stanowiskach: wydruk PDF i skan otwierający kartę zwierzęcia (telefon).
- „Jak ostatnio” w „+”: ostatni oprysk lub nawóz jednym dotknięciem.
- Widżet z terminami na ekranie telefonu (Android).
- Próbne odtworzenie kopii z potwierdzeniem, przypomnienie co kwartał.
- Dane przykładowe dla nowych użytkowników, usuwane jednym przyciskiem.
- Więcej samouzupełniania: leczenie, siew, resztki po zbiorze, polisy, godzina „Teraz”, ostatnia cena zakupu, podpowiedzi grup pasz i notatek o miejscach.

## 0.69.0

- Więcej → Pogoda do oprysku: godziny zielone, żółte i czerwone (wiatr, deszcz,
  temperatura, Delta T), zasady dla pszczół, ostrzeżenie o zarazie ziemniaka i
  linki do sygnalizacji agrofagów. Ostrzeżenie o pszczołach przy zapisie
  oprysku w kwitnącej uprawie.
- Więcej → Punkty w polu i Szkody: punkt na mapie ze zdjęciem, zestawienie
  szkód w PDF, przypomnienie o zgłoszeniu szkody łowieckiej.
- Więcej → Sprzedaż plonów: należności, średnie ceny, historia partii (PDF),
  rejestr PIORiN dla ziemniaków.
- Więcej → Lista zakupów i Plony i odmiany.

## 0.68.0

- Płodozmian: uprawę na działce zaznaczasz tak samo jak w „Zaznacz uprawę”
  (rysowanie, cała działka, prostokąt) albo zostawiasz w pasie.
- Ostrzeżenia i podpowiedzi przy zaznaczaniu: czego nie siać, słaba gleba,
  herbicyd z zeszłego roku, spadek, woda, za wąsko dla maszyny, ekoschematy.
- Dane z internetu: link do podglądu działki w przeglądarce Copernicus (NDVI).
- Więcej → Akcyza, opłaty, polisy: zwrot akcyzy z faktur, KRUS i podatek rolny
  z odhaczaniem, ubezpieczenia i ile upraw jest ubezpieczonych.
- Więcej → Przed kontrolą: braki w ewidencji oprysków, obowiązki azotowe,
  teczka PDF i lista zdjęć do ekoschematów.
- Ewidencja oprysków: ostrzeżenia także o fazie BBCH i godzinie, w eksporcie
  identyfikator działki.
- Ostrzeżenie o terminie azotu zależy od nawozu i od tego, czy to użytek
  zielony.

## 0.67.0

- Terminy ekoschematów: kiedy można siać międzyplon ozimy, do kiedy, od kiedy
  wolno go mulczować i uprawiać pole, od kiedy kosić rośliny miododajne oraz
  przypomnienie o słomie po zbiorze.
- Układ działki: szerokość siewnika (granica przeskakuje co pełny przejazd),
  szerokość pasa, liczba przejazdów, materiał siewny i NPK dla każdej rośliny.
- Więcej → Dane z internetu: ostrzeżenia IMGW dla powiatu, susza rolnicza IUNG,
  spadki terenu z GUGiK i kondycja upraw z satelity Copernicus (z własnym
  darmowym kontem).
- Więcej → Mieszanie pasz: receptury, wsady do mieszalnika, zdejmowanie
  składników z magazynu, koszt, białko i energia, na ile dni starczy zapas
  oraz ile kiszonki, zboża i siana potrzeba na rok.
- Kilka stad w jednym budynku: właściciele zwierząt i lista zaplanowanych
  przenosin na stanowiska.
- Więcej → Skaner kodów i etykiet: zapamiętuje kody z opakowań, odczytuje
  etykietę ze zdjęcia i dodaje do magazynu.

## 0.66.1

- Usunięte zaznaczanie dojazdu do działki: po usunięciu automatu nie było potrzebne. Małe uprawy (np. ziemniaki) są układane na jednym końcu działki.
- W ustawieniach płodozmianu zostały tylko plon i wysiew: ceny, koszty i dopłaty służyły automatowi. Zysk liczysz w „Koszty i zysk”.

## 0.66.0

- Koniec z automatem: rośliny i hektary ustawiasz sam. Usunięte „Rozłóż na działkach”, warianty i automatyczny plan płodozmianu.
- Płodozmian: dotknij pola w tabeli (działka i rok), dodaj rośliny i hektary.
- Na mapie działki pasy wzdłuż; granicę przeciągasz palcem, hektary zmieniają się na żywo.
- Podpowiedzi przy każdej roślinie (przerwa, ta sama co rok temu, gleba, pH, za późny siew, herbicydy) i „Dobrze pasowałyby tu”.
- Zestawienie sezonu: hektary roślin, wolne, nasiona, NPK, próchnica.

## 0.65.0

- Płodozmian: na jednej działce można ustawić kilka roślin z hektarami dla każdej, przy propozycjach i w planie na kolejne lata.
- Tabela płodozmianu pokazuje wszystkie rośliny z działki, nie tylko największą.
- Planer pól korzysta z płodozmianu: przerwy i choroby na działce, kategoria gleby i pH, rośliny zakazane, działki wyłączone i dzierżawy, uprawy ustawione ręcznie.
- Przycisk „Uzupełnij z płodozmianu” wpisuje hektary roślin z propozycji.
- Pod działką w planie są uwagi płodozmianu, np. „ta sama co rok temu”.

## 0.64.0

- Klasy ziemi: pola z „?” są po aktualizacji odczytywane jeszcze raz same (wystarczy włączyć klasy na mapie). Nazwy już przypisane zostają.
- Planer pól: przypinanie rośliny do działki (pinezka przy roślinie).
- Planer pól: kilka wariantów do wyboru: „Jak zwykle”, „Pod ziemię”, „Najmniej dzielenia”.
- Planer pól: uczy się z poprzednich sezonów, jak dzielisz działki i gdzie zwykle masz małe uprawy.

## 0.63.2

- Planer pól: pasy wzdłuż działki, równo z jej bokami (bez skosów). Najpierw całe działki pod jedną roślinę, dopiero potem dzielenie. Przełącznik „W poprzek” daje zwarte kawałki. Małe uprawy (np. ziemniaki) to krótki wąski pasek przy wjeździe, między dwiema dużymi.

## 0.63.1

- Klasy gleb: aplikacja czyta z mapy wszystkie klasy (RI–RVIz, ŁI–ŁVI, PsI–PsVI, lasy Ls, Lz, Lzr, Br, Wsr), nie tylko RIVa, RIVb i RV.
- Klasy gleb: pobieram szerszy wycinek mapy, żeby znaleźć napisy klas leżące dalej od działki. Na polu z „?” wybierz „Pobierz pola od nowa”.
- Planer pól: dojazd zaznaczasz dwoma dotknięciami jako odcinek krawędzi, nie cały bok.
- Planer pól: małe uprawy (np. 4 a ziemniaków) zostają w zadanej wielkości, jako prostokąt, nie cienki pasek.
- Obora: każde zwierzę ma ikonę według rodzaju (krowa, jałówka, byk, cielę, locha, knur, owca, koza itd.), na stanowisku, na listach i na karcie.

## 0.63.0

- Planer pól (Płodozmian → Planer pól): wpisujesz, ile hektarów czego chcesz, a aplikacja rozkłada to po działkach według klas gleb i poprzednich upraw, bez skrawków. Po zaznaczeniu dojazdu tnie działkę na proste pasy od strony wjazdu. Plan zapiszesz jako uprawy sezonu.

## 0.62.0

- Klasy gleb to teraz kolorowe pola na działkach, z nazwą klasy i hektarami. Pobierają się raz i działają bez internetu.
- Pole z „?” albo ze złą klasą: dotknij go i wybierz właściwą.

## 0.61.5

- Wniosek PDF: aplikacja czyta już tylko dane (uprawy, hektary, ekoschematy), bez mapek. Obrysy upraw pobierzesz z ARiMR albo narysujesz.
- Numer działki na mapie jest zawsze w jej obrębie.
- Pobieranie z ARiMR samo ponawia pytanie, gdy odpowiedź nie przychodzi, i pyta o kilka działek naraz.

## 0.61.4

- Uprawy z ARiMR narysowane skośnie do granicy dochodzą teraz do niej na całej długości (pobierz je ponownie).

## 0.61.3

- Mapa pokazuje, gdzie jest wolne (żółte paski z powierzchnią) i co jest nieuprawne (szare).
- Powierzchnia uprawna działki (bez zabudowań, rowów i zadrzewień) pobierana z ARiMR razem z uprawami, z możliwością ręcznej poprawki. „Wolne” liczy się od niej.

## 0.61.2

- Uprawy pobrane z ARiMR są dociągane do granic działek (przy różnicy do 2,5 m). Żeby poprawić już zapisane, pobierz je jeszcze raz.
- Mapa: klasy gleb widać tylko na Twoich działkach.
- Integracje: ostrzeżenie przed zmianą adresu.
- Uprawy z ARiMR: aplikacja dłużej czeka na wolny serwer, a przy błędzie pokazuje jego powód.

## 0.61.1

- Nowy ekran „Integracje” (Więcej → Ustawienia i kopia): można tam zmienić adres usługi ARiMR, gdyby agencja go zmieniła.
- Import wniosku po pobraniu upraw z ARiMR nie dodaje ich drugi raz.

## 0.61.0

- Pola: nowy przycisk „Uprawy z ARiMR” pobiera zadeklarowane uprawy z Twoich działek (od 2025 r.) razem z obrysami i powierzchnią z publicznej mapy agencji. Uprawom, które już są w aplikacji, poprawia obrys.

## 0.60.0

- Klasa ziemi przy działce: pobierana z rejestru gruntów (GUGiK) albo wpisana ręcznie; po imporcie wniosku uzupełnia się sama.
- Mapa: przełącznik „Klasy gleb” pokazuje granice i oznaczenia klas.
- Import z PDF: tereny zakreskowane na mapkach (bez płatności) są zapisywane i widoczne na mapie działki.

## 0.59.0

- Wąskie paski mają wspólne boki z sąsiednimi uprawami: bez szczelin i ściętych rogów.
- Obrys uprawy można poprawić lub narysować od razu w oknie importu: dotknij uprawy na mapie albo „Popraw obrys”.
- Z PDF wniosku czytane są: powierzchnia gruntów rolnych i położenie działek, skład międzyplonu (zakłada międzyplon), płatności z sumami hektarów, numer i status dokumentu oraz numer producenta.
- Po imporcie dane wniosku są w „Więcej” → „Wniosek”.
- Przełącznik zastępowania rysunków działa też przy imporcie z GML.

## 0.58.2

- Obrysy upraw z PDF idą dokładnie po niebieskich liniach: proste boki bez załamań, ostre rogi, także wąskie paski.
- Wierzchołki blisko granicy działki są do niej dociągane.
- Gdy działka jest na kilku mapkach, każda uprawa jest brana z tej, na której wyszła najlepiej.
- Powierzchnia rysunku jest dopasowywana co do ara do powierzchni z wniosku, o ile pozwala na to granica działki.

## 0.58.1

- Obrysy upraw z PDF czytane po liniach na mapkach: proste boki, bez nachodzenia upraw na siebie, lepiej rozróżnione podobne pola.
- Przed zapisem importu widać podgląd mapy. Nowe rysunki mogą zastąpić wcześniejsze.
- Bardzo małe i wąskie uprawy mogą zostać bez rysunku — są wymienione przed zapisem.
- Poprawiony napis nachodzący na pole „Roślina” w imporcie.

## 0.58.0

- Import wniosku o płatności z pliku PDF: sezon, uprawy z literami i powierzchniami, działki, ekoschematy oraz obrysy upraw odczytane z mapek. Działki bez granic są pobierane z internetu.
- Uprawa bez rysunku (np. bardzo mała) jest wymieniona przed zapisem — trzeba ją narysować ręcznie. Obrysy z mapek są przybliżone, warto je obejrzeć.
- Rysowanie uprawy: przycisk „Dopasuj do …” przesuwa najdłuższy swobodny bok tak, żeby powierzchnia zgadzała się z wpisaną.
- Na komputerze mapa przy rysowaniu uprawy zajmuje całą wysokość, przyciski są obok.

## 0.57.0

- Obora od razu pokazuje plan budynku z dużymi numerami, „Zajmij się” i szukanie. Dodawanie budynków, filtry, zgłoszenia, rejestr i eksport są pod trzema kropkami.
- Start na komputerze: sprawy na dziś, duże przyciski i mapa pól; w menu „Ustawienia”.
- Oprysk, nawóz i prace: rzadziej używane pola pod „Pozostałe dane”.
- Po imporcie z xlsx: pobieranie granic działek i zaznaczanie, gdzie co rośnie. Plik wniosku (GML) zaznacza uprawy sam.
- Wczytywanie granicy działki z pliku GML (układ 2000) — numer z nazwy pliku.
- Wyczyść bazę: bez zalogowania widać przycisk „Zaloguj się na serwer” — wtedy po haśle usuwana jest też baza na serwerze.

## 0.56.0

- Import wykazu działań z arkusza xlsx: uprawy, prace, opryski i nawożenie, z podglądem przed zapisem. Ponowny import dodaje tylko nowe wiersze.

## 0.55.2

- Rysunek uprawy sam przycina się do granic działki i omija mniejsze uprawy, które leżą w środku.
- Punkty mocniej przyciągają się do granic.
- Po usunięciu uprawy wracasz do listy pól zamiast na czarny ekran.
- Aktualizacja pokazuje pobrane i wszystkie MB oraz procent.

## 0.55.1

- Uprawy nie nakładają się na siebie: narysowana uprawa odejmuje swój kawałek od tej, na której leży (po potwierdzeniu).
- Stare nakładające się uprawy można poprawić jednym dotknięciem na karcie z mapą uprawy.

## 0.55.0

- Aktualizacje mają własny kafelek w „Więcej”.
- Faktury: „Zapłacone / Do zapłaty”, termin płatności trafia do terminów, filtry na liście.
- Wydruki dla kontroli: opryski, nawożenie, rejestr zwierząt i wszystkie prace na polu.
- Koszty i zysk: duża kwota zysku i paski przy polach.
- Terminy pokazują, ile dni zostało; pilne w ramce.
- Maszyny: ramka przy zbliżającym się przeglądzie i ostatnia naprawa.
- Ustawienia: większe litery i wyłączanie ruchomych obrazków.
- Na komputerze: menu po lewej, a na Starcie rysunek pól.

## 0.54.0

- Moje pola: rysunek pól z kolorami upraw, lista upraw, „Dodaj działkę” zawsze na dole.
- Karta uprawy: rysunek, powierzchnia, gleba i pH, prace po kolei, „Zakończ uprawę” i „+ Zapisz pracę” (praca, oprysk albo nawożenie).
- Mapa uprawy: zaznaczanie przez „Narysuj”, „Cała działka” lub „Prostokąt”; podział i łączenie przez „Linia”, „Kwadrat w środku”, „Połącz pola”.
- Zdjęcia i notatki na jednym ekranie, z wyborem uprawy.
- Płodozmian automatyczny: ekran „Co zasiać?” z oceną planu i przyciskiem przyjęcia na dole.

## 0.53.0

- Obora: karta „Zajmij się”, szukanie po numerze, ekran „Zgłoszenia”, nowy wygląd karty zwierzęcia, leczenia i sprzedaży.
- Plan budynków: ostrzeżenie o porodach z przyciskiem „Przenieś”, większe potwierdzenie przeniesienia.
- Magazyn jako półki z kafelkami.
- Nowe okno aktualizacji z listą zmian i etapami instalacji.
- Ekran „Wersje i kopie” pokazuje nową wersję, listę zmian i przycisk
  „Pobierz i zainstaluj”; na komputerze okno aktualizacji jest na środku.

## 0.52.0

- Prace w polu: animacja na górze formularza, uprawy do klikania, duże przyciski − i + przy dawce, wysiewie i zbiorze, „Zapisz” i „Wróć” zawsze na dole.
- Po nowym wpisie pieczątka „Zapisane” z przyciskiem „Cofnij”.
- Głos: ekran „Dobrze zrozumiałem?” pokazuje pracę, uprawę, dzień i dawkę do poprawienia. Orkę i podobne prace zapisuje od razu.

## 0.51.0

- Nowy wygląd: duże przyciski z grubą ramką, czcionka Barlow, nowe ikony.
- Start „Co dziś robisz?”: pilne sprawy w jednej karcie, prace w kółku i przycisk „Powiedz” (mówisz przez mikrofon na klawiaturze, aplikacja otwiera właściwy formularz).
- Na dole Obora, Magazyn i Więcej; pozostałe ekrany mają przycisk „Wróć”.
- „Więcej” w czterech rozwijanych grupach; „Pola” i „Dziennik” są w grupie „Pola i płodozmian”.

## 0.50.0

- Rysowanie uprawy na mapie: punkty przyciągają się do narożników i boków sąsiednich upraw i działek, a bok biegnie po łagodnie wygiętej granicy. Można to wyłączyć.
- Komputer: otwieranie PDF-ów etykiet, zdjęć faktur i nagrań działa na Linuksie i Windowsie.

## 0.49.1

- Paragony: odczyt pozycji bez jednostki („2 x3,49”, „1.000*4,99”) i w kolumnach; nazwa sklepu z góry paragonu.
- Android: poprawka ustawień budowania, przez które odczyt tekstu i kodów mógł nie działać w wydanej aplikacji.
- Nieudany odczyt pokazuje treść błędu.

## 0.49.0

- Jeden oprysk lub nawożenie na kilka upraw naraz: osobny wpis dla każdej, według jej powierzchni. Przy oprysku tylko ta sama roślina.
- Gotowe zestawy w opryskach i nawożeniu: zapis pod nazwą i wypełnienie jednym dotknięciem.
- Faktura od znanego sprzedawcy: pozycje dostają kategorię i maszynę jak poprzednio.

## 0.48.0

- Podpowiedzi z historii i z gotowej listy: naprawy i nazwy maszyn, opisy zdjęć.
- Podpowiedzi z historii: sprzedawca i nabywca na fakturze, uwagi do prac, zwierząt, sprzedaży i padnięć, powód użycia środka, osoba przy szkoleniu.
- Przy pracy podpowiadają się też maszyny z Twojej listy.

## 0.47.0

- Wyczyść bazę (Ustawienia): z hasłem i potwierdzeniem, po kopii na serwerze; dane znikają też z innych urządzeń.
- Serwer: liczba trzymanych kopii, stan drugiej kopii, aktualizacja PocketBase, poprawki systemu w nocy, historia operacji i cofanie.
- Drugi adres przez VPN oraz zdjęcia i faktury tylko w domu.
- Przy urządzeniach widać wersję aplikacji.
- Żeby działały nowe funkcje serwera, uruchom w kontenerze jeszcze raz serwer.sh.

## 0.46.0

- Nowy ekoschemat: materiał siewny elitarny lub kwalifikowany, z terminem na dokumenty.
- Ewidencja: informacja, że od 2027 do odczytu maszynowego służy plik CSV.
- Aplikacja działa dużo szybciej przy dużej liczbie wpisów.
- Porządek w kodzie: podzielone największe ekrany, testy pilnują warstw i ekranów bez testów.

## 0.45.0

Mapa i powierzchnie:

- Ortofotomapa ładuje się kawałkami i zostaje w pamięci, więc przy przesuwaniu i przybliżaniu nie znika.
- Mapa pokazuje uprawy w kolorach, z nazwą i powierzchnią, oraz sumę zajętej i wolnej ziemi.
- Przy zaznaczaniu uprawy widać powierzchnię w arach i hektarach oraz ile wychodzi poza działki.
- Ostrzeżenie, gdy uprawy zajmują więcej niż działka; w formularzu i przy działce widać wolne miejsce.

## 0.44.0

Faktury KSeF, sprawdzone na przykładowych plikach Ministerstwa Finansów:

- Korekta pokazuje różnicę, a nie dwie pozycje (przed i po).
- Faktura w obcej walucie jest przeliczana kursem z faktury; bez kursu kwoty zostają do wpisania.
- Faktura uproszczona z jedną pozycją dostaje kwotę z podsumowania.
- Informacja przy korekcie, zaliczce i fakturze końcowej.

## 0.43.0

- Linux: token logowania i token Proxmoxa trafiają do pęku kluczy (KWallet, GNOME Keyring), w bazie zostaje tylko nazwa. Potrzebny program `secret-tool`.
- Windows: oba tokeny są szyfrowane kontem użytkownika.
- Zabezpieczenia pokazują, czy token jest zaszyfrowany.
- Zablokowany pęk kluczy nie wylogowuje.

## 0.42.0

- Ekrany synchronizacji i serwera wyglądają jak na makietach: zakładki jako przyciski, kolorowe karty, a na komputerze menu z boku i kolumny.
- Nowy serwer: konto właściciela zakładasz na tym samym ekranie.
- Owce i kozy obok bydła i świń, z własnymi terminami zgłoszeń.
- Własne liczby dni (ruja, ciąża, zasuszenie, odsadzenie) i pojemność kojców.
- Leki z ilością oraz zużycie paszy schodzą z magazynu.
- Eksport zwierząt i zdarzeń do CSV.
- Poprawione normy: spis dotyczy świń, nie owiec.

## 0.41.0

- Panel serwera w aplikacji: stan, dysk, kopie i przywracanie, dziennik, ponowne uruchomienie, poprawki systemu. Na starszym serwerze trzeba raz uruchomić `serwer.sh`.
- Karta Proxmox: stan kontenera, włączanie i wyłączanie, migawki, powiększanie dysku.
- Nowy serwer: polecenie dla Proxmoxa, instalacja na komputerze z Linuksem, szukanie w sieci domowej.
- Parowanie telefonu kodem QR.
- „Plan na dziś” na pierwszym ekranie, kafle ze zwierzętami do sprawdzenia, filtry terminów.
- Normy opisane prostym językiem, podsumowanie zadeklarowanych ekoschematów.

## 0.40.0

- Role: dla każdego działu Brak, Podgląd, Edycja albo Edycja i usuwanie.
- Faktury, magazyn i koszty widzi tylko właściciel i rola, której to nadano.
- Przyciski, których konto nie może użyć, są ukryte.
- Po odebraniu dostępu dane znikają z urządzenia przy synchronizacji.

## 0.39.0

- Konta pracowników: właściciel dodaje je w Więcej → Zabezpieczenia.
- Własne role: nazwa i to, co rola może dopisywać i czy może usuwać. Gotowe: Właściciel, Pracownik, Podgląd; konto można zablokować.
- Zmiany, których konto nie może wprowadzić, są cofane z informacją (kopia zostaje w bazie).

## 0.38.1

- Naprawiona synchronizacja, gdy w starszej wersji był usunięty jakiś wpis („Bad state: No element”).
- Błąd aplikacji nie jest już pokazywany jako brak połączenia.

## 0.38.0

- Więcej → Zabezpieczenia: blokada PIN-em, na Androidzie także odciskiem palca.
- Android: sesja logowania jest zaszyfrowana kluczem z magazynu systemu.
- Nowe hasła mają co najmniej 15 znaków; stare nadal działają.
- Zmiana hasła wylogowuje pozostałe urządzenia; lista urządzeń konta.
- Adresy Tailscale działają bez HTTPS.
- Instalacja serwera nie przerywa się, gdy konto już istnieje.

## 0.37.0

- Codzienna kopia na serwerze (7 dziennych, 4 tygodniowe, 3 miesięczne), każda sprawdzana przez uruchomienie z niej serwera.
- Druga kopia poza serwerem (folder sieciowy lub SSH) i przywracanie: `miedza-restore`.
- Android nie zabiera danych Miedzy do kopii systemowej ani przy przenoszeniu na nowy telefon.
- Na istniejącym serwerze uruchom ponownie polecenie instalacyjne.

## 0.36.0

- Nowa synchronizacja (CRDT): wysyłane są pojedyncze zmienione pola, więc zmiany z kilku urządzeń łączą się same i niczego nie nadpisują.
- To samo pole zmienione na dwóch urządzeniach: obowiązuje nowsza wartość, a „Historia zmian” pozwala przywrócić drugą.
- Poprawka wygrywa z usunięciem tego samego wpisu gdzie indziej.
- Serwer ogranicza liczbę prób logowania.
- Po aktualizacji serwera zaktualizuj aplikację na wszystkich urządzeniach: starsze wersje nie wyślą zmian, dopóki nie zostaną zaktualizowane.

## 0.35.0

- Paragony i faktury jak w Obwodzie: skanowanie na żywo (Android) z latarką, długi paragon składany w jedną listę.
- Lepszy odczyt: „2 szt x 9,99”, długie nazwy w dwóch wierszach, rabaty, ceny netto przeliczane na brutto, prostowanie krzywego zdjęcia.
- Zdjęcie z powiększaniem, wklejanie tekstu dokumentu, stała informacja o różnicy sumy.
- Nazwy dopasowywane do już używanych; ostrzeżenie przy dodaniu drugi raz tego samego dokumentu.

## 0.34.0

- Faktura ze zdjęcia (telefon) lub z pliku PDF: odczyt daty, numeru, sprzedawcy, kwoty i pozycji, do sprawdzenia przed zapisem. Działa na urządzeniu.
- Wczytywanie faktury z KSeF (plik XML).
- Eksport kosztów i sprzedaży oraz wyników upraw do CSV.
- Pobieranie nazw nawozów z wykazu MRiRW (podpowiedzi przy wpisywaniu).

## 0.33.0

- Mapy można przybliżać dwoma palcami, przyciskami i kółkiem myszy, a przesuwać palcem. Po przybliżeniu zdjęcie z geoportalu jest dokładniejsze.
- Dodając uprawę, wybierasz „Cała działka” albo „Zaznacz na mapie”.
- Poprawione pobieranie zdjęcia z geoportalu przy podziale i wycinaniu uprawy.

## 0.32.0

- Magazyn: zakupy z faktur minus zużycie z zabiegów, nawożenia i siewu, z ręcznym spisem.
- Faktury i paragony ze zdjęciem lub PDF, zakupy i sprzedaż, z wyszukiwaniem.
- Koszty i zysk: cały rok oraz wynik każdej uprawy i na hektar.
- Maszyny: przegląd, ubezpieczenie, serwis z przypomnieniami i historia napraw.
- Notatki głosowe i pisane, też z przycisku „+”.
- Serwer synchronizacji przyjmuje PDF i nagrania (aktualizuje się sam).

## 0.31.0

- Podział uprawy na mapie jak w eWniosekPlus: linia z załamaniami, obie części zachowują roślinę, zabiegi i karencja idą za obiema.
- Scalanie stykających się upraw z wyborem rośliny dla całości.
- Można też narysować granice uprawy na mapie.
- Dotychczasowy podział i łączenie działek nazywa się teraz „po podziale/scaleniu geodezyjnym”.

## 0.30.0

- Wytnij prostokąt (w edycji działki): narysuj kwadrat lub prostokąt w środku działki albo na styku kilku, przesuń i obróć. Aplikacja liczy hektary z każdej działki i dodaje na tym uprawę; uprawa, która tam rosła, jest pomniejszana po potwierdzeniu.

## 0.29.0

- Płodozmian w nowym wyglądzie: kolorowa tabela pól i sezonów, warianty jako karty, „Dlaczego tak?”.
- Rośliny do płodozmianu (z przerwami) i ustawienia automatu na osobnych stronach.
- Propozycje na bieżący sezon wybiera się przyciskami i zapisuje razem.
- Podział działki: przycisk „Równe części”.

## 0.28.0

- Podział działki na mniejsze i łączenie kilku w jedną (w edycji działki). Uprawy od wybranego sezonu przechodzą na nowe działki, starsze zapisy zostają.

## 0.27.0

- Płodozmian: trzy warianty (jak dotąd, zysk, gleba) i opłacalność z własnych plonów, cen, kosztów i dopłat.
- Ustawienia działki: choroby, blok pól, koniec dzierżawy, historia upraw i odmian.
- Braki maszyn, poplony, obornik, lista nasion, zapotrzebowanie N, P, K, próchnica i spiętrzenie zbiorów.
- Kwaśna gleba z badań, przypomnienie o herbicydach z poprzedniego roku, mapa i PDF planu.

## 0.26.0

- Płodozmian: minimum i maksimum hektarów dla rośliny, np. pod paszę.
- Ustawienia działek: pomijanie w planie i rośliny, których nie siać.
- Ręczny wybór uprawy w planie; reszta działek przelicza się wokół niego.

## 0.25.0

- Płodozmian układa się z danych gospodarstwa: zachowuje dotychczasowe proporcje upraw, uwzględnia glebę i zostawia sady oraz trwałe trawy.
- Nie proponuje rzepaku ozimego ani jęczmienia ozimego po roślinach zbieranych za późno.

## 0.24.0

- Płodozmian automatyczny: plan na 1–5 sezonów dla wszystkich działek, z własną kolejnością roślin albo dobieraniem przez aplikację.
- Ustawienia przerw między uprawami.

## 0.23.0

- Więcej → Płodozmian: historia upraw z trzech lat na każdej działce i propozycje na wybrany sezon z uwzględnieniem gleby.
- Sprawdzenie normy GAEC 7 (zmianowanie albo dywersyfikacja).
- Wybór roślin do propozycji i dodawanie uprawy jednym przyciskiem.

## 0.22.2

- Leczenie: lista typowych dolegliwości krów i świń w polu „Co dolega”.
- Rejestr leków pobiera się sam przy pierwszym wpisie; podpowiedzi także po nazwie substancji (po ponownym pobraniu rejestru), a błąd pobierania widać w formularzu.

## 0.22.1

- Plan budynków: na komputerze zwierzę przeciąga się od razu myszą; kursor i podświetlenie pokazują, co można zrobić.
- Dotknięcie wolnego miejsca pozwala wybrać zwierzę, które tam wstawić.
- „Przenieś” w karcie także dla zwierzęcia bez miejsca.
- Ikonki krowy i świni na planie.

## 0.22.0

- Pola → import z wniosku: plik GML z eWniosekPlus (działki rolne) z podglądem przed zapisem; granice na mapie, powierzchnie, uprawy i ekoschematy.
- Uwaga: import nie był jeszcze sprawdzony na prawdziwym pliku z ARiMR.

## 0.21.0

- Zwierzęta → „Budynki i zwierzęta”: obory i chlewnie z własnymi nazwami, plan rysowany ze stanowisk, klatek porodowych i kojców.
- Przenoszenie przeciągnięciem, z potwierdzeniem i zamianą miejsc.
- Karta sztuki: rodzaj, płeć, wiek, miejsce, kolczyk i duplikat, ruja, krycie, poród i przewidywane terminy.
- Historia leczenia z karencją na mleko i mięso liczoną od ostatniej dawki, uzupełnianie z wcześniejszych wpisów, leczenie całego kojca.
- Karencje z Rejestru Produktów Leczniczych (pobierany w aplikacji, źródło: Centrum e-Zdrowia, CC BY 4.0).
- Szukanie zwierzęcia z podświetleniem na planie, filtry i najbliższe terminy.
- Sprzedaż i padnięcie trafiają do rejestru z terminem zgłoszenia; ostrzeżenie o karencji przy sprzedaży.
- Przypomnienia o rui, porodzie, zasuszeniu i kolejnej dawce leku.

## 0.20.0

- Jedną pracę (np. orkę) można wpisać od razu na kilka pól; czas pracy dzieli się według powierzchni.
- Przy pracy: głębokość, ciągnik i maszyna, kto wykonał, czas. Maszyna i głębokość wpisują się z ostatniej takiej pracy.
- Zbiór: plon razem lub z hektara (liczy się sam), a przy pokosie albo zbiorze części pola uprawa zostaje.
- Przy wpisach (prace, zbiór, oprysk, nawóz) przypomnienia o zgłoszonych ekoschematach i normach GAEC 5 i 6, z ostrzeżeniem, gdy wpis może łamać warunek.
- „Zbiór” w menu „+” otwiera od razu zbiór z plonem.

## 0.19.0

- Nowy wygląd i motywy: Łąka, Noc, Słońce, OLED, Miedź.
- Dolne menu: Dziennik, Pola, przycisk „+”, Zwierzęta, Więcej.
- Moje pola: karty upraw z kształtem działki i najbliższym terminem.
- Dziennik: wszystkie prace, opryski, nawozy, zdarzenia i zdjęcia w kolejności dni.
- Ewidencja, eksport, ustawienia i pozostałe ekrany są w „Więcej”.

## 0.18.0

- Powiadomienia o terminach na telefonie: zgłoszenia zwierząt, dopłaty i nabory, karencja, badania, ekoschematy.
- Ustawienia > Powiadomienia: co przypominać i o której, próbne powiadomienie.
- Po aktualizacji pozwól Miedzy na powiadomienia.

## 0.17.0

- Nowa zakładka Zwierzęta: bydło i świnie, rejestr zdarzeń.
- Terminy zgłoszeń do IRZplus i spisu świń (Miedza nic nie wysyła).
- Normy i przepisy są teraz w Ustawieniach.
- Zaktualizuj aplikację na wszystkich urządzeniach, żeby zwierzęta się synchronizowały.

## 0.16.1

- Ortofotomapa: dodany brakujący parametr wymagany przez Geoportal.

## 0.16.0

- Terminy naborów ARiMR pobierają się same z gov.pl (raz dziennie).
- Przedłużenie wniosku o dopłaty zmienia termin w aplikacji.
- Przy przesuniętym terminie widać starą i nową datę.

## 0.15.1

- Poprawione pobieranie ortofotomapy; przy błędzie widać jego treść.
- Przy błędzie pobierania granic widać numery działek.

## 0.15.0

- Mapa z granicami działek i ortofotomapą.
- Zdjęcia z lokalizacją, przypisywane do działki i synchronizowane (serwer zaktualizuje się sam).
- Ekoschematy działek i lista terminów.
- Terminy opryskiwacza, szkolenia i badań gleby.
- Kopia zapasowa nie obejmuje plików zdjęć.

## 0.14.0

- Siew: wysiew kg/ha z obsady, MTZ i zdolności kiełkowania, ilość na pole.
- Badania gleby z oceną zasobności i potrzeb wapnowania.
- Plan nawożenia z limitem azotu dla uprawy.
- Ostrzeżenia o wodzie i stokach (ustawiane w działce).
- Zaktualizuj wszystkie urządzenia: starsza wersja gubi nowe pola przy edycji.

## 0.13.0

- Zaprawianie w porcjach: ile środka i wody na każdą.
- Ewidencja → Prace: zabiegi ze wszystkich pól, z filtrami i eksportem do PDF.

## 0.12.0

- Zaprawianie i pomieszczenia: baza środków z rejestru, dawki i obliczanie potrzebnej ilości środka i wody.

## 0.11.0

- Ewidencja zaprawiania nasion i zabiegów w magazynach i szklarniach.
- Eksport ewidencji oprysków do PDF.
- Zaktualizuj wszystkie urządzenia, żeby widziały nowe wpisy.

## 0.10.0

- Przed instalacją aktualizacji widać, co nowego, także z pominiętych wersji.
- Linux: aktualizacja pobiera tylko zmienione pliki (od następnej wersji).

## 0.9.1

- Baza nawozów i podpowiedzi pokazują nawozy wybranego rodzaju, pogrupowane.

## 0.9.0

- Baza nawozów ze składem (N, P2O5, K2O, CaO, MgO, SO3), także bez azotu.
- Szybki wybór dawki i ilość nawozu na pole.
- Na komputerze okno startuje zmaksymalizowane.
- Zaktualizuj wszystkie urządzenia: starsza wersja przy edycji gubi nowe składniki.

## 0.8.0

- Ewidencja nawożenia azotem z wyliczaniem N i eksportem CSV.
- Kolejność prac przy każdej uprawie, także zaplanowanych.
- Zaktualizuj aplikację na wszystkich urządzeniach, żeby widziały nowe wpisy.

## 0.7.1

- Naprawione natychmiastowe pobieranie zmian z drugiego urządzenia.

## 0.7.0

- Zmiana z drugiego urządzenia przychodzi od razu, a pasek u góry pokazuje stan synchronizacji.
- Serwer sam się aktualizuje. Na istniejącym serwerze uruchom jeszcze raz skrypt instalacyjny.
- Dzienna kopia bazy przed przyjęciem zmian z serwera.

## 0.6.1

- Pierwsze konto na serwerze można utworzyć w aplikacji. Na serwerze z 0.6.0 uruchom jeszcze raz skrypt instalacyjny.

## 0.6.0

- Synchronizacja telefon–komputer przez własny serwer ([instrukcja](docs/SERWER.md)).
- Z etykiety odczytywane są też: maksymalna dawka, liczba zabiegów, odstęp i ilość wody, z ostrzeżeniami przed zapisem.

## 0.5.3

- Pogoda: do identyfikatora zawierającego sam obręb dopisywany jest numer działki. Błąd pokazuje szukany identyfikator.

## 0.5.2

- Naprawione pobieranie pogody: odpowiedź GUGiK błędnie oznaczona jako skompresowana jest czytana poprawnie. Ta sama obsługa przy wyszukiwaniu działki.

## 0.5.1

- Błąd pobierania pogody pokazuje, który serwis zawiódł i dlaczego.

## 0.5.0

- Temperatura i wiatr przy zabiegu, z przyciskiem pobrania z IMGW (najbliższa stacja).
- Ostrzeżenie przy wietrze powyżej 4 m/s.

## 0.4.0

- Kalkulator przy zabiegu: ilość środka na powierzchnię, ciecz i podział na zbiorniki.
- Karencja czytana z etykiety dla wybranej uprawy (do sprawdzenia przez użytkownika).

## 0.3.1

- Naprawione „Odśwież bazę środków”: gov.pl wstawia w nazwy plików niewidoczne znaki.

## 0.3.0

- Wbudowany rejestr środków ochrony roślin MRiRW z 14.12.2026 (działa bez internetu).
- Przycisk „Odśwież bazę środków” w Ustawieniach pobiera aktualne pliki z gov.pl.
- Przycisk „Etykieta” pobiera etykietę środka (PDF) z gov.pl i zapamięta ją na później.
- Podpowiadanie nazwy i numeru zezwolenia; wybór zastosowania dla uprawy uzupełnia dawkę i przyczynę.
- Ostrzeżenia: środek po terminie, uprawa spoza rejestru, dawka powyżej maksymalnej.

## 0.2.1

- Szybkie wypełnianie zabiegu: ostatnie środki, gotowe przyczyny, powtórzenie zabiegu, oprysk z ekranu uprawy.
- Sprawdzanie przed zapisem: dawka, data, godzina, faza BBCH, powtórzony zabieg, braki.

## 0.2.0

- Ewidencja oprysków: mieszaniny, dawki, faza BBCH, przyczyna zabiegu.
- Karencja: termin zbioru przy uprawie i ostrzeżenie przy wcześniejszym zbiorze.
- Eksport zabiegów z przedziału dat do CSV.
- Kopia zapasowa i przywracanie danych.

## 0.1.4

- Przycisk „Pobierz dane z GUGiK”: obręb, gmina i powierzchnia z mapy po identyfikatorze działki.
- Niepełny identyfikator uzupełnia się o numer działki, a błędny jest zgłaszany.

## 0.1.3

- Podpowiedzi upraw, odmian, obrębów i gmin.
- Automatyczne uzupełnianie: kod EPPO, wolna powierzchnia, litera działki rolnej, numer działki z identyfikatora TERYT.
- Klawiatura dopasowana do pola.

## 0.1.2

- Automatyczne aktualizacje z Releases: pytanie przy starcie i przycisk w Ustawieniach.
- Przed aktualizacją powstaje kopia bazy `before-update.db`.

## 0.1.1

- Instalacja na Linuksie skryptem `install.sh` (ikona w menu).
- Instalator dla Windowsa.
- Instrukcje instalacji i ustawienia.

## 0.1.0

Pierwsza wersja testowa.

- Działki i uprawy: kilka upraw na działce, jedna uprawa na kilku działkach.
- Zakończenie uprawy, historia i sezony.
- Motywy i lista przepisów.
- Dane zapisywane lokalnie, bez kopii zapasowej i synchronizacji.
