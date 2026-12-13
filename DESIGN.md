---
name: TerminalConfig
description: 终端配置情境仪表盘——离线单文件，状态、配置与速查一页读完
colors:
  night-bg: "rgb(22,18,14)"
  night-surface: "rgb(32,26,21)"
  night-surface-2: "rgb(44,38,32)"
  night-card: "rgb(36,31,27)"
  night-hairline: "rgb(46,40,35)"
  night-border: "rgb(58,52,45)"
  night-control-line: "rgb(112,105,96)"
  night-text: "rgb(237,228,216)"
  night-text-muted: "rgb(192,183,169)"
  night-text-dim: "rgb(163,157,147)"
  night-accent: "rgb(242,87,15)"
  night-accent-hover: "rgb(194,70,11)"
  night-accent-foreground: "rgb(23,22,20)"
  night-accent-text: "rgb(255,179,128)"
  night-brand: "rgb(242,87,15)"
  night-brand-text: "rgb(255,179,128)"
  night-nav-active-text: "rgb(255,198,160)"
  night-focus: "rgb(217,92,30)"
  night-ok: "rgb(81,145,117)"
  night-warn: "rgb(159,128,59)"
  night-danger: "rgb(207,100,92)"
  night-info: "rgb(116,128,202)"
  night-pill-text: "rgb(23,22,20)"
  dawn-bg: "rgb(250,241,233)"
  dawn-surface: "rgb(251,232,221)"
  dawn-surface-2: "rgb(237,232,222)"
  dawn-card: "rgb(255,255,255)"
  dawn-hairline: "rgb(242,233,224)"
  dawn-border: "rgb(226,221,211)"
  dawn-control-line: "rgb(137,133,127)"
  dawn-text: "rgb(23,22,20)"
  dawn-text-muted: "rgb(85,82,76)"
  dawn-text-dim: "rgb(112,110,105)"
  dawn-accent: "rgb(255,106,43)"
  dawn-accent-hover: "rgb(209,87,35)"
  dawn-accent-foreground: "rgb(23,22,20)"
  dawn-accent-text: "rgb(140,58,18)"
  dawn-brand: "rgb(184,74,20)"
  dawn-brand-text: "rgb(140,58,18)"
  dawn-nav-active-text: "rgb(176,70,16)"
  dawn-focus: "rgb(176,106,63)"
  dawn-ok: "rgb(37,117,82)"
  dawn-warn: "rgb(138,100,16)"
  dawn-danger: "rgb(194,56,46)"
  dawn-info: "rgb(67,83,184)"
  dawn-pill-text: "rgb(250,241,233)"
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
    backgroundColor: "{colors.night-surface}"
    textColor: "{colors.night-text}"
    rounded: "{rounded.xl}"
    padding: "18px 20px"
  panel-raised:
    backgroundColor: "{colors.night-surface-2}"
    textColor: "{colors.night-text}"
    rounded: "{rounded.lg}"
    padding: "12px"
  status-pill-ok:
    backgroundColor: "{colors.night-ok}"
    textColor: "{colors.night-pill-text}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  status-pill-warn:
    backgroundColor: "{colors.night-warn}"
    textColor: "{colors.night-pill-text}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  status-pill-danger:
    backgroundColor: "{colors.night-danger}"
    textColor: "{colors.night-pill-text}"
    rounded: "{rounded.pill}"
    padding: "2px 9px"
    size: "11.5px"
  command-row:
    backgroundColor: "{colors.night-card}"
    textColor: "{colors.night-text}"
    rounded: "{rounded.md}"
    padding: "8px 10px"
  copy-button:
    backgroundColor: "{colors.night-surface-2}"
    textColor: "{colors.night-text}"
    rounded: "7px"
    padding: "5px 10px"
    height: "32px"
  theme-pill:
    backgroundColor: "{colors.night-surface-2}"
    textColor: "{colors.night-text-dim}"
    borderColor: "{colors.night-border}"
    rounded: "{rounded.pill}"
    padding: "4px 12px"
    height: "32px"
  theme-pill-selected:
    backgroundColor: "{colors.night-accent}"
    textColor: "{colors.night-accent-foreground}"
    rounded: "{rounded.pill}"
    padding: "4px 12px"
    height: "32px"
  action-card:
    backgroundColor: "{colors.night-surface-2}"
    textColor: "{colors.night-text}"
    rounded: "{rounded.lg}"
    padding: "12px 14px"
  eyebrow-repo-link:
    textColor: "{colors.night-brand-text}"
    size: "12.5px"
    icon: "14px inline SVG"
  snapshot-bar:
    backgroundColor: "{colors.night-surface}"
    borderColor: "{colors.night-border}"
    textColor: "{colors.night-brand-text}"
    size: "13px"
