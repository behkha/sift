# Design inspiration (Pinterest via signed-in Chrome, grids only, 2026-12-15)

Pins: https://nl.pinterest.com/pin/<id>/
- 497507090112613411 Now Playing widget, Liquid Glass Tahoe: small glass card, one control row, big primary type -> menu bar panel scale.
- 628252216822227773 Monochrome time tracker popover: hierarchy by type weight, one accent -> one-key triage.
- 1096345103076623967 Menu bar focus popover: title row, short list, bottom action row -> panel density.
- 825988387960028661 Quark minimal sidebar: text-only items, one selected state -> 5-Intent sidebar.
- 890164682595516454 Inbox list+detail; 277956608248751777 light 3-pane Mac mail -> main window baseline.
- 1055179387690968714 / ...710 Matter read-later; 999165867351428685 immersive article -> serif detail + Briefs reading.
Not reached: Dribbble, Mobbin, Refero, Godly.

## Directions
A Mail-like three-pane (familiar, scales; generic).
B Single-card triage (fastest, distinctive; weak for browsing).
C Spotlight-style command surface (keyboard-first; hides structure).
D Editorial digest (Briefs first; most design work).
Likely hybrid: B for menu bar panel, A or D for main window.

## Avoid
Body text on busy glass; iridescent/pastel card stacks; unlabeled circular icon rows;
dashboard stat tiles; glass on every layer (keep to sidebar, toolbar, floating panels).

## Pass 2 (Fable, 2026-12-15, 22 pins opened full size, 13 kept; sizes are estimates)
Pins: https://www.pinterest.com/pin/<id>/
- Today: 725220346217407013 numbered list (grey numeral column, hairlines); 414823815701145269 Saydraft grey borderless cards, keycap chips; 283797214008115827 serif measure ~60-65ch, leading ~1.6.
- Three-pane: 1096345103076141642 PromptVault (right-aligned grey counts, 3-line rows, one blue primary + shortcut hints); 212302569978285434 inset rounded selected row.
- Triage: 352054895896720808 Dial (chosen chip = 2px ring + gap; footer quiet text left, pill right); 1100989440179241946 + 92323861107726486 peeking card stack (offset, narrower, blurred); 569494315394299806 popover 6-8pt under menu bar; 876583514988552169 caught-up empty state (glyph, semibold line, grey line).
- Capture/toast: 497507090112651618 capsule field + separate panel, top-edge highlight; 414823815701145269 capsule toast overlapping window top-right.
- Dark: 387661480448222761 three-step dark (sidebar, inset content, raised), neutral grey selection; 350577152266528824 solid content beside glass reads well.
Refinements that fit the approved design: inset ~8pt selected row r8; selected blue row all-white text stepped opacity; concentric radii (inner = outer - padding); glass edge = 1px light top highlight, no dark outline; dark = Apple system colours, hairlines white ~8%.
Avoid: glass content cards on gradients, rainbow/stripe toasts, empty-state mascots, purple glass dashboards.
Not verified: spring motion (stills only), segmented switch refs, native glass toast.
