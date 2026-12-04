---
version: "alpha"
name: "Etoong"
description: "Clean, friendly, light-mode POS and UMKM operations design system for Flutter (tablet, mobile, and desktop) built on deep navy and crisp sky-blue accents."
colors:
  primary: "#1A2B48"
  primary-hover: "#0F1E36"
  primary-soft: "#324A76"
  on-primary: "#FFFFFF"
  accent: "#2563EB"
  accent-surface: "#EFF6FF"
  on-accent: "#FFFFFF"
  bg: "#F7F9FB"
  surface: "#FFFFFF"
  surface-muted: "#F1F5F9"
  text-primary: "#1A2B48"
  text-secondary: "#5B6475"
  border: "#E5E7EB"
  success: "#16A34A"
  success-surface: "#DCFCE7"
  on-success-surface: "#166534"
  warning: "#D97706"
  warning-surface: "#FEF3C7"
  on-warning-surface: "#78350F"
  error: "#DC2626"
  error-surface: "#FEE2E2"
  on-error-surface: "#991B1B"
  info: "#0284C7"
  info-surface: "#E0F2FE"
  on-info-surface: "#075985"
  chart-muted: "#DBEAFE"
  chart-series-2: "#D97706"
typography:
  headline-lg:
    fontFamily: "Inter"
    fontSize: "28px"
    fontWeight: 700
    lineHeight: "36px"
    letterSpacing: "-0.02em"
  headline-md:
    fontFamily: "Inter"
    fontSize: "22px"
    fontWeight: 600
    lineHeight: "30px"
    letterSpacing: "-0.015em"
  headline-sm:
    fontFamily: "Inter"
    fontSize: "18px"
    fontWeight: 600
    lineHeight: "26px"
  title-md:
    fontFamily: "Inter"
    fontSize: "15px"
    fontWeight: 600
    lineHeight: "22px"
  body-lg:
    fontFamily: "Inter"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: "22px"
  body-md:
    fontFamily: "Inter"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: "20px"
  body-sm:
    fontFamily: "Inter"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: "18px"
  label-lg:
    fontFamily: "Inter"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: "20px"
  label-sm:
    fontFamily: "Inter"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: "16px"
  price-lg:
    fontFamily: "Inter"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: "32px"
    letterSpacing: "-0.02em"
    fontFeature: "tnum"
  price-md:
    fontFamily: "Inter"
    fontSize: "16px"
    fontWeight: 700
    lineHeight: "22px"
    fontFeature: "tnum"
rounded:
  sm: "8px"
  md: "10px"
  lg: "12px"
  xl: "16px"
  2xl: "24px"
  full: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  lg: "24px"
  xl: "32px"