---

# Design System: TerminalConfig

## Overview

**Creative North Star: "Terminal Atrium"**

The page behaves like a warm-lit atrium: a narrow beam of ember light marks the way in, then the space opens into stacked levels — verdict first, configuration beneath it, reference chambers after that. Nothing is hidden behind a menu; the whole building is visible at once, but each level has its own light and depth. The same building has two lighting states: **夜灯** (night lamp, default dark) and **晨光** (morning light).

The voice is exact, warm, slightly cybernetic. Information density is high, yet the surface stays quiet: text carries the reading, accent color appears only where it has a job — the eyebrow, the section index, the active navigation underline, the highlighted word in the title. State colors are even more restrained: green, amber, and red exist only to say whether something is OK, needs attention, or is broken.

Depth comes from tone, not shadow. Panels sit one step above the atrium floor, raised panels one step above that, and a single hairline defines every edge. The only light effects are the focus ring, the glowing eyebrow dot, and the active-tab glow — each tied to interaction or status, never decoration.

**Theme source.** Page chrome comes from ThemeVault `erge` — 夜灯 (`themes/erge/dark`) and 晨光 (`themes/erge/light`) — with a local snapshot in `tools/preview/erge-theme.json`. The terminal side still uses `PowerShell/Modules/TerminalConfig.Palette`; the page does not read or override it (Owner decision, 2026-12-12).

**Key Characteristics:**
- Two complete themes: 夜灯 (default dark) and 晨光 (light), switched in-page with no reload; first visit is always 夜灯.
- Warm tonal planes: three surface levels plus a hairline, no ambient shadows.
- Ember accent as wayfinding; status colors kept on a short leash.
- Pills for state, left-border action cards for work, mono type everywhere.
- Flat by philosophy: elevation is color difference, not blur.

## Colors

A warm night-lamp atrium by default, with a paper-light morning variant; both share one semantic token set and one ember brand.

### Primary
- **Brand, large tier** (`--brand`: 夜灯 `rgb(242,87,15)` / 晨光 `rgb(184,74,20)`): the title highlight, the eyebrow dot, the top gradient and the active navigation underline — anything ≥24px, bold ≥18.66px, or non-text decoration, measured against a 3:1 threshold. 晨光 uses `accent-deep` because the raw `#FF6A2B` is only 2.56:1 on paper and cannot clear that threshold; 夜灯 uses the raw accent.
- **Brand, small tier** (`--brand-text`: 夜灯 `rgb(255,179,128)` / 晨光 `rgb(140,58,18)`): the readable brand tone for small text and links — eyebrow text, subheads, group headings, tags, dates, list markers, detail arrows. Measured against 4.5:1. 晨光 cannot use the raw `#FF6A2B` for small text either (2.41:1 on paper); it uses the theme's `accent-secondary` instead.
- **Nav Active Text** (`--nav-active-text`: 夜灯 `rgb(255,198,160)` / 晨光 `rgb(176,70,16)`): the active navigation tab label, one step lighter on the night lamp and one step more vivid on the morning paper than `--brand-text`; the 2px active underline still uses `--brand`. The sticky nav can float over any surface, so the 13px label is measured against all four surfaces at 4.5:1.
- **Accent Ember** (夜灯 `rgb(242,87,15)` / 晨光 `rgb(255,106,43)`): brand fill — the active theme button, the current-theme pill — and the gradient partner on the top rule.
- **Accent Hover** (夜灯 `rgb(194,70,11)` / 晨光 `rgb(209,87,35)`): gradient partner and hover fill.
- **Accent Foreground** (`rgb(23,22,20)`): text on accent fills; also the night pill text.
- **Accent Text** (夜灯 `rgb(255,179,128)` / 晨光 `rgb(140,58,18)`): the same readable accent as the small brand tier; kept as a token name for links and hover text.

