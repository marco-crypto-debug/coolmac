# CoolMac Apple-Style Web Redesign — Design Spec

**Date:** 2026-12-29
**Status:** Approved
**Scope:** Local rebuild of `web/index.html`, `web/styles.css`, and `web/app.js` (no Cloudflare deploy yet)

## Intent & Goals
- Rebuild CoolMac's marketing and feature showcase website from scratch in vanilla HTML, CSS, and JS strictly adhering to the provided Apple Web Design System specification.
- Comprehensively document all 8 core CoolMac v1.6.6 modules grounded in the live Swift codebase.
- Preserve zero-bundler static architecture and existing distribution files (`web/version.json`, `web/_headers`, `web/CoolMac.dmg`, `web/MacFanController.dmg`, `web/assets/app-icon.png`) so `./pack.sh` continues to work seamlessly later.

## Non-Goals & Constraints
- Do NOT push to GitHub or deploy to Cloudflare Pages (`./pack.sh` is deferred until user previews and approves).
- Do NOT edit `web/version.json`, `web/_headers`, or `.dmg` binaries.
- Zero decorative gradients, zero card/button/text drop-shadows (single product shadow `rgba(0, 0, 0, 0.22) 3px 5px 30px 0` reserved for product visuals only), zero `font-weight: 500`, single accent `#0066cc` (light) / `#2997ff` (dark links) / `#0071e3` (focus ring).

## Approaches Considered
1. **Direct rebuild in `web/` (Selected)**: Replace `web/index.html`, `web/styles.css`, `web/app.js` in-place while leaving `version.json`, `_headers`, `assets/`, and `.dmg` untouched. Enables immediate `python3 -m http.server` preview and direct `./pack.sh` publishing later.
2. **Separate `web-new/` directory**: Zero-risk side-by-side preview, but requires copying/merging back into `web/` later and duplicates DMG/version paths.

## Approved Design
- **Navigation**: 44px `#000000` `global-nav` + 52px frosted-glass `sub-nav-frosted` (`rgba(245, 245, 247, 0.8)` + `backdrop-filter: saturate(180%) blur(20px)`) with persistent `#0066cc` pill download CTA and dynamic `version.json` hydration.
- **Full-Bleed Alternating Tiles (0px radius, 80px vertical padding)**:
  1. Light Hero (`#ffffff`): 56px SF Pro Display 600 (`-0.28px` tracking), tagline, dual pill CTAs, elevated macOS Menu Bar Trio + 332pt Popover visual.
  2. Dark Tile 1 (`#272729`): AppleSMC Fan Curves & Thermal Control (4-point curve, 2,000 → 0 RPM damping slider, Silent/Balanced/Performance/Auto presets, Plug-In Auto Mode, 64+ sensors, interactive fan/curve preview).
  3. Parchment Tile (`#f5f5f7`): Power & Battery Telemetry (IOKit battery health, USB-C/MagSafe rails, Sankey wattage flow, 2×2 telemetry graphs).
  4. Dark Tile 2 (`#2a2a2c`): Display & XDR Control (native brightness, external DDC/CI, 1600-nit XDR/EDR boost without clipping, Display Mode switcher).
  5. Light Tile (`#ffffff`): Cinema Sound & Headphone Spatial Engine (CoreAudio process tap DSP, ≤0.95 transient ceiling, spatial headphone engine).
  6. Dark Tile 1 (`#272729`): Force Touch Trackpad Edges (`MultitouchSupport` edge gestures, haptic feedback, customizable actions).
  7. Parchment 2-Column Tiles (`#f5f5f7`): Liquid Glass Music Player (Spotify/MediaRemote queue & synced lyrics) + Keep Awake (`AwakeSessionManager` timed/indefinite assertions).
  8. Light Utility Grid (`#ffffff`, 18px radius cards, `1px solid #e0e0e0` hairline): Architecture & Safety (zero LaunchDaemon, on-demand setuid `MacFanHelper`, CLI `--verify`), Hardware & OS Support (Apple Silicon M1–M4, Intel, macOS 14+), Setup Guide, and FAQ.
  9. Parchment Footer (`#f5f5f7`, `2.41` line-height link columns, `12px` fine print) + bottom `floating-sticky-bar` on scroll.
- **Localization & Micro-interactions**: Bilingual Traditional Chinese (default) & English toggle; `transform: scale(0.95)` press state on all buttons; full responsive breakpoints (`1440 / 1068 / 833 / 734 / 640 / 419px`).
