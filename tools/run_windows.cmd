@echo off
setlocal
if defined ANANOGRAM_FFMPEG_BIN set "PATH=%ANANOGRAM_FFMPEG_BIN%;%PATH%"
for %%F in (ffmpeg.exe ffprobe.exe ffplay.exe) do (
    where /q %%F
    if errorlevel 1 (
        echo %%F is required. Set ANANOGRAM_FFMPEG_BIN to the FFmpeg bin directory or add it to PATH.
        exit /b 1
    )
)

pushd "%~dp0.." || exit /b 1
if /i "%~1"=="build" (
    call flutter build windows --release
) else if /i "%~1"=="release" (
    "build\windows\x64\runner\Release\ananogram_flutter.exe"
) else (
    call flutter run -d windows %*
)
set "ananogram_status=%errorlevel%"
popd
exit /b %ananogram_status%
