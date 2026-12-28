# Plan

- [x] 0.1: działki, uprawy (kilka na działce, jedna na kilku działkach), zakończenie uprawy, sezony, motywy, lista przepisów, zapis lokalny.
- [ ] Opryski z importem rejestru środków ochrony roślin, karencja, eksport z przedziału dat.
- [ ] Kopia zapasowa i synchronizacja z własnym serwerem (PocketBase).
- [ ] Kolejność prac i nawożenie.
- [ ] Zdjęcia geotagowane, granice działek z ULDK.
- [ ] Asystent AI (niżej).
- [ ] Ekoschematy i terminy, sprzęt i szkolenia.
- [ ] Zwierzęta i IRZplus.

## Asystent AI

Działa w całej aplikacji:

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
