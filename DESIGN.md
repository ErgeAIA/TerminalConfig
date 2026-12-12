---
name: TerminalConfig
description: 终端配置情境仪表盘——离线单文件，状态、配置与速查一页读完
colors:
  atrium-bg: "rgb(12,12,11)"
  panel: "rgb(19,18,17)"
  panel-raised: "rgb(25,25,24)"
  hairline: "rgb(48,47,45)"
  code-well: "rgb(9,9,8)"
  ink: "rgb(219,215,205)"
  ink-dim: "rgb(173,170,162)"
  ink-muted: "rgb(102,105,111)"
  brand-iris: "rgb(193,137,252)"
  accent-rose: "rgb(251,108,160)"
  signal-info: "rgb(0,188,197)"
  link-blue: "rgb(59,156,246)"
  status-ok: "rgb(17,188,109)"
  status-warn: "rgb(230,152,37)"
  status-danger: "rgb(233,110,80)"
  highlight-lime: "rgb(183,184,64)"
typography:
  display:
    fontFamily: "JetBrainsMono NF, CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, Microsoft YaHei, monospace"
    fontSize: "clamp(28px, 4.4vw, 44px)"
    fontWeight: 800
    lineHeight: 1.25
    letterSpacing: "-0.5px"
  headline:
    fontFamily: "JetBrainsMono NF, CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, Microsoft YaHei, monospace"
    fontSize: "clamp(20px, 2.6vw, 26px)"
    fontWeight: 800
    lineHeight: 1.25
    letterSpacing: "0.2px"
  title:
    fontFamily: "JetBrainsMono NF, CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, Microsoft YaHei, monospace"
    fontSize: "15px"
    fontWeight: 700
    lineHeight: 1.4
  body:
    fontFamily: "JetBrainsMono NF, CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, Microsoft YaHei, monospace"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.65
  label:
    fontFamily: "JetBrainsMono NF, CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, Microsoft YaHei, monospace"
    fontSize: "11.5px"
    fontWeight: 700
    lineHeight: 1.7
    letterSpacing: "0.4px"
rounded:
  sm: "6px"
  md: "8px"
  lg: "10px"
  xl: "14px"
  pill: "999px"
spacing:
  sm: "8px"
  md: "10px"
  lg: "18px"
  xl: "34px"
components:
  panel:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.ink}"
    rounded: "{rounded.xl}"
    padding: "18px 20px"
  panel-raised:
    backgroundColor: "{colors.panel-raised}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    padding: "12px"
  status-pill-ok:
    backgroundColor: "{colors.status-ok}"
    textColor: "{colors.atrium-bg}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  status-pill-warn:
    backgroundColor: "{colors.status-warn}"
    textColor: "{colors.atrium-bg}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  status-pill-danger:
    backgroundColor: "{colors.status-danger}"
    textColor: "{colors.atrium-bg}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  command-row:
    backgroundColor: "{colors.code-well}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "8px 10px"
  copy-button:
    backgroundColor: "{colors.panel-raised}"
    textColor: "{colors.ink}"
    rounded: "7px"
    padding: "5px 10px"
    height: "32px"
  action-card:
    backgroundColor: "{colors.panel-raised}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    padding: "12px 14px"
---

# Design System: TerminalConfig

## Overview

**Creative North Star: "Terminal Atrium"**

The page behaves like a dark atrium: a narrow beam of brand light marks the way in, then the space opens into stacked levels — verdict first, configuration beneath it, reference chambers after that. Nothing is hidden behind a menu; the whole building is visible at once, but each level has its own light and depth.

The voice is cold, exact, slightly cybernetic. Information density is high, yet the surface stays quiet: ink text carries the reading, brand color appears only where it has a job — the eyebrow, the section index, the active navigation underline, the highlighted word in the title. State colors are even more restrained: green, amber, and red exist only to say whether something is OK, needs attention, or is broken.

Depth comes from tone, not shadow. Panels sit one step above the atrium floor, raised panels one step above that, and a single hairline defines every edge. The only light effects are the focus ring, the glowing eyebrow dot, and the active-tab glow — each tied to interaction or status, never decoration.

**Key Characteristics:**
- Dark tonal atrium: three near-black levels plus one hairline, no ambient shadows.
- Brand iris light as wayfinding; rose, teal, blue, lime used as secondary signals only.
- Pills for state, left-border action cards for work, mono type everywhere.
- Flat by philosophy: elevation is color difference, not blur.

## Colors

A near-black atrium lit by one violet beam, with a full status palette kept on a short leash.

### Primary
- **Brand Iris** (`rgb(193,137,252)`): title highlight, eyebrow text and dot, active section index, navigation active underline, focus-adjacent accents. It is the only color allowed to read as "brand".
- **Accent Rose** (`rgb(251,108,160)`): secondary emphasis, gradient partner of the iris in the top hairline, occasional headline pairing. Never used for status.

### Secondary
- **Signal Teal** (`rgb(0,188,197)`): interactive focus (search focus border), hover on copy buttons, informational emphasis.
- **Link Blue** (`rgb(59,156,246)`): inline hyperlinks only.

### Status
- **Status OK** (`rgb(17,188,109)`): healthy counts, resolved states, copy-success fill.
- **Status Warn** (`rgb(230,152,37)`): action cards that can be auto-fixed, drift notes, "needs you" pills.
- **Status Danger** (`rgb(233,110,80)`): hard failures, danger action cards, destructive notes.
- **Highlight Lime** (`rgb(183,184,64)`): reserved highlight token in the palette; no active usage in the dashboard yet.

