@echo off
setlocal EnableExtensions
cd /d "%~dp0"

if not exist "ORTAM_LIVE_ENV_0_17.bat" goto :missing
call "ORTAM_LIVE_ENV_0_17.bat"
if "%SUPABASE_URL%"=="" goto :missing
if "%SUPABASE_PUBLISHABLE_KEY%"=="" goto :missing
if "%PUBLIC_WEB_BASE_URL%"=="" set "PUBLIC_WEB_BASE_URL=https://ortam-app.web.app"

if not exist ".dart_tool\package_config.json" call flutter pub get
if errorlevel 1 goto :developer_mode
call flutter build web --release --no-pub ^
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
if errorlevel 1 goto :fail

echo BASARILI: build\web hazir.
exit /b 0

:missing
echo HATA: ORTAM_LIVE_ENV_0_17.bat eksik veya Supabase public alanlari bos.
exit /b 1

:fail
echo HATA: Canli web derlemesi tamamlanamadi.
exit /b 1

:developer_mode
echo HATA: Paket kurulumu tamamlanamadi. Windows Gelistirici Modu aciliyor.
start "" ms-settings:developers
exit /b 1
