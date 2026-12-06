@echo off
setlocal enabledelayedexpansion

rem ============================================================
rem ImmGraphics - MinGW-w64 build script
rem Usage: run build_mingw.bat
rem Set MINGW_PREFIX to your MinGW-w64 install prefix if needed.
rem Output: out\build\mingw-Release\
rem ============================================================

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

if not defined MINGW_PREFIX set "MINGW_PREFIX=%LOCALAPPDATA%\Programs\mingw64"
if not exist "%MINGW_PREFIX%\bin\g++.exe" if exist "C:\msys64\mingw64\bin\g++.exe" set "MINGW_PREFIX=C:\msys64\mingw64"

if exist "%MINGW_PREFIX%\bin\g++.exe" (
    set "CXX=%MINGW_PREFIX%\bin\g++.exe"
) else (
    where g++ >nul 2>nul
    if errorlevel 1 (
        echo [ERROR] g++ not found. Set MINGW_PREFIX or add MinGW-w64 to PATH.
        exit /b 1
    )
    set "CXX=g++"
)

set "OUT=%ROOT%\out\build\mingw-Release"
set "FLAGS=-std=c++17 -O2 -I"%ROOT%\include""
set "LIBS=-static -static-libgcc -static-libstdc++ -lgdi32 -luser32"

if exist "%OUT%" rmdir /s /q "%OUT%"
mkdir "%OUT%" || exit /b 1

set "SRCS="
for /r "%ROOT%\src" %%f in (*.cpp) do set "SRCS=!SRCS! "%%f""

echo Compiler: %CXX%
echo.

for %%t in (triangle phong capability performance) do (
    echo Building %%t.exe ...
    "%CXX%" %FLAGS% -DNDEBUG "%ROOT%\test\%%t.cpp" !SRCS! -o "%OUT%\%%t.exe" %LIBS% || exit /b 1
)

rem gmath_test macros only expand under _DEBUG, so build it separately.
echo Building gmath_test.exe ...
"%CXX%" %FLAGS% -D_DEBUG "%ROOT%\test\gmath_test.cpp" !SRCS! -o "%OUT%\gmath_test.exe" %LIBS% || exit /b 1

echo.
echo Build finished:
echo   %OUT%
dir /b "%OUT%\*.exe"
endlocal
