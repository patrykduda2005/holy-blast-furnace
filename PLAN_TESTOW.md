# Plan testowania – Holy Blast Furnaces!

| | |
|---|---|
| **Projekt** | holy-blast-furnace (gra Tower Defense, Godot Engine 4.7.2, GDScript) |
| **Wersja planu** | 1.0 (2026-12-07) |
| **Odpowiedzialny za UI / UAT** | Osoba 2 |
| **Dokumenty powiązane** | `ADR.md`, `.specify/memory/constitution.md` (REQ-F, REQ-NF) |

---

## 1. Cele i zakres testowania

### 1.1 Cele
1. Potwierdzić, że kluczowe ścieżki użytkownika interfejsu (start gry → rozgrywka z HUD → ekran końcowy) działają zgodnie z kryteriami akceptacji.
2. Wykryć regresje w logice gry (baza, przeciwnicy, wieżyczki, fale) na poziomie pojedynczych klas oraz ich współpracy.
3. Sprawdzić, czy prototyp spełnia wymaganie niefunkcjonalne **REQ-NF1** (płynność > 60 FPS).
4. Dostarczyć powtarzalny, w pełni automatyczny sposób uruchomienia testów (bez klikania w edytorze), nadający się do CI.

### 1.2 Zakres (w zakresie testów)
| Obszar | Pliki / sceny |
|---|---|
| Menu główne i wybór poziomu | `Menu/Menu.tscn`, `Menu/menu.gd` |
| HUD poziomu | `UI/HUD.tscn`, `UI/hud.gd` |
| Ekran końcowy | `UI/EndScreen.tscn`, `UI/end_screen.gd` |
| Stan gry (HP bazy) | `utils/globals.gd`, `Baza/base.gd`, `Baza/base_health_bar.gd` |
| Poziom 1 | `lvl_singleplayer/lvl_1/*` (`lvl_1.gd`, `WaveManager.gd`, `towers.gd`, `enemy_path.gd`) |
| Przeciwnicy i wieżyczki | `Enemies/*`, `Towers/*`, `utils/enemy_factory.gd`, `utils/tower_factory.gd`, `utils/bullet_factory.gd` |
| Ustawienia (SQLite) | `Database/SQLite_manager.gd`, `Menu/settings.gd` |

### 1.3 Poza zakresem (prototyp)
Multiplayer (ADR-03), edytor map i publikacja map (US2–US5 z konstytucji), poziomy `lvl_2`…`lvl_20` (przyciski są w menu, sceny jeszcze nie istnieją), testy wizualne (grafika, animacje), testy dźwięku.

---

## 2. Historie użytkownika i kryteria akceptacji (UAT)

> Numeracja US1–US3 dotyczy historii **interfejsu** weryfikowanych testem UAT. Odpowiadają one historii „Rozegranie standardowego poziomu” z `constitution.md` (start → rozgrywka → ekran porażki), rozbitej na trzy etapy.

### US1 – Start gry
**Jako** gracz **chcę** kliknąć przycisk startu w menu głównym **aby** rozpocząć rozgrywkę na poziomie 1.

| Kryterium | Given / When / Then |
|---|---|
| **AC1.1** | **Given** uruchomione menu główne, **when** gracz klika „Singleplayer”, **then** pojawia się lista poziomów. |
| **AC1.2** | **Given** widoczna lista poziomów, **when** gracz klika przycisk `lvl_1`, **then** ładowana jest scena `res://lvl_singleplayer/lvl_1/lvl_1.tscn`. |
| **AC1.3** | **Given** załadowany poziom, **then** scena zawiera węzeł `HUD`, a `Globals.menu_on == false` (można stawiać wieżyczki). |

### US2 – Akcja w grze i aktualizacja HUD
**Jako** gracz **chcę** widzieć na bieżąco stan gry **aby** podejmować decyzje (stawianie wież, obrona pieca).

| Kryterium | Given / When / Then |
|---|---|
| **AC2.1** | **Given** świeżo rozpoczęty poziom, **then** HUD pokazuje `HP Pieca: 500 / 500`, a pasek `HpBar` ma wartość 500. |
| **AC2.2** | **Given** trwająca rozgrywka, **when** gracz stawia wieżyczkę, **then** liczba wieżyczek na poziomie rośnie o 1. |
| **AC2.3** | **Given** trwająca rozgrywka, **when** baza otrzymuje 100 obrażeń, **then** etykieta HUD zmienia się na `HP Pieca: 400 / 500`, pasek `HpBar` = 400, `Globals.player_hp == 400` – bez przeładowania sceny. |

