# Obsługa błędów i odtwarzanie po awarii – Holy Blast Furnaces!

Dotyczy zadań „Osoby 1” (Error Handling & Error Recovery). Silnik: Godot 4.7.2, baza: SQLite (`godot-sqlite`).

## 1. Powiązanie z konstytucją

| Wymaganie | Co mówi | Jak jest wspierane |
|---|---|---|
| **REQ-NF4** (Odtwarzalność) | MTTR < 1h dla błędów zapisu w SQLite | Uszkodzenie jest wykrywane przy następnym otwarciu bazy i naprawiane automatycznie z `.bak`, bez udziału programisty. Procedura ręczna (sekcja 5) obejmuje przypadki, w których automat nie wystarcza. |
| **REQ-NF3** (Niezawodność) | MTBF > 50h | Błędy bazy, danych mapy i ładowania scen kończą się kodem błędu i komunikatem zamiast crasha. MTBF **nie został zmierzony** – testy sprawdzają reakcję na awarie, nie czas bezawaryjnej pracy. |
| **US2** (Nowa mapa w edytorze) | Poprawny układ z bazą i ścieżką | `MapData` odrzuca niekompletną siatkę, a uszkodzone dane mapy nie przerywają pracy edytora (otwiera się pusta plansza i komunikat). |
| **US3** (Zapis mapy do SQLite) | Trwały zapis pod podaną nazwą | Walidacja przed zapisem, backup przed zapisem, pusta nazwa nie nadpisuje istniejącej mapy, błąd zapisu zostawia gracza w edytorze. US3 wymaga też komunikatu o sukcesie – gra go jeszcze nie pokazuje (poza zakresem tego zadania). |
| **ADR-02** | SQLite w jednym pliku lokalnym | Backup to kopia tego pliku. |
| **ADR-03** | Host–Client (Listen Server) | Sekcja 6. |

## 2. Pliki baz i kopie zapasowe

Nazwy wynikają z `Database/SQLite_manager.gd`:

| Baza | Zawartość | Backup | Kwarantanna |
|---|---|---|---|
| `user://settings.db` | ustawienia | `settings.db.bak` | `settings.db.corrupt` |
| `user://general_database.db` | mapy i użytkownicy | `general_database.db.bak` | `general_database.db.corrupt` |

Na Windows `user://` to `%APPDATA%\Godot\app_userdata\holy-blast-furnace\`.

> `maps.db` to nazwa sprzed dodania logowania. Obecny kod jej nie używa i nie przenosi z niej danych.

## 3. Klasyfikacja błędów i obsługa w GDScript

| Klasa | Przykłady | Kod `Error` | Obsługa |
|---|---|---|---|
| **Walidacyjne** | pusta nazwa mapy lub użytkownika | `ERR_INVALID_PARAMETER` | Sprawdzenie przed otwarciem bazy, nic nie jest zapisywane. W edytorze pusta nazwa daje `Nowa_mapa`, `Nowa_mapa_2`… i komunikat. |
| Walidacyjne | niekompletna siatka, zły rozmiar mapy, brak `width`/`height`/`tiles` | `ERR_INVALID_DATA` | `MapData.validate_for_save()` / `parse_json()` zwraca kod i opis. |
| Walidacyjne | błędna składnia JSON | `ERR_PARSE_ERROR` | `from_json_string()` zwraca `null`, bez crasha. |
| **Odzyskiwalne** | brak `name`, `spawn`, `base`; nieznane kafelki | ostrzeżenie (`ERR_INVALID_DATA`) | Wartość domyślna albo odtworzenie z kafelków, komunikat „loaded with repairs”. |
| Odzyskiwalne | uszkodzony rekord jednej mapy | `ERR_PARSE_ERROR` / `ERR_INVALID_DATA` | Przywrócenie tylko tego rekordu z `.bak`; reszta bazy się nie cofa. |
| Odzyskiwalne | uszkodzony, ucięty, pusty lub usunięty plik bazy | `ERR_FILE_CORRUPT` / `ERR_FILE_NOT_FOUND` | Uszkodzony plik trafia do `.corrupt`, przywracany jest `.bak`. |
| Odzyskiwalne | brakująca scena poziomu lub błąd `change_scene_to_file()` | `ERR_FILE_NOT_FOUND`, `ERR_CANT_OPEN`… | `SafeSceneLoader` wraca do `Menu/Menu.tscn`, odpauzowuje grę, pokazuje komunikat. |
| **Krytyczne** | baza i `.bak` uszkodzone | `ERR_FILE_CORRUPT` | Nowa pusta baza z domyślnymi ustawieniami; dane zostają w `.corrupt`. |
| Krytyczne | nie da się otworzyć pliku (ścieżka, uprawnienia) | `ERR_CANT_OPEN` | Operacja przerwana, wartości domyślne. **Plik nie jest ruszany.** |
| Krytyczne | baza zablokowana przez inny proces (np. druga instancja gry) | `ERR_BUSY` | Operacja przerwana. **Plik nie jest ruszany.** |
| Krytyczne | zapytanie zapisu/odczytu nie powiodło się | `ERR_FILE_CANT_WRITE` / `ERR_FILE_CANT_READ` | Komunikat, gra działa dalej. |

### Konwencje

- **Kody zwrotne.** `init_db()`, `save_settings()`, `create_new_user()` i `SafeSceneLoader.change_scene()` zwracają `Error`. `save_map()` nadal zwraca `bool`, a `load_map()` – `MapData` lub `null`; przyczyna jest w `SqLiteManager.last_error` i `last_error_message`.
- **Błąd bazy to nie „brak danych”.** Po `does_user_exist() == false` trzeba sprawdzić `last_error`, inaczej gra próbowałaby założyć konto na zepsutej bazie.
- **`push_error`.** Każdy błąd przechodzi przez `GameLogger.error()`, które woła `push_error()`, zapisuje `user://logs/game.log` i pokazuje alert.
- **Komunikat dla gracza.** Jeden `AcceptDialog` tworzony w kodzie (`utils/error_dialog.gd`); kolejne błędy są w nim dopisywane. Żaden plik `.tscn` nie został zmieniony.

