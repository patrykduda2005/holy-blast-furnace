# Raport z testów wydajnościowych aplikacji — *Holy Blast Furnace*

## 1. Cel i zakres testów

Celem przeprowadzonych testów wydajnościowych (niefunkcjonalnych) była weryfikacja stabilności, płynności działania oraz skalowalności gry *Holy Blast Furnace* pod zmiennym obciążeniem — zarówno w zakresie **liczby operacji w jednostce czasu** (rozgrywka w czasie rzeczywistym), jak i **rozmiaru przetwarzanych danych** (kreator map, walidacja ścieżki oraz baza danych SQLite).

Testy objęły cztery główne obszary:

1. **Testy obciążeniowe i przeciążeniowe (Load / Stress Testing):** badanie zachowania sceny rozgrywki (`lvl_1`) przy rosnącej liczbie aktywnych przeciwników i prowadzących ostrzał wieżyczek.

2. **Testy skalowalności i wolumenowe (Scalability / Volume Testing):** pomiar czasu działania algorytmu walidacji ścieżki (BFS), przerysowywania warstwy kafelków (`TileMapLayer`) oraz serializacji/deserializacji JSON dla map o rosnącym rozmiarze siatki.

3. **Testy przepustowości bazy danych (SQLite Load / Volume Testing):** ocena czasu zapisu, odczytu i listowania map w bazie `user://maps.db` dla serii 10, 50 oraz 100 rekordów.

4. **Testy wytrzymałościowe (Soak / Endurance Testing):** długotrwałe, ciągłe generowanie i niszczenie obiektów (wrogowie, pociski) w celu wykrycia ewentualnych wycieków pamięci oraz niezwolnionych węzłów (*orphan nodes*).

## 2. Środowisko i metodologia testowa

### Środowisko uruchomieniowe

* **Procesor (CPU):** AMD Ryzen 5 PRO 3600

* **Karta graficzna (GPU):** NVIDIA GeForce RTX 3060 Ti 8 GB

* **Pamięć RAM:** 16 GB ($2 \times 8\text{ GB}$) DDR4 3000 MHz CL16

* **System operacyjny:** Windows 11 Pro 26H2

* **Silnik:** Godot Engine `v4.7.2.stable.official`

* **Renderer:** `Forward+` (Direct3D 12)

* **Konfiguracja pomiaru:** uruchomienie w trybie **Debug** (z edytora), **V-Sync wyłączony** (w celu pomiaru rzeczywistego zapasu klatek na sekundę bez sztucznego ograniczenia częstotliwością monitora).

### Narzędzia pomiarowe

* **Zautomatyzowany zestaw testowy (`res://tests/perf_test_suite.gd`):** dedykowany skrypt podpięty do sceny `lvl_1.tscn`, uruchamiający poszczególne scenariusze klawiszami `1`–`4` i zapisujący surowe próbki do plików CSV w katalogu `user://`:

  * `perf_test1_stress.csv`

  * `perf_test2_scalability.csv`

  * `perf_test3_sqlite.csv`

  * `perf_test4_soak.csv`

* **Wbudowane API wydajnościowe Godota:** `Performance.get_monitor()` (FPS, czas `_process`, czas `_physics_process`, statyczne zużycie RAM, liczba obiektów, węzłów, osieroconych węzłów, ciał fizycznych i par kolizji) oraz `Time.get_ticks_usec()` (pomiar czasu wykonania operacji z dokładnością do mikrosekund).

* **Debugger Godota (`Monitory` i `Profiler`):** weryfikacja wykresów w czasie rzeczywistym i identyfikacja potencjalnych wycieków pamięci.

## 3. Podsumowanie wyników i kryteriów akceptacji

