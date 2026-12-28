# 栖律 QILV Flutter client

The Flutter client talks to the local Go core at `http://127.0.0.1:43821`.
Desktop development starts the core from `../backend` separately. Android embeds
the Go core through Go Mobile and uses the Storage Access Framework for local
folders. Core startup, SAF scanning, persisted access, and cached playback have
been verified on an x86_64 Android 16 emulator; physical devices still need
verification. See the repository [README](../README.md) for setup instructions
and platform status.

Build one Android ABI at a time from the repository root, for example:

```powershell
.\scripts\build-android.ps1 -Architecture x86_64 -Mode debug
```

Run checks from this directory:

```powershell
flutter pub get
flutter analyze
flutter test
```
