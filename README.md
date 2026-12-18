# 9Router Desktop

Nieoficjalny launcher Windows dla projektu [9Router](https://github.com/decolua/9router),
z instalacją Node.js/9Router, interfejsem mobilnym dla iPhone, kodem QR do tunelu
oraz aktualizacjami launchera z GitHub Releases.

## Publikowanie aktualizacji

1. Zmień `$launcherVersion` w `build9/launcher.ps1`, np. na `1.4.1`.
2. Zaktualizuj kod i zatwierdź zmiany w gałęzi `main`.
3. Utwórz i wypchnij tag z tym samym numerem:

   ```bash
   git tag v1.4.1
   git push origin v1.4.1
   ```

Workflow zbuduje EXE, utworzy sumę SHA-256 i opublikuje wydanie GitHub.
Launcher odczytuje wyłącznie najnowsze wydanie repozytorium
`endiszyd-rgb/9Router-Desktop`, pobiera aktywo o dokładnej nazwie
`9Router_Desktop_Setup_x64.exe` i wymaga odpowiadającego mu pliku
`9Router_Desktop_Setup_x64.exe.sha256`.

## Bezpieczeństwo aktualizacji

- aktualizacje są pobierane przez HTTPS z GitHub Releases;
- rozmiar pliku oraz SHA-256 są sprawdzane przed podmianą;
- SHA-256 jest sprawdzane ponownie przez proces aktualizatora;
- nieprawidłowy plik jest usuwany, a działający launcher pozostaje bez zmian;
- serwer 9Router nie jest zatrzymywany podczas aktualizacji launchera.

Projekt nie jest powiązany z autorami 9Router. EXE nie ma podpisu Authenticode.