| Nr | Scenariusz testowy | Typ testu | Kryterium akceptacji | Zmierzony wynik | Status | 
| ----- | ----- | ----- | ----- | ----- | ----- | 
| **1** | Fala wrogów i ostrzał wieżyczek (`lvl_1`) | Load / Stress | $\ge 60$ FPS przy 100 wrogach i 15 wieżach | **958 FPS** (99 wr.) / **424,2 FPS** śr. w stanie ustalonym (\~262 wr., 16 wież), min **355 FPS** | **PASS** | 
| **2** | Skalowalność kreatora map (`MapData` + `TileMapLayer`) | Volume / Scalability | `BFS + redraw` $< 16{,}67\text{ ms}$ (budżet klatki 60 FPS) | **0,37 ms** ($16 \times 10$), **5,69 ms** ($50 \times 50$), **23,01 ms** ($100 \times 100$ — przekroczone) | **CZĘŚCIOWY PASS** | 
| **3** | Przepustowość zapisu i odczytu SQLite (`SQLite_manager`) | Load / Volume | Pojedynczy `save_map` / `load_map` $< 50\text{ ms}$ | Zapis śr. **5,33 ms**, odczyt śr. **7,06 ms** (mapy $50 \times 50$), lista 100 nazw **3,16 ms** | **PASS** | 
| **4** | Długotrwała rozgrywka — wycieki pamięci (`lvl_1`) | Soak / Endurance | `orphan_nodes == 0`, brak rosnącego trendu RAM | `orphan_nodes = 0`, RAM po czyszczeniu **107,11 MB** (poniżej startowego 107,44 MB) | **PASS** | 

## 4. Szczegółowa analiza wyników

### 4.1. Test 1 — Rozgrywka pod obciążeniem (Load / Stress)

**Przebieg testu:** Na mapie `lvl_1` rozmieszczono łącznie 16 aktywnych wieżyczek wzdłuż `EnemyPath` (1 bazowa + 15 testowych). Co 1 sekundę generowano paczkę 10 wrogów (łącznie 500 przeciwników w ciągu 50 sekund, $n = 50$ próbek). Bazę (Wielki Piec) zabezpieczono przed zniszczeniem na czas pomiaru.

Liczba aktywnych wrogów rosła liniowo do $t = 27\text{ s}$, po czym osiągnęła **stan ustalony na poziomie 261–263 jednoczesnych przeciwników** (tempo spawnowania 10/s zrównało się z tempem ich eliminacji oraz docierania do końca ścieżki). Próg załamania wydajności ($< 60$ FPS) nie został osiągnięty.

| Metryka | Cały przebieg ($n = 50$) | Stan ustalony $t \ge 26\text{ s}$ ($n = 25$) | 
| ----- | ----- | ----- | 
| **Aktywni wrogowie** (śr. / med. / max) | 194,6 / 249,0 / 263 | 261,7 / 262,0 / 263 | 
| **FPS** (śr. / med. / min / max / std) | 688,0 / 444,0 / 355,0 / 2493,0 / 517,6 | 424,2 / 426,0 / 367,0 / 472,0 / 18,9 | 
| **Czas `_process`** (śr. / med. / max) | 4,88 / 3,90 / 12,62 ms | 4,09 / 3,98 / 5,51 ms | 
| **Czas `_physics_process`** (śr. / max) | 0,84 / 2,24 ms | 0,77 / 0,94 ms | 
| **RAM statyczny** (śr. / min–max / std) | 112,71 / 105,09–115,47 MB / 3,44 | 115,42 / 115,15–115,47 MB / 0,06 | 
| **Węzły w drzewie (`nodes`)** | 101 – 1619 | 1565 – 1619 | 
| **Osierocone węzły (`orphan_nodes`)** | 60 *(artefakt pomiaru — patrz niżej)* | 60 | 

**Wybrane punkty pomiarowe FPS w czasie:**

* $t = 1\text{ s}$ (10 wrogów): **2493 FPS**

* $t = 5\text{ s}$ (50 wrogów): **1542 FPS**

* $t = 10\text{ s}$ (99 wrogów): **958 FPS**

* $t = 17\text{ s}$ (166 wrogów): **355 FPS** *(minimum całego testu)*

* $t = 30\text{ s}$ (262 wrogów): **433 FPS**

