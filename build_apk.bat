@echo off
cd /d "%~dp0"
if "%~1"=="_run" goto :main

echo Building... please wait. Log: build_log.txt
echo.
cmd /c ""%~f0" _run" > "%~dp0build_log.txt" 2>&1
set "BUILD_ERR=%errorlevel%"

echo ==========================================
echo   BUILD LOG
echo ==========================================
type "%~dp0build_log.txt"
echo.
echo ==========================================
if %BUILD_ERR%==0 (
    echo   FINISHED (exit code 0)
) else (
    echo   FAILED (exit code %BUILD_ERR%)
)
echo   Log saved to: %~dp0build_log.txt
echo ==========================================
echo.
pause
exit /b %BUILD_ERR%

:main
setlocal
cd /d "%~dp0"

echo ==========================================
echo   Hyperion Launcher - build APK
echo ==========================================
echo.

REM --- find flutter ---
set "FLUTTER_CMD=flutter"
where flutter >nul 2>nul
if %errorlevel%==0 goto :found_flutter
if exist "%USERPROFILE%\develop\flutter\bin\flutter.bat" (
    set "FLUTTER_CMD=%USERPROFILE%\develop\flutter\bin\flutter.bat"
    set "PATH=%USERPROFILE%\develop\flutter\bin;%PATH%"
    goto :found_flutter
)
if exist "C:\flutter\bin\flutter.bat" (
    set "FLUTTER_CMD=C:\flutter\bin\flutter.bat"
    set "PATH=C:\flutter\bin;%PATH%"
    goto :found_flutter
)
echo [ERROR] Flutter not found.
exit /b 1

:found_flutter
echo [OK] Flutter: %FLUTTER_CMD%
call %FLUTTER_CMD% --version
echo.

REM --- find cargo/rust ---
if exist "%USERPROFILE%\.cargo\bin\cargo.exe" set "PATH=%USERPROFILE%\.cargo\bin;%PATH%"
where cargo >nul 2>nul
if %errorlevel%==0 goto :found_cargo
echo [ERROR] Rust/cargo not found. Install from https://rustup.rs
exit /b 1

:found_cargo
echo [OK] cargo found.
echo.

REM --- find Android NDK ---
if defined ANDROID_NDK_HOME if exist "%ANDROID_NDK_HOME%\toolchains" goto :found_ndk_home
if defined ANDROID_NDK_ROOT if exist "%ANDROID_NDK_ROOT%\toolchains" set "ANDROID_NDK_HOME=%ANDROID_NDK_ROOT%" & goto :found_ndk_home
if defined NDK_HOME if exist "%NDK_HOME%\toolchains" set "ANDROID_NDK_HOME=%NDK_HOME%" & goto :found_ndk_home

call :find_ndk_in "%LOCALAPPDATA%\Android\Sdk\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home
call :find_ndk_in "C:\Android\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home
call :find_ndk_in "C:\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home
call :find_ndk_in "%USERPROFILE%\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home
call :find_ndk_in "C:\Android\Sdk\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home
if defined ANDROID_HOME call :find_ndk_in "%ANDROID_HOME%\ndk"
if defined ANDROID_NDK_HOME goto :found_ndk_home

echo [ERROR] Android NDK not found.
echo Download: https://dl.google.com/android/repository/android-ndk-r26d-windows.zip
echo Extract so this exists: C:\Android\ndk\android-ndk-r26d\toolchains
exit /b 1

:find_ndk_in
if not exist "%~1" exit /b 0
if exist "%~1\toolchains" set "ANDROID_NDK_HOME=%~1" & exit /b 0
for /f "delims=" %%D in ('dir /b /ad /o-n "%~1" 2^>nul') do (
    if not defined ANDROID_NDK_HOME if exist "%~1\%%D\toolchains" set "ANDROID_NDK_HOME=%~1\%%D"
)
exit /b 0

:found_ndk_home
echo [OK] ANDROID_NDK_HOME=%ANDROID_NDK_HOME%
echo.

where cargo-ndk >nul 2>nul
if %errorlevel%==0 goto :found_cargo_ndk
echo [INFO] Installing cargo-ndk...
call cargo install cargo-ndk
if errorlevel 1 exit /b 1
if exist "%USERPROFILE%\.cargo\bin\cargo-ndk.exe" set "PATH=%USERPROFILE%\.cargo\bin;%PATH%"

:found_cargo_ndk
echo [1/4] Adding Rust Android targets...
call rustup target add aarch64-linux-android armv7-linux-androideabi
if errorlevel 1 exit /b 1

echo.
echo [2/4] Building Rust animations libhyperion_anim.so ...
if not exist "rust\Cargo.toml" (
    echo [ERROR] rust\Cargo.toml not found. Run this bat from the HyperionLauncher folder.
    exit /b 1
)
cd rust
call cargo ndk -t arm64-v8a -t armeabi-v7a -o ..\android\app\src\main\jniLibs build --release
if errorlevel 1 (
    cd ..
    echo [ERROR] Rust build failed.
    exit /b 1
)
cd ..