### Secondary
- **Info** (夜灯 `rgb(116,128,202)` / 晨光 `rgb(67,83,184)`): informational state, active filter fill, hover tint. Night uses the theme's `info-on-dark` derivation.
- **Focus** (夜灯 `rgb(217,92,30)` / 晨光 `rgb(176,106,63)`): focus ring, search focus border, hover borders. Non-text, ≥3:1 on both themes.

### Status
- **Status OK** (夜灯 `rgb(81,145,117)` / 晨光 `rgb(37,117,82)`): healthy counts, resolved states, copy-success fill.
- **Status Warn** (夜灯 `rgb(159,128,59)` / 晨光 `rgb(138,100,16)`): action cards that can be auto-fixed, drift notes, "needs you" pills.
- **Status Danger** (夜灯 `rgb(207,100,92)` / 晨光 `rgb(194,56,46)`): hard failures, danger action cards, destructive notes.
- Night values are derived with the theme's `*-on-dark` rule (base color mixed with white: ok 80%, warn 82%, danger 78%, info 74%); dawn uses the theme's base values. Filled pills use **Pill Text** (夜灯 `rgb(23,22,20)` / 晨光 `rgb(250,241,233)`), never a fixed green/red text on paper — this is the ThemeVault-recorded 1.4:1 badge failure that must not return.

### Neutral
- **BG** (夜灯 `rgb(22,18,14)` / 晨光 `rgb(250,241,233)`): page floor.
- **Surface** (夜灯 `rgb(32,26,21)` / 晨光 `rgb(251,232,221)`): primary panels.
- **Surface 2** (夜灯 `rgb(44,38,32)` / 晨光 `rgb(237,232,222)`): raised rows, cards, buttons.
- **Card** (夜灯 `rgb(36,31,27)` / 晨光 `rgb(255,255,255)`): command rows and code wells.
- **Hairline** (夜灯 `rgb(46,40,35)` / 晨光 `rgb(242,233,224)`): faint dividers.
- **Border** (夜灯 `rgb(58,52,45)` / 晨光 `rgb(226,221,211)`): every structural border.
- **Control Border** (夜灯 `rgb(112,105,96)` / 晨光 `rgb(137,133,127)`): the stronger neutral boundary reserved for form controls whose edge must stay visible without hover (the search field). Derived at generation time by mixing text into border until it clears 3:1 against both `bg` and `bg-surface`; structural borders keep `--border`.
- **Text** (夜灯 `rgb(237,228,216)` / 晨光 `rgb(23,22,20)`): body text and values.
- **Text Muted** (夜灯 `rgb(192,183,169)` / 晨光 `rgb(85,82,76)`): explanatory copy, metadata, small labels.
- **Text Dim** (夜灯 `rgb(163,157,147)` / 晨光 `rgb(112,110,105)`): decorative large numerals and unknown-state borders only; never small body text.

### Token Table