### Neutral
- **Atrium BG** (`rgb(12,12,11)`): page floor.
- **Panel** (`rgb(19,18,17)`): primary sections and cards.
- **Panel Raised** (`rgb(25,25,24)`): secondary cards, buttons, code chrome.
- **Hairline** (`rgb(48,47,45)`): every border, table rule, and divider.
- **Code Well** (`rgb(9,9,8)`): command rows and code surfaces — one step darker than the floor.
- **Ink** (`rgb(219,215,205)`): body text and values.
- **Ink Dim** (`rgb(173,170,162)`): explanatory copy, metadata.
- **Ink Muted** (`rgb(102,105,111)`): decorative large numerals and disabled-feeling labels only; never small body text.

### Named Rules
**The Signal-Only Rule.** OK, warn, and danger may appear only as state: values, pills, left borders, success fills. Using them as decoration is a defect.

**The One Beam Rule.** Brand iris marks navigation and hierarchy, never large fills. A screen with more than a few iris highlights has lost the atrium.

## Typography

**Display / Body / Label Fonts:** JetBrainsMono NF with CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, and Microsoft YaHei as fallbacks. One monospace family for the entire product; character comes from weight, scale, and tracking rather than from a second typeface.

### Hierarchy
- **Display** (800, clamp 28–44px, line-height 1.25, tracking −0.5px): page title only; the highlighted word takes the brand iris.
- **Headline** (800, clamp 20–26px): section titles, paired with the numeric section index.
- **Title** (700, 15px): panel and card headings.
- **Body** (400, 15px, line-height 1.65): reading text; explanations step down to 13.5px in ink dim.
- **Label** (700, 10.5–12.5px, letter-spacing 0.4px): eyebrows, pills, tags, table headers, keyboard hints.

## Layout

A single 1180px column centered on the floor, with 20–24px side padding and section rhythm at 34px top spacing. The hero is a two-column flex (identity left, generation stamp right) that collapses to one column under 1000px. Content uses two-column grids (`config-grid`, `health-grid`, `changes-grid`) that fold to one column at 720px; navigation chips scroll horizontally at narrow widths; tables and the contrast report keep their own horizontal scroll containers rather than breaking the page. Breakpoints: 1000px (hero collapse), 720px (two-column to one), 430px (compact pills and spacing). Spacing rhythm is 8 / 10 / 18 / 34px; cards use 18–20px inner padding, compact rows use 8–12px.

## Elevation & Depth

Flat by philosophy. There are no ambient shadows; depth is expressed as three tonal planes (atrium BG → panel → panel raised) separated by a 1px hairline, plus the code well as a recessed fourth plane. The only box-shadows in the system are functional: a 3px teal ring at 18% opacity around focused inputs, and a brand glow on the eyebrow dot and active brand underline.

**Shadow Vocabulary**
- `0 0 0 3px color-mix(in srgb, var(--info) 18%, transparent)` — focus ring only.
- `0 0 10px color-mix(in srgb, var(--brand) 65%, transparent)` — brand signal glow (eyebrow dot, active tab).

## Shapes

Generous but geometric radii: 6px for inline code and keys, 7–8px for compact buttons and command rows, 9–10px for chips, rows and action cards, 14px for primary panels, and a full pill for every state chip. Action cards carry a 3px left border in warn or danger — the one place where color becomes a shape. Borders are always 1px hairline; no double borders and no clipped corners.

## Components

**Panels** carry the atrium's main rooms: panel background, 14px radius, 18–20px padding, hairline border, headings at 15px/700. Raised panels (12px radius, panel-raised fill) hold secondary readings such as runtime metrics.

**Status pills** are the state vocabulary: full pill radius, 2px 9px padding, 700 weight at 11.5px, filled with OK/warn/danger and using atrium BG as text for contrast. They always carry a word, never color alone.

**Action cards** are the only components with a colored edge: panel-raised fill, 10px radius, 3px left border in warn by default and danger when hard-blocking. Each carries a head row (icon + label + pill), an explanation, an optional command row, and a provenance line.

**Command rows + copy** pair a recessed code well (8px radius, 8px 10px padding, 12.5px mono, wrap-anywhere) with a raised copy button (7px radius, 5px 10px, 32px min height). Hover moves the button border and text to signal teal; success fills it with status OK.

**Navigation** is a horizontal chip rail under the hero: 13px dim links, 2px transparent bottom border, active state in brand iris with a matching underline and soft glow; the rail scrolls horizontally instead of wrapping.

**Search + filter chips** sit at the head of the quick-reference chamber: search field on panel fill with 12px radius and a teal focus ring; filter chips are 9px-radius pills on panel-raised with hairline borders.

**Keys** (`kbd`) are raised 6px chips with a 2px bottom border to read as physical keys; inline `code` uses the code well with a 6px radius.

## Do's and Don'ts

### Do:
- **Do** keep every surface on one of the three tonal planes and separate them with the 1px hairline.
- **Do** use brand iris for wayfinding only (eyebrow, section index, active nav, title highlight).
- **Do** give every status a word inside its pill; color is reinforcement, not the message.
- **Do** keep body text at 15px/1.65 in ink, with explanations at 13.5px in ink dim.
- **Do** use the mono family for everything, differentiating with weight and scale.
- **Do** preserve AA contrast: `-Contrast` must pass before any color token changes.

### Don't:
- **Don't** add ambient or structural shadows; depth is tonal.
- **Don't** use OK/warn/danger as decoration or gradients.
- **Don't** set small body text in ink muted; it is reserved for large decorative numerals.
- **Don't** introduce a second typeface, icon font, or icon package.
- **Don't** soften radii beyond 14px for panels or square off pills.
- **Don't** add external fonts, CDNs, or runtime network requests to the single file.