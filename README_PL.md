# Karpia daj! — wersja natywna

Rozpakuj ZIP, zaimportuj project.godot w Godot 4.4.1 Standard i poczekaj na import zasobów. F5 uruchamia Main.tscn. Projekt używa renderera Forward+ i GDScript. Nie wymaga dodatków. Głos lektora zależy od dostępności polskiej syntezy mowy w systemie.

## Wersja 9

- W domu zbierz siatkę i gazetkę, znajdź klucze w kuchni i wróć do drzwi. F przełącza nawigację między głównym zadaniem a najbliższą brakującą bombką. Komplet pięciu bombek daje dodatkowe serce na parkingu i w sklepie.
- W sklepie ścigasz się na trasie o długości około 215 m. W przyspiesza, S hamuje, A i D zmieniają tor jazdy. Spacja daje krótkie pchnięcie. Jedź za rywalem, aby odzyskać siłę. Turkusowe strzałki uruchamiają turbo, a pominięcie pola przerywa serię.
- Wynik wyścigu decyduje o przewadze przy ladzie. Rekord czasu zapisuje się lokalnie w user://slalom.cfg.
- W menu używaj myszy albo strzałek w górę i w dół. Enter zatwierdza zaznaczoną opcję. Esc wraca o jeden poziom.
- Trasa w scenes/Slalom.tres zawiera próbki co 10 cm, począwszy od 5 m przed startem. Składowe X i Y zapisują położenie na płaszczyźnie XZ. Z to kąt w radianach, W to maksymalne bezpieczne przesunięcie w bok. Przy zmianach układu sklepu zaktualizuj trasę i granice kolizji.

## Sterowanie

- WASD lub strzałki sterują ruchem i pojazdem. Shift włącza bieg.
- Podczas chodzenia poruszaj myszą bez klikania, aby obracać kamerę. Q i E też działają. Esc zwalnia kursor.
- Spacja obsługuje akcję etapu, przepychanie i szarpanie ryby. Podczas jazdy można też użyć R.
- Przy kasie kliknij ekran, wybierz rybę, użyj wagi, sprawdź kwotę, zapłać przy terminalu i odbierz paragon. Klawisze 1–3 wybierają produkt, Enter przechodzi dalej.
- Esc otwiera pauzę, M wycisza dźwięk, F11 przełącza pełny ekran. Przełączenie na inne okno włącza pauzę, a wyciszenie zapisuje się w user://audio.cfg.

## Telefon

Lewy kciuk steruje ruchem i jazdą, przeciąganie po prawej stronie obraca kamerę. ⚡ to akcja, ✦ szukanie bombek w domu, II pauza. Telefon startuje na profilu Niski.

APK: w Godot 4.4.1 zainstaluj szablony eksportu, ustaw Android SDK i JDK 17 w ustawieniach edytora, potem wyeksportuj preset Android.

## Edycja

Main.tscn buduje grę podczas uruchomienia. Poszczególne lokacje otwieraj bezpośrednio z katalogu scenes. Modele znajdują się w models. Po przesunięciu ścian sprawdź też granice ruchu w metadanych Routes.res. Skrypt game.gd prowadzi kampanię, road.gd odpowiada za jazdę, interface.gd za interfejs, a rig.gd za animację postaci: odtwarza klipy idle, walk, run i wave na Skeleton3D i dokłada IK dłoni. Postacie to skinowane modele w models/human, z teksturami w textures/humans. Generuje je tools/make_humans.py (zmiany w CAST, potem ponowne uruchomienie skryptu; instrukcja w nagłówku pliku).

## Testy i eksport

Po imporcie uruchom z katalogu projektu `godot --headless --path . --script res://Check.gd`. Test przechodzi dwa warianty kampanii. Aby zbudować grę, zainstaluj szablony eksportu 4.4.1 i wybierz Windows Desktop. Zachowaj pliki EXE oraz PCK razem.

## Zmiany w wersji 4

W menu i podczas pauzy wybierz Ustawienia → Grafika szczegółowa. Trzy strony mieszczą dziewięć opcji. Zmiany zapisują się w user://video.cfg. Zmiana profilu nadpisuje ręczne ustawienia. Profil Średni dodaje poświatę i korekcję kolorów, a Wysoki i Ultra także cienie kontaktowe (SSAO, tylko Forward+). Przy słabszej karcie zacznij od obniżenia skali 3D i MSAA.

Courtyard.tscn to podwórko widoczne w oknach. Osobna kamera śledzi kamerę mieszkania. W Parking.tscn duże grupy obiektów są podzielone przestrzennie. W sklepie hamowanie zwiększa kontrolę nad skrętem, a jazda za rywalem przyspiesza regenerację siły. Spacja pozwala mocniej odepchnąć rywala w kontakcie. Klienci korzystają z siatki nawigacji i ustępują przy podejściu do kasy.