| Token | 夜灯 (default) | 晨光 | Use |
| --- | --- | --- | --- |
| `bg` | `#16120E` | `#FAF1E9` | page floor |
| `bg-surface` | `#201A15` | `#FBE8DD` | panels |
| `bg-surface-2` | `#2C2620` | `#EDE8DE` | raised rows |
| `card` | `#241F1B` | `#FFFFFF` | code wells |
| `text` | `#EDE4D8` | `#171614` | body |
| `text-muted` | `#C0B7A9` | `#55524C` | small copy |
| `text-dim` | `#A39D93` | `#706E69` | large/decorative |
| `border` | `#3A342D` | `#E2DDD3` | structural border |
| `control-line` | `#706960` | `#89857F` | form-control boundary — 3:1 |
| `hairline` | `#2E2823` | `#F2E9E0` | faint divider |
| `accent` | `#F2570F` | `#FF6A2B` | brand fill |
| `accent-hover` | `#C2460B` | `#D15723` | hover fill |
| `accent-foreground` | `#171614` | `#171614` | text on accent |
| `accent-text` | `#FFB380` | `#8C3A12` | accent small text/links |
| `brand` | `#F2570F` | `#B84A14` | brand, large tier (≥24px, bold ≥18.66px, decoration) — 3:1 |
| `brand-text` | `#FFB380` | `#8C3A12` | brand, small tier — 4.5:1 |
| `nav-active-text` | `#FFC6A0` | `#B04610` | active nav tab label (13px) — 4.5:1 |
| `focus` | `#D95C1E` | `#B06A3F` | focus ring |
| `ok` | `#519175` | `#257552` | success |
| `warn` | `#9F803B` | `#8A6410` | warning |
| `danger` | `#CF645C` | `#C2382E` | danger |
| `info` | `#7480CA` | `#4353B8` | information |
| `pill-text` | `#171614` | `#FAF1E9` | text on filled status pills |

### Named Rules
**The Signal-Only Rule.** OK, warn, and danger may appear only as state: values, pills, left borders, success fills. Using them as decoration is a defect.

**The Two-Tier Brand Rule.** Brand color has two tiers and the size of the element picks the tier: large text and decoration use `--brand` (≥24px, bold ≥18.66px, borders, glyphs — 3:1), small text uses `--brand-text` (4.5:1). A single "brand" color for both tiers is the defect this rule exists to prevent.

**The One Beam Rule.** Accent ember marks navigation and hierarchy, never large fills. A screen with more than a few ember highlights has lost the atrium.

**The Theme Pair Rule.** Every color change must pass `-Contrast` in both 夜灯 and 晨光. Night status colors use the theme's `*-on-dark` derivation; dawn status colors use the theme's base values. A token that only works in one theme is not done.

## Typography

**Display / Body / Label Fonts:** JetBrainsMono NF with CaskaydiaCove NF, FiraCode NF, Cascadia Code, Consolas, and Microsoft YaHei as fallbacks. One monospace family for the entire product; character comes from weight, scale, and tracking rather than from a second typeface.

### Hierarchy
- **Display** (800, clamp 28–44px, line-height 1.25, tracking −0.5px): page title only; the highlighted word takes the large-tier brand color (`--brand`).
- **Headline** (800, clamp 20–26px): section titles, paired with the numeric section index.
- **Title** (700, 15px): panel and card headings.
- **Body** (400, 15px, line-height 1.65): reading text; explanations step down to 13.5px in text muted.
- **Label** (700, 10.5–12.5px, letter-spacing 0.4px): eyebrows, pills, tags, table headers, keyboard hints.

## Layout

