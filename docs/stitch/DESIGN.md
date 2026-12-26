---
name: "顺手记 (TapLedger) Design System"
description: "Crisp, calm, editorial mobile bookkeeping design system tailored for Chinese young white-collar workers tracking pure income and expenses."
---

## Overview

**顺手记 (TapLedger)** is a focused, distraction-free personal bookkeeping system built for Chinese young white-collar workers who want clarity over their daily income and expenses without budget guilt, social feeds, or financial product upsells.

The aesthetic is **极简白瓷 · 渐变微光 (Porcelain Minimalist)**: airy alabaster ground (`#F6F7FA`), pure white ceramic cards (`#FFFFFF`) with whisper-soft indigo mist gradients (`#EEF2FF`), crisp `1px` hairline borders (`#E4E7ED`), deep obsidian ink (`#111315`) for high-contrast CTAs and primary figures, and custom duotone SVG category icons.

## Colors

The palette uses **Porcelain & Indigo Mist** as its foundation, keeping surfaces luminous and calm while giving income (`income`) and expense (`expense`) unmistakable semantic clarity.

- **Primary (Indigo Accent):** `#3B5BDB` anchors sparklines, active filter accents, and soft tint gradients (`#EEF2FF`).
- **Primary Ink Action:** Deep obsidian (`#111315`) with crisp white (`#FFFFFF`) text powers the floating `+ 记一笔` capsule and primary confirmation actions.
- **Income & Expense:** Emerald (`#047857` on `#E6F7F0`) signals income inflows; burnt terracotta (`#C2410C` on `#FFF0E6`) signals expenses, always paired with `+`/`-` signs and text labels.
- **Surfaces:** Alabaster ground (`#F6F7FA`), pure white ceramic cards (`#FFFFFF`), recessed subtle pills (`#F1F3F6`), and hairline borders (`#E4E7ED`).

```yaml
colors:
  income: "#047857"
  on-income: "#FFFFFF"
  income-container: "#E6F7F0"
  on-income-container: "#065F46"
  expense: "#C2410C"
  on-expense: "#FFFFFF"
  expense-container: "#FFF0E6"
  on-expense-container: "#9A3412"
  light:
    primary: "#3B5BDB"
    on-primary: "#FFFFFF"
    primary-container: "#EEF2FF"
    on-primary-container: "#2B44B8"
    secondary: "#111315"
    on-secondary: "#FFFFFF"
    secondary-container: "#F1F3F6"
    on-secondary-container: "#111315"
    tertiary: "#C2410C"
    on-tertiary: "#FFFFFF"
    error: "#BA1A1A"
    on-error: "#FFFFFF"
    error-container: "#FFDAD6"
    on-error-container: "#93000A"
    background: "#F6F7FA"
    on-background: "#111315"
    surface: "#F6F7FA"
    surface-dim: "#E4E7ED"
    surface-bright: "#FFFFFF"
    surface-container-lowest: "#FFFFFF"
    surface-container-low: "#F1F3F6"
    surface-container: "#ECEEF2"
    surface-container-high: "#E4E7ED"
    surface-container-highest: "#D8DCE3"
    on-surface: "#111315"
    surface-variant: "#EEF2FF"
    on-surface-variant: "#5F6672"
    outline: "#747B87"
    outline-variant: "#E4E7ED"
    inverse-surface: "#111315"
    inverse-on-surface: "#FFFFFF"
    inverse-primary: "#BAC8FF"
  dark:
    primary: "#BAC8FF"
    on-primary: "#192B7A"
    primary-container: "#3B5BDB"
    on-primary-container: "#FFFFFF"
    secondary: "#E4E7ED"
    on-secondary: "#111315"
    secondary-container: "#272A2D"
    on-secondary-container: "#E4E7ED"
    tertiary: "#FDBA74"
    on-tertiary: "#5C1900"
    error: "#FFB4AB"
    on-error: "#690005"
    error-container: "#93000A"
    on-error-container: "#FFDAD6"
    background: "#101417"
    on-background: "#E0E3E6"
    surface: "#101417"
    surface-dim: "#101417"
    surface-bright: "#363A3D"
    surface-container-lowest: "#0B0F11"
    surface-container-low: "#181C1F"
    surface-container: "#1D2023"
    surface-container-high: "#272A2D"
    surface-container-highest: "#323538"
    on-surface: "#E0E3E6"
    surface-variant: "#272A2D"
    on-surface-variant: "#9CA3AF"
    outline: "#8E90A0"
    outline-variant: "#2E3238"
    inverse-surface: "#E0E3E6"
    inverse-on-surface: "#111315"
    inverse-primary: "#3B5BDB"
```

