///|
/// Selûne + Material Design 3 three-tier token system (`ref -> sys -> comp`)
/// for Jenevelle v4 (`SWB4-033`, `SWB4-034`, `SWB4-035`, `SWB4-036`, `SWB4-039`).
///
/// Preserves exact Astral Midnight (dark) and Celestial Vellum (light) palettes,
/// WCAG 2.1 contrast verification, Zero-Halo Rule, Single-Declaration Elevation Rule,
/// four Impeccable surface modes, responsive CSS Grid breakpoints, container queries,
/// 48x48 CSS px touch targets with >= 8px spacing, and `prefers-reduced-motion: reduce`.

///|
#derive(Eq, Debug)
pub(all) enum ThemeMode {
  AstralMidnight
  CelestialVellum
}

///|
pub fn ThemeMode::attr_value(self : ThemeMode) -> String {
  match self {
    AstralMidnight => "midnight"
    CelestialVellum => "vellum"
  }
}

///|
pub fn ThemeMode::display_label(self : ThemeMode) -> String {
  match self {
    AstralMidnight => "Astral Midnight"
    CelestialVellum => "Celestial Vellum"
  }
}

///|
pub fn ThemeMode::toggle(self : ThemeMode) -> ThemeMode {
  match self {
    AstralMidnight => CelestialVellum
    CelestialVellum => AstralMidnight
  }
}