A single 1180px column centered on the floor, with 20–24px side padding and section rhythm at 34px top spacing. The hero is a two-column flex (identity left, generation stamp right) that collapses to one column under 1000px; the right rail carries the generation stamp. Between the hero and the sticky navigation sits the snapshot status band: a content-width (1180px) shallow surface bounded top and bottom by 1px hairlines that stop at the content column edges, inner content aligned to the same 1180px column; its bottom hairline is the single separator shared with the navigation (the nav no longer draws its own full-width top border). The band is a single-column stack at every width: the snapshot attribution is one inline line (flag + explanation, allowed to wrap on narrow screens) above a full-content-width terminal panel for first use. At 1024px and up the panel spans the full 1180px content column, so all three commands and their comments display unclipped; at 720px and below the band keeps one column with 16px side padding, the terminal's command column wraps, comments move under their command, and copy buttons reach 44px. The identity column's eyebrow is the page's single meta line: brand dot, the Bilibili link, `TERMINALCONFIG`, then one repo link that carries the GitHub mark, the version, and the Star invite — all separated by `·`. The hero's last row carries only the theme switch, left flow. Content uses two-column grids only where both sides carry comparable weight: `config-grid` pairs the group and link tables at 50/50 and folds to one column at 1000px, while `status-grid` (verdict above actions) and `changes-grid` (latest-commit card above the changelog) are single-column stacks at every width. Every grid uses `align-items: start` so cards end with their content instead of stretching to a taller neighbour. Navigation chips scroll horizontally at narrow widths; at 430px and below a right-edge fade plus a 44px arrow button makes the hidden chapters reachable without adding a second nav row (the arrow disappears at the end of the rail), and the nav content padding matches the content column (24px desktop, 16px mobile). Tables and the contrast report keep their own horizontal scroll containers rather than breaking the page; the quick-reference and group lists drop their `max-height` at 720px so the page has one scroll axis on touch screens, while desktop keeps the window and a sticky `226 条 · 滚动查看` count above the rows. Breakpoints: 1000px (hero and config-grid collapse), 720px (one-column layout, generation stamp folded into `<details>` while the first-use terminal panel stays visible, 44px touch targets), 430px (compact pills, 44px eyebrow links, nav fade arrow). Spacing rhythm is 8 / 10 / 18 / 34px; cards use 18–20px inner padding, compact rows use 8–12px. At 720px and below, the mobile-only density trims the hero, section and verdict spacing; at 390×844 the first screen is filled by the source band and its first-use terminal panel, and the verdict follows immediately below. The first-use panel, not the verdict, carries the first-screen primary action on mobile: its Bootstrap copy button is reachable without scrolling.

**Prose measure.** The hero lede is one sentence and must stay on one line from 1024px up: its `max-width` is `min(100%, 66em)` (≈66 CJK characters, the comfortable reading measure) and it carries `text-wrap: pretty` so a short last line is never left behind. Section intros, notes and footer lines carry `text-wrap: pretty` as well; a last line of one or two characters is a defect, not a style.

## Elevation & Depth

Flat by philosophy. There are no ambient shadows; depth is expressed as three tonal planes (BG → surface → surface 2) separated by a 1px hairline, plus the card/code well as a distinct fourth plane. The only box-shadows in the system are functional: a 3px focus ring at 18% opacity around focused inputs. Keyboard focus is a 2px `--focus` outline with a positive offset on ordinary controls; tool/appendix summaries, quick-reference rows and nav chips use an inset −4px offset because their overflow or sticky containers would clip an outer ring.

**Shadow Vocabulary**
- `0 0 0 3px color-mix(in srgb, var(--focus) 18%, transparent)` — focus ring only.
- `0 0 10px color-mix(in srgb, var(--accent-text) 65%, transparent)` — accent signal glow (eyebrow dot, active tab).

## Shapes

Generous but geometric radii: 6px for inline code and keys, 7–8px for compact buttons and command rows, 9–10px for chips, rows and action cards, 14px for primary panels, and a full pill for every state chip. Action cards carry a 3px left border in warn or danger — the one place where color becomes a shape. Borders are always 1px hairline; no double borders and no clipped corners.

## Components

**Panels** carry the atrium's main rooms: surface background, 14px radius, 18–20px padding, hairline border, headings at 15px/700. Raised panels (12px radius, surface-2 fill) hold secondary readings such as runtime metrics.

**Status pills** are the state vocabulary: full pill radius, 2px 9px padding, 700 weight at 11.5px, filled with OK/warn/danger/info and using `pill-text` as text for contrast. They always carry a word, never color alone. Availability is not a state: 必装/可选 use the neutral outline pill (`--panel2` fill, `--line` border, `--dim` text), green is reserved for 已装, and amber only for actionable states (未装/需升级/配置漂移).