```gdscript
if not SqLiteManager.save_map(final_name, map_data):
    push_error(error_string(SqLiteManager.last_error))
    return # zostajemy w edytorze

if SafeSceneLoader.change_scene(get_tree(), scene_path) == OK:
    Globals.menu_on = false
```

## 4. Error Recovery bazy SQLite

```mermaid
flowchart TD
    A[Operacja na bazie] --> B{Plik istnieje?}
    B -- nie --> C{Jest .bak?}
    C -- nie --> N[Utworz nowa baze i tabele]
    C -- tak --> R
    B -- tak --> D[PRAGMA quick_check]
    D -- ok --> H{Operacja zapisuje?}
    D -- zablokowana lub brak dostepu --> X[push_error i komunikat<br/>ERR_BUSY / ERR_CANT_OPEN<br/>plik bez zmian]
    D -- uszkodzona lub 0 B przy istniejacym .bak --> Q[Przenies plik do .corrupt]
    Q --> R{.bak zdrowy?}
    R -- tak --> S[Skopiuj .bak na miejsce bazy<br/>komunikat o przywroceniu]
    R -- nie --> T[Komunikat krytyczny<br/>dane zostaja w .corrupt]
    T --> N
    N --> H
    S --> H
    H -- tak --> I[Napraw uszkodzone rekordy map z .bak]
    I --> J[Skopiuj baze do .bak.tmp i zmien nazwe na .bak]
    J --> K[Wykonaj zapytanie]
    H -- nie --> K
    K -- blad --> Y[push_error, komunikat, kod Error]
    K -- ok --> L{Odczytany JSON mapy poprawny?}
    L -- tak lub nie dotyczy --> OK[Zwroc wynik]
    L -- nie --> M{Dobry rekord w .bak?}
    M -- tak --> P[Przywroc rekord i powiadom] --> OK
    M -- nie --> Y
```

Kluczowe zasady:

1. `.bak` powstaje **tylko ze zdrowej bazy**, więc uszkodzony plik nie nadpisze dobrej kopii.
2. Kopiowanie idzie przez `.bak.tmp`, więc przerwany backup nie niszczy poprzedniego.
3. Nieudany backup (np. brak miejsca) daje ostrzeżenie w logu i nie blokuje zapisu.
4. Uszkodzony plik nie jest kasowany, tylko przenoszony do `.corrupt`.

## 5. Ręczna naprawa (gdy automat nie wystarcza)

1. Zamknij wszystkie instancje gry.
2. Skopiuj cały katalog `user://` w bezpieczne miejsce.
3. Sprawdź `logs/game.log` (wpisy `[ERROR][SQLite]`).
4. Aby cofnąć się do kopii: usuń plik `.db` i uruchom grę – zostanie odtworzony z `.bak`.
5. Aby zacząć od zera: usuń **zarówno** `.db`, jak i `.db.bak`.
6. Dane z `.corrupt` można próbować odzyskać narzędziem `sqlite3 plik.corrupt .recover`.

## 6. Multiplayer: utrata połączenia (ADR-03)

**Status: strategia projektowa. W repozytorium nie ma jeszcze kodu sieciowego**, więc nic z tej sekcji nie jest zaimplementowane ani przetestowane (przycisk „Multiplayer” w menu nie ma akcji).