### US3 – Ekran końcowy
**Jako** gracz **chcę** zobaczyć wyraźny komunikat porażki i móc wrócić do gry **aby** spróbować ponownie.

| Kryterium | Given / When / Then |
|---|---|
| **AC3.1** | **Given** trwająca rozgrywka, **when** HP Wielkiego Pieca spadnie do 0, **then** gra przechodzi do `res://UI/EndScreen.tscn`. |
| **AC3.2** | **Given** ekran końcowy, **then** widoczny jest komunikat zawierający „PRZEGRANA” oraz przyciski „Zagraj ponownie” i „Wroc do menu”. |
| **AC3.3** | **Given** ekran końcowy, **when** gracz klika „Zagraj ponownie”, **then** ładuje się ostatnio grany poziom z pełnym HP pieca (`500 / 500`). |
| **AC3.4** | **Given** ekran końcowy, **when** gracz klika „Wroc do menu”, **then** wyświetla się menu główne. |

---

## 3. Narzędzia i środowisko

| Element | Wartość |
|---|---|
| Silnik | Godot Engine **4.7.2-stable** (wymagany przez `project.godot`: feature `4.7`) |
| Język | GDScript (typowany, styl sprawdzany dodatkiem `addons/gdstyle`) |
| Baza danych | SQLite przez GDExtension `addons/godot-sqlite` (ustawienia w `user://settings.db`) |
| Framework testowy – UAT | **Samodzielny skrypt** `extends SceneTree` (`tests/test_uat_ui.gd`) uruchamiany trybem `--headless -s`. W repozytorium **nie ma** zainstalowanego GUT ani gdUnit4 (`addons/` zawiera tylko `gdstyle` i `godot-sqlite`). |
| Framework testowy – pozostałe poziomy | Ten sam wzorzec skryptu SceneTree **albo** GUT 9.x (jeśli zespół go doda do `addons/gut`) – patrz sekcja 4. |
| System | Windows 10/11, PowerShell (komendy poniżej działają analogicznie w bash na Linux/macOS) |
| Tryb uruchomienia | Bez okna (`--headless`), kod wyjścia procesu = wynik testu (0 = OK, ≠0 = błąd) |

**Przygotowanie (jednorazowo):**
1. Pobrać Godot 4.7.2 i (opcjonalnie) dodać plik wykonywalny do `PATH` pod nazwą `godot`. W PowerShell wygodnie ustawić zmienną:
   ```powershell
   $godot = "C:\ścieżka\do\Godot_v4.7.2-stable_win64_console.exe"
   ```
2. Przejść do katalogu projektu (tam, gdzie leży `project.godot`).
3. Po świeżym sklonowaniu repozytorium zaimportować zasoby (folder `.godot/` jest w `.gitignore`):
   ```powershell
   & $godot --headless --path . --import
   ```

---

## 4. Instrukcja uruchomienia czterech poziomów testów

Wszystkie komendy wykonuje się **z katalogu głównego projektu**. Po każdej komendzie sprawdzamy kod wyjścia: `echo $LASTEXITCODE` (PowerShell) / `echo $?` (bash).

### 4.1 Testy jednostkowe (unit)
**Co testują:** pojedyncze klasy w izolacji, bez ładowania poziomu – np. `Base.take_damage()` (przycinanie HP do 0..max), `Globals.update_player_hp()` (sygnały `player_hp_changed` / `player_died`), `basic_enemy.damage()` (zachowanie wg `towerType`), konfiguracja fal w `WaveManager`.

**Lokalizacja:** `tests/unit/test_*.gd`

**Uruchomienie – skrypt SceneTree (jak w UAT):**
```powershell
& $godot --headless --path . -s tests/unit/test_<nazwa>.gd
```
**Uruchomienie – GUT (jeśli zainstalowany):**
```powershell
& $godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -ginclude_subdirs -gexit
```
> **Stan na dzień 2026-12-07:** w repozytorium nie ma jeszcze plików z testami jednostkowymi. Do uzupełnienia przez autora logiki rozgrywki; wiersz w tabeli wyników (sekcja 6) należy zaktualizować po ich dodaniu.