**Action cards** are the only components with a colored edge: surface-2 fill, 10px radius, 3px left border in warn by default and danger when hard-blocking. Each carries a head row (label + pill + name), a 为什么 line sourced from `deps.json` `why[0]`/`summary` with the EnvCheck `item.Detail` cause folded into the same paragraph (never a repeated command), a command row, and — when the action maps to a tool — a 查看工具说明 link. Provenance is stated once at the bottom of the panel (`来源：Invoke-EnvCheck.ps1 -Json → plan.Actions`), not per card. Manual cards always expose an executable entry (a rerun-check command) instead of an empty command block, and their "no automatic command" note is folded into the cause line. Above the cards sits the **一键引导** guide card (`powershell -NoProfile -File tools\Bootstrap.ps1` → `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`), followed by 复制全部命令; the individual cards live in a collapsed `逐项处理` details, and the Windows Terminal Configure card is omitted because Bootstrap covers it. The panel ends with a footer carrying 重新体检 (`powershell ... Invoke-EnvCheck.ps1`) and 重新生成 (`pwsh ... New-ConfigPreview.ps1`), the `cd <你的克隆目录>` prerequisite and the pwsh fallback. The prerequisite never renders the generator's real clone path and has no copy button. When winget is missing on Windows, a prerequisite block above the guide states the App Installer requirement and links to the Microsoft Store web page (`apps.microsoft.com`, not an `ms-windows-store:` deep link); it is absent when winget exists, on non-Windows and on exit 3. When EnvCheck is unavailable or exits 3, the whole panel is replaced by a failure panel — error, cause, rerun commands (`powershell` and `pwsh`) and a regenerate command — never an all-clear.

**Verdict next step** is a mobile-only row at the end of the verdict card, after the health exit code: a 下一步 kicker, one accent-filled primary link (查看需要你处理 N 项 / 按页首三步在本机检测并生成 / 查看重跑体检命令 depending on state) and an optional secondary text link back to the first-use bar. It is `display:none` above 720px, so the desktop verdict layout is unchanged; on mobile it gives the verdict an explicit action after the numbers instead of leaving the reader at the exit code.

**Command rows + copy** pair a recessed card/code well (8px radius, 8px 10px padding, 12.5px mono, wrap-anywhere) with a raised copy button (7px radius, 5px 10px, 32px min height). Every copy button carries an `aria-label="复制命令：<command>"` (the theme command updates both `data-copy` and its label when previewing), so no two controls share the bare accessible name 复制. Hover moves the button border to focus and text to accent text; success fills it with status OK and pill text. Quick-reference rows are compound buttons (tag/title/meta/copy); copying flashes only the row's `.qcopy` fragment and never rewrites the row's text content.

**Navigation** is a horizontal chip rail under the hero: 13px muted links, 2px transparent bottom border, active state text in the small-tier brand color with a matching 2px underline in the large-tier brand color and a soft glow; the rail scrolls horizontally instead of wrapping. The active link also carries `aria-current="location"` and the attribute is removed from every other link on each observer update. Below 430px a right-edge fade and a 44px arrow button scroll the rail by most of its width; the button is hidden once the rail reaches its end, so 05/06 stay reachable without a second row.

**Search + filter chips** sit at the head of the quick-reference chamber: search field on surface fill with 12px radius, a `--control-line` boundary (≥3:1 against the page floor and panel fill even before focus) and a focus ring; filter chips are 9px-radius pills on surface-2 with hairline borders. The selected filter uses the accent fill and `--accent-foreground` text, matching the current theme pill; `--info` is reserved for semantic information states, not selection. Quick-row hover tints surface-2 with 8% accent. Copy buttons, theme buttons, theme pills, filters and quick rows dip 1px on `:active`; tool and appendix summaries tint their background by 4% text on hover, all with a 150ms transition that `prefers-reduced-motion` removes.

**Tool blocks** are native `<details>` rows, collapsed by default: the summary carries the tool name as an `h3`, a neutral 必装/可选 outline pill, and a state pill; the body carries a one-line summary, a 用途 list, 命令 rows, and one 安装 command. Every command reuses the same copy button and failure message as the rest of the page. State comes from the health detail — the block never re-detects. The healthy-required `<details>` states its own folded state in the summary; the `（已折叠）/（已展开）` pair swaps on `open` so an expanded list never claims to be folded.

**Generation stamp** is the hero's right rail: a bordered `dl` of generation time, HEAD, data status, page themes and contrast. Below 720px it becomes a single `<details>` summary line (`生成 HH:mm · HEAD <sha>`, ~44px) with the full `dl` still expandable; the summary keeps a 44px touch target and an inset focus ring.