* $t = 50\text{ s}$ (263 wrogów): **426 FPS**

**Wnioski szczegółowe:**

* **Koszt jednostkowy:** jeden przeciwnik zajmuje dokładnie **6 węzłów** w drzewie sceny oraz ok. **41,97 KB** pamięci RAM; jedna wieżyczka to **4 węzły**. Przy \~262 aktywnych jednostkach przyrost pamięci RAM wyniósł zaledwie **10,38 MB**.

* **Wyjaśnienie stałej wartości `orphan_nodes = 60`:** nie jest to wyciek pamięci. Skrypt testowy wywoływał `EnemyFactory.spawnBasicEnemy()` (który podpina wroga przez `add_child.call_deferred()`), a następnie w tej samej klatce odczytywał metryki. Wartość `60` odpowiada dokładnie $10 \text{ wrogom} \times 6 \text{ węzłów}$ oczekującym w kolejce `call_deferred` do końca klatki (co potwierdza bilans węzłów w $t = 50\text{ s}$: $41 + 60 + 253 \times 6 = 1619$).

* **Przejściowy skok CPU (**$t = 11\text{–}18\text{ s}$**):** czas `_process` chwilowo wzrósł do **9,60–12,62 ms** (spadek do 355 FPS w $t = 17\text{ s}$), po czym od $t = 19\text{ s}$ ustabilizował się na poziomie **3,72–4,33 ms** mimo dalszego wzrostu liczby wrogów. Wskazuje to na przejściowe obciążenie tła systemu lub początkowe nałożenie się timerów efektów, a nie na trwałą degradację wydajności silnika.

### 4.2. Test 2 — Skalowalność kreatora map (BFS, TileMapLayer, JSON)

**Przebieg testu:** Wygenerowano najgorszy przypadek testowy dla algorytmu wyszukiwania ścieżki — mapy z drogą typu „zygzak” wijącą się przez niemal całą powierzchnię planszy. Dla każdego rozmiaru uśredniono czasy z 20 iteracji (10 iteracji dla przerysowania `TileMapLayer`).

| Rozmiar mapy | Liczba pól ($V$) | Długość ścieżki | BFS śr. (ms) | Redraw śr. (ms) | **BFS + Redraw (ms)** | JSON save (ms) | JSON load (ms) | Rozmiar JSON | 
| ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | 
| $16 \times 10$ | 160 | 84 | 0,321 | 0,052 | **0,373** | 0,115 | 0,427 | 949 B | 
| $32 \times 32$ | 1 024 | 527 | 2,055 | 0,335 | **2,390** | 0,666 | 2,634 | 6 025 B | 
| $50 \times 50$ | 2 500 | 1 274 | 4,895 | 0,791 | **5,686** | 1,573 | 6,435 | 14 769 B | 
| $100 \times 100$ | 10 000 | 5 049 | **19,712** | 3,297 | **23,009** | 7,255 | 25,791 | 59 458 B (58,1 KB) | 

**Wnioski szczegółowe:**

* **Złożoność liniowa** $O(V)$**:** regresja liniowa względem liczby kafelków potwierdza niemal idealne skalowanie liniowe: $R^2 = 0{,}99999$ dla BFS (**1,97 ms na 1000 pól**) oraz $R^2 = 0{,}99989$ dla przerysowania `TileMapLayer` (**0,33 ms na 1000 pól**). Rozmiar danych JSON rośnie stabilnie o **\~5,9 B na kafelek**.

* **Zidentyfikowane wąskie gardło (**$100 \times 100$**):** dla typowych rozmiarów map ($16 \times 10$ do $50 \times 50$) łączny czas walidacji i przerysowania mieści się w przedziale **0,37–5,69 ms**, gwarantując pełną płynność 60 FPS podczas malowania. Dla maksymalnego rozmiaru $100 \times 100$ suma `BFS + Redraw` wynosi jednak **23,01 ms**, co przekracza budżet pojedynczej klatki 60 FPS ($16{,}67\text{ ms}$) i ogranicza płynność ciągłego przeciągania pędzlem do ok. **43,5 FPS**.