motion:
  fast:
    duration: "120ms"
    timingFunction: "ease-out"
  standard:
    duration: "200ms"
    timingFunction: "ease-out"
  modal:
    duration: "240ms"
    timingFunction: "ease-out"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.label-lg}"
    rounded: "{rounded.md}"
    padding: "14px"
    height: "48px"
  button-primary-hover:
    backgroundColor: "{colors.primary-hover}"
    textColor: "{colors.on-primary}"
  button-secondary:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.primary}"
    typography: "{typography.label-lg}"
    rounded: "{rounded.md}"
    padding: "14px"
    height: "48px"
  button-tonal:
    backgroundColor: "{colors.accent-surface}"
    textColor: "{colors.primary}"
    typography: "{typography.label-lg}"
    rounded: "{rounded.md}"
    padding: "12px"
    height: "44px"
  button-accent:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.on-accent}"
    typography: "{typography.label-lg}"
    rounded: "{rounded.md}"
    padding: "12px"
    height: "48px"
  input-field:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    typography: "{typography.body-md}"
    rounded: "{rounded.md}"
    padding: "14px"
    height: "48px"
  card-standard:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.lg}"
    padding: "16px"
  card-highlight:
    backgroundColor: "{colors.accent-surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.lg}"
    padding: "16px"
  product-card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.lg}"
    padding: "12px"
  product-card-selected:
    backgroundColor: "{colors.accent-surface}"
    textColor: "{colors.primary}"
    rounded: "{rounded.lg}"
    padding: "12px"
  cart-panel:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    width: "380px"
    padding: "16px"
  nav-item-active:
    backgroundColor: "{colors.accent-surface}"
    textColor: "{colors.primary}"
    typography: "{typography.label-lg}"
    rounded: "{rounded.md}"
    height: "48px"
  filter-chip-default:
    backgroundColor: "{colors.surface-muted}"
    textColor: "{colors.text-secondary}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    height: "36px"
  filter-chip-active:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    height: "36px"
  badge-success:
    backgroundColor: "{colors.success-surface}"
    textColor: "{colors.on-success-surface}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    padding: "8px"
  badge-warning:
    backgroundColor: "{colors.warning-surface}"
    textColor: "{colors.on-warning-surface}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    padding: "8px"
  badge-error:
    backgroundColor: "{colors.error-surface}"
    textColor: "{colors.on-error-surface}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    padding: "8px"
  badge-info:
    backgroundColor: "{colors.info-surface}"
    textColor: "{colors.on-info-surface}"
    typography: "{typography.label-sm}"
    rounded: "{rounded.full}"
    padding: "8px"
  chart-line-series-1:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.on-accent}"
  chart-line-series-2:
    backgroundColor: "{colors.warning}"
    textColor: "{colors.on-warning-surface}"
  chart-line-negative-point:
    backgroundColor: "{colors.error}"
    textColor: "{colors.on-primary}"
  summary-strip-muted:
    backgroundColor: "{colors.bg}"
    textColor: "{colors.primary-soft}"
    rounded: "{rounded.lg}"
    padding: "16px"
  divider-hairline:
    backgroundColor: "{colors.border}"
    textColor: "{colors.text-secondary}"
    height: "1px"
  status-dot-success:
    backgroundColor: "{colors.success}"
    textColor: "{colors.on-primary}"
    size: "8px"
  status-dot-warning:
    backgroundColor: "{colors.warning}"
    textColor: "{colors.on-primary}"
    size: "8px"
  status-dot-info:
    backgroundColor: "{colors.info}"
    textColor: "{colors.on-primary}"
    size: "8px"
---

## Overview

Etoong is a **clean, calm, and fast Light-Mode POS & UMKM operations app** built with Flutter (Material 3) for Android phones, cashier tablets, and desktop screens.

The visual direction combines **Swiss-clean SaaS clarity** (crisp hairline borders, generous whitespace, high-scannability KPI strips, selective chart highlights) with **thumb-friendly mobile POS speed** (48dp touch targets, inline quantity steppers, sticky checkout bars). Every screen must feel part of one cohesive family—never jarring shifts between light screens and heavy black cards.

- **Primary audience:** Cashiers working 8-hour shifts (need zero-friction tapping, instant visual feedback, zero eye fatigue) and UMKM owners checking multi-outlet performance (need dense but scannable financial numbers).
- **Theme mode:** Light Mode only (`Brightness.light`).

## Colors

Follow a strict **60 / 30 / 10** balance so financial data and primary actions never compete for attention:

