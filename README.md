# KeyClack

A tiny macOS menu-bar app that plays a mechanical-keyboard click every time
you press a key: your own app, built so your keystrokes never leave your Mac.

## Privacy, and how to check it yourself

An app like this can see every key you press, so it's built to be trustworthy:

| Promise | How it's enforced |
|---|---|
| **No internet** | Runs in Apple's App Sandbox with **no network permission**, so macOS itself blocks any connection. |
| **No key logging** | Reads only a key's number (e.g. 49 = Space) and whether it went down or up, picks a sound, and forgets it. There is no logging code anywhere in the app. |
| **No outside code** | Zero third-party packages. Only Apple's frameworks plus the code in `Sources/`. |
| **Can't change your typing** | Uses a *listen-only* event tap: it can observe keys, never block or inject them. |

Check it yourself after building:

```bash
scripts/verify-privacy.sh build/KeyClack.app
```

```
PASS: app is sandboxed               ← App Sandbox is on
PASS: no network entitlement         ← no permission to use the network
PASS: no third-party dependencies    ← Package.swift pulls in nothing
PASS: only allowed imports           ← only Apple frameworks are used
PASS: no logging or file writing in app code  ← no print/NSLog/Logger/file writes anywhere
```

You can also inspect the raw permissions with
`codesign -d --entitlements - build/KeyClack.app`. You should see only
`com.apple.security.app-sandbox`.

## Download (no building needed)

1. Download **KeyClack.zip** from the [latest release](https://github.com/HeyVenom49/keyclack/releases/latest) and unzip it.
2. Drag **KeyClack.app** into **Applications**.
3. Open it. macOS will warn that it can't check the app for malware, because KeyClack is
   free and isn't signed with a paid Apple Developer ID. To open it anyway:
   **System Settings → Privacy & Security** → scroll down → **Open Anyway** next to KeyClack.
   (Or in Terminal: `xattr -dr com.apple.quarantine /Applications/KeyClack.app`)
4. Click the ⌨︎ menu-bar icon → **Grant keyboard access…** → turn on KeyClack under
   *Input Monitoring* → quit and reopen KeyClack.

Works on macOS 14 or later, on both Apple Silicon and Intel Macs. Every release lists a SHA-256 checksum, so
you can confirm your download: `shasum -a 256 KeyClack.zip`.

## Build it yourself

Needs only Apple's Command Line Tools (`xcode-select --install`), not full Xcode.

```bash
./build.sh                       # runs checks, builds, signs, verifies privacy
cp -R build/KeyClack.app /Applications/
open /Applications/KeyClack.app
```

Then click the keyboard icon in the menu bar → **Grant keyboard access…** →
turn on **KeyClack** under *Privacy & Security → Input Monitoring* → quit and
reopen KeyClack.

> **After every rebuild**, macOS may ask for Input Monitoring again. The app
> is signed "ad-hoc" (no paid Apple developer account), and macOS ties the
> permission to the exact build. If clicks stop after a rebuild, remove
> KeyClack from the Input Monitoring list, add it again, and reopen it.

## Using it

Click the ⌨︎ icon in the menu bar:

- **Sounds On**: off means fully off. KeyClack stops listening to keys and pauses audio.
- **Volume** slider.
- **Style**: one button per sound pack.
- **Launch at Login**.
- **Quit**.

Settings are remembered. That's the only thing KeyClack saves.

### Expected silence (not bugs)

- **Modifier keys** (Shift, ⌘, ⌥, Ctrl, Caps Lock, fn), plus media and brightness keys.
- **Password fields**, and Terminal with *Secure Keyboard Entry* on. macOS hides
  keys from every app there, KeyClack included. Clicks resume when you leave the field.
- **Holding a key down** clicks once, like a real keyboard.

## Sound packs

Each style is a folder in `Sounds/`:

```
Sounds/
  CREDITS.md          ← source, author and license for every file
  Clicky/
    pack.json
    down1.caf  down2.caf  up1.caf  space.caf  enter.caf  backspace.caf
```

`pack.json`:

```json
{
  "name": "Clicky",
  "down": ["down1.caf", "down2.caf"],
  "up": ["up1.caf"],
  "space": ["space.caf"],
  "enter": ["enter.caf"],
  "backspace": ["backspace.caf"]
}
```

- `name` must match the folder name. `down` is required (KeyClack picks one at random per press).
- `up`, `space`, `enter` and `backspace` are optional. Missing special keys use the `down` sounds.
- Every file must be **44.1 kHz mono**, shorter than 0.4 s. Convert with:
  `afconvert -f caff -d LEI16@44100 -c 1 input.wav output.caf`
  (The app would convert other formats when loading, but the build checks keep bundled packs uniform.)
- Only use sounds you're allowed to reuse (CC0, or CC-BY with credit). Add the source to
  `Sounds/CREDITS.md`, plus a line listing the pack's files:
  `- **MyStyle:** down1.caf down2.caf up1.caf …`
- Then run `./build.sh`. Its checks reject a pack with a missing file, the wrong format, or a file
  that isn't listed on that pack's own line in `CREDITS.md`.
- If a pack can't be loaded, KeyClack switches to the next style that works and says so in the menu.

## App icon

The icon is drawn by code: `swift scripts/make-icon.swift icon.png`. Turn that PNG into
`Resources/AppIcon.icns` with `sips` + `iconutil` (any 1024 px PNG works).

## Code tour (for JS/TS folks)

| File | What it does | JS/TS analogy |
|---|---|---|
| `Sources/KeyClackCore/KeyEvents.swift` | Key code → key type; ignores held-key repeats | pure utility functions |
| `Sources/KeyClackCore/SoundPack.swift` | Reads `pack.json`, picks a sound, volume/style rules | pure functions + a `JSON.parse` type |
| `Sources/KeyClack/KeyListener.swift` | Listen-only keyboard tap | a global `keydown` listener |
| `Sources/KeyClack/SoundEngine.swift` | Preloads sounds, plays them with 16 overlapping players | Web Audio `AudioBufferSourceNode`s |
| `Sources/KeyClack/AppModel.swift` | Wires everything together, holds settings | a store (`@Published` ≈ observable state) |
| `Sources/KeyClack/KeyClackApp.swift` | The menu-bar panel UI | a React component |
| `Sources/KeyClackChecks/` | The tests | Jest, minus the library |

Run the tests on their own with `swift run KeyClackChecks`. (Apple's XCTest and Swift
Testing need full Xcode, so KeyClack uses a small runner of its own instead: `check(condition, "name")`.)

## Manual test checklist

After `./build.sh` and installing:

- [ ] Typing in TextEdit clicks once per key; key release makes the up sound (if the pack has one).
- [ ] Space, Enter and Backspace sound different (if the pack has them).
- [ ] Holding a key clicks once, not a stream.
- [ ] Shift / ⌘ alone are silent; a password field is silent.
- [ ] Very fast typing: clicks overlap rather than cut off.
- [ ] Plug in or unplug headphones (or switch output in Control Center): clicks continue.
- [ ] Sounds Off is silent; the icon changes. Back On clicks again.
- [ ] Volume and Style changes are audible, and are remembered after Quit and reopen.
- [ ] Launch at Login appears under *System Settings → General → Login Items*.
