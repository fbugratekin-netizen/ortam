@echo off
setlocal EnableExtensions
cd /d "%~dp0"

title ORTAM Web
where flutter >nul 2>nul
if errorlevel 1 goto :missing_flutter

if not exist ".dart_tool\package_config.json" (
  echo [ORTAM] Paketler hazirlaniyor...
  call flutter pub get
  if errorlevel 1 (
    if not exist ".dart_tool\package_config.json" goto :developer_mode
    echo [ORTAM] Uyari: Windows eklenti baglantisi kurulamadi; mevcut paketlerle devam ediliyor.
  )
)

set "ORTAM_ENV_FILE=ORTAM_LIVE_ENV_0_17.bat"
if exist "%ORTAM_ENV_FILE%" (
  call "%ORTAM_ENV_FILE%"
)

if not "%SUPABASE_URL%"=="" if not "%SUPABASE_PUBLISHABLE_KEY%"=="" goto :live

echo [ORTAM] Demo modu Chrome uzerinde baslatiliyor...
call flutter run -d chrome --web-port 7357 --no-pub
if errorlevel 1 goto :run_failed
exit /b 0

:live
if "%PUBLIC_WEB_BASE_URL%"=="" set "PUBLIC_WEB_BASE_URL=http://127.0.0.1:7357"
echo [ORTAM] Canli mod Chrome uzerinde baslatiliyor...
call flutter run -d chrome --web-port 7357 --no-pub ^
  --dart-define=SUPABASE_URL=%SUPABASE_URL% ^
  --dart-define=SUPABASE_PUBLISHABLE_KEY=%SUPABASE_PUBLISHABLE_KEY% ^
  --dart-define=PUBLIC_WEB_BASE_URL=%PUBLIC_WEB_BASE_URL% ^
  --dart-define=FIREBASE_API_KEY=%FIREBASE_API_KEY% ^
  --dart-define=FIREBASE_APP_ID=%FIREBASE_APP_ID% ^
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=%FIREBASE_MESSAGING_SENDER_ID% ^
  --dart-define=FIREBASE_PROJECT_ID=%FIREBASE_PROJECT_ID% ^
  --dart-define=FIREBASE_AUTH_DOMAIN=%FIREBASE_AUTH_DOMAIN% ^
  --dart-define=FIREBASE_STORAGE_BUCKET=%FIREBASE_STORAGE_BUCKET% ^
  --dart-define=FIREBASE_WEB_VAPID_KEY=%FIREBASE_WEB_VAPID_KEY%
if errorlevel 1 goto :run_failed
exit /b 0

:missing_flutter
echo.
echo HATA: Flutter PATH uzerinde bulunamadi.
echo Flutter SDK kurulumunu tamamlayip bu dosyayi yeniden ac.
goto :pause_error

:developer_mode
echo.
echo HATA: Flutter eklentileri icin Windows Gelistirici Modu gerekli.
echo Ayarlar ^> Gizlilik ve guvenlik ^> Gelistiriciler icin bolumunden etkinlestir.
start "" ms-settings:developers
goto :pause_error

:run_failed
echo.
echo HATA: ORTAM baslatilamadi. Yukaridaki ilk hata esas alinmalidir.

:pause_error
pause
exit /b 1