### 4.2 Testy komponentowe (integracyjne, kilka węzłów)
**Co testują:** współpracę kilku elementów na wycinku sceny, np. baza + pasek zdrowia + `Globals` + HUD; wieżyczka + przeciwnik + `EnemyFactory`; `WaveManager` → `EnemyFactory` → `EnemyPath`.

**Lokalizacja:** `tests/component/test_*.gd`

**Uruchomienie – skrypt SceneTree:**
```powershell
& $godot --headless --path . -s tests/component/test_<nazwa>.gd
```
**Uruchomienie – GUT:**
```powershell
& $godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/component -ginclude_subdirs -gexit
```
> **Stan na dzień 2026-12-07:** brak plików w repozytorium – do dostarczenia przez zespół. Wzorzec instancjonowania scen i czekania na klatki można skopiować z `tests/test_uat_ui.gd`.

### 4.3 Testy wydajnościowe
**Co testują:** REQ-NF1 – płynność > 60 FPS przy obciążeniu (np. 50–100 przeciwników na ścieżce i kilkanaście wieżyczek) oraz brak wycieku węzłów po zakończeniu poziomu.

**Lokalizacja:** `tests/performance/test_*.gd`

**Uruchomienie:** metryki FPS/klatki są miarodajne tylko **z renderowaniem**, dlatego **nie** używamy `--headless` do pomiaru FPS (headless nadaje się jedynie do pomiarów czasu CPU logiki, np. przez `Time.get_ticks_usec()`):
```powershell
# pomiar FPS (z oknem)
& $godot --path . -s tests/performance/test_<nazwa>.gd
# pomiar czasu CPU logiki / liczby węzłów (bez okna)
& $godot --headless --path . -s tests/performance/test_<nazwa>.gd
```
Skrypt powinien wypisać średni FPS / czas klatki i zakończyć się `quit(1)`, gdy próg z sekcji 5 nie jest spełniony. Wskaźniki: `Engine.get_frames_per_second()`, `Performance.get_monitor(Performance.TIME_PROCESS)`, `Performance.get_monitor(Performance.OBJECT_NODE_COUNT)`.
> **Stan na dzień 2026-12-07:** brak plików w repozytorium – do dostarczenia przez zespół.

### 4.4 Test akceptacyjny UAT (UI) – **zaimplementowany**
**Co testuje:** pełny scenariusz US1 → US2 → US3 przez prawdziwe sceny (`Menu.tscn` → `lvl_1.tscn` → `EndScreen.tscn`), symulując kliknięcia przez `button.pressed.emit()`.

**Plik:** `tests/test_uat_ui.gd`

**Uruchomienie:**
```powershell
& $godot --headless --path . -s tests/test_uat_ui.gd
echo $LASTEXITCODE   # 0 = zielony, 1 = są niezaliczone asercje
```
**Oczekiwane wyjście (fragment):**
```
== US1: start gry z menu glownego ==
  [PASS] klik przycisku lvl_1 laduje scene res://lvl_singleplayer/lvl_1/lvl_1.tscn
...
WYNIK UAT UI: 19 zaliczonych, 0 niezaliczonych
```
**Przebieg scenariusza (asercje):**
| Krok | Weryfikacja |
|---|---|
| Menu: „Singleplayer” → `lvl_1` | lista poziomów widoczna; załadowana scena `lvl_1.tscn`; obecny węzeł `HUD`; `Globals.menu_on == false` |
| Poziom: stan początkowy | etykieta `HP Pieca: 500 / 500`, pasek = 500 |
| Poziom: `TowerFactory.spawnTower()` | liczba wieżyczek +1 |
| Poziom: `base.take_damage(100)` | etykieta `400 / 500`, pasek = 400, `Globals.player_hp == 400` |
| Poziom: `base.take_damage(1000)` (HP → 0) | przejście do `EndScreen.tscn`, komunikat „PRZEGRANA”, widoczne 2 przyciski |
| EndScreen: „Zagraj ponownie” | powrót do `lvl_1.tscn`, HUD `500 / 500` |
| EndScreen: „Wroc do menu” | powrót do `Menu.tscn` |

**Uruchomienie ręczne (uzupełniająco):** F5 w edytorze → Singleplayer → `1` → postawić wieżyczkę LPM → zaczekać aż przeciwnicy dotrą do pieca (lub klawisz `Spacja` spawnuje przeciwnika) → obserwować HUD, a po zniszczeniu pieca ekran końcowy.

---

