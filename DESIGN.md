# Design System — Akouo

## Direction & Craft Bar
- **Visual World:** Native macOS Sequoia utility canon (`The usual`), held to the craft bar of **Wispr Flow** and **Superwhisper**.
- **Platform:** 100% native macOS 14+ (Apple Silicon), SwiftUI + AppKit (`NavigationSplitView`, `MenuBarExtra(.window)`, `NSWindow`, `NSPanel`).
- **Appearance:** First-class **Light Mode** and **Dark Mode**, strictly driven by macOS semantic system colors (`NSColor` / `Color`).

## Color & Surface Tokens (`App/DesignSystem.swift`)
- **Canvas (`AkouoTheme.windowBackground`):** `Color(nsColor: .windowBackgroundColor)`
- **Card Surface (`AkouoTheme.cardBackground`):** `Color(nsColor: .controlBackgroundColor)`
- **Subtle Recessed Fill (`AkouoTheme.subtleFill`):** `Color.primary.opacity(0.04)`
- **Hairline Separator (`AkouoTheme.hairline`):** `Color(nsColor: .separatorColor).opacity(0.55)`
- **Interactive Accent (`AkouoTheme.accent`):** `Color.accentColor` (macOS System Blue default, adapts to user macOS accent preference)
- **Semantic State Colors:**
  - Ready / Local Verified: `Color(nsColor: .systemGreen)`
  - Attention / Voice Edit / Permissions: `Color(nsColor: .systemOrange)`
  - Error / Load Failure: `Color(nsColor: .systemRed)`
  - App Category Icon Tints: Email (`orange`), Work Messaging (`teal`), Personal Messaging (`green`), Code & Terminal (`indigo`), Docs & General (`blue`).

## Typography
- **UI & Body:** Native San Francisco (`SF Pro`) via SwiftUI `.system(size:weight:)`:
  - Page Titles: `22pt` Semibold
  - Section Titles: `13pt` Semibold
  - Primary Row Labels / Dictation Body: `13pt` Regular / Medium
  - Secondary Descriptions: `11.5pt–12.5pt` `.secondary`
- **Data, Hotkeys & Telemetry:** `SF Mono` (`design: .monospaced`) with `.monospacedDigit()` for keycaps (`Fn`, `Right ⌥`), timestamps, model sizes (`≈ 610 MB`, `≈ 1.1 GB`), quantization tags, and recording timer.

## Layout & Component Grammar
- **Main Window (`MainWindowView` in `App/SettingsView.swift`):** Resizable `920×640` (min `760×540`) `NavigationSplitView` with `214pt` translucent macOS sidebar (`Home`, `Dictionary`, `App Styles`, `Models`, `Settings`) and pinned bottom `100% On-Device` privacy footer.
- **Grouped Cards (`SectionCard`):** `12pt` continuous corner radius, `0.85pt` hairline border, `16pt` horizontal padding, `CardDivider` inset dividers; never nested cards.
- **Menu Bar Popover (`MenuContent` in `App/MenuContent.swift`):** `320pt` native `.menuBarExtraStyle(.window)` popover with live status header, quick toggles, recent dictations with 1-click `CopyConfirmationButton`, and hover-highlighted action rows.
- **Onboarding (`OnboardingView`):** `520×440` guided 4-step sheet (`Mic` → `Accessibility` → `Fn Key` → `Ready`) with live permission polling, interactive dictation sandbox, and optional Smart Formatting download card.
- **About (`AboutView`):** `420×430` window with `AkouoAppGlyph`, version & MIT badge, and structured open-weights attribution cards.
- **Floating Indicator (`IndicatorPanel`):** Borderless non-activating bottom-edge HUD capsule harmonized to macOS system blue/sky/indigo for recording, emerald for hands-free lock, and warm amber for Voice Edit, honoring `@Environment(\.accessibilityReduceMotion)`.
