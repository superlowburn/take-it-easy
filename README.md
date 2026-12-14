# Take It Easy

**One click — or one glide — transforms your entire Mac environment smoothly and reversibly.**

A native macOS menu bar app and Environment Studio built with SwiftUI, macOS Liquid Glass, 256-entry hardware RGB color-grading LUTs, Frosted Bokeh Window Spotlight, and real native desktop wallpapers.

**[Download v3.3.1 for Apple Silicon Mac](https://github.com/superlowburn/take-it-easy/releases/latest)** · **macOS 15+ (Apple Silicon)** · **MIT License**

![Menu Bar Control Center](assets/screenshots/menubar-control-center.png)

---

## Three Ways to Switch

### 1. Menu Bar Control Center
Click the eye icon in your menu bar to slide **Productive ↔ Relaxed** live or jump straight into any environment in one click. Right-click for instant power actions and updates.

### 2. Floating Quick-Switcher HUD (`⌃⇧⌘Space`)
Summon a floating Liquid Glass switcher over any app. Navigate with `←`/`→` or `1–6`, blend live with `[`/`]`, press `↩` to apply, or `0`/`⌫` to return to Usual.

![Floating Quick-Switcher HUD](assets/screenshots/quick-switcher-hud.png)

### 3. Environment Studio
Opens directly to **Productive ↔ Relaxed** with a live miniature MacBook preview that mirrors every change in real time.

![Environment Studio — Productive ↔ Relaxed](assets/screenshots/studio-blend.png)

Each environment editor follows Apple Human Interface Guidelines — tab-free, calm, and grouped around four everyday choices (**Look**, **Desktop Image**, **Comfort & Focus**, **Shortcut**), with deeper hardware & app controls tucked under **Fine-Tune & Hardware ›**.

![Environment Studio — Evening Mode](assets/screenshots/studio-evening.png)

---

## Six Opinionated Built-In Vibes

| Mode | Color Grade & Light | Bundled Studio Wallpaper | Focus, Chrome & System |
| :--- | :--- | :--- | :--- |
| **Take it easy** | *Candlelight* (`3900K`, `55%` bright, `10%` dim, `20%` vignette) | Solstice Silk | Larger text, Amber accent, soft `28%` Bokeh Spotlight, `25%` keyboard light |
| **Deep Work** | *Nordic* (`6500K`, `108%` contrast, `78%` bright, True Tone Off) | Glacier Monolith | Full workspace, Blue accent, `48%` Bokeh Spotlight, Auto-Hide Dock (small), Hide Desktop Icons |
| **Reading** | *Warm Paper* (`3300K`, `90%` low-glare contrast, `22%` white softness) | Linen Sun | Larger text, Gold accent, Reduce Motion, `38%` Bokeh Spotlight, Browser Zoom `120%`, Auto-Hide Dock & Icons |
| **Evening** | *Velvet Dusk* (`2650K`, Dark Mode, `35%` bright, `18%` dim, `34%` vignette) | Velvet Horizon | Larger text, Purple accent, Reduce Motion, `42%` Bokeh Spotlight, Auto-Hide Dock & Menu Bar, `12%` keyboard light |
| **Paper & Ink** | *E-Ink* (Hardware Monochrome, Light Mode, `114%` crisp contrast) | Architectural Stone | Largest text, Graphite accent, `1.5×` pointer, Reduce Motion, Increase Contrast, `0%` keyboard light |
| **Darkroom** | *Darkroom Red* (Zero-blue night-vision red shift, Dark Mode, `22%` bright) | Ember Void | Red accent, Reduce Motion, `52%` Bokeh Spotlight, Auto-Hide Dock, Menu Bar & Icons, `8%` keyboard light, Editor `+2pt` |

### Take it easy — *Candlelight & Solstice Silk*
![Take it easy vibe](assets/screenshots/vibe-take-it-easy.png)

### Deep Work — *Nordic & Glacier Monolith*
![Deep Work vibe](assets/screenshots/vibe-deep-work.png)

### Reading — *Warm Paper & Linen Sun*
![Reading vibe](assets/screenshots/vibe-reading.png)

### Evening — *Velvet Dusk & Velvet Horizon*
![Evening vibe](assets/screenshots/vibe-evening.png)

### Paper & Ink — *Hardware E-Ink & Architectural Stone*
![Paper & Ink vibe](assets/screenshots/vibe-paper-and-ink.png)

### Darkroom — *Zero-Blue Red Shift & Ember Void*
![Darkroom vibe](assets/screenshots/vibe-darkroom.png)

---

## What It Controls & Safely Restores

- **Display & Color Science** — 256-entry hardware RGB gamma LUTs (`CGSetDisplayTransferByTable`) preserving pure ink-black floors, 7 cinema color grades, Kelvin color temperature (`1900K–9000K`), contrast curve, white-point softness, black-preserving extra dim, hardware E-Ink grayscale (`CGDisplayForceToGray`), built-in display scaling, smooth 60fps brightness fades, radial edge vignette, True Tone, keyboard backlight, external display support, and native macOS desktop wallpapers.
- **Focus & System Chrome** — Frosted Bokeh Adaptive Window Spotlight (`NSVisualEffectView` ordered directly behind your active window), native Auto-Hide Dock, Dock Icon Size, Auto-Hide Menu Bar, Hide Desktop Icons, macOS System Accent Color, Light/Dark appearance (respecting Auto), pointer scale, and accessibility controls (reduce motion, reduce transparency, increase contrast).
- **Apps, Shortcuts & Schedule** — Reversible Browser Zoom (Chrome, Safari, Arc), non-destructive Editor Font Boost (VS Code, Cursor), custom global Hotkey Recorder, opt-in Apple Shortcuts Focus pairs, and a 24-hour Solar Schedule with sunrise/sunset estimation and sleep catch-up.

Every system mutation is recorded transactionally before being applied. Manual changes made outside Take It Easy are respected, and **Back to Usual**, quitting, or relaunching after an unexpected exit restores your exact original Mac settings and wallpaper.

---

## Build, Install & Test

Requires macOS 15+ on Apple Silicon.

### From Release Zip
1. Download `Take-It-Easy-v3.3-macOS-arm64.zip` from [Releases](https://github.com/superlowburn/take-it-easy/releases/latest), unzip, and drag **Take It Easy.app** into `/Applications`.
2. Because this free open-source build is ad-hoc signed, macOS 15+ Gatekeeper will block the first launch — either open **System Settings → Privacy & Security → Open Anyway**, or run:
   ```bash
   xattr -cr "/Applications/Take It Easy.app"
   ```

### From Source (Xcode Command Line Tools)
```bash
make install   # Builds (macOS 15+ target), signs, and installs to /Applications/Take It Easy.app
make run       # Installs and launches /Applications/Take It Easy.app
make test      # Runs the headless verification suite (zero focus steal)
```

Click **Update** in the Menu Bar popover or Studio sidebar anytime to check GitHub Releases (or rebuild from your local clone).