## 5. Kryteria zaliczenia

| Poziom | Kryterium zaliczenia |
|---|---|
| Jednostkowe | 100% asercji zaliczone; brak błędów skryptu w logu; kod wyjścia 0. |
| Komponentowe | 100% asercji zaliczone; kod wyjścia 0; brak „orphan nodes” po zakończeniu testu. |
| Wydajnościowe | średni FPS **> 60** (REQ-NF1) w scenariuszu docelowym; brak monotonicznego wzrostu `OBJECT_NODE_COUNT` po restarcie poziomu. |
| UAT (US1–US3) | wszystkie kryteria akceptacji AC1.1–AC3.4 spełnione (19/19 asercji), kod wyjścia 0, brak linii `ERROR` w logu. |
| **Całość (wydanie prototypu)** | wszystkie 4 poziomy zaliczone; brak otwartych błędów o priorytecie krytycznym/wysokim. |

Wynik testu = **NIEZALICZONY**, gdy: którakolwiek asercja się nie powiodła, proces zakończył się kodem ≠ 0, wystąpił błąd skryptu uniemożliwiający wykonanie scenariusza lub przekroczono limit czasu (test UAT czeka maks. 600 klatek na każdą zmianę sceny).

---

## 6. Tabela wyników

Środowisko pomiaru: Windows 10/11, Godot 4.7.2-stable, tryb `--headless`.

| Poziom | Plik / narzędzie | Liczba asercji | Zaliczone | Niezaliczone | Wynik | Data | Uwagi |
|---|---|---:|---:|---:|:---:|---|---|
| Jednostkowe | `tests/unit/*` | – | – | – | ⏳ brak testów w repo | – | Do dostarczenia przez zespół (sekcja 4.1). |
| Komponentowe | `tests/component/*` | – | – | – | ⏳ brak testów w repo | – | Do dostarczenia przez zespół (sekcja 4.2). |
| Wydajnościowe | `tests/performance/*` | – | – | – | ⏳ brak testów w repo | – | Do dostarczenia przez zespół (sekcja 4.3). |
| **UAT – US1** | `tests/test_uat_ui.gd` | 5 | 5 | 0 | ✅ zaliczony | 2026-12-07 | AC1.1–AC1.3 |
| **UAT – US2** | `tests/test_uat_ui.gd` | 6 | 6 | 0 | ✅ zaliczony | 2026-12-07 | AC2.1–AC2.3 (+ wieżyczka) |
| **UAT – US3** | `tests/test_uat_ui.gd` | 8 | 8 | 0 | ✅ zaliczony | 2026-12-07 | AC3.1–AC3.4 (+ restart i powrót do menu) |
| **UAT – razem** | `tests/test_uat_ui.gd` | **19** | **19** | **0** | ✅ **zaliczony** | 2026-12-07 | Kod wyjścia 0, uruchomienie powtórzone 3× z tym samym wynikiem |

Legenda: ✅ zaliczony · ❌ niezaliczony · ⏳ nie wykonano (brak testów).

---

## 7. Znane ryzyka i uwagi z przeglądu kodu

Zauważone podczas analizy repozytorium – kandydaci na przypadki testowe:
1. `Menu/escape_menu.gd` – „Exit to Menu” nie przywraca `Engine.time_scale = 1` po wyjściu z pauzy; kolejny start poziomu może być „zamrożony”. (`EndScreen` resetuje `time_scale` i `paused` sam.)
2. `utils/enemy_factory.gd` – `getFistEnemyInRange()` ignoruje parametr `range` (na stałe 300) i nie czyści listy `enemies` przy opuszczaniu poziomu (poza `reset()`, wywoływanym teraz z `EndScreen`).
3. `Enemies/basic_enemy.gd` – węzeł bazy nie należy do grupy `Base`, więc `_on_area_2d_body_entered` nie zadziała; obrażenia bazie wynikają wyłącznie z pętli w `_process()`. Dodanie grupy bez zmiany logiki spowodowałoby śmierć wroga bez obrażeń dla bazy.
4. `WaveManager.gd` używa `await create_timer(...)`; przy zmianie sceny w trakcie oczekiwania silnik może zgłosić ostrzeżenie o wznowieniu funkcji na zwolnionej instancji (nie wpływa na wynik UAT).
5. Tryb `--headless` nie testuje renderowania – wygląd HUD/EndScreen wymaga okresowej kontroli ręcznej.
