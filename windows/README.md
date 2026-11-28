# Ananogram on Windows

## Run from source

Use Windows 11 x64, Flutter 3.41.8, and Visual Studio with the Desktop development
with C++ workload. Check the toolchain with `flutter doctor -v`.

Install a Windows FFmpeg build that includes `ffmpeg.exe`, `ffprobe.exe`, and
`ffplay.exe`, with the FFV1, ProRes, and libx264 encoders. Put its `bin` directory
on PATH or set it in PowerShell before launching.

```powershell
$env:ANANOGRAM_FFMPEG_BIN = 'C:\ffmpeg\bin'
.\tools\run_windows.cmd
```

Use `.\tools\run_windows.cmd build` to build the release and
`.\tools\run_windows.cmd release` to run it. Keep the EXE, DLLs, and `data`
folder together when copying the release. FFmpeg is a separate runtime
dependency. Exports go into `export\` in the current working directory.

## Smoke test

1. Open a WAV, then open an MP3 or FLAC whose path contains a space.
2. Play the preview, pause, scrub to a new position, and resume. Listen for
   audio on the Windows default output and check that the visualizer follows
   the new position. Windows preview uses the default device through ffplay.
3. Export a short clip with at least two workers. Check that the video has
   audio, the expected frame count, and a JSON sidecar. Check the alpha on
   a ProRes 4444 export and both files from an H.264 plus matte export.
4. Cancel a longer export while frames are rendering, then export it again.

Run `flutter test` with FFmpeg and FFprobe on PATH to check CPU and GPU export.