- **60% Clean Neutrals:** `#F7F9FB` (`bg`) for the page canvas, `#FFFFFF` (`surface`) for cards/panels/drawers, `#F1F5F9` (`surface-muted`) for inactive pills and subtle recessed areas, and `#E5E7EB` (`border`) for `1px` structural hairlines.
- **30% Deep Navy (`#1A2B48`):** The single authoritative anchor for primary text (`text-primary`), primary CTA buttons (`Bayar`, `Buka Kasir POS`, `Tambah Karyawan`, `Catat Pengeluaran`, `Masuk Outlet`), and active filter pills. Always rename legacy `gold*` tokens in `app_theme.dart` to `primary*`.
- **10% Crisp Light Blue (`#2563EB` & `#EFF6FF`):** Reserved for interactive emphasis and lightweight selection states—active navigation pills in `TabletSideMenu`, selected `ProductCard` border/tint, outlet badges (`Laut Meriah`), primary `fl_chart` line series (`#2563EB`), and tonal secondary buttons (`button-tonal`).
- **Semantic Status Colors:** Use tinted surfaces (`*-surface`) paired with high-contrast dark ink (`on-*-surface`, all >= 7:1 WCAG AAA) for badges and inline alerts. Standardize `warning-surface` to `#FEF3C7` everywhere (retire `#FFDCC0`).
- **No heavy dark hero cards:** Replace near-black summary blocks (`#051120`) in `Absensi & Tim` and `Rekap Kas` with clean white `card-standard` or soft `card-highlight` (`#EFF6FF`) summary strips separated by `1px` hairlines.

## Typography

Use **Inter** (`GoogleFonts.interTextTheme`) across all platforms for crisp legibility at small sizes on budget Android screens and tablets.

- **Tabular numerals are mandatory:** Apply `fontFeatures: [FontFeature.tabularFigures()]` (`tnum`) to every currency figure (`Rp ...`), KPI metric, stock counter, receipt line, and report column so numbers align vertically and never jitter when quantities update.
- **Strict truncation limits:** Product names in `ProductCard` cap at 2 lines (`maxLines: 2, overflow: TextOverflow.ellipsis`). Employee names and status badges in `Absensi & Tim` must never truncate mid-word—reduce grid column count before clipping text.
- **Contrast floor:** Secondary/caption text must use `#5B6475` (`text-secondary`, >= 5.7:1 on white and >= 5.4:1 on `#F7F9FB`). Never use washed-out grays like `#9CA3AF` for readable text.

## Layout

Design mobile-first (`< 600dp`) and scale gracefully up to cashier tablets and desktop monitors using `MainShell` and `AppPage`:

- **Breakpoints:**
  - **Mobile (`< 600dp`):** `AppDrawer` navigation, single-column or 2-column compact grids, `16dp` outer padding, `CartScreen` accessed via a sticky bottom checkout bar (`X Item · Rp ... | Lanjut`).
  - **Tablet (`600–899dp`) & Large Tablet (`900–1199dp`):** Collapsible `TabletSideMenu` rail on the left, `24dp` outer padding, `CartPanel` fixed at `380dp` on the right in POS, 2–3 column responsive grids for employee/product cards (never force 4 tight columns if buttons clip).
  - **Desktop (`>= 1200dp`):** `kMaxPageWidth = 1680dp`, `kMaxFormWidth = 640dp`, `kMaxSettingsWidth = 960dp`, `kMaxModalWidth = 540dp`.
- **Clean Mobile `AppPage` Header:** Place the page title inline with the hamburger menu button on the left, and keep compact utility icon buttons (such as Refresh `↻`, filter, or `+` add icon) pinned to the **top-right of the header row**. Never render a full-width gray pill refresh bar or a floating centered refresh icon below the header.
- **Zero Duplicate Status or Dead Space:**
  - Show `Kasir belum dibuka` in **one** place on Dashboard (top status bar only, not repeated inside the greeting card).
  - In `Rekap Kas`, keep the primary action directly below the summary or rely on a single CTA—never leave empty vertical voids between a warning banner and a bottom button, and never duplicate the same CTA in both left and right panes.
- **8px Spatial Rhythm:** All gaps, paddings, and margins follow the `4 / 8 / 16 / 24 / 32px` scale. Every tappable POS control must maintain a minimum `48x48dp` hit target.

## Elevation & Depth

Use a **flat, hairline-first surface model** rather than stacked shadows:

