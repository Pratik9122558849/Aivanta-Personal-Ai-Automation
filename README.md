# Aivanta

![Aivanta app screenshot](screenshots/1.png)

**A voice-controlled AI companion for macOS.** Ask Aivanta to find information, work with files, control apps and windows, or help with tasks on your Mac. Its on-screen character listens and responds while you work.

> The screenshot above is `screenshots/1.png`. Add your image there to show it on GitHub.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1f6feb?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.10-F05138?style=flat-square&logo=swift&logoColor=white)
![Version](https://img.shields.io/badge/version-1.0.0-2563EB?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-475569?style=flat-square)

## Characters

Choose a character from **Character** in the dashboard. Each character has its own look, animation and starting voice. You can change the voice in the **Voice** page.

| Character | Look and behavior | Default voice |
| --- | --- | --- |
| **Bit** | A small blue CRT-style companion. | Kore |
| **Nova** | A golden galaxy orb with a soft, responsive glow. | Charon |
| **Bujji** | A lively animated robot that reacts with idle, thinking, yes, no, alert and jump behaviors. | Puck |
| **Lucy** | A vector-art robot with subtle silver and white effects while listening, thinking and speaking. | Autonoe — Indian English female |

## What Aivanta can do

- **Talk naturally:** use voice sessions with Gemini Live. The app supports push-to-talk and hands-free modes, plus a configurable wake phrase such as “Hey Aivanta.”
- **See and act on your screen:** use macOS Screen Recording and Accessibility access to inspect visible UI, click, type, and verify actions.
- **Work with files:** find, list, read and open files or folders that your macOS account can access.
- **Point things out:** mark a location, draw annotations, or circle an item on screen.
- **Control apps and windows:** open apps and web pages, arrange windows, and use supported system controls.
- **Use a private credential vault:** store login details in the macOS Keychain. When a login needs credentials, Aivanta can ask in a secure native popup and offer to save them for next time.
- **Review activity:** see request and action history in the local Activity page.

Some tasks need additional macOS permissions. Aivanta requests them when the feature is used; you can manage access in **System Settings → Privacy & Security**.

## Requirements

- macOS 14 or later
- Xcode 16 command line tools or a full Xcode installation
- A Gemini API key from [Google AI Studio](https://aistudio.google.com/apikey)
- Apple Development signing identity to build and install the app with the provided script (a free Apple ID certificate can be used)

## Build and run

```bash
git clone https://github.com/Pratik9122558849/Aivanta---Ai-Assistant.git Aivanta
cd Aivanta
./scripts/build-app.sh
```

The script builds, signs and installs `Aivanta.app` in `/Applications`, then you can launch it with:

```bash
open /Applications/Aivanta.app
```

## Publish a new version

The GitHub Actions release workflow builds a universal macOS `.dmg` and a self-contained Windows x64 `.exe`, then attaches both to a GitHub Release. To publish a version, push a tag in `vMAJOR.MINOR.PATCH` format:

```bash
git tag v1.0.1
git push origin v1.0.1
```

Use a new version tag for each release. You can also start the workflow from GitHub’s **Actions** tab and enter the version manually. The macOS image is ad-hoc signed and not notarized; macOS may show a first-open security prompt for downloaded builds.

To build without installing over the copy in `/Applications`:

```bash
NO_INSTALL=1 CLANG_MODULE_CACHE_PATH=/tmp/aivanta-clang-cache ./scripts/build-app.sh
open build/Aivanta.app
```

On first launch, open **Connection** in the dashboard and add your Gemini API key. Grant Microphone, Accessibility and Screen Recording access when prompted or from macOS Privacy & Security settings. Quit and reopen Aivanta after changing a permission.

## Basic use

1. Choose a character and voice in the dashboard.
2. Set your preferred way to talk under **Talking**. You can use the configured keyboard shortcut, hands-free mode, or a wake phrase.
3. Ask Aivanta to do a task. Use the on-screen Stop control or say a configured stop phrase to stop an active session.
4. Add saved website logins through **Vault**. Credentials are kept in macOS Keychain; multi-factor authentication may still require you to respond yourself.

The floating character can be set to **Always**, **Talking**, or **Hidden**, and can be dragged to a convenient spot on screen.

## Privacy and control

- The Gemini API key and saved vault credentials are stored in macOS Keychain.
- Screen and microphone data are used for the active AI session and sent to the configured Gemini service.
- Accessibility access allows Aivanta to interact with other apps on your behalf. Review and revoke permissions in macOS System Settings at any time.
- Confirm sensitive actions yourself. Aivanta’s ability to act depends on the task, app, and permissions available.

## Project layout

```text
Sources/Aivanta/       Swift app source
Resources/             App icon and character animation resources
scripts/build-app.sh   Release build, signing and install script
screenshots/           README screenshots (add 1.png here)
```

## License

This project is released under the MIT License. See [LICENSE](LICENSE).