## Typography

A three-family system optimized for bilingual Chinese + numerical clarity: **Plus Jakarta Sans** leads geometric numerals and display figures, **Noto Sans SC** handles all Simplified Chinese UI copy and labels with even stroke weight, and **DM Mono** renders timestamps, account tags, and ledger codes. All currency figures apply `tabular-nums`.

```yaml
typography:
  display-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 40px
    fontWeight: 800
    lineHeight: 46px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 32px
    fontWeight: 800
    lineHeight: 38px
    letterSpacing: -0.4px
  headline-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 34px
    fontWeight: 700
    lineHeight: 40px
    letterSpacing: -0.3px
  headline-lg-mobile:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 24px
    fontWeight: 700
    lineHeight: 32px
    letterSpacing: -0.2px
  headline-md:
    fontFamily: "Noto Sans SC"
    fontSize: 20px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: 0px
  title-lg:
    fontFamily: "Noto Sans SC"
    fontSize: 18px
    fontWeight: 600
    lineHeight: 26px
    letterSpacing: 0px
  title-md:
    fontFamily: "Noto Sans SC"
    fontSize: 16px
    fontWeight: 600
    lineHeight: 24px
    letterSpacing: 0px
  body-lg:
    fontFamily: "Noto Sans SC"
    fontSize: 15px
    fontWeight: 400
    lineHeight: 22px
    letterSpacing: 0px
  body-md:
    fontFamily: "Noto Sans SC"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Noto Sans SC"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0px
  label-md:
    fontFamily: "Noto Sans SC"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
  label-sm:
    fontFamily: "DM Mono"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 14px
    letterSpacing: 0.2px
```

## Layout & Spacing

Mobile-first **Fluid Grid** for `390px` viewports with `16px` horizontal page margins and an **Airy Editorial** rhythm (`24px` vertical section gaps). Inside cards and ledger rows, spacing steps down to `12px` and `16px` on a strict `4px` base grid so groups separate cleanly through whitespace before borders.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  gutter-lg: 16px
  gutter-xl: 24px
  section: 24px
  page-margin: 16px
```

## Elevation & Depth

Hierarchy relies on **Tonal Layers** paired with **Low-Contrast Ghost Borders** (`1px solid outline-variant` at subtle contrast) rather than heavy drop shadows. Primary summary cards and the floating "记一笔" action pill sit on `surface-container-lowest` (`#FFFFFF`) or `primary` over the `#F7F9FD` ground, with only a whisper-soft ambient shadow on floating action pills.

## Shapes

**Porcelain Capsule & Card** geometry: hero gradient cards use generous `26px` (`xl`) corners, ledger list cards use `22px` (`lg`), inset trend/summary capsules use `16px` (`md`), duotone icon badges use `10px` (`sm`), and navigation docks, filter chips, and primary action buttons use full pill (`9999px`) capsules.

```yaml
rounded:
  sm: 10px
  DEFAULT: 14px
  md: 16px
  lg: 22px
  xl: 26px
  full: 9999px
```

## Motion & Micro-interaction

Motion is crisp and immediate so daily bookkeeping feels effortless. Tab switches and keypad taps respond within `100ms`, while expandable detail drawers (account/note/tag selectors) ease open in `220ms` with smooth deceleration. Only `transform`, `opacity`, and color properties animate.

```yaml
motion:
  state-change:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 220ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 150ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

- **Tone of voice:** Calm, concise, and respectful of a busy white-collar user's time—never preachy about spending ("少喝一杯奶茶" is banned) and never gamified.
- **Terminology:** Consistently use **收入** (Income), **支出** (Expense), **结余** (Net Balance), **记一笔** (Quick Entry), **概览** (Overview), **明细** (Ledger), and **统计** (Analytics).
- **Button & action labels:** Action-oriented Chinese verbs: `记一笔`, `保存账单`, `展开账户与备注`, `按月查看`.
- **Numbers & dates:** Always `¥1,280.50` format with two decimal places on totals and `tabular-nums`, `+¥` / `-¥` prefixes on individual entries, and `12月25日 · 周五` / `今天` / `昨天` date headers.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **List** → `@components/list.html` — `list-single`, `list-two-line`, `list-leading-icon`, `list-trailing-action`, `list-interactive`, `list-interactive-2`
- **Tabs** → `@components/tabs.html` — `tabs-horizontal`, `tabs-with-icon`