- **Level 0 (Canvas):** `#F7F9FB` background.
- **Level 1 (Standard Cards & Panels):** `#FFFFFF` with `1px solid #E5E7EB` border and **elevation `0`** (no drop shadow). Use hairline vertical/horizontal dividers inside KPI strips and `CartPanel` instead of nesting cards inside cards.
- **Level 2 (Floating Overlays):** Reserve soft elevation shadows (`0 4px 12px rgba(26, 43, 72, 0.08)`) exclusively for floating surfaces: `AnchoredSelect` popups, `SheetSurface` bottom sheets, `OpenCashRegisterPopup` modals, `AppDrawer`, and the mobile sticky checkout bar.

## Shapes

Every shape maps to a clear functional role—never mix square buttons and full-pill buttons for the same action tier:

- **`8px` (`sm`):** Small icon badges and compact modifier tags inside `CartPanel`.
- **`10px` (`md`):** All standard buttons (`ElevatedButton`, `OutlinedButton`, tonal buttons), text inputs, search boxes, and sidebar active items.
- **`12px` (`lg`):** All standard cards (`CardTheme`, KPI cards, `ProductCard`, employee cards, activity rows). Retire `16px` on standard cards to eliminate `12dp` vs `16dp` inconsistency.
- **`16px` (`xl`):** Modals, dialogs (`OpenCashRegisterPopup`), and major grouped containers.
- **`24px` (`2xl`):** Top corners of `SheetSurface` bottom sheets and right corners of `AppDrawer`.
- **`999px` (`full`):** Strictly for filter chips, status badges (`Aktif`, `Hari Ini`, `Stok Menipis`), circular avatars, and `+ / -` circular stepper buttons.

## Motion & Micro-interaction

Cashier interactions must feel **instant and never block rapid consecutive taps**:

- **Fast (`120ms ease-out`):** Product card selection state, inline `- qty +` stepper updates, filter chip toggles, `AnchoredSelect` open/close.
- **Standard (`200ms ease-out`):** `TabletSideMenu` expand/collapse, tab switches, line chart transitions.
- **Modal (`240ms ease-out`):** `SheetSurface` slide-up and dialog fade/scale.
- **Operational Feedback:** Provide immediate visual confirmation on add-to-cart (card border switches to `#2563EB` + `#EFF6FF` tint + quantity badge/stepper) and subtle non-blocking top indicators for offline-first sync status.

## Voice & Content Strategy

Write all UI copy in **clear, natural, concise Indonesian** tailored for daily UMKM operations:

- **Action-first labels (1–2 words):** Use direct verbs (`Bayar`, `Buka Kasir`, `Simpan`, `Absen Masuk`, `Catat Pengeluaran`, `Masuk Outlet`). Avoid vague labels or truncated labels.
- **Currency & Date Formatting:** Always format currency through `currency_formatter.dart` (`Rp 18.000`, `Rp 0`) and dates in concise Indonesian (`04 Des 2026`, `Jumat, 4 Desember 2026`).
- **Helpful Empty & Blocked States:** Always pair an empty state or prerequisite banner with a clear, styled next step (e.g., inside the `Rekap Kas` warning banner, render `Buka Kasir` as a clear outlined button rather than plain text).
- **RBAC Transparency:** Hide or disable unauthorized actions cleanly via `PermissionGateScreen` without leaving broken buttons.

## Components

Reuse and standardize existing shared widgets instead of creating one-off screen styles:

- **Theme & Tokens** -> `@lib/config/app_theme.dart` — single source of truth for `AppColors` (migrated from `gold*` to `primary*`), `AppTheme`, `CardTheme` (`12dp`, flat bordered), and `Inter` typography with `tnum`.
- **Page Shell & Navigation** -> `@lib/screens/main_shell.dart`, `@lib/widgets/app_page.dart`, `@lib/widgets/tablet_side_menu.dart`, `@lib/widgets/app_drawer.dart` — responsive rail/drawer with `#EFF6FF` active pill and compact right-aligned mobile header actions.
- **POS Catalog & Cart** -> `@lib/screens/pos/pos_screen.dart` — `ProductCard` with optional thumbnail (clean typographic fallback when no image), `#2563EB` active border + inline `- qty +` stepper when in cart, hairline-separated `CartPanel` (`380dp`), and mobile sticky checkout bar.
- **KPI Strip & Charts** -> `@lib/screens/dashboard/dashboard_screen.dart` — 4-metric hairline KPI strip and `fl_chart` line charts (see **Line charts** below).
- **Contextual Selection & Sheets** -> `@lib/widgets/anchored_select.dart`, `@lib/widgets/sheet_surface.dart` — standard surfaces for single-select pickers and bottom sheets.
- **Access & Outlet Context** -> `@lib/widgets/branch_employee_header.dart`, `@lib/widgets/owner_outlet_banner.dart`, `@lib/widgets/permission_gate_screen.dart`.