Przy Listen Serverze Host jest autorytatywny, więc jego utrata kończy sesję. Nie ma migracji hosta.

| Zdarzenie | Sygnał Godot | Reakcja |
|---|---|---|
| Klient traci Hosta | `multiplayer.server_disconnected` | Zatrzymaj symulację, zamknij peer, wyczyść stan, wróć do menu, pokaż „Connection to the host was lost”. |
| Klient nie może dołączyć | `multiplayer.connection_failed` | Zamknij peer, zostań w menu, pokaż komunikat. |
| Host traci klienta | `multiplayer.peer_disconnected(id)` | Usuń węzły gracza, gra Hosta trwa dalej, pokaż informację. |

Szkic obsługi po stronie klienta (do podłączenia w przyszłym autoloadzie sieciowym):

```gdscript
func _ready() -> void:
    multiplayer.server_disconnected.connect(_on_server_disconnected)

func _on_server_disconnected() -> void:
    multiplayer.multiplayer_peer.close()
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    EnemyFactory.reset()
    GameLogger.error("Network", "Host disconnected")
    ErrorDialog.show("Connection to the host was lost. The session has ended.", "Multiplayer")
    SafeSceneLoader.change_scene(get_tree(), SafeSceneLoader.MENU_PATH)
```

Dodatkowe założenia:

- Klient nie zapisuje stanu meczu do swojej bazy, więc zerwana sesja nie może jej uszkodzić.
- Mapa od Hosta (ADR-03) przechodzi u klienta przez `MapData.parse_json()`; przy błędzie klient nie dołącza do meczu.
- `ENetMultiplayerPeer` wykrywa zerwanie po przekroczeniu limitu czasu, więc komunikat może pojawić się z kilkusekundowym opóźnieniem.

## 7. Testy odporności

Z katalogu projektu (na Windows użyj `Godot_v4.7.2-stable_win64_console.exe`):

```bash
godot --headless --path . --import                              # raz, po świeżym sklonowaniu
godot --headless --path . -s tests/test_error_recovery.gd
godot --headless --path . -s tests/test_uat_ui.gd
godot --headless --path . -s tests/run_all_tests.gd
```

`test_error_recovery.gd` i `test_uat_ui.gd` ustawiają w `_init()` osobny katalog baz, więc nie otwierają prawdziwych baz gracza. Wpisy z testów trafiają jednak do wspólnego logu `user://logs/game.log`. Komunikaty `ERROR:` w konsoli są oczekiwane, bo testy celowo psują pliki.

### Wyniki

Uruchomione 22.12.2026 (czas Europe/Warsaw), Godot `4.7.2.stable.official.ed1daf0bf`, **Linux x86_64, headless**. Na Windows i w wyeksportowanej grze nie uruchamiano.

| Sekcja `test_error_recovery.gd` | Zaliczone asercje |
|---|---|
| Izolacja testu | 2 / 2 |
| Pusta nazwa mapy | 12 / 12 |
| Brakujące klucze | 8 / 8 |
| Uszkodzony JSON w `from_json_string()` | 15 / 15 |
| Uszkodzony rekord mapy w bazie | 7 / 7 |
| Backup i odtwarzanie bazy map | 14 / 14 |
| Backup i odtwarzanie ustawień | 7 / 7 |
| Nie da się otworzyć bazy | 8 / 8 |
| Bezpieczne ładowanie sceny | 13 / 13 |
| Prawdziwe bazy użytkownika nietknięte | 1 / 1 |

```text
test_error_recovery.gd -> WYNIK ODPORNOSCI: 87 zaliczonych, 0 niezaliczonych   (kod wyjscia 0)
test_uat_ui.gd         -> WYNIK UAT UI: 16 zaliczonych, 0 niezaliczonych       (kod wyjscia 0)
run_all_tests.gd       -> Tests: 44 passed, 0 failed; Assertions: 292 passed   (kod wyjscia 0)
```

Kontrola, czy test wykrywa regresję: po tymczasowym wyłączeniu przywracania z `.bak` wynik to 79 zaliczonych, 8 niezaliczonych, kod wyjścia 1.

## 8. Ograniczenia

- Przechowywana jest **jedna generacja** backupu (stan sprzed ostatniego zapisu). Po przywróceniu ostatnia zmiana może przepaść.
- Kolejna kwarantanna nadpisuje poprzedni plik `.corrupt`.
- Usunięcie samego pliku `.db` przy istniejącym `.bak` powoduje jego odtworzenie (patrz sekcja 5).
- `SafeSceneLoader` wykrywa brak pliku i błąd ładowania, ale nie błędy skryptów wykonywane już wewnątrz załadowanej sceny.
- Pominięto opcjonalny autozapis szkicu mapy (`user://autosave_map.json`).