* **Rozkład kosztu:** wbrew początkowym założeniom głównym kosztem nie jest pełne przerysowywanie `TileMapLayer` (`3,30 ms` = **14,3%**), lecz **algorytm BFS w GDScript (`19,71 ms` = 85,7%)**, który jest niemal **6-krotnie wolniejszy** od samego renderowania kafelków.

### 4.3. Test 3 — Przepustowość i wolumen bazy SQLite

**Przebieg testu:** Zmierzono czas seryjnego zapisu (`save_map`), odczytu (`load_map`) oraz pobierania listy nazw (`get_all_map_names`) dla partii 10, 50 oraz 100 map o rozmiarze $50 \times 50$ (2500 pól, 14,77 KB JSON każda).

| Liczba map w serii | Zapis łącznie (ms) | Zapis śr. / mapę (ms) | Przepustowość zapisu | Odczyt łącznie (ms) | Odczyt śr. / mapę (ms) | Przepustowość odczytu | `get_all_map_names()` (ms) | Rozmiar `maps.db` | 
| ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | 
| **10** | 55,34 | 5,534 | 180,7 map/s | 70,47 | 7,047 | 141,9 map/s | 0,665 | 176 KB | 
| **50** | 260,74 | 5,215 | 191,8 map/s | 351,00 | 7,020 | 142,5 map/s | 1,433 | 976 KB | 
| **100** | 524,98 | 5,250 | 190,5 map/s | 710,50 | 7,105 | 140,7 map/s | 3,164 | 2 576 KB (2,52 MB) | 

**Wnioski szczegółowe:**

* **Stabilność czasów operacji:** średni czas zapisu jednej mapy wyniósł **5,333 ms** ($\sigma = 0{,}175\text{ ms}$), a odczytu **7,057 ms** ($\sigma = 0{,}043\text{ ms}$). Wyniki są ponad **7-krotnie lepsze** od przyjętego kryterium akceptacji ($< 50\text{ ms}$) i nie ulegają degradacji wraz ze wzrostem liczby rekordów w tabeli.

* **Dekompozycja kosztu (zestawienie z Testem 2 dla** $50 \times 50$**):**

  * Podczas **odczytu (`7,06 ms`)** aż **91,2% czasu (`6,44 ms`)** pochłania deserializacja JSON w GDScript (`MapData.from_json_string()`), natomiast samo zapytanie `SELECT` w SQLite zajmuje zaledwie ok. **0,62 ms**.

  * Podczas **zapisu (`5,33 ms`)** serializacja JSON stanowi **29,5% (`1,57 ms`)**, a narzut otwarcia pliku, transakcji `INSERT ... ON CONFLICT` i zamknięcia połączenia to ok. **3,76 ms**.

* **Przyrost rozmiaru bazy na dysku:** kolejne serie (łącznie 10, 60 i 160 rekordów przed czyszczeniem) powiększały plik `maps.db` dokładnie o **16,00 KB na jedną mapę** $50 \times 50$ (14,77 KB ładunku JSON + \~1,23 KB narzutu stron SQLite).

### 4.4. Test 4 — Test wytrzymałościowy i wykrywanie wycieków pamięci (Soak)

**Przebieg testu:** Przez 120 sekund ($n = 60$ próbek logowanych co 2 s) pod ostrzałem 12 wieżyczek ciągle generowano przeciwników co 0,25 s (łącznie 478 zespawnowanych wrogów). Po zakończeniu czasu wykonano pełne czyszczenie planszy (`AFTER_CLEANUP`) i zweryfikowano stan pamięci oraz drzewa sceny.

