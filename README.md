# Holy Blast Furnace

Gra 2D typu **Tower Defense** o tematyce hutniczej, stworzona w silniku **Godot Engine 4.7** (GDScript). Gracz broni **Wielkiego Pieca** przed falami przeciwników, rozstawiając wyspecjalizowane wieżyczki obronne, zarządzając zasobami oraz tworząc własne plansze we wbudowanym edytorze map.

---

## Zawartość i funkcje projektu

- **Rozgrywka Tower Defense** (`lvl_singleplayer/`, `Baza/`, `Towers/`, `Enemies/`):
  - Obrona Wielkiego Pieca (500 HP) przed kolejnymi falami wrogów zarządzanymi przez `WaveManager`.
  - **4 typy wieżyczek** (`Działko`, `Grabber`, `Walec`, `Fister`) o różnym koszcie i działaniu (obrażenia, ogłuszanie, spowalnianie) skalującym się względem cech przeciwników (wytrzymałość, twardość, plastyczność).
  - System ekonomii (nagrody za eliminację przeciwników, zakup wieżyczek) oraz ekrany zwycięstwa i porażki.
- **Wbudowany Edytor Map** (`Map_creator/`):
  - Projektowanie własnych plansz kafelkowych (zmiana wymiarów, ścieżki, przeszkody, Spawner, Wielki Piec, cofanie/ponawianie zmian, zoom i przesuwanie kamery).
  - Automatyczna walidacja układu mapy i wyznaczanie ścieżki algorytmem BFS (`MapData`).
- **Lokalna baza danych SQLite** (`Database/`, `addons/godot-sqlite`):
  - Rejestracja i logowanie kont użytkowników (hashowanie haseł SHA-256).
  - Trwały zapis i wczytywanie własnych map (przypisanych do konta) oraz ustawień wyświetlania (tryb okna, rozdzielczość).
- **Monitoring, logowanie i testy** (`utils/`, `Game_UI/`, `tests/`):
  - Zapis logów do pliku z rotacją (`GameLogger`) oraz nakładka diagnostyczna pod klawiszem **`F3`** (`MonitorManager` / `MonitorOverlay`) z podglądem FPS, czasu klatki, pamięci i alertami wydajności (cel: > 60 FPS).
  - Zestaw automatycznych testów jednostkowych i integracyjnych uruchamianych w trybie headless.

---

## Technologie

- **Silnik:** Godot Engine 4.7 (Forward Plus)
- **Język:** GDScript
- **Baza danych:** SQLite (GDExtension `godot-sqlite`)
- **Dodatki:** `gdstyle` (formatowanie kodu GDScript)

---

## Struktura katalogów

```text
holy-blast-furnace/
├── addons/            # Rozszerzenia GDExtension (godot-sqlite, gdstyle)
├── Baza/              # Wielki Piec (logika bazy i pasek zdrowia)
├── Database/          # Warstwa dostępu do lokalnej bazy SQLite
├── Enemies/           # Przeciwnicy, ich właściwości i paski HP
├── Game_UI/           # HUD, logowanie, ekrany końca gry, overlay F3
├── lvl_singleplayer/  # Poziomy singleplayer i WaveManager
├── Map_creator/       # Edytor map, walidacja BFS i serializacja (MapData)
├── Menu/              # Menu główne, menu pauzy (Esc) i ustawienia
├── Towers/            # Wieżyczki obronne i pociski
├── utils/             # Autoloady: fabryki obiektów, Globals, logger, monitor
├── tests/             # Testy jednostkowe i integracyjne (headless runner)
├── textures/ & Theme/ # Zasoby graficzne i motyw UI
└── ADR.md             # Rejestr decyzji architektonicznych
```

---

## Uruchomienie i testy

1. Otwórz plik `project.godot` w **Godot Engine 4.7** i uruchom grę (`F5`).
2. **Podstawowe skróty:**
   - `LPM` – stawianie wybranej wieżyczki / malowanie kafelków w edytorze
   - `PPM` – przesuwanie kamery w edytorze map
   - `Esc` – menu pauzy
   - `F3` – panel diagnostyczny (FPS, pamięć, ostatnie logi)
3. **Uruchomienie testów automatycznych** (z katalogu głównego projektu):
   ```bash
   godot --headless --path . -s tests/run_all_tests.gd
   ```
   Dostępne opcje filtrowania:
   ```bash
   godot --headless --path . -s tests/run_all_tests.gd -- --unit
   godot --headless --path . -s tests/run_all_tests.gd -- --integration
   godot --headless --path . -s tests/run_all_tests.gd -- --filter=map_data
   ```

---

## Autorzy

Projekt semestralny realizowany przez 3-osobowy zespół:
- **Patryk Duda** ([@patrykduda2005](https://github.com/patrykduda2005))
- **Marcel Brukało** ([@rodzeer](https://github.com/rodzeer))
- **Tymoteusz Adamek** ([@TymekAdamek](https://github.com/TymekAdamek))

Repozytorium: [github.com/patrykduda2005/holy-blast-furnace](https://github.com/patrykduda2005/holy-blast-furnace)