echo.
echo [3/4] flutter pub get...
call %FLUTTER_CMD% pub get
if errorlevel 1 (
    echo [ERROR] flutter pub get failed.
    exit /b 1
)

echo.
REM --- find or install Android SDK ---
if not defined ANDROID_HOME if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools" set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
if not defined ANDROID_HOME if exist "%USERPROFILE%\AppData\Local\Android\Sdk\platform-tools" set "ANDROID_HOME=%USERPROFILE%\AppData\Local\Android\Sdk"
if not defined ANDROID_HOME if exist "C:\Android\Sdk\platform-tools" set "ANDROID_HOME=C:\Android\Sdk"
if not defined ANDROID_HOME if exist "C:\Android\platform-tools" set "ANDROID_HOME=C:\Android"
if defined ANDROID_HOME goto :found_sdk

echo [INFO] Android SDK not found. Installing command line tools automatically...
echo.
if exist "C:\Android\cmdline-tools\latest\bin\sdkmanager.bat" goto :have_cmdline
echo [INFO] Downloading Android command line tools...
if not exist "C:\Android\cmdline-tools" mkdir "C:\Android\cmdline-tools"
curl -L -o "%TEMP%\cmdline-tools.zip" "https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip"
if errorlevel 1 (
    echo [ERROR] Failed to download command line tools.
    exit /b 1
)
echo [INFO] Extracting...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -Path '%TEMP%\cmdline-tools.zip' -DestinationPath 'C:\Android\cmdline-tools\tmp' -Force"
if errorlevel 1 (
    echo [ERROR] Failed to extract command line tools.
    exit /b 1
)
if exist "C:\Android\cmdline-tools\tmp\cmdline-tools" move "C:\Android\cmdline-tools\tmp\cmdline-tools" "C:\Android\cmdline-tools\latest" >nul
if exist "C:\Android\cmdline-tools\tmp" rmdir /s /q "C:\Android\cmdline-tools\tmp"
if exist "%TEMP%\cmdline-tools.zip" del "%TEMP%\cmdline-tools.zip"

:have_cmdline
if not exist "C:\Android\cmdline-tools\latest\bin\sdkmanager.bat" (
    echo [ERROR] sdkmanager not found after extraction.
    exit /b 1
)
set "ANDROID_HOME=C:\Android"
set "ANDROID_SDK_ROOT=C:\Android"
set "PATH=C:\Android\cmdline-tools\latest\bin;C:\Android\platform-tools;%PATH%"
echo [INFO] Installing Android SDK packages - this can take a while...
REM --- find Java for sdkmanager ---
where java >nul 2>nul
if %errorlevel%==1 if defined JAVA_HOME if exist "%JAVA_HOME%\bin\java.exe" set "PATH=%JAVA_HOME%\bin;%PATH%"
where java >nul 2>nul
if %errorlevel%==1 for /d %%D in ("C:\Program Files\Java\jdk*") do if exist "%%D\bin\java.exe" (set "JAVA_HOME=%%D" & set "PATH=%%D\bin;%PATH%")
where java >nul 2>nul
if %errorlevel%==1 for /d %%D in ("C:\Program Files\Eclipse Adoptium\jdk*") do if exist "%%D\bin\java.exe" (set "JAVA_HOME=%%D" & set "PATH=%%D\bin;%PATH%")
where java >nul 2>nul
if %errorlevel%==1 for /d %%D in ("%LOCALAPPDATA%\Programs\Android Studio\jbr") do if exist "%%D\bin\java.exe" (set "JAVA_HOME=%%D" & set "PATH=%%D\bin;%PATH%")
where java >nul 2>nul
if %errorlevel%==1 for /d %%D in ("C:\Program Files\Android\Android Studio\jbr") do if exist "%%D\bin\java.exe" (set "JAVA_HOME=%%D" & set "PATH=%%D\bin;%PATH%")
where java >nul 2>nul
if %errorlevel%==1 (
    echo [ERROR] Java not found. sdkmanager needs JDK 17.
    echo Install JDK 17: https://adoptium.net/temurin/releases/?version=17
    exit /b 1
)
echo [OK] Java found.
call "C:\Android\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root="C:\Android" "platform-tools" "platforms;android-34" "build-tools;34.0.0"
if errorlevel 1 (
    echo [ERROR] sdkmanager failed.
    exit /b 1
)
echo [INFO] Accepting licenses...
(echo y & echo y & echo y & echo y & echo y & echo y & echo y & echo y) | call "C:\Android\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root="C:\Android" --licenses >nul 2>nul

:found_sdk
echo [OK] ANDROID_HOME=%ANDROID_HOME%
set "ANDROID_SDK_ROOT=%ANDROID_HOME%"
echo.

echo [4/4] Building release APK...
call %FLUTTER_CMD% build apk --release
if errorlevel 1 (
    echo [ERROR] APK build failed.
    exit /b 1
)

echo.
echo ==========================================
echo   DONE
echo   APK: build\app\outputs\flutter-apk\app-release.apk
echo ==========================================
if exist "build\app\outputs\flutter-apk\app-release.apk" (
    explorer /select,"build\app\outputs\flutter-apk\app-release.apk"
)
exit /b 0