**Theme panel** states three facts up front — engine, current theme, and its real file path (`PowerShell/themes/<id>.omp.json`) — then renders one pill per file in that directory. Clicking a pill is preview-only: it swaps the prompt preview, rewrites the file-path label and the copyable `erge profile theme <id>` command, and reveals a `预览：<id>` state with a `返回当前` button. The `当前主题` label is data-derived and never changes on click; `返回当前` restores the file path, command, and current prompt. Theme commands reuse the page's copy interaction. The pill list is the filesystem truth, never a hardcoded array.

**Snapshot attribution + first use** is the content-width status band between the hero and the sticky navigation: a `--bg-surface` strip bounded top and bottom by 1px `--line` hairlines that stop at the content column edges, whose inner content aligns to the 1180px column; the bottom hairline is the single separator shared with the navigation. The attribution is one inline line inside the content column: the 13px bold `--brand-text` flag `生成时快照 · 数据来自生成者机器` and the 12.5px `--text-muted` explanation `这份数据在生成时采集，不检测打开者的终端；若你不是生成者，请以本机为准并重新生成。`, wrapping only when the column cannot hold both. Below it sits a full-content-width terminal panel on the `--code` plane with a `--line` border and 12px radius: the header reads `首次使用 · 三步走` with a `先 cd 到克隆目录再执行` hint and a `复制全部` button on the right. A `cd <你的克隆目录>` placeholder row follows, with the note `把 <你的克隆目录> 换成你 clone 的位置（仓库根目录）` and no copy button. Three step blocks then run in fixed order — 只读检测 `pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1` (comment `# 1 · 只读检测；5.1 用 powershell`), 安装/修复 `powershell -NoProfile -File tools\Bootstrap.ps1` (comment `# 2 · 安装/修复；无 pwsh 也可用`), and 生成本页/验收 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1` (comment `# 3 · 生成本页/验收`). Each step is one `$` line plus one 12px `--text-muted` 预期 result line directly beneath the command. The prompt uses `--brand-text` and the trailing comments use `--dim`; each line has its own `复制` button with `aria-label="复制命令：<command>"`. `复制全部` copies the three actual commands in order, newline-separated, without the placeholder or comments. At 720px and below each line becomes a small grid — prompt, command and copy on the first row, the comment beneath the command — result lines align to 12px, copy buttons are 44px, and code wraps anywhere so 390px has no horizontal overflow. The panel is never folded, so both 1440 and 390 first screens contain the read-only check and the Bootstrap command. The page footer repeats the generation time and adds `本页生成于 <sha>；仓库可能已更新，重新生成以同步。`, so the page never claims to be current with the repository.

**Share mode** (`-Share`) redacts generator identity at the data layer before rendering: the repository's absolute path becomes `<repo>`, the user profile `C:\Users\<user>`, the user name `<user>`, and the machine name `<host>`. Both the visible text and the embedded `tc-stable` / `tc-snapshot` JSON are redacted; the prompt preview is covered by the same string pass. Share mode also drops working-tree dirty markers: the hero stamp and footer show `分享版` instead of `生成时 N 处未提交`, and `tc-snapshot.git.dirty` is `null`. The page-size gate is 320 KiB (`-Check` enforces it), leaving headroom above the current ~300 KiB page. The committed `config-preview.html` is generated with `-Share`; the stable projection records `shareMode`, so `-Check -Share` validates the committed page while a plain `-Check` validates a local page. Default generation stays local and shows real paths for the generator's own troubleshooting. Maintenance rule: regenerate the page and screenshots with `-Share` before committing.

**Head metadata** is generated with the page, not hand-edited: `description`, Open Graph (`title`/`description`/`type`/`image` at 1200×630), `twitter:card=summary_large_image`, an inline data-URI SVG favicon, and two `theme-color` declarations for 夜灯/晨光 via `prefers-color-scheme`. The OG image is the repository screenshot `docs/assets/preview/og-1200x630.jpg` served from the GitHub raw URL; no runtime network request is introduced.

