# Take It Easy

**Make your Mac easier to read and calmer to look at with one click — or one glide. Press again to snap cleanly back to your usual setup.**

Instead of paying for and gluing together separate utilities and Shortcuts (f.lux, HazeOver, BetterDisplay presets, wallpaper switchers, Dock toggles), **Take It Easy** puts your whole Mac environment into one free, open-source native menu bar app:

- **One atomic, reversible environment** — Switch display scale, 256-entry hardware RGB color grades (pure blacks, hardware E-Ink grayscale, zero-blue Darkroom), Frosted Bokeh window spotlight, wallpaper, Dock, brightness, keyboard light, system accent, and optional browser/editor zoom together. Click **Back to Usual** (or quit) to restore your exact starting state, with crash recovery and respect for manual overrides.
- **Live `Productive ↔ Relaxed` slider** — Glide smoothly between two environments from the menu bar, floating HUD (`⌃⇧⌘Space`), or Studio instead of flipping five separate toggles.
- **Zero setup tax** — Six built-in vibes work out of the box (`⌃⇧⌘E` toggles your favorite), or customize and capture your current setup.

**[Download the latest release](https://github.com/superlowburn/take-it-easy/releases/latest)** · **macOS 15+ (Apple Silicon)** · **MIT License**

![Menu Bar Control Center](assets/screenshots/menubar-control-center.png)

---

## Three Ways to Switch

### 1. Menu Bar Control Center
Click the eye icon in your menu bar to slide **Productive ↔ Relaxed** live or jump straight into any environment in one click. Right-click for instant power actions and updates.
If larger text crowds the menu bar, click **«** (Show Hidden Menu Bar Items) on supported macOS versions to find the eye again.

### 2. Floating Quick-Switcher HUD (`⌃⇧⌘Space`)
Navigate with `←`/`→` and press `↩` to apply, or press `1–9` to switch directly. Blend live with `[`/`]` or press `0`/`⌫` to return to Usual.

![Floating Quick-Switcher HUD](assets/screenshots/quick-switcher-hud.png)

### 3. Environment Studio
Pick the two ends of **Productive ↔ Relaxed**. The miniature Mac illustrates the look. Live Preview changes your actual display. Some settings, including display scale and wallpaper, switch in steps.

![Environment Studio — Productive ↔ Relaxed](assets/screenshots/studio-blend.png)

Edit **Look**, **Desktop Image**, **Comfort & Focus**, and **Shortcut**, or expand **Fine-Tune & Hardware** for more controls.

![Environment Studio — Evening Mode](assets/screenshots/studio-evening.png)

---

## Six Opinionated Built-In Vibes

| Mode | Color & light | Wallpaper | Other settings |
| :--- | :--- | :--- | :--- |
| **Take it easy** | Candlelight, 3900K, 55% brightness | Solstice Silk | One step larger, orange accent, 28% spotlight, 25% keyboard light |
| **Deep Work** | Nordic, 6500K, 78% brightness, True Tone off | Glacier Monolith | Usual scale, blue accent, 48% spotlight, small auto-hiding Dock |
| **Reading** | Warm Paper, 3300K, 52% brightness | Linen Sun | One step larger, reduced motion, 38% spotlight, 120% browser zoom if permitted, auto-hiding Dock |
| **Evening** | Velvet Dusk, 2650K, dark appearance, 36% brightness, 18% extra dim | Velvet Horizon | One step larger, reduced motion, 42% spotlight, auto-hiding Dock, 12% keyboard light |
| **Paper & Ink** | Grayscale, light appearance, 114% contrast | Architectural Stone | One step larger, 1.5× pointer, reduced motion, increased contrast, keyboard light off |
| **Darkroom** | Deep red with reduced blue, dark appearance, 30% brightness, 16% extra dim, 34% vignette | Ember Void | Usual scale, reduced motion, 46% spotlight, auto-hiding Dock, 10% keyboard light |

These are the defaults for a new library. No starter hides desktop icons or the menu bar. Older or edited setups can differ. **One step larger** changes the built-in display scale, not the system font. Auto appearance stays in control when enabled.

### Take it easy — *Candlelight & Solstice Silk*
![Take it easy vibe](assets/screenshots/vibe-take-it-easy.png)

### Deep Work — *Nordic & Glacier Monolith*
![Deep Work vibe](assets/screenshots/vibe-deep-work.png)

### Reading — *Warm Paper & Linen Sun*
![Reading vibe](assets/screenshots/vibe-reading.png)

### Evening — *Velvet Dusk & Velvet Horizon*
![Evening vibe](assets/screenshots/vibe-evening.png)

### Paper & Ink — *Grayscale & Architectural Stone*
![Paper & Ink vibe](assets/screenshots/vibe-paper-and-ink.png)

### Darkroom — *Deep Red & Ember Void*
![Darkroom vibe](assets/screenshots/vibe-darkroom.png)

---

## What Changes and How to Undo It

- **Displays:** Scaling and brightness target the built-in screen. The starters include unmirrored external displays for color grading, overlays and wallpaper. Turn off **External Displays** in a vibe to exclude them. Grayscale, appearance and accessibility preferences are system-wide. Hardware controls vary by Mac and macOS version.
- **Desktop:** Spotlight softens windows behind the active one. You can also change the Dock, pointer, accent and menu bar. The optional **Hide Desktop Icons** setting restarts Finder.
- **Accessibility:** Without Accessibility access, the app skips Reduce Motion, Reduce Transparency and Increase Contrast. Other settings still work. If access is revoked before a restore, grant it again and choose **Back to Usual** to retry.
- **Apps:** Reading requests temporary page zoom in the front tab of each running supported browser (Chrome, Safari, Arc). This requires Automation and JavaScript from Apple Events. Switching tabs or reloading may clear zoom. Editor Font Boost is opt-in: it rewrites supported VS Code and Cursor `settings.json` files and may reformat them.
- **Automation:** Set keyboard shortcuts, pair Apple Shortcuts for entering and leaving Focus, or schedule a switch at a fixed time or estimated sunrise/sunset.

**Back to Usual** or quitting attempts to restore the settings the app changed. Display scaling is temporary. For saved changes, the app checks for manual overrides and retries pending restores at launch. If a display is disconnected, reconnect it and try **Back to Usual** again. Check the menu for skipped settings. Window positions, dynamic wallpaper behavior, browser zoom and third-party Shortcuts aren’t guaranteed to recover after a crash.

---

## Build, Install & Test

Requires macOS 15+ on Apple Silicon.

### From Release Zip
1. Download the macOS `arm64` ZIP from [Releases](https://github.com/superlowburn/take-it-easy/releases/latest), unzip it and drag **Take It Easy.app** into `/Applications`.
2. Try opening the app. The ad-hoc signed build isn’t notarized. If macOS can’t verify the developer, only use **System Settings → Privacy & Security → Open Anyway** if you trust the source. [Apple’s guidance](https://support.apple.com/en-us/102445)

### From Source (Xcode Command Line Tools)
```bash
make install   # Builds (macOS 15+ target), signs, and installs to /Applications/Take It Easy.app
make run       # Installs and launches /Applications/Take It Easy.app
make test      # Runs the headless verification suite (zero focus steal)
```

Click **Update** in the menu or Studio to check for a release. Source builds check your local clone and offer to rebuild and install. Checking alone never replaces the app.