| Metryka | Stan ustalony $t \ge 30\text{ s}$ ($n = 45$) | Po czyszczeniu (`AFTER_CLEANUP`) | 
| ----- | ----- | ----- | 
| **Aktywni wrogowie** (śr. / med. / max) | 112,5 / 113,0 / 116 | **0** | 
| **FPS** (śr. / med. / min / max / std) | 805,6 / 807,0 / 652,0 / 896,0 / 36,0 | **764,0** | 
| **RAM statyczny** (śr. / min–max / std) | 110,90 / 110,67–111,00 MB / 0,08 | **107,11 MB** *(start: 107,44 MB)* | 
| **Węzły w drzewie (`nodes`)** | 725 – 785 (śr. 763,9) | **41** *(stan bazowy)* | 
| **Osierocone węzły (`orphan_nodes`)** | **0** | **0** | 

**Wnioski szczegółowe:**

* **Brak wycieków pamięci:** zużycie pamięci RAM w stanie ustalonym utrzymywało się na płaskim poziomie **110,90 MB** ($\sigma = 0{,}08\text{ MB}$), bez jakiegokolwiek trendu rosnącego.

* **Poprawne zwalnianie zasobów:** we wszystkich 60 próbkach liczba osieroconych węzłów wyniosła **0**, a po wyczyszczeniu planszy pamięć spadła do **107,11 MB** (poniżej wartości z początku testu) przy dokładnym powrocie do bazowej liczby **41 węzłów**.

## 5. Problemy wykryte podczas przygotowania i realizacji testów

1. **Wyciek osieroconego węzła w `SQLite_manager.gd`:** podczas wstępnej analizy zakładki *Monitory* zaobserwowano pojawianie się osieroconego węzła (`orphan_nodes = 1`) przy przełączaniu scen. Przyczyną było tworzenie instancji klasy dziedziczącej po `Node` przez `.new()` bez dodawania jej do drzewa sceny (`add_child()`). Rozwiązaniem jest zmiana dziedziczenia na `RefCounted`, rejestracja jako *Autoload* lub podpinanie instancji do drzewa.

2. **Jednoczesne uderzenie paczki wrogów w bazę:** przy generowaniu 10 wrogów w jednej klatce ich jednoczesne dotarcie do Wielkiego Pieca powodowało zadanie $10 \times 100 = 1000$ obrażeń w obrębie tej samej klatki, co natychmiast niszczyło bazę ($500$ HP) przed zadziałaniem okresowego leczenia w `_process()`. Wprowadzono flagę nieśmiertelności na czas testów.

3. **Wąskie gardło walidacji BFS dla map** $100 \times 100$**:** wykryto przekroczenie budżetu klatki 60 FPS (`23,01 ms > 16,67 ms`) przy ciągłym malowaniu na maksymalnym rozmiarze siatki.

## 6. Rekomendacje optymalizacyjne

1. **Opóźnienie (debounce) walidacji BFS w kreatorze map:** zamiast wywoływać `map_data.validate()` przy każdym pojedynczym kafelku podczas przeciągania kursorem, walidację należy uruchamiać po puszczeniu przycisku myszy lub z opóźnieniem \~100 ms. Zredukuje to koszt pojedynczego kroku malowania na mapie $100 \times 100$ z **23,01 ms** do **3,30 ms**, przywracając pełne 60+ FPS.

2. **Opcjonalna optymalizacja formatu zapisu map:** sama baza SQLite nie stanowi wąskiego gardła ($< 1\text{ ms}$ odczytu, $\sim 3{,}8\text{ ms}$ zapisu). Jeśli w przyszłości wymagane będzie szybsze ładowanie dużych map ($100 \times 100$, obecnie \~26 ms), największy zysk przyniesie zastąpienie słownika JSON płaską tablicą bajtów (`PackedByteArray`).

3. **Skalowanie wyszukiwania celów w `EnemyFactory`:** obecna liniowa pętla w `getFistEnemyInRange()` o złożoności $O(T \cdot N)$ działa z ogromnym zapasem przy \~260 wrogach ($> 420$ FPS). Przejście na podział przestrzenny lub detekcję kolizji `Area2D` będzie uzasadnione dopiero w scenariuszach przekraczających 1000 jednoczesnych jednostek na planszy.