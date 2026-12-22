# Aivanta for Windows (coming soon)

The Windows version is started but **not ready to use yet**. We finish it when enough people ask:
👍 the [Windows version issue](https://github.com/Pratik9122558849/Aivanta---Ai-Assistant/issues/1) to vote.

## Plan: the same Aivanta, Windows parts

| What it does | Mac (done) | Windows (planned) |
| --- | --- | --- |
| Talk key | Carbon `RegisterEventHotKey` (⌥ Space) | `RegisterHotKey` (Alt + Space) |
| Microphone and voice | AVAudioEngine, 16 kHz in / 24 kHz out | NAudio (WASAPI), same formats |
| Brain | Gemini Live WebSocket | the same Gemini Live WebSocket |
| Read the screen as a list | Accessibility (AX) tree | UI Automation (`System.Windows.Automation`) |
| Click and type | CGEvent | `SendInput` |
| Screenshot | ScreenCaptureKit | `Windows.Graphics.Capture` |
| Move windows, corners, halves | AX position and size | `SetWindowPos`, `ShowWindow` |
| Key storage | macOS Keychain | Windows Credential Manager |
| Character on screen | borderless panel | transparent click-through WPF window |
| Dashboard | SwiftUI | WPF |

The power moves (cart, Gmail draft, YouTube comment, links) work in the browser page, so their steps carry over; only the "read the page" and "click" layer changes.

## Build (when it is ready)

```powershell
cd windows\Aivanta.Windows
dotnet build -c Release
```

Today this builds a tray app with the Alt + Space key and an empty dashboard: nothing talks yet.
