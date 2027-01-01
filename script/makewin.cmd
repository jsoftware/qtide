@REM Set up Windows SDK for 64bit / arm64 / 32bit (Qt 5)
@REM 1st argument is arch, e.g. "x64" "arm64" "x86"
@REM 2nd argument is Qt version, e.g. "6.10.3" or "5.15.2"

@echo off
setlocal EnableExtensions EnableDelayedExpansion

echo "%~1"
echo "%~2"
IF "%~1"=="x86" GOTO L0
IF "%~1"=="x64" GOTO L0
IF "%~1" NEQ "arm64" EXIT /b 1
:L0

set "QT_ARCH_DIR=msvc2022_64"
IF "%~1"=="x86" set "QT_ARCH_DIR=msvc2019"
IF "%~1"=="arm64" set "QT_ARCH_DIR=msvc2022_arm64"

IF EXIST "%GITHUB_WORKSPACE%\Qt\%~2\%QT_ARCH_DIR%\bin\qmake.exe" (
  set "QT_BIN=%GITHUB_WORKSPACE%\Qt\%~2\%QT_ARCH_DIR%\bin"
) ELSE IF EXIST "%GITHUB_WORKSPACE%\Qt\%~2\msvc2022_64\bin\qmake.exe" (
  set "QT_BIN=%GITHUB_WORKSPACE%\Qt\%~2\msvc2022_64\bin"
) ELSE (
  set "QT_BIN=%GITHUB_WORKSPACE%\Qt\%~2\%QT_ARCH_DIR%\bin"
)

set "PATH=%QT_BIN%;%PATH%"
echo %PATH%
set JQTSLIM=
set

call :ENSURE_JOM
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%

IF "%~1"=="arm64" GOTO L20

cd lib
qmake
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
call :BUILD_MAKE
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..\main
qmake
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
call :BUILD_MAKE
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..

IF "%~1"=="x86" (
  IF EXIST bin\win-x86\release (
    move bin\win-x86\release jqt-win32
  ) ELSE IF EXIST bin\win32\release (
    move bin\win32\release jqt-win32
  ) ELSE (
    move bin\win-x86_64\release jqt-win32
  )
) ELSE (
  move bin\win-x86_64\release jqt-win
)
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%

IF "%~1"=="x86" (
  cd jqt-win32
  powershell Compress-Archive * ..\jqt-win32.zip
) ELSE (
  cd jqt-win
  powershell Compress-Archive * ..\jqt-win.zip
)
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..

RD /S /Q release
RD /S /Q bin
RD /S /Q lib\build
RD /S /Q main\build

:L20

set JQTSLIM=1
cd lib
qmake
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
call :BUILD_MAKE
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..\main
qmake
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
call :BUILD_MAKE
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..

IF "%~1"=="arm64" (
  move bin\win-aarch64\release jqt-winarm64-slim
) ELSE IF "%~1"=="x86" (
  IF EXIST bin\win-x86\release (
    move bin\win-x86\release jqt-win32-slim
  ) ELSE IF EXIST bin\win32\release (
    move bin\win32\release jqt-win32-slim
  ) ELSE (
    move bin\win-x86_64\release jqt-win32-slim
  )
) ELSE (
  move bin\win-x86_64\release jqt-win-slim
)
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%

IF "%~1"=="arm64" (
  cd jqt-winarm64-slim
  powershell Compress-Archive * ..\jqt-winarm64-slim.zip
) ELSE IF "%~1"=="x86" (
  cd jqt-win32-slim
  powershell Compress-Archive * ..\jqt-win32-slim.zip
) ELSE (
  cd jqt-win-slim
  powershell Compress-Archive * ..\jqt-win-slim.zip
)
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%
cd ..

IF "%~1"=="arm64" (
  powershell Compress-Archive Qt winarm64-Qt.zip
) ELSE IF "%~1"=="x86" (
  powershell Compress-Archive Qt win32-Qt.zip
) ELSE (
  powershell Compress-Archive Qt win-Qt.zip
)
IF %ERRORLEVEL% NEQ 0 EXIT /b %ERRORLEVEL%

RD /S /Q release
RD /S /Q bin
RD /S /Q lib\build
RD /S /Q main\build
exit /b 0

:ENSURE_JOM
set "JOM_EXE="
where jom >nul 2>nul && set "JOM_EXE=jom"
if not defined JOM_EXE (
  for %%D in (
    "%~dp0..\Qt\Tools\QtCreator\bin\jom\jom.exe"
    "C:\Qt\Tools\QtCreator\bin\jom\jom.exe"
    "D:\a\_temp\jom\jom.exe"
  ) do (
    if not defined JOM_EXE if exist "%%~fD" set "JOM_EXE=%%~fD"
  )
)
if not defined JOM_EXE (
  echo jom not found; attempting install...
  where winget >nul 2>nul && (
    winget install --id QtProject.Jom --silent --accept-package-agreements --accept-source-agreements >nul 2>nul
    where jom >nul 2>nul && set "JOM_EXE=jom"
  )
)
if not defined JOM_EXE (
  set "JOM_DIR=%TEMP%\jom_bin"
  set "JOM_ZIP=%TEMP%\jom.zip"
  if not exist "!JOM_DIR!" mkdir "!JOM_DIR!" >nul 2>nul
  where curl >nul 2>nul && (
    curl -fsSL "https://download.qt.io/official_releases/jom/jom_1_1_4.zip" -o "!JOM_ZIP!" >nul 2>nul
    if exist "!JOM_ZIP!" (
      where tar >nul 2>nul && tar -xf "!JOM_ZIP!" -C "!JOM_DIR!" >nul 2>nul
      if exist "!JOM_DIR!\jom.exe" set "JOM_EXE=!JOM_DIR!\jom.exe"
    )
  )
)
exit /b 0

:BUILD_MAKE
if defined JOM_EXE (
  echo Using JOM: "!JOM_EXE!" -J4L
  "%JOM_EXE%" -J4L
  exit /b %ERRORLEVEL%
) else (
  echo Falling back to nmake /NOLOGO
  nmake /NOLOGO
  exit /b %ERRORLEVEL%
)

