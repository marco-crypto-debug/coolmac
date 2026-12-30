# CoolMac Apple-Style Web Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild CoolMac's static marketing site (`web/index.html`, `web/styles.css`, `web/app.js`) strictly following the Apple Web Design System spec and documenting all 8 current v1.6.6 modules for local preview.

**Architecture:** Zero-build vanilla HTML5, CSS3 custom properties (design tokens), and ES6 vanilla JavaScript served directly from `web/`. Preserves `web/version.json`, `web/_headers`, `web/CoolMac.dmg`, `web/MacFanController.dmg`, and `web/assets/app-icon.png` untouched.

**Tech Stack:** HTML5, CSS3 (SF Pro Display / SF Pro Text + Inter fallback, custom properties, CSS Grid/Flexbox, backdrop-filter), Vanilla JS (bilingual `zh-Hant` / `en` i18n, interactive fan curve simulator, `version.json` hydration, mobile drawer, sticky bar).

**Spec:** `docs/superpowers/specs/2026-12-29-coolmac-apple-web-design.md`

## Global Constraints
- Zero decorative CSS gradients anywhere in `web/styles.css`.
- Zero `font-weight: 500` anywhere (strictly 300 / 400 / 600 / 700).
- Single accent color: `#0066cc` (light interactive), `#2997ff` (dark-tile links), `#0071e3` (focus ring).
- Single drop-shadow (`rgba(0, 0, 0, 0.22) 3px 5px 30px 0`) applied ONLY to product visuals — never on cards, buttons, or text.
- Body text strictly `17px / 400 / 1.47 / -0.374px`; hero display `56px / 600 / 1.07 / -0.28px`; tile headline `40px / 600 / 1.10 / 0`; footer links `17px / 400 / 2.41`.
- Button active micro-interaction: `transform: scale(0.95)` on all buttons.
- Do NOT mention removed HiDPI / virtual display features; accurately reflect v1.6.6 codebase.
- Do NOT modify `web/version.json`, `web/_headers`, or `.dmg` files; do NOT push or deploy to Cloudflare Pages.

## Review Focus
- Missing or offline `version.json` fetch: fallback cleanly to `v1.6.6` and `CoolMac.dmg` without breaking CTA labels or throwing uncaught errors.
- Bilingual toggle (`zh-Hant` ↔ `en`): every `data-i18n` key must exist in both dictionaries and update `<html lang>` and `aria-pressed` states.
- Mobile viewports (`<= 833px`, `<= 640px`, `<= 419px`): `global-nav` collapses cleanly to hamburger, `sub-nav-frosted` hides inline links while retaining category title + primary pill CTA, and no horizontal overflow occurs.
- Interactive Fan Curve & Preset Simulator: switching Silent / Balanced / Performance / Auto and dragging temperature/RPM slider updates visual curve and telemetry live without NaN or out-of-bounds values.
- Reduced motion & keyboard accessibility: `focus-visible` shows `2px solid #0071e3`, skip-link works, and all interactive controls meet 44×44px touch targets.

---

### Task 1: Build Design-Token Stylesheet (`web/styles.css`)

**Files:**
- Modify: `web/styles.css`

**Interfaces:**
- Produces: CSS custom properties (`--color-primary`, `--color-primary-focus`, `--color-primary-on-dark`, `--color-canvas`, `--color-canvas-parchment`, `--color-surface-pearl`, `--color-surface-tile-1/2/3`, `--color-surface-black`, `--color-ink`, `--color-ink-muted-80/48`, `--color-hairline`, `--shadow-product`), component classes (`global-nav`, `sub-nav-frosted`, `tile--light`, `tile--parchment`, `tile--dark-1`, `tile--dark-2`, `tile--dark-3`, `btn-primary`, `btn-secondary-pill`, `btn-dark-utility`, `btn-pearl-capsule`, `btn-icon-circular`, `utility-card`, `option-chip`, `floating-sticky-bar`, `site-footer`), and responsive rules (`1440 / 1068 / 833 / 734 / 640 / 419px`).

- [ ] **Step 1: Write `web/styles.css` with exact Apple Web Design System tokens, component classes, product-visual styles, and responsive breakpoints**
- [ ] **Step 2: Verify zero gradients, zero `font-weight: 500`, and single product shadow via grep check**

### Task 2: Build Semantic Bilingual HTML (`web/index.html`)

**Files:**
- Modify: `web/index.html`

**Interfaces:**
- Consumes: `web/styles.css`, `web/assets/app-icon.png`, `web/CoolMac.dmg`, `web/app.js`
- Produces: Complete 9-section alternating tile structure (`global-nav`, `sub-nav-frosted`, Hero Light Tile, AppleSMC Dark Tile 1 with interactive simulator, Power & Battery Parchment Tile, Display & XDR Dark Tile 2, Cinema Sound & Spatial Light Tile, Trackpad Edges Dark Tile 1, Music Player + Keep Awake 2-column Parchment Tiles, Utility Card Grids for Architecture/Specs/Setup/FAQ, Parchment Footer, and `floating-sticky-bar`).

- [ ] **Step 1: Write `web/index.html` with full Traditional Chinese default copy and `data-i18n` hooks on every translatable string**
- [ ] **Step 2: Verify valid HTML structure and zero references to removed HiDPI features**

### Task 3: Build Interactive Logic & Bilingual Engine (`web/app.js`)

**Files:**
- Modify: `web/app.js`

**Interfaces:**
- Consumes: DOM hooks in `web/index.html` (`[data-i18n]`, `[data-lang]`, `#simPresetGroup`, `#simTempRange`, `#simCurveSvg`, `#musicSurfaceTabs`, `#mobileNavToggle`, `#floatingStickyBar`, `[data-version-label]`, `[data-sha-label]`) and `./version.json`.
- Produces: Bilingual `zh-Hant` / `en` switcher with `localStorage` persistence, live `version.json` hydration with safe fallback, interactive 4-point AppleSMC fan curve & preset simulator, Liquid Glass Music Player 5-surface switcher preview, FAQ accordion, mobile drawer, and scroll-triggered `floating-sticky-bar`.

- [ ] **Step 1: Write `web/app.js`**
- [ ] **Step 2: Run Node syntax check (`node --check web/app.js`) and automated verification script checking all `data-i18n` keys, CSS constraints, and HTTP 200 serving on localhost**
