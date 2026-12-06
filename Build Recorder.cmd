@echo off
setlocal
cd /d "%~dp0" || goto :no_log
if not exist "build" mkdir "build"
if not exist "build\" goto :no_log
set "STAMP=%RANDOM%-%RANDOM%"
for /f %%T in ('powershell.exe -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss-fff" 2^>nul') do set "STAMP=%%T-%RANDOM%"
set "LOG=%CD%\build\SBORecorder-Launcher-%STAMP%.log"
> "%LOG%" echo Recorder build launched from "%CD%"
if errorlevel 1 goto :no_log
echo Launcher log: "%LOG%"
echo Starting recorder build. Live progress follows.
if not exist "Build-Recorder.ps1" (
  >> "%LOG%" echo ERROR: Build-Recorder.ps1 missing. Extract the complete source ZIP first.
  goto :failed
)
where powershell.exe >> "%LOG%" 2>&1
if errorlevel 1 goto :failed
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Recorder.ps1"
set "BUILD_RC=%ERRORLEVEL%"
>> "%LOG%" echo PowerShell exit code: %BUILD_RC%
if not "%BUILD_RC%"=="0" goto :failed
if not exist "out\SBORecorder-0.1.1.zip" (
  >> "%LOG%" echo ERROR: PowerShell exited without producing the expected ZIP.
  goto :failed
)
>> "%LOG%" echo SUCCESS: out\SBORecorder-0.1.1.zip
exit /b 0
:failed
echo BUILD FAILED. Send "%LOG%" and any SBORecorder-Build log.
pause
exit /b 1
:no_log
echo Cannot create the build log. Extract the full source ZIP into a writable folder and run this file there.
pause
exit /b 1