**Eyebrow repo link** is the page's only outbound repo entry and sits at the end of the eyebrow line, inheriting the 12.5px `--brand-text` eyebrow treatment: a 14px inline SVG GitHub mark (vertically centered with the text), then `GitHub vX.Y.Z`, then `· Star 一下`, all inside a single link. The version is read from the repo-root `VERSION` at generation time, never hardcoded. The `·` before both the repo link and the Star invite is preserved, matching the eyebrow's separator rhythm. The link has no underline by default; hover and focus-visible underline the whole segment, and focus reuses the global focus ring. `white-space: nowrap` keeps the version and Star invite as one unbreakable group, so at narrow widths the whole group wraps to the next line while the rest of the eyebrow wraps normally. Below 720px the eyebrow switches to `align-items: flex-start` (with `vertical-align: top`) and the 8px dot gets a 2px top offset, so the dot stays beside the first brand line instead of floating between the two wrapped lines. No border, background, pill radius, shields, or external images.

**Keys** (`kbd`) are raised 6px chips with a 2px bottom border to read as physical keys; inline `code` uses the code well with a 6px radius.

## Do's and Don'ts

### Do:
- **Do** keep every surface on one of the three tonal planes and separate them with the 1px hairline.
- **Do** use the two brand tiers for wayfinding only: `--brand` for the title highlight, the eyebrow dot, the top gradient and the active nav underline; `--brand-text` for eyebrow text, subheads, group headings, tags and dates; `--nav-active-text` for the active nav tab label.
- **Do** give every status a word inside its pill; color is reinforcement, not the message.
- **Do** keep body text at 15px/1.65 in text, with explanations at 13.5px in text muted.
- **Do** keep metadata at 11–12px (11.5px for paths, ids, contrast headers and footer code; 11px for swatches and WezTerm key codes) and quick-row titles at 13px.
- **Do** use the mono family for everything, differentiating with weight and scale.
- **Do** preserve AA contrast in both themes: `-Contrast` must pass 夜灯 and 晨光 before any color token changes.
- **Do** derive night status colors with the theme's `*-on-dark` rule and use `pill-text` on filled pills.
- **Do** keep tool blocks collapsed by default and show the state that EnvCheck already decided.
- **Do** lead the status panel with 一键引导 and keep 逐项处理 collapsed; every card needs a 为什么 line and an executable entry, and provenance is stated once at the panel footer.
- **Do** state the winget prerequisite (App Installer + Microsoft Store web link) when winget is missing on Windows, instead of emitting `winget install` commands that cannot run.
- **Do** qualify the verdict as a generation-time snapshot (`生成时健康` / `生成者机器：…`), never an unqualified 健康.
- **Do** replace the action panel with a failure panel when EnvCheck is unavailable or exits 3; unknown is not all-clear, and non-Windows gets no winget actions.
- **Do** give form controls a `--control-line` edge that clears 3:1 before focus; structural borders stay `--border`.
- **Do** keep one scroll axis on touch screens: the quick and group lists release their `max-height` at 720px.

### Don't:
- **Don't** add ambient or structural shadows; depth is tonal.
- **Don't** use OK/warn/danger as decoration or gradients.
- **Don't** set small body text in text dim; it is reserved for large decorative numerals.
- **Don't** put a fixed green/red text badge on the dawn paper background; that is the ThemeVault 1.4:1 failure.
- **Don't** re-detect or re-judge a tool's state inside its block; link to the health detail instead.
- **Don't** follow `prefers-color-scheme`; first visit is always 夜灯, and the stored choice is the only override.
- **Don't** introduce a second typeface, icon font, or icon package.
- **Don't** soften radii beyond 14px for panels or square off pills.
- **Don't** hide the snapshot attribution in small print or below the fold; it is the status band directly above the navigation and must state whose machine the data came from.
- **Don't** assert that the page is "非你的机器"; say it is a generation-time snapshot and tell non-generators to regenerate on their own machine.
- **Don't** add external fonts, CDNs, or runtime network requests to the single file.
- **Don't** leave a collapsed-state claim in static text: fold/unfold copy follows `details[open]`.