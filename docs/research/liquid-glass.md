# Liquid Glass on macOS 26/27 — build notes (research 2026-12-15)

Sources: developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass,
github.com/conorluddy/LiquidGlassReference, WWDC26 session 269.

## Rules
1. Standard NavigationSplitView, toolbar, List(.sidebar) on the macOS 27 SDK; glass comes from the system.
   glassEffect only on custom floating controls, never on rows/content. Never glass on glass.
2. Sibling custom glass inside GlassEffectContainer(spacing:); morph with glassEffectID + @Namespace + animation.
3. System text styles + SF Symbols. Toolbar groups split by ToolbarSpacer; icons with accessibility labels;
   only the one primary action uses .glassProminent.
4. Set scrollEdgeEffectStyle explicitly (.soft had bugs; .automatic may resolve differently on SDK 27).
   backgroundExtensionEffect() for content beside the sidebar.
5. Motion: .smooth default, .snappy for quick UI, .bouncy rarely; respect Reduce Motion.
6. Respect Reduce Transparency / Increase Contrast; concentric radii (ConcentricRectangle);
   dim custom chrome with @Environment(\.appearsActive); template menu bar glyph; compact panel with Quit.

## APIs
glassEffect(_ glass: Glass = .regular, in: some Shape, isEnabled:) — Glass: .regular .clear .tint(_) .interactive()
GlassEffectContainer(spacing:) · glassEffectID(_:in:) · glassEffectUnion(id:namespace:)
.buttonStyle(.glass / .glassProminent) · ToolbarSpacer(.fixed/.flexible) · safeAreaBar(edge:...)

## Build without Xcode
- .app via SwiftPM + package script (see Dimillian/skills macos-spm-app-packaging). LSUIElement for menu bar.
- Share extension: separate executable in App.app/Contents/PlugIns/X.appex, NSExtension Info.plist keys,
  must be sandboxed (entitlements), register with `pluginkit -a`. Unproven without Xcode; fallback = Services menu.
- Hotkey: sindresorhus/KeyboardShortcuts (MIT) or Carbon RegisterEventHotKey.
- Not verified: MenuBarExtra(.window) glass details, Apple app motion specifics.
