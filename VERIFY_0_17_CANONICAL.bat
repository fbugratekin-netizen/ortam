@echo off
setlocal EnableExtensions
cd /d "%~dp0"

echo [1/7] Flutter kurulumu kontrol ediliyor...
where flutter >nul 2>nul
if errorlevel 1 goto :missing_flutter
where dart >nul 2>nul
if errorlevel 1 goto :missing_flutter

echo [2/7] Ana dosyalar kontrol ediliyor...
if not exist "pubspec.yaml" goto :missing_file
if not exist "lib\main.dart" goto :missing_file
if not exist "supabase\migrations\0019_city_events_and_uni_access.sql" goto :missing_file
if not exist "supabase\functions\call-gateway\index.ts" goto :missing_file
if not exist "docs\ORTAM_CANONICAL_STATUS_0_17.json" goto :missing_file

echo [3/7] Paketler kontrol ediliyor...
if not exist ".dart_tool\package_config.json" call flutter pub get
if errorlevel 1 goto :developer_mode

echo [4/7] Kod formatlaniyor...
call dart format lib test
if errorlevel 1 goto :fail

echo [5/7] Statik analiz...
call flutter analyze --no-pub
if errorlevel 1 goto :fail

echo [6/7] Otomatik testler...
call flutter test --no-pub
if errorlevel 1 goto :fail

echo [7/7] Web release derlemesi...
call flutter build web --release --no-pub
if errorlevel 1 goto :fail

echo.
echo BASARILI: ORTAM 0.17 kanonik paket tum Flutter kabul adimlarindan gecti.
exit /b 0

:missing_flutter
echo HATA: Flutter veya Dart PATH uzerinde bulunamadi.
exit /b 1

:missing_file
echo HATA: Kanonik paket icin gerekli bir dosya eksik.
exit /b 1

:developer_mode
echo HATA: Paket kurulumu tamamlanamadi.
echo Windows sembolik bag hatasi goruyorsan Gelistirici Modu'nu ac.
start "" ms-settings:developers
exit /b 1

:fail
echo.
echo HATA: Kabul adimlarindan biri basarisiz oldu. Yukaridaki ilk hata esas alinmalidir.
exit /b 1