///|
pub fn ThemeMode::parse(raw : String) -> ThemeMode {
  if raw == "vellum" || raw == "light" {
    CelestialVellum
  } else {
    AstralMidnight
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ThemePalette {
  mode : ThemeMode
  surface_container_lowest : String
  surface : String
  surface_container_low : String
  surface_container : String
  surface_container_high : String
  surface_container_highest : String
  on_surface : String
  on_surface_variant : String
  on_surface_muted : String
  outline : String
  outline_variant : String
  primary : String
  on_primary : String
  primary_container : String
  on_primary_container : String
  secondary : String
  on_secondary : String
  secondary_container : String
  on_secondary_container : String
  tertiary : String
  on_tertiary : String
  tertiary_container : String
  on_tertiary_container : String
  warning : String
  on_warning : String
  warning_container : String
  on_warning_container : String
  error : String
  on_error : String
  error_container : String
  on_error_container : String
  silver : String
  on_silver : String
  silver_container : String
  on_silver_container : String
  inverse_surface : String
  inverse_on_surface : String
  inverse_primary : String
}

///|
pub fn theme_palette(mode : ThemeMode) -> ThemePalette {
  match mode {
    AstralMidnight =>
      {
        mode: AstralMidnight,
        surface_container_lowest: "#050811",
        surface: "#070B16",
        surface_container_low: "#0B1222",
        surface_container: "#101A30",
        surface_container_high: "#162340",
        surface_container_highest: "#1D2D4F",
        on_surface: "#F0F5FC",
        on_surface_variant: "#B8C8DF",
        on_surface_muted: "#9BB0CF",
        outline: "#748EB5",
        outline_variant: "#2A3E63",
        primary: "#38E8C6",
        on_primary: "#04261F",
        primary_container: "#0C3D35",
        on_primary_container: "#A8F9E7",
        secondary: "#38BDF8",
        on_secondary: "#042235",
        secondary_container: "#0C334D",
        on_secondary_container: "#BAE6FD",
        tertiary: "#B79CFF",
        on_tertiary: "#1E0B4B",
        tertiary_container: "#2C1F56",
        on_tertiary_container: "#E5DBFF",
        warning: "#FBBF24",
        on_warning: "#2A1A02",
        warning_container: "#422B05",
        on_warning_container: "#FDE68A",
        error: "#FF758F",
        on_error: "#380410",
        error_container: "#4C1020",
        on_error_container: "#FFD6DE",
        silver: "#DCE7F5",
        on_silver: "#0B1324",
        silver_container: "#182744",
        on_silver_container: "#E6EFFA",
        inverse_surface: "#E8EFF8",
        inverse_on_surface: "#0B1324",
        inverse_primary: "#08665E",
      }
    CelestialVellum =>
      {
        mode: CelestialVellum,
        surface_container_lowest: "#FFFFFF",
        surface: "#F7F9FC",
        surface_container_low: "#F0F4FA",
        surface_container: "#E7EEF7",
        surface_container_high: "#DEE7F3",
        surface_container_highest: "#D4E0EE",
        on_surface: "#0B1324",
        on_surface_variant: "#2E4260",
        on_surface_muted: "#405370",
        outline: "#556A8A",
        outline_variant: "#B8C8DC",
        primary: "#08665E",
        on_primary: "#FFFFFF",
        primary_container: "#CCF5EC",
        on_primary_container: "#043A35",
        secondary: "#035E91",
        on_secondary: "#FFFFFF",
        secondary_container: "#D6F0FD",
        on_secondary_container: "#072E4A",
        tertiary: "#6324C9",
        on_tertiary: "#FFFFFF",
        tertiary_container: "#EAE2FF",
        on_tertiary_container: "#2A0D5E",
        warning: "#8A3B0B",
        on_warning: "#FFFFFF",
        warning_container: "#FEF0C7",
        on_warning_container: "#451A03",
        error: "#AD1237",
        on_error: "#FFFFFF",
        error_container: "#FFE0E6",
        on_error_container: "#520518",
        silver: "#1E293B",
        on_silver: "#F7F9FC",
        silver_container: "#DFE7F2",
        on_silver_container: "#0F172A",
        inverse_surface: "#101A30",
        inverse_on_surface: "#F0F5FC",
        inverse_primary: "#38E8C6",
      }
  }
}

///|
fn hex_nibble(cu : Int) -> Int {
  if cu >= 48 && cu <= 57 {
    cu - 48
  } else if cu >= 65 && cu <= 70 {
    cu - 55
  } else if cu >= 97 && cu <= 102 {
    cu - 87
  } else {
    -1
  }
}

///|
pub fn parse_hex_rgb(hex : String) -> (Int, Int, Int)? {
  if hex.length() != 7 || hex.code_unit_at(0).to_int() != 35 {
    return None
  }
  let r1 = hex_nibble(hex.code_unit_at(1).to_int())
  let r2 = hex_nibble(hex.code_unit_at(2).to_int())
  let g1 = hex_nibble(hex.code_unit_at(3).to_int())
  let g2 = hex_nibble(hex.code_unit_at(4).to_int())
  let b1 = hex_nibble(hex.code_unit_at(5).to_int())
  let b2 = hex_nibble(hex.code_unit_at(6).to_int())
  if r1 < 0 || r2 < 0 || g1 < 0 || g2 < 0 || b1 < 0 || b2 < 0 {
    return None
  }
  Some((r1 * 16 + r2, g1 * 16 + g2, b1 * 16 + b2))
}

///|
/// Approximates `x^2.4` for `x in [0, 1]` using exact IEEE-754 power decomposition
/// via `ln` / `exp` series so relative luminance works identically across `js`,
/// `native`, and `wasm-gc` without extra dependencies.
fn srgb_channel_linear(c8 : Int) -> Double {
  let c = c8.to_double() / 255.0
  if c <= 0.04045 {
    c / 12.92
  } else {
    let base = (c + 0.055) / 1.055
    // Compute base^2.4 = exp(2.4 * ln(base)) via fast high-precision series on (0, 1].
    let mut x = base
    let mut k = 0
    while x < 0.5 {
      x = x * 2.0
      k = k - 1
    }
    let y = (x - 1.0) / (x + 1.0)
    let y2 = y * y
    let mut term = y
    let mut sum = y
    for n = 3; n <= 19; n = n + 2 {
      term = term * y2
      sum = sum + term / n.to_double()
    }
    let ln2 = 0.6931471805599453
    let ln_base = 2.0 * sum + k.to_double() * ln2
    let p = 2.4 * ln_base
    // exp(p) via range reduction
    let mut e_term = 1.0
    let mut e_sum = 1.0
    for i = 1; i <= 24; i = i + 1 {
      e_term = e_term * p / i.to_double()
      e_sum = e_sum + e_term
    }
    e_sum
  }
}

///|
pub fn relative_luminance_hex(hex : String) -> Double? {
  match parse_hex_rgb(hex) {
    None => None
    Some((r, g, b)) => {
      let rl = srgb_channel_linear(r)
      let gl = srgb_channel_linear(g)
      let bl = srgb_channel_linear(b)
      Some(0.2126 * rl + 0.7152 * gl + 0.0722 * bl)
    }
  }
}

///|
pub fn contrast_ratio_hex(fg : String, bg : String) -> Double? {
  match (relative_luminance_hex(fg), relative_luminance_hex(bg)) {
    (Some(l1), Some(l2)) => {
      let hi = if l1 > l2 { l1 } else { l2 }
      let lo = if l1 > l2 { l2 } else { l1 }
      Some((hi + 0.05) / (lo + 0.05))
    }
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ContrastCheck {
  pair_name : String
  fg : String
  bg : String
  min_ratio : Double
  measured_ratio : Double
  ok : Bool
}

///|
/// Audits all required WCAG AA text (>= 4.5:1) and UI/outline/disabled (>= 3.0:1)
/// pairs for a `ThemePalette` (`SWB4-033`).
pub fn audit_palette_contrast(p : ThemePalette) -> Array[ContrastCheck] {
  let specs : Array[(String, String, String, Double)] = [
    ("on-surface / surface", p.on_surface, p.surface, 4.5),
    ("on-surface / container-highest", p.on_surface, p.surface_container_highest, 4.5),
    ("on-surface-variant / surface", p.on_surface_variant, p.surface, 4.5),
    (
      "on-surface-variant / container-highest",
      p.on_surface_variant,
      p.surface_container_highest,
      4.5,
    ),
    ("on-surface-muted / surface", p.on_surface_muted, p.surface, 4.5),
    (
      "on-surface-muted / container-highest",
      p.on_surface_muted,
      p.surface_container_highest,
      4.5,
    ),
    ("on-primary / primary", p.on_primary, p.primary, 4.5),
    (
      "on-primary-container / primary-container",
      p.on_primary_container,
      p.primary_container,
      4.5,
    ),
    ("on-secondary / secondary", p.on_secondary, p.secondary, 4.5),
    (
      "on-secondary-container / secondary-container",
      p.on_secondary_container,
      p.secondary_container,
      4.5,
    ),
    (
      "on-tertiary-container / tertiary-container",
      p.on_tertiary_container,
      p.tertiary_container,
      4.5,
    ),
    (
      "on-warning-container / warning-container",
      p.on_warning_container,
      p.warning_container,
      4.5,
    ),
    (
      "on-error-container / error-container",
      p.on_error_container,
      p.error_container,
      4.5,
    ),
    ("outline / surface", p.outline, p.surface, 3.0),
    ("outline / container-highest", p.outline, p.surface_container_highest, 3.0),
    ("focus-ring(secondary) / surface", p.secondary, p.surface, 3.0),
    (
      "focus-ring(secondary) / container-high",
      p.secondary,
      p.surface_container_high,
      3.0,
    ),
    (
      "disabled-text(muted) / container-high",
      p.on_surface_muted,
      p.surface_container_high,
      3.0,
    ),
  ]
  let out : Array[ContrastCheck] = []
  for spec in specs {
    let ratio = match contrast_ratio_hex(spec.1, spec.2) {
      Some(r) => r
      None => 0.0
    }
    out.push({
      pair_name: spec.0,
      fg: spec.1,
      bg: spec.2,
      min_ratio: spec.3,
      measured_ratio: ratio,
      ok: ratio >= spec.3,
    })
  }
  out
}

///|
/// Window size classes matching Material Design 3 and Selûne (`SWB4-035`).
#derive(Eq, Debug)
pub(all) enum WindowSizeClass {
  Compact
  Medium
  Expanded
  Large
  ExtraLarge
}

///|
pub fn classify_window_width(width_px : Int) -> WindowSizeClass {
  if width_px < 600 {
    Compact
  } else if width_px < 840 {
    Medium
  } else if width_px < 1200 {
    Expanded
  } else if width_px < 1600 {
    Large
  } else {
    ExtraLarge
  }
}

///|
/// Touch target geometry check (`SWB4-034`): verifies >= 48x48 CSS px hit areas
/// and >= 8px separation between adjacent controls.
#derive(Eq, Debug)
pub(all) struct HitBox {
  id : String
  x : Int
  y : Int
  width : Int
  height : Int
}

///|
pub fn validate_touch_targets(boxes : Array[HitBox]) -> Result[Unit, String] {
  for b in boxes {
    if b.width < 48 || b.height < 48 {
      return Err(
        "touch target below 48x48 floor: " +
        b.id +
        " (" +
        b.width.to_string() +
        "x" +
        b.height.to_string() +
        ")",
      )
    }
  }
  let n = boxes.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      let a = boxes[i]
      let b = boxes[j]
      let dx = if a.x + a.width <= b.x {
        b.x - (a.x + a.width)
      } else if b.x + b.width <= a.x {
        a.x - (b.x + b.width)
      } else {
        -1
      }
      let dy = if a.y + a.height <= b.y {
        b.y - (a.y + a.height)
      } else if b.y + b.height <= a.y {
        a.y - (b.y + b.height)
      } else {
        -1
      }
      if dx < 0 && dy < 0 {
        return Err("overlapping hit targets: " + a.id + " and " + b.id)
      }
      let gap = if dx >= 0 && dy >= 0 {
        if dx > dy { dx } else { dy }
      } else if dx >= 0 {
        dx
      } else {
        dy
      }
      if gap < 8 {
        return Err(
          "insufficient hit target gap (<8px): " +
          a.id +
          " and " +
          b.id +
          " (" +
          gap.to_string() +
          "px)",
        )
      }
    }
  }
  Ok(())
}

///|
/// Rejects raw hex literals inside component CSS blocks (only token declarations
/// in `:root` / `[data-theme]` may define hex colors, enforcing `--selune-sys-*`
/// semantic binding per `SWB4-033`).
pub fn validate_no_raw_hex_in_component_css(css : String) -> Result[Unit, String] {
  let n = css.length()
  for i = 0; i < n; i = i + 1 {
    if css.code_unit_at(i).to_int() == 35 && i + 3 < n {
      let c1 = hex_nibble(css.code_unit_at(i + 1).to_int())
      let c2 = hex_nibble(css.code_unit_at(i + 2).to_int())
      let c3 = hex_nibble(css.code_unit_at(i + 3).to_int())
      if c1 >= 0 && c2 >= 0 && c3 >= 0 {
        return Err("raw hex color forbidden in component CSS at offset " + i.to_string())
      }
    }
  }
  Ok(())
}

///|
/// Emits the complete, strict-CSP Selûne + MD3 stylesheet served at `/assets/selune-v4.css`.
/// Token declarations live exclusively in `:root` / `[data-theme="midnight"]` and
/// `[data-theme="vellum"]`; every component rule binds strictly to `--selune-sys-*`
/// and `--selune-comp-*` custom properties with zero raw hex values.
pub fn emit_tokens_css() -> String {
  let token_block =
    #|/* Jenevelle v4 Browser Shell Stylesheet — Selûne + Material Design 3
    #| * Three-tier token chain: ref -> sys (--selune-sys-*) -> comp (--selune-comp-*)
    #| * Zero external CDNs · Zero-Halo Rule · Single-Declaration Elevation Rule
    #| */
    #|
    #|@font-face {
    #|  font-family: 'Cinzel';
    #|  font-style: normal;
    #|  font-weight: 500;
    #|  font-display: swap;
    #|  src: url('/fonts/cinzel-latin-500-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'Cinzel';
    #|  font-style: normal;
    #|  font-weight: 600;
    #|  font-display: swap;
    #|  src: url('/fonts/cinzel-latin-600-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'Inter';
    #|  font-style: normal;
    #|  font-weight: 400;
    #|  font-display: swap;
    #|  src: url('/fonts/inter-latin-400-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'Inter';
    #|  font-style: normal;
    #|  font-weight: 500;
    #|  font-display: swap;
    #|  src: url('/fonts/inter-latin-500-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'Inter';
    #|  font-style: normal;
    #|  font-weight: 600;
    #|  font-display: swap;
    #|  src: url('/fonts/inter-latin-600-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'JetBrains Mono';
    #|  font-style: normal;
    #|  font-weight: 400;
    #|  font-display: swap;
    #|  src: url('/fonts/jetbrains-mono-latin-400-normal.woff2') format('woff2');
    #|}
    #|@font-face {
    #|  font-family: 'JetBrains Mono';
    #|  font-style: normal;
    #|  font-weight: 500;
    #|  font-display: swap;
    #|  src: url('/fonts/jetbrains-mono-latin-500-normal.woff2') format('woff2');
    #|}
    #|
    #|:root,
    #|[data-theme="midnight"] {
    #|  color-scheme: dark;
    #|  /* Ref -> Sys: Astral Midnight */
    #|  --selune-sys-color-primary: #38E8C6;
    #|  --selune-sys-color-on-primary: #04261F;
    #|  --selune-sys-color-primary-container: #0C3D35;
    #|  --selune-sys-color-on-primary-container: #A8F9E7;
    #|  --selune-sys-color-secondary: #38BDF8;
    #|  --selune-sys-color-on-secondary: #042235;
    #|  --selune-sys-color-secondary-container: #0C334D;
    #|  --selune-sys-color-on-secondary-container: #BAE6FD;
    #|  --selune-sys-color-tertiary: #B79CFF;
    #|  --selune-sys-color-on-tertiary: #1E0B4B;
    #|  --selune-sys-color-tertiary-container: #2C1F56;
    #|  --selune-sys-color-on-tertiary-container: #E5DBFF;
    #|  --selune-sys-color-warning: #FBBF24;
    #|  --selune-sys-color-on-warning: #2A1A02;
    #|  --selune-sys-color-warning-container: #422B05;
    #|  --selune-sys-color-on-warning-container: #FDE68A;
    #|  --selune-sys-color-error: #FF758F;
    #|  --selune-sys-color-on-error: #380410;
    #|  --selune-sys-color-error-container: #4C1020;
    #|  --selune-sys-color-on-error-container: #FFD6DE;
    #|  --selune-sys-color-silver: #DCE7F5;
    #|  --selune-sys-color-on-silver: #0B1324;
    #|  --selune-sys-color-silver-container: #182744;
    #|  --selune-sys-color-on-silver-container: #E6EFFA;
    #|  --selune-sys-color-surface-container-lowest: #050811;
    #|  --selune-sys-color-surface: #070B16;
    #|  --selune-sys-color-surface-container-low: #0B1222;
    #|  --selune-sys-color-surface-container: #101A30;
    #|  --selune-sys-color-surface-container-high: #162340;
    #|  --selune-sys-color-surface-container-highest: #1D2D4F;
    #|  --selune-sys-color-on-surface: #F0F5FC;
    #|  --selune-sys-color-on-surface-variant: #B8C8DF;
    #|  --selune-sys-color-on-surface-muted: #9BB0CF;
    #|  --selune-sys-color-outline: #748EB5;
    #|  --selune-sys-color-outline-variant: #2A3E63;
    #|  --selune-sys-color-inverse-surface: #E8EFF8;
    #|  --selune-sys-color-inverse-on-surface: #0B1324;
    #|  --selune-sys-color-inverse-primary: #08665E;
    #|  /* Typography */
    #|  --selune-sys-font-display: 'Cinzel', 'Space Grotesk', system-ui, sans-serif;
    #|  --selune-sys-font-headline: 'Space Grotesk', 'Inter', system-ui, sans-serif;
    #|  --selune-sys-font-plain: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif;
    #|  --selune-sys-font-mono: 'JetBrains Mono', ui-monospace, SFMono-Regular, monospace;
    #|  --selune-sys-typescale-display-size: 3.5rem;
    #|  --selune-sys-typescale-headline-size: 2rem;
    #|  --selune-sys-typescale-title-size: 1.25rem;
    #|  --selune-sys-typescale-body-size: 1rem;
    #|  --selune-sys-typescale-label-size: 0.75rem;
    #|  --selune-sys-typescale-mono-size: 0.875rem;
    #|  /* Shape */
    #|  --selune-sys-shape-none: 0px;
    #|  --selune-sys-shape-xs: 4px;
    #|  --selune-sys-shape-sm: 8px;
    #|  --selune-sys-shape-md: 12px;
    #|  --selune-sys-shape-lg: 16px;
    #|  --selune-sys-shape-xl: 28px;
    #|  --selune-sys-shape-full: 9999px;
    #|  /* Spacing */
    #|  --selune-sys-space-1: 4px;
    #|  --selune-sys-space-2: 8px;
    #|  --selune-sys-space-3: 12px;
    #|  --selune-sys-space-4: 16px;
    #|  --selune-sys-space-5: 24px;
    #|  --selune-sys-space-6: 32px;
    #|  --selune-sys-space-7: 48px;
    #|  --selune-sys-space-8: 64px;
    #|  /* Elevation (Single-Declaration Rule, Zero-Halo) */
    #|  --selune-sys-elevation-0: none;
    #|  --selune-sys-elevation-3: 0 4px 14px -2px rgba(2, 6, 18, 0.45);
    #|  --selune-sys-elevation-4: 0 8px 22px -4px rgba(2, 6, 18, 0.55);
    #|  --selune-sys-elevation-5: 0 14px 34px -6px rgba(2, 6, 18, 0.65);
    #|  /* Motion */
    #|  --selune-sys-motion-spatial-fast: 180ms cubic-bezier(0.2, 0, 0, 1);
    #|  --selune-sys-motion-spatial-default: 260ms cubic-bezier(0.2, 0, 0, 1);
    #|  --selune-sys-motion-effects-fast: 120ms cubic-bezier(0.31, 0.94, 0.34, 1);
    #|  --selune-sys-backdrop-scrim: rgba(5, 8, 17, 0.72);
    #|  /* Component Tokens (comp -> sys) */
    #|  --selune-comp-hit-min: 48px;
    #|  --selune-comp-hit-gap: 10px;
    #|  --selune-comp-focus-color: var(--selune-sys-color-secondary);
    #|  --selune-comp-btn-primary-bg: var(--selune-sys-color-primary);
    #|  --selune-comp-btn-primary-fg: var(--selune-sys-color-on-primary);
    #|  --selune-comp-btn-tonal-bg: var(--selune-sys-color-secondary-container);
    #|  --selune-comp-btn-tonal-fg: var(--selune-sys-color-on-secondary-container);
    #|  --selune-comp-btn-outline-bg: var(--selune-sys-color-surface-container);
    #|  --selune-comp-btn-outline-fg: var(--selune-sys-color-on-surface);
    #|  --selune-comp-btn-outline-border: var(--selune-sys-color-outline);
    #|  --selune-comp-disabled-bg: var(--selune-sys-color-surface-container-high);
    #|  --selune-comp-disabled-fg: var(--selune-sys-color-on-surface-muted);
    #|  --selune-comp-disabled-border: var(--selune-sys-color-outline);
    #|}
    #|
    #|[data-theme="vellum"] {
    #|  color-scheme: light;
    #|  /* Ref -> Sys: Celestial Vellum */
    #|  --selune-sys-color-primary: #08665E;
    #|  --selune-sys-color-on-primary: #FFFFFF;
    #|  --selune-sys-color-primary-container: #CCF5EC;
    #|  --selune-sys-color-on-primary-container: #043A35;
    #|  --selune-sys-color-secondary: #035E91;
    #|  --selune-sys-color-on-secondary: #FFFFFF;
    #|  --selune-sys-color-secondary-container: #D6F0FD;
    #|  --selune-sys-color-on-secondary-container: #072E4A;
    #|  --selune-sys-color-tertiary: #6324C9;
    #|  --selune-sys-color-on-tertiary: #FFFFFF;
    #|  --selune-sys-color-tertiary-container: #EAE2FF;
    #|  --selune-sys-color-on-tertiary-container: #2A0D5E;
    #|  --selune-sys-color-warning: #8A3B0B;
    #|  --selune-sys-color-on-warning: #FFFFFF;
    #|  --selune-sys-color-warning-container: #FEF0C7;
    #|  --selune-sys-color-on-warning-container: #451A03;
    #|  --selune-sys-color-error: #AD1237;
    #|  --selune-sys-color-on-error: #FFFFFF;
    #|  --selune-sys-color-error-container: #FFE0E6;
    #|  --selune-sys-color-on-error-container: #520518;
    #|  --selune-sys-color-silver: #1E293B;
    #|  --selune-sys-color-on-silver: #F7F9FC;
    #|  --selune-sys-color-silver-container: #DFE7F2;
    #|  --selune-sys-color-on-silver-container: #0F172A;
    #|  --selune-sys-color-surface-container-lowest: #FFFFFF;
    #|  --selune-sys-color-surface: #F7F9FC;
    #|  --selune-sys-color-surface-container-low: #F0F4FA;
    #|  --selune-sys-color-surface-container: #E7EEF7;
    #|  --selune-sys-color-surface-container-high: #DEE7F3;
    #|  --selune-sys-color-surface-container-highest: #D4E0EE;
    #|  --selune-sys-color-on-surface: #0B1324;
    #|  --selune-sys-color-on-surface-variant: #2E4260;
    #|  --selune-sys-color-on-surface-muted: #405370;
    #|  --selune-sys-color-outline: #556A8A;
    #|  --selune-sys-color-outline-variant: #B8C8DC;
    #|  --selune-sys-color-inverse-surface: #101A30;
    #|  --selune-sys-color-inverse-on-surface: #F0F5FC;
    #|  --selune-sys-color-inverse-primary: #38E8C6;
    #|  --selune-sys-elevation-3: 0 4px 12px -2px rgba(11, 19, 36, 0.12);
    #|  --selune-sys-elevation-4: 0 8px 20px -4px rgba(11, 19, 36, 0.16);
    #|  --selune-sys-elevation-5: 0 14px 30px -6px rgba(11, 19, 36, 0.20);
    #|  --selune-sys-backdrop-scrim: rgba(11, 19, 36, 0.45);
    #|}
    #|
    #|@media (prefers-reduced-motion: reduce) {
    #|  :root,
    #|  [data-theme="midnight"],
    #|  [data-theme="vellum"] {
    #|    --selune-sys-motion-spatial-fast: 0ms linear;
    #|    --selune-sys-motion-spatial-default: 0ms linear;
    #|    --selune-sys-motion-effects-fast: 0ms linear;
    #|  }
    #|  *, *::before, *::after {
    #|    animation-duration: 0ms !important;
    #|    animation-iteration-count: 1 !important;
    #|    transition-duration: 0ms !important;
    #|    scroll-behavior: auto !important;
    #|  }
    #|}
    #|
  token_block + emit_component_css()
}

///|
/// Pure semantic component CSS using exclusively `--selune-sys-*` and `--selune-comp-*`
/// custom properties (zero raw hex literals; verified by `validate_no_raw_hex_in_component_css`).
pub fn emit_component_css() -> String {
  let css =
    #|*, *::before, *::after {
    #|  box-sizing: border-box;
    #|}
    #|
    #|html {
    #|  background-color: var(--selune-sys-color-surface);
    #|  color: var(--selune-sys-color-on-surface);
    #|  font-family: var(--selune-sys-font-plain);
    #|  font-size: 16px;
    #|  line-height: 1.55;
    #|  caret-color: var(--selune-sys-color-primary);
    #|  scrollbar-color: var(--selune-sys-color-outline) var(--selune-sys-color-surface-container-lowest);
    #|  scrollbar-width: thin;
    #|  overflow-x: clip;
    #|}
    #|
    #|body {
    #|  margin: 0;
    #|  min-height: 100dvh;
    #|  background-color: var(--selune-sys-color-surface);
    #|  color: var(--selune-sys-color-on-surface);
    #|  overflow-x: clip;
    #|}
    #|
    #|::selection {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|}
    #|
    #|:focus-visible {
    #|  outline: 2px solid var(--selune-comp-focus-color);
    #|  outline-offset: 2px;
    #|}
    #|
    #|a {
    #|  color: var(--selune-sys-color-secondary);
    #|  text-underline-offset: 0.2em;
    #|  text-decoration-thickness: 1px;
    #|}
    #|
    #|h1, h2, h3 {
    #|  font-family: var(--selune-sys-font-headline);
    #|  color: var(--selune-sys-color-on-surface);
    #|  text-wrap: balance;
    #|  letter-spacing: -0.02em;
    #|  margin: 0;
    #|}
    #|
    #|p, dd, figcaption {
    #|  text-wrap: pretty;
    #|}
    #|
    #|code, pre, kbd, samp, .jv-mono {
    #|  font-family: var(--selune-sys-font-mono);
    #|  font-size: var(--selune-sys-typescale-mono-size);
    #|  font-variant-numeric: tabular-nums slashed-zero;
    #|}
    #|
    #|.jv-tabular {
    #|  font-variant-numeric: tabular-nums;
    #|}
    #|
    #|.jv-sr-only {
    #|  position: absolute;
    #|  width: 1px;
    #|  height: 1px;
    #|  padding: 0;
    #|  margin: -1px;
    #|  overflow: hidden;
    #|  clip-path: inset(50%);
    #|  white-space: nowrap;
    #|  border: 0;
    #|}
    #|
    #|.jv-skip-link {
    #|  position: absolute;
    #|  left: -9999px;
    #|  top: var(--selune-sys-space-2);
    #|  z-index: 100;
    #|  min-height: var(--selune-comp-hit-min);
    #|  min-width: var(--selune-comp-hit-min);
    #|  padding: var(--selune-sys-space-3) var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-primary);
    #|  color: var(--selune-sys-color-on-primary);
    #|  border-radius: var(--selune-sys-shape-sm);
    #|  font-weight: 600;
    #|  text-decoration: none;
    #|}
    #|
    #|.jv-skip-link:focus-visible {
    #|  left: var(--selune-sys-space-4);
    #|}
    #|
    #|/* ========================================================================
    #| * Interactive Controls (MD3 Semantic Roles + 9 States + 48x48 Hit Floor)
    #| * ======================================================================== */
    #|.jv-btn,
    #|.jv-nav-link,
    #|.jv-tab,
    #|.jv-menu-item {
    #|  display: inline-flex;
    #|  align-items: center;
    #|  justify-content: center;
    #|  gap: var(--selune-sys-space-2);
    #|  min-width: var(--selune-comp-hit-min);
    #|  min-height: var(--selune-comp-hit-min);
    #|  padding: 0 var(--selune-sys-space-4);
    #|  font-family: var(--selune-sys-font-plain);
    #|  font-size: 0.875rem;
    #|  font-weight: 600;
    #|  line-height: 1.25;
    #|  border-radius: var(--selune-sys-shape-sm);
    #|  cursor: pointer;
    #|  text-decoration: none;
    #|  white-space: nowrap;
    #|  flex-shrink: 0;
    #|  border: 1px solid transparent;
    #|  background-color: var(--selune-comp-btn-outline-bg);
    #|  color: var(--selune-comp-btn-outline-fg);
    #|  transition: none;
    #|}
    #|
    #|.jv-btn-primary {
    #|  background-color: var(--selune-comp-btn-primary-bg);
    #|  color: var(--selune-comp-btn-primary-fg);
    #|  border-color: transparent;
    #|  border-radius: var(--selune-sys-shape-full);
    #|}
    #|
    #|.jv-btn-primary:hover:not(:disabled):not([aria-disabled="true"]) {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|  border-color: var(--selune-sys-color-primary);
    #|}
    #|
    #|.jv-btn-primary:active:not(:disabled):not([aria-disabled="true"]),
    #|.jv-btn-primary[aria-pressed="true"] {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|  border-color: var(--selune-sys-color-on-primary-container);
    #|}
    #|
    #|.jv-btn-tonal {
    #|  background-color: var(--selune-comp-btn-tonal-bg);
    #|  color: var(--selune-comp-btn-tonal-fg);
    #|  border-color: transparent;
    #|}
    #|
    #|.jv-btn-tonal:hover:not(:disabled):not([aria-disabled="true"]) {
    #|  background-color: var(--selune-sys-color-surface-container-highest);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-color: var(--selune-sys-color-outline);
    #|}
    #|
    #|.jv-btn-tonal[aria-pressed="true"],
    #|.jv-btn-tonal[aria-expanded="true"],
    #|.jv-btn-tonal:active:not(:disabled):not([aria-disabled="true"]) {
    #|  background-color: var(--selune-sys-color-secondary);
    #|  color: var(--selune-sys-color-on-secondary);
    #|}
    #|
    #|.jv-btn-outline,
    #|.jv-nav-link {
    #|  background-color: var(--selune-comp-btn-outline-bg);
    #|  color: var(--selune-comp-btn-outline-fg);
    #|  border-color: var(--selune-comp-btn-outline-border);
    #|}
    #|
    #|.jv-btn-outline:hover:not(:disabled):not([aria-disabled="true"]),
    #|.jv-nav-link:hover {
    #|  background-color: var(--selune-sys-color-surface-container-high);
    #|  color: var(--selune-sys-color-on-surface);
    #|}
    #|
    #|.jv-nav-link[aria-current="page"] {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|  border-color: var(--selune-sys-color-primary);
    #|}
    #|
    #|.jv-btn:disabled,
    #|.jv-btn[aria-disabled="true"] {
    #|  background-color: var(--selune-comp-disabled-bg);
    #|  color: var(--selune-comp-disabled-fg);
    #|  border: 1px dashed var(--selune-comp-disabled-border);
    #|  cursor: not-allowed;
    #|}
    #|
    #|.jv-btn[data-state="loading"] {
    #|  background-color: var(--selune-sys-color-tertiary-container);
    #|  color: var(--selune-sys-color-on-tertiary-container);
    #|  border-color: var(--selune-sys-color-tertiary);
    #|}
    #|
    #|.jv-btn[data-state="error"] {
    #|  background-color: var(--selune-sys-color-error-container);
    #|  color: var(--selune-sys-color-on-error-container);
    #|  border-color: var(--selune-sys-color-error);
    #|}
    #|
    #|.jv-icon {
    #|  width: 16px;
    #|  height: 16px;
    #|  flex-shrink: 0;
    #|  display: inline-block;
    #|}
    #|
    #|/* ========================================================================
    #| * Shell Header & Navigation
    #| * ======================================================================== */
    #|.jv-header {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  gap: var(--selune-sys-space-3);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-surface-container-low);
    #|  border-bottom: 1px solid var(--selune-sys-color-outline-variant);
    #|  position: relative;
    #|  z-index: 20;
    #|}
    #|
    #|.jv-brand {
    #|  display: flex;
    #|  align-items: center;
    #|  gap: var(--selune-sys-space-3);
    #|  min-width: 0;
    #|}
    #|
    #|.jv-brand-title {
    #|  font-family: var(--selune-sys-font-headline);
    #|  font-size: 1.25rem;
    #|  font-weight: 600;
    #|  line-height: 1.25;
    #|  color: var(--selune-sys-color-on-surface);
    #|}
    #|
    #|.jv-wordmark {
    #|  font-family: var(--selune-sys-font-display);
    #|  font-size: 2rem;
    #|  font-weight: 600;
    #|  line-height: 1.15;
    #|  letter-spacing: -0.01em;
    #|}
    #|
    #|.jv-nav {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  gap: var(--selune-comp-hit-gap);
    #|}
    #|
    #|.jv-header-actions {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  gap: var(--selune-comp-hit-gap);
    #|  position: relative;
    #|}
    #|
    #|/* ========================================================================
    #| * Experience Surface Mode (Dominant 100dvh Canvas + Bottom Timeline + Inspector)
    #| * ======================================================================== */
    #|.jv-shell-experience {
    #|  display: grid;
    #|  grid-template-rows: auto minmax(0, 1fr);
    #|  min-height: 100dvh;
    #|}
    #|
    #|.jv-exp-workspace {
    #|  display: grid;
    #|  grid-template-columns: minmax(0, 1fr);
    #|  grid-template-rows: minmax(0, 1fr) auto;
    #|  gap: var(--selune-sys-space-3);
    #|  padding: var(--selune-sys-space-3) var(--selune-sys-space-4) var(--selune-sys-space-4);
    #|  min-width: 0;
    #|}
    #|
    #|@media (min-width: 1200px) {
    #|  .jv-shell-experience {
    #|    height: 100dvh;
    #|  }
    #|  .jv-exp-workspace[data-inspector-open="true"] {
    #|    grid-template-columns: minmax(0, 1fr) 340px;
    #|    grid-template-rows: minmax(0, 1fr);
    #|    align-items: stretch;
    #|  }
    #|  .jv-exp-workspace[data-inspector-open="false"] {
    #|    grid-template-columns: minmax(0, 1fr);
    #|    grid-template-rows: minmax(0, 1fr);
    #|  }
    #|  .jv-exp-workspace[data-inspector-open="false"] .jv-inspector {
    #|    display: none;
    #|  }
    #|}
    #|
    #|@media (max-width: 1199px) {
    #|  .jv-exp-workspace[data-inspector-open="false"] .jv-inspector {
    #|    display: none;
    #|  }
    #|}
    #|
    #|.jv-stage-column {
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-3);
    #|  min-width: 0;
    #|  min-height: 0;
    #|}
    #|
    #|.jv-viewport-frame {
    #|  position: relative;
    #|  flex: 1 1 0;
    #|  background-color: var(--selune-sys-color-surface-container-lowest);
    #|  border: 1px solid var(--selune-sys-color-outline-variant);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  overflow: hidden;
    #|  min-height: 220px;
    #|  display: flex;
    #|  align-items: center;
    #|  justify-content: center;
    #|}
    #|
    #|.jv-canvas {
    #|  display: block;
    #|  width: 100%;
    #|  height: 100%;
    #|  object-fit: contain;
    #|}
    #|
    #|.jv-viewport-frame[data-backend="static-fallback"] .jv-canvas,
    #|.jv-viewport-frame[data-hydrated="false"] .jv-canvas {
    #|  display: none;
    #|}
    #|
    #|.jv-static-figure {
    #|  margin: 0;
    #|  width: 100%;
    #|  height: 100%;
    #|  min-height: 0;
    #|  overflow: hidden;
    #|  display: flex;
    #|  flex-direction: column;
    #|  align-items: center;
    #|  justify-content: center;
    #|  padding: var(--selune-sys-space-3);
    #|  gap: var(--selune-sys-space-2);
    #|}
    #|
    #|.jv-viewport-frame[data-hydrated="true"][data-backend="webgpu"] .jv-static-figure,
    #|.jv-viewport-frame[data-hydrated="true"][data-backend="webgl2"] .jv-static-figure {
    #|  display: none;
    #|}
    #|
    #|.jv-preview-img {
    #|  flex: 1 1 auto;
    #|  min-height: 0;
    #|  max-width: 100%;
    #|  max-height: calc(100% - 48px);
    #|  width: auto;
    #|  height: auto;
    #|  object-fit: contain;
    #|  display: block;
    #|  border-radius: var(--selune-sys-shape-sm);
    #|}
    #|
    #|.jv-figure-caption {
    #|  flex-shrink: 0;
    #|  font-size: 0.8125rem;
    #|  line-height: 1.35;
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|  text-align: center;
    #|  overflow-wrap: anywhere;
    #|}
    #|
    #|.jv-viewport-overlay {
    #|  position: relative;
    #|  flex-shrink: 0;
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  gap: var(--selune-sys-space-2);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-surface-container-high);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-radius: var(--selune-sys-shape-md);
    #|}
    #|
    #|.jv-viewport-overlay[hidden] {
    #|  display: none;
    #|}
    #|
    #|.jv-viewport-overlay[data-kind="refusal"] {
    #|  background-color: var(--selune-sys-color-error-container);
    #|  color: var(--selune-sys-color-on-error-container);
    #|}
    #|
    #|.jv-viewport-overlay[data-kind="recovery"] {
    #|  background-color: var(--selune-sys-color-warning-container);
    #|  color: var(--selune-sys-color-on-warning-container);
    #|}
    #|
    #|.jv-overlay-actions {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  gap: var(--selune-sys-space-2);
    #|}
    #|
    #|/* ========================================================================
    #| * Timeline Bar (48x48 Touch Targets, >=8px Gap, Material Range Slider)
    #| * ======================================================================== */
    #|.jv-timeline {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  gap: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  background-color: var(--selune-sys-color-surface-container);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  min-width: 0;
    #|}
    #|
    #|.jv-timeline-controls {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  gap: var(--selune-comp-hit-gap);
    #|}
    #|
    #|.jv-timeline-controls .jv-btn {
    #|  padding: 0 var(--selune-sys-space-3);
    #|}
    #|
    #|.jv-scrubber-wrap {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  gap: var(--selune-comp-hit-gap);
    #|  flex: 1 1 280px;
    #|  min-width: 0;
    #|}
    #|
    #|.jv-scrubber {
    #|  flex: 1 1 110px;
    #|  min-width: 112px;
    #|  min-height: var(--selune-comp-hit-min);
    #|  height: var(--selune-comp-hit-min);
    #|  margin: 0;
    #|  background: transparent;
    #|  cursor: pointer;
    #|  accent-color: var(--selune-sys-color-primary);
    #|  -webkit-appearance: none;
    #|  appearance: none;
    #|}
    #|
    #|.jv-scrubber::-webkit-slider-runnable-track {
    #|  height: 8px;
    #|  border-radius: var(--selune-sys-shape-full);
    #|  background-color: var(--selune-sys-color-surface-container-lowest);
    #|  border: 1px solid var(--selune-sys-color-outline);
    #|}
    #|
    #|.jv-scrubber::-webkit-slider-thumb {
    #|  -webkit-appearance: none;
    #|  appearance: none;
    #|  box-sizing: border-box;
    #|  width: 48px;
    #|  height: 48px;
    #|  margin-top: -21px;
    #|  border-radius: var(--selune-sys-shape-full);
    #|  background-color: var(--selune-sys-color-primary);
    #|  border: 12px solid transparent;
    #|  background-clip: content-box;
    #|}
    #|
    #|.jv-scrubber::-moz-range-track {
    #|  height: 8px;
    #|  border-radius: var(--selune-sys-shape-full);
    #|  background-color: var(--selune-sys-color-surface-container-lowest);
    #|  border: 1px solid var(--selune-sys-color-outline);
    #|}
    #|
    #|.jv-scrubber::-moz-range-thumb {
    #|  box-sizing: border-box;
    #|  width: 48px;
    #|  height: 48px;
    #|  border-radius: var(--selune-sys-shape-full);
    #|  background-color: var(--selune-sys-color-primary);
    #|  border: 12px solid transparent;
    #|  background-clip: content-box;
    #|}
    #|
    #|.jv-time-readout {
    #|  color: var(--selune-sys-color-on-surface);
    #|  white-space: nowrap;
    #|  font-size: 0.8125rem;
    #|}
    #|
    #|.jv-scene-status {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  gap: var(--selune-sys-space-2) var(--selune-sys-space-4);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-surface-container-low);
    #|  border-radius: var(--selune-sys-shape-sm);
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|  font-size: 0.875rem;
    #|}
    #|
    #|.jv-status-item {
    #|  display: inline-flex;
    #|  align-items: center;
    #|  gap: var(--selune-sys-space-2);
    #|  min-width: 0;
    #|}
    #|
    #|/* ========================================================================
    #| * Collapsible Inspector Pane (Container Queries, Tabs, VirtualList, Form)
    #| * ======================================================================== */
    #|.jv-inspector {
    #|  container-type: inline-size;
    #|  container-name: inspector;
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-3);
    #|  padding: var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-surface-container-low);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  min-width: 0;
    #|  overflow-y: auto;
    #|}
    #|
    #|.jv-tablist {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  gap: var(--selune-comp-hit-gap);
    #|  padding-bottom: var(--selune-sys-space-2);
    #|  border-bottom: 1px solid var(--selune-sys-color-outline-variant);
    #|}
    #|
    #|.jv-tab {
    #|  background-color: var(--selune-sys-color-surface-container);
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|  border-color: var(--selune-sys-color-outline);
    #|  padding: 0 var(--selune-sys-space-3);
    #|}
    #|
    #|.jv-tab[aria-selected="true"] {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|  border-color: var(--selune-sys-color-primary);
    #|}
    #|
    #|.jv-tabpanel {
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-3);
    #|  min-width: 0;
    #|}
    #|
    #|.jv-tabpanel[hidden] {
    #|  display: none;
    #|}
    #|
    #|.jv-panel-heading {
    #|  font-size: 1rem;
    #|  font-weight: 600;
    #|  margin-top: var(--selune-sys-space-4);
    #|  margin-bottom: var(--selune-sys-space-1);
    #|}
    #|
    #|.jv-panel-heading:first-child {
    #|  margin-top: 0;
    #|}
    #|
    #|.jv-kv-list {
    #|  display: grid;
    #|  grid-template-columns: auto minmax(0, 1fr);
    #|  gap: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  margin: 0;
    #|}
    #|
    #|.jv-kv-list dt {
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|  font-size: 0.875rem;
    #|}
    #|
    #|.jv-kv-list dd {
    #|  margin: 0;
    #|  color: var(--selune-sys-color-on-surface);
    #|  font-size: 0.875rem;
    #|  overflow-wrap: anywhere;
    #|}
    #|
    #|@container inspector (max-width: 340px) {
    #|  .jv-kv-list {
    #|    grid-template-columns: minmax(0, 1fr);
    #|  }
    #|}
    #|
    #|.jv-link-row {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  gap: var(--selune-comp-hit-gap);
    #|}
    #|
    #|/* ========================================================================
    #| * Canonical 10-Value Evidence Badges (Trust-Hue Separation + Shape + Word)
    #| * ======================================================================== */
    #|.jv-badge-grid {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  gap: var(--selune-sys-space-2);
    #|  list-style: none;
    #|  margin: 0;
    #|  padding: 0;
    #|}
    #|
    #|.jv-badge {
    #|  display: inline-flex;
    #|  align-items: center;
    #|  gap: 6px;
    #|  padding: 4px 10px;
    #|  border-radius: var(--selune-sys-shape-xs);
    #|  font-family: var(--selune-sys-font-mono);
    #|  font-size: 0.75rem;
    #|  font-weight: 600;
    #|  line-height: 1.33;
    #|  border: 1px solid transparent;
    #|}
    #|
    #|.jv-badge-proved {
    #|  background-color: var(--selune-sys-color-primary-container);
    #|  color: var(--selune-sys-color-on-primary-container);
    #|  border-color: var(--selune-sys-color-primary);
    #|}
    #|
    #|.jv-badge-passed {
    #|  background-color: var(--selune-sys-color-secondary-container);
    #|  color: var(--selune-sys-color-on-secondary-container);
    #|  border-color: var(--selune-sys-color-secondary);
    #|}
    #|
    #|.jv-badge-inconclusive {
    #|  background-color: var(--selune-sys-color-warning-container);
    #|  color: var(--selune-sys-color-on-warning-container);
    #|  border-color: var(--selune-sys-color-warning);
    #|}
    #|
    #|.jv-badge-failure {
    #|  background-color: var(--selune-sys-color-error-container);
    #|  color: var(--selune-sys-color-on-error-container);
    #|  border-color: var(--selune-sys-color-error);
    #|}
    #|
    #|/* ========================================================================
    #| * VirtualList, Form, Popover Menu, Dialog Modal, Toast
    #| * ======================================================================== */
    #|.jv-vlist {
    #|  max-height: 220px;
    #|  overflow-y: auto;
    #|  background-color: var(--selune-sys-color-surface-container);
    #|  border-radius: var(--selune-sys-shape-sm);
    #|  padding: var(--selune-sys-space-2);
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-2);
    #|}
    #|
    #|.jv-vlist-row {
    #|  display: flex;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  gap: var(--selune-sys-space-2);
    #|  min-height: var(--selune-comp-hit-min);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  background-color: var(--selune-sys-color-surface-container-high);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-radius: var(--selune-sys-shape-xs);
    #|  font-size: 0.875rem;
    #|}
    #|
    #|.jv-vlist-row[aria-selected="true"] {
    #|  background-color: var(--selune-sys-color-secondary-container);
    #|  color: var(--selune-sys-color-on-secondary-container);
    #|}
    #|
    #|.jv-form {
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-3);
    #|}
    #|
    #|.jv-field {
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-1);
    #|}
    #|
    #|.jv-label {
    #|  font-size: 0.875rem;
    #|  font-weight: 600;
    #|  color: var(--selune-sys-color-on-surface);
    #|}
    #|
    #|.jv-input {
    #|  min-width: var(--selune-comp-hit-min);
    #|  min-height: var(--selune-comp-hit-min);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  background-color: var(--selune-sys-color-surface-container-lowest);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border: 1px solid var(--selune-sys-color-outline);
    #|  border-radius: var(--selune-sys-shape-xs);
    #|  font-family: var(--selune-sys-font-mono);
    #|  font-size: 0.875rem;
    #|}
    #|
    #|.jv-input[aria-invalid="true"] {
    #|  border-color: var(--selune-sys-color-error);
    #|}
    #|
    #|.jv-field-error {
    #|  color: var(--selune-sys-color-on-error-container);
    #|  background-color: var(--selune-sys-color-error-container);
    #|  padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  border-radius: var(--selune-sys-shape-xs);
    #|  font-size: 0.875rem;
    #|  overflow-wrap: anywhere;
    #|  word-break: break-word;
    #|}
    #|
    #|.jv-field-error[hidden] {
    #|  display: none;
    #|}
    #|
    #|.jv-popover {
    #|  position: absolute;
    #|  top: calc(100% + var(--selune-comp-hit-gap));
    #|  right: 0;
    #|  min-width: 240px;
    #|  padding: var(--selune-sys-space-2);
    #|  background-color: var(--selune-sys-color-surface-container-highest);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  box-shadow: var(--selune-sys-elevation-4);
    #|  z-index: 40;
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-comp-hit-gap);
    #|}
    #|
    #|.jv-popover[hidden] {
    #|  display: none;
    #|}
    #|
    #|.jv-menu-item {
    #|  width: 100%;
    #|  justify-content: flex-start;
    #|  background-color: var(--selune-sys-color-surface-container-high);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-color: transparent;
    #|}
    #|
    #|.jv-menu-item:hover,
    #|.jv-menu-item[data-active="true"] {
    #|  background-color: var(--selune-sys-color-secondary-container);
    #|  color: var(--selune-sys-color-on-secondary-container);
    #|}
    #|
    #|.jv-dialog {
    #|  padding: var(--selune-sys-space-5);
    #|  max-width: min(520px, calc(100vw - 32px));
    #|  width: 100%;
    #|  background-color: var(--selune-sys-color-surface-container-highest);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border: none;
    #|  border-radius: var(--selune-sys-shape-lg);
    #|  box-shadow: var(--selune-sys-elevation-5);
    #|}
    #|
    #|.jv-dialog::backdrop {
    #|  background-color: var(--selune-sys-backdrop-scrim);
    #|}
    #|
    #|.jv-dialog-header {
    #|  display: flex;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  gap: var(--selune-sys-space-3);
    #|  margin-bottom: var(--selune-sys-space-4);
    #|}
    #|
    #|.jv-dialog-actions {
    #|  display: flex;
    #|  flex-wrap: wrap;
    #|  justify-content: flex-end;
    #|  gap: var(--selune-comp-hit-gap);
    #|  margin-top: var(--selune-sys-space-4);
    #|}
    #|
    #|.jv-toast-region {
    #|  position: fixed;
    #|  bottom: var(--selune-sys-space-4);
    #|  right: var(--selune-sys-space-4);
    #|  z-index: 50;
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-2);
    #|  max-width: min(400px, calc(100vw - 32px));
    #|}
    #|
    #|.jv-toast {
    #|  padding: var(--selune-sys-space-3) var(--selune-sys-space-4);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  background-color: var(--selune-sys-color-surface-container-highest);
    #|  color: var(--selune-sys-color-on-surface);
    #|  box-shadow: var(--selune-sys-elevation-3);
    #|  font-size: 0.875rem;
    #|}
    #|
    #|/* ========================================================================
    #| * Operate Surface Mode (Flat Tonal Workbench, 16px outer, 12-16px gutters)
    #| * ======================================================================== */
    #|.jv-operate-main {
    #|  display: grid;
    #|  grid-template-columns: minmax(0, 1fr);
    #|  gap: var(--selune-sys-space-4);
    #|  padding: var(--selune-sys-space-4);
    #|}
    #|
    #|@media (min-width: 840px) {
    #|  .jv-operate-main {
    #|    grid-template-columns: minmax(0, 2fr) minmax(300px, 1fr);
    #|    align-items: stretch;
    #|  }
    #|  .jv-operate-main .jv-inspector {
    #|    overflow-y: visible;
    #|    padding-bottom: var(--selune-sys-space-5);
    #|  }
    #|}
    #|
    #|.jv-pane {
    #|  background-color: var(--selune-sys-color-surface-container-low);
    #|  border-radius: var(--selune-sys-shape-md);
    #|  padding: var(--selune-sys-space-4);
    #|  display: flex;
    #|  flex-direction: column;
    #|  gap: var(--selune-sys-space-3);
    #|  min-width: 0;
    #|}
    #|
    #|.jv-table-wrap {
    #|  overflow-x: auto;
    #|  max-width: 100%;
    #|}
    #|
    #|.jv-table {
    #|  width: 100%;
    #|  border-collapse: collapse;
    #|  font-size: 0.875rem;
    #|  font-variant-numeric: tabular-nums;
    #|}
    #|
    #|.jv-table th {
    #|  position: sticky;
    #|  top: 0;
    #|  text-align: left;
    #|  padding: var(--selune-sys-space-3);
    #|  background-color: var(--selune-sys-color-surface-container-high);
    #|  color: var(--selune-sys-color-on-surface);
    #|  border-bottom: 1px solid var(--selune-sys-color-outline);
    #|}
    #|
    #|.jv-table td {
    #|  padding: var(--selune-sys-space-3);
    #|  border-bottom: 1px solid var(--selune-sys-color-outline-variant);
    #|  color: var(--selune-sys-color-on-surface);
    #|}
    #|
    #|/* ========================================================================
    #| * Read Surface Mode (Single 65-75ch Column, 32-48px Heading Separation)
    #| * ======================================================================== */
    #|.jv-read-main {
    #|  max-width: 72ch;
    #|  margin: 0 auto;
    #|  padding: var(--selune-sys-space-6) var(--selune-sys-space-4) var(--selune-sys-space-8);
    #|}
    #|
    #|.jv-read-main h1 {
    #|  font-size: var(--selune-sys-typescale-headline-size);
    #|  margin-bottom: var(--selune-sys-space-4);
    #|}
    #|
    #|.jv-read-main h2 {
    #|  font-size: var(--selune-sys-typescale-title-size);
    #|  margin-top: 40px;
    #|  margin-bottom: var(--selune-sys-space-3);
    #|}
    #|
    #|.jv-read-main p {
    #|  margin-top: 0;
    #|  margin-bottom: var(--selune-sys-space-4);
    #|  color: var(--selune-sys-color-on-surface);
    #|}
    #|
    #|.jv-read-main .jv-table-wrap {
    #|  margin-bottom: var(--selune-sys-space-5);
    #|}
    #|
    #|.jv-read-figure {
    #|  margin: var(--selune-sys-space-5) 0;
    #|  padding: var(--selune-sys-space-4);
    #|  background-color: var(--selune-sys-color-surface-container-low);
    #|  border-radius: var(--selune-sys-shape-md);
    #|}
    #|
    #|.jv-read-figure figcaption {
    #|  margin-top: var(--selune-sys-space-3);
    #|  font-size: 0.875rem;
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|}
    #|
    #|/* ========================================================================
    #| * Persuade Surface Mode (Single Clear Primary Action, Zero Competing CTAs)
    #| * ======================================================================== */
    #|.jv-persuade-main {
    #|  max-width: 960px;
    #|  margin: 0 auto;
    #|  padding: var(--selune-sys-space-7) var(--selune-sys-space-4);
    #|  display: grid;
    #|  grid-template-columns: minmax(0, 1fr);
    #|  gap: var(--selune-sys-space-6);
    #|}
    #|
    #|@media (min-width: 840px) {
    #|  .jv-persuade-main {
    #|    grid-template-columns: minmax(0, 1fr) minmax(0, 1.15fr);
    #|    align-items: center;
    #|  }
    #|}
    #|
    #|.jv-persuade-copy {
    #|  display: flex;
    #|  flex-direction: column;
    #|  align-items: flex-start;
    #|  gap: var(--selune-sys-space-4);
    #|}
    #|
    #|.jv-persuade-copy p {
    #|  margin: 0;
    #|  max-width: 65ch;
    #|  color: var(--selune-sys-color-on-surface-variant);
    #|}
    #|
    #|/* ========================================================================
    #| * Phone Compact / Landscape Tuning (P1-P3 Zero Overflow)
    #| * ======================================================================== */
    #|@media (max-width: 1199px) {
    #|  .jv-viewport-frame {
    #|    flex: 0 0 auto;
    #|    min-height: 220px;
    #|    height: min(44dvh, 360px);
    #|  }
    #|}
    #|
    #|@media (max-width: 599px) {
    #|  .jv-header {
    #|    padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  }
    #|  .jv-exp-workspace {
    #|    padding: var(--selune-sys-space-2) var(--selune-sys-space-3) var(--selune-sys-space-4);
    #|  }
    #|  .jv-timeline {
    #|    padding: var(--selune-sys-space-2) var(--selune-sys-space-3);
    #|  }
    #|  .jv-viewport-frame {
    #|    flex: 0 0 auto;
    #|    min-height: 220px;
    #|    height: 260px;
    #|  }
    #|}
    #|
    #|@media (max-height: 440px) and (max-width: 900px) {
    #|  .jv-viewport-frame {
    #|    flex: 0 0 auto;
    #|    min-height: 170px;
    #|    height: 196px;
    #|  }
    #|}
    #|
  css
}
