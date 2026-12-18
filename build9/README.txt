9Router Desktop – nieoficjalny launcher dla Windows 10/11 x64
=============================================================
Uruchom 9Router_Desktop_Setup_x64.exe i naciśnij "Zainstaluj / napraw".
Instalator pobiera przenośne Node.js 22 LTS z nodejs.org, weryfikuje
sumę SHA-256 z manifestu producenta, a następnie pobiera aktualną
wersję pakietu 9router z registry.npmjs.org (pakiet upstream).

Nie potrzeba administratora. Instalacja wymaga internetu, wolnego miejsca
oraz działającego Windows PowerShell 5.1. Pierwsze uruchomienie może
potrwać kilka minut; w zależności od rozmiaru pakietu i prędkości łącza dłużej.

Instalacja zapisuje pliki do %LOCALAPPDATA%\9RouterDesktop.
Skróty: Pulpit i menu Start. Podwójne kliknięcie skrótu próbuje uruchomić
serwer, a panel otwiera się w oknie Edge (tryb aplikacji) lub w przeglądarce.
9Router ma własną ikonę w zasobniku systemowym.
Zamknięcie launchera nie powinno kończyć serwera. Korzystaj z ikony
9Router w zasobniku, aby zakończyć pracę w normalny sposób.
Przycisk Zatrzymaj/Restart wymusza zatrzymanie własnego drzewa procesu;
przerwij wcześniej zadania AI. Nie zatrzymuje obcego serwera na porcie 20128.
Autostart jest domyślnie wyłączony. Włącz go przyciskiem Autostart ON.

Aktualizacje
------------
Launcher rozróżnia dwa kanały:
- "Aktualizuj 9Router" pobiera aktualny oficjalny pakiet z npm;
- "Aktualizuj launcher" pobiera nasze wydanie z GitHub Releases:
  https://github.com/endiszyd-rgb/9Router-Desktop/releases

Przy uruchomieniu launcher automatycznie sprawdza oba kanały. Aktualizacja
launchera wymaga aktywów 9Router_Desktop_Setup_x64.exe oraz odpowiadającego
pliku 9Router_Desktop_Setup_x64.exe.sha256. Sprawdzany jest rozmiar i suma
SHA-256, również ponownie tuż przed podmianą. Następnie launcher zamyka się,
podmienia wyłącznie swój EXE i uruchamia ponownie; serwer 9Router pozostaje
aktywny. Nieprawidłowo zweryfikowana aktualizacja jest usuwana.

Dostęp z iPhone przez Internet (bez zdalnego pulpitu)
------------------------------------------------------
Komputer w warsztacie musi pozostać włączony, mieć dostęp do Internetu,
a 9Router musi działać w zasobniku. W launcherze wybierz przycisk
"iPhone – konfiguracja i kod QR" i wykonaj wyświetlone kroki:
1. Zmień domyślne hasło panelu i włącz Require login.
2. W Endpoint włącz Require API key i utwórz klucz.
3. Włącz wbudowany Cloudflare Tunnel.
4. Włącz Allow dashboard access via tunnel.
5. Ponownie wybierz przycisk i zeskanuj kod QR aparatem iPhone'a.

Tryb iPhone jest automatycznie dodawany po instalacji i każdej aktualizacji
9Router. Zmienia wyłącznie układ dla ekranów poniżej 1024 px: uwzględnia
notch i Home Indicator, powiększa elementy dotykowe, zamienia boczne menu
w dolny wysuwany panel, składa formularze do jednej kolumny oraz umożliwia
przewijanie szerokich tabel. Wersja komputerowa nie jest zmieniana.
9Router ma własny manifest PWA, dlatego w Safari można wybrać Udostępnij
→ Do ekranu początkowego i uruchamiać panel jak aplikację.

Kod QR jest generowany lokalnie przez przypięty pakiet qrcode 1.5.4;
adres nie jest wysyłany do zewnętrznego generatora kodów QR. Adres tunelu
nie zawiera hasła, ale
nadal nie należy go publicznie udostępniać. Połączenie HTTPS kończy się
w infrastrukturze tunelu Cloudflare/9Router. Launcher nie obchodzi
logowania 9Router i nie zapisuje hasła w kodzie QR.

URL: http://127.0.0.1:20128/dashboard
API: http://127.0.0.1:20128/v1
Repozytorium: https://github.com/decolua/9router
Pakiet: https://www.npmjs.com/package/9router
Wersja upstream aktualizowana jest z npm; nie jest nadpisywana konfiguracja
użytkownika. Launcher nie tworzy kont ani nie pobiera haseł. Logowanie
do dostawców odbywa się w oryginalnym panelu 9Router.
Wykorzystanie nieoficjalnych integracji może podlegać ograniczeniom i
regulaminom poszczególnych dostawców. Nie uruchamiaj tunelu przed zmianą
domyślnego hasła, włączeniem logowania oraz wymagania klucza API. Nie
udostępniaj tokenów OAuth ani klucza endpointu.

Diagnostyka: folder %LOCALAPPDATA%\9RouterDesktop (przycisk Folder logów).
npm-out.log / npm-error.log – instalacja i aktualizacja
server-out.log / server-error.log – uruchomienie serwera
Nie udostępniaj logów bez sprawdzenia, czy nie zawierają danych wrażliwych.

Usunięcie: zakończ zadania, zatrzymaj 9Router z zasobnika, wyłącz autostart,
zamknij launcher, usuń folder %LOCALAPPDATA%\9RouterDesktop i skróty 9Router.
Dane aplikacji upstream (np. ~/.9router) zachowaj lub usuń oddzielnie,
wyłącznie jeśli świadomie chcesz skasować ustawienia i konta.

Kod źródłowy launchera: launcher.ps1; stub.S i build.py odtwarzają EXE
na Linuksie x86-64 przy użyciu GNU binutils, Python 3 i Pillow.
Bootstrap używa zwykłego Windows PowerShell i nie zmienia polityki
wykonywania skryptów ani ustawień zabezpieczeń systemu.
EXE nie posiada podpisu Authenticode. Nie wyłączaj programu antywirusowego.
Wariant stworzony dla tego zadania, bez związku z twórcami 9Router.
Instalacja npm ma limit 20 minut i po jego przekroczeniu jest zatrzymywana,
aby launcher nie wisiał bez końca.
Weryfikacja statyczna dotyczy formatu PE, importów, ikony, osadzonego
skryptu i parametrów uruchomienia. Nie wykonano testu instalacji na Windows
ani testu z prawdziwym kontem Cloudflare/9Router.