### Line charts

All data charts use line charts; bar charts are retired, replacing the previous `chart-bar` rules and the old U7 green/red line rule:

- **Chart Type:** `LineChart` everywhere (`fl_chart`). No bar charts.
- **Line Style:** Curved lines (`isCurved: true`, `preventCurveOverShooting: true` so curves never dip falsely below zero), stroke width `2.5dp`.
- **Series Colors:** Series 1 `#2563EB` (`accent`), Series 2 `#D97706` (`chart-series-2`).
- **Data Points:** Radius `4dp`, white fill (`#FFFFFF`), `2dp` stroke matching the series color. Negative data points are colored `#DC2626` (`error`).
- **Area Fill:** Single-series charts show a vertical gradient from `#DBEAFE` (`chart-muted`) to transparent beneath the line. Multi-series (`>= 2` series) charts omit area fills.
- **Grid & Zero Line:** Horizontal hairline grid in `#E5E7EB` (`border`), no vertical grid lines. Draw a stronger zero baseline when negative values exist.
- **Axes & Numerals:** Compact left axis labels (`rb` / `jt`) and bottom axis labels in `body-sm` `#5B6475` (`text-secondary`), all numerals using `tnum`.
- **Tooltip:** `#1A2B48` (`primary`) background with white `tnum` text.
- **Legend:** Dot + label legend shown only when `>= 2` series are present.
- **Data Table Below Chart:** Shown only on tablets with width `>= 900dp` and `<= 12` data points — one row per series, compact `tnum` values, horizontally scrollable. Phones never show a table; tapping a point reveals the tooltip.
- **Card Surface & States:** White `card-standard` card background (`#FFFFFF`), never a dark card background. Animate over `200ms ease-out`; empty or all-zero states keep the existing empty-state copy.

## Do's and Don'ts

- **Do** use Deep Navy (`#1A2B48`) for every primary CTA button across Dashboard, POS, Rekap Kas, Karyawan, and Ringkasan Usaha.
- **Do** use Light Blue (`#2563EB` / `#EFF6FF`) for active states, selected POS product cards, active sidebar items, and primary line chart series (`#2563EB`).
- **Do** keep all standard cards flat (`elevation: 0`, `1px #E5E7EB` border, `12px` radius) and apply `tnum` to all Rupiah figures.
- **Do** place mobile secondary actions (like Refresh `↻`) as compact icon buttons on the right of the header row.
- **Do** use `AnchoredSelect` for all single-select pickers and maintain `>= 48dp` touch targets on POS screens.
- **Don't** use legacy `gold*` color names or mix Teal (`#006782`) as a primary CTA button color.
- **Don't** use near-black full-bleed hero cards (`#051120`) on `Absensi & Tim` or `Rekap Kas`.
- **Don't** render full-width gray pill refresh bars or floating centered refresh icons on mobile screens.
- **Don't** force 4 columns on tablet employee/action cards if it causes `...` text truncation on status or action buttons.
- **Don't** mix `12dp` and `16dp` radii on sibling cards, or mix full-pill (`999px`) and rectangular (`10px`) shapes on primary CTA buttons.
- **Don't** duplicate status pills (`Kasir belum dibuka`) or primary action buttons (`+ Catat Pengeluaran`) on the same screen.
