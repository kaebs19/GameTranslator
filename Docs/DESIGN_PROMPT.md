# Design prompt: first launch (splash + 3 onboarding screens) and icons

Paste the prompt below into your design tool (Figma AI, Midjourney, v0, Galileo, …). It is in English
because design tools follow English best; the Arabic text to put on the screens is inside it as is.

---

## Prompt 1: the 4 screens

```
Design 4 mobile screens for an iPhone app called "مترجم الألعاب" (Game Translator).
The app reads English text in video games (subtitles, menus, missions) and shows an Arabic
translation, on-device and private. Audience: Arabic-speaking gamers, 14–35.

FORMAT
- iPhone 17 Pro, 402×874 pt (export @3x: 1206×2622 px). Respect the Dynamic Island and the home indicator.
- Arabic first, right-to-left layout: text aligned right, back/next arrows mirrored, page dots read right to left.
- Font: SF Arabic (system). Titles bold 34 pt, body regular 17 pt, captions 13 pt.
- Make every screen in TWO versions: Light mode and Dark mode.

COLORS (use exactly these)
- Dark mode:  background #0A1020, card #131B30, raised card #1D2743, border #2C385A,
              text #F4F6FF, secondary text #A7B1CF, accent #9A8CFF
- Light mode: background #F4F6FB, card #FFFFFF, raised card #ECEFF7, border #D5DBEA,
              text #0F1529, secondary text #4A5472, accent #5541D9
- Brand gradient (buttons, highlights, both modes): #3D63F5 → #7C4DEB → #EC4899
- Success #34D399 (dark) / #047857 (light)
- Primary buttons: full-width, 56 pt tall, corner radius 18, gradient #3D63F5 → #7C4DEB, white text.
- Cards: corner radius 18, 1 pt border, generous padding (16–20 pt).

STYLE
Modern, calm, premium, a little playful. Rounded shapes, soft glows of the brand gradient behind
illustrations, no clutter. NO real game names, characters, logos, controllers of a specific brand,
or screenshots of real games — use invented, generic game scenes only.

SCREEN 1 — SPLASH
- Centered app logo: a rounded game controller filled with the brand gradient (blue → violet → pink),
  a two-way arrow "⇄" in the middle (translation), four colored face buttons (yellow, red, green, cyan),
  and a small speech-bubble tail under it.
- Under the logo: "مترجم الألعاب" bold 28 pt.
- Nothing else. Plain background color. It must look identical to the system launch screen, so the
  logo stays exactly centered.

SCREEN 2 — ONBOARDING 1 (what it does)
- Top-left: "تخطَّ" text button.
- Illustration (upper half): a stylized TV/monitor showing an invented game scene at night; at the
  bottom of the game screen an English subtitle "Follow me, we're almost there." morphs (with a soft
  gradient sparkle) into the Arabic "اتبعني، اقتربنا." in a dark rounded box.
- Title: "ترجم أي لعبة إلى العربية"
- Body: "الحوار والقوائم والمهمات، تُقرأ بالإنجليزية وتظهر لك بالعربية خلال لحظة."
- Page dots (3), first active. Primary button: "التالي".

SCREEN 3 — ONBOARDING 2 (three ways)
- Title: "ثلاث طرق للترجمة"
- Three stacked cards, each with an icon tile (34 pt rounded square, tinted background), a title and
  one line:
  1. Icon: camera viewfinder — "صوّر الشاشة" — "صورة واحدة لشاشة التلفزيون، والترجمة فوقها فورًا. مجانًا."
     Add a small green pill badge "مجاني".
  2. Icon: live camera with motion lines — "الكاميرا المباشرة" — "وجّه الجوال إلى الشاشة وتابع الترجمة وأنت تلعب."
  3. Icon: phone with broadcast waves — "ألعاب الجوال" — "ابدأ بث الشاشة، وتُجمع الترجمة سطرًا بسطر."
- Small caption under the cards: "٣٠ دقيقة من الترجمة المباشرة مجانًا كل يوم."
- Page dots, second active. Primary button: "التالي".

SCREEN 4 — ONBOARDING 3 (privacy + start)
- Illustration: a shield with a lock, soft brand-gradient glow, small floating Arabic and English
  letters around it.
- Title: "خصوصيتك أولًا"
- Three short points with check icons:
  • "القراءة والترجمة على جهازك."
  • "لا تُحفظ صورك، ولا حساب ولا إعلانات."
  • "الترجمة المحسّنة اختيارية، ولا تعمل إلا إذا فعّلتها."
- Page dots, third active. Primary button: "ابدأ".

Deliver: 8 frames (4 screens × light/dark), consistent spacing on an 8 pt grid, plus a small
component sheet (button, card, icon tile, page dots, badge) in both modes.
```

---

## Prompt 2: the icons

```
Design a set of 20 UI icons for the iPhone app "مترجم الألعاب" (Game Translator).

STYLE
- Matches Apple SF Symbols: 24×24 pt grid, 2 pt rounded strokes (line style), rounded caps and
  joins, optical size balanced, no tiny details, readable at 20 pt.
- Each icon in two variants: "line" (outline, for unselected) and "fill" (for selected / in tiles).
- Single color (they are tinted in code). Show them on: dark #0A1020 and light #F4F6FB, tinted
  with accent #9A8CFF (dark) / #5541D9 (light), and once inside a 34 pt rounded-square tile filled
  with the brand gradient #3D63F5 → #7C4DEB → #EC4899 with a white glyph.
- No brand logos, no specific console controllers (keep controllers generic and rounded).
- Deliver SVG (and a symbol template for Xcode if possible), named exactly as below.

TAB BAR (5)
1. tab-home — generic rounded game controller
2. tab-instant — camera viewfinder corners with a small spark (instant photo)
3. tab-devices — phone next to a laptop/monitor
4. tab-history — clock with a counter-clockwise arrow
5. tab-settings — gear

FEATURES (8)
6. snapshot — camera shutter with a screen outline inside
7. live-camera — camera with two small motion lines
8. photo-pick — two stacked photos
9. latest-screenshot — phone outline with a corner-crop mark
10. phone-game — phone with broadcast waves on both sides
11. translate — "A" and "ع" with a two-way arrow between them
12. enhanced — sparkles (three stars, different sizes)
13. subtitles-box — dashed rounded rectangle with two text lines inside (the reading box)

STATUS & SUBSCRIPTION (7)
14. languages — closed book with "ع" on the cover
15. pro — star inside a rounded badge
16. free-time — clock with a small gift ribbon
17. privacy — shield with a lock
18. ready — check mark in a circle
19. attention — exclamation mark in a rounded triangle
20. share — square with an up arrow
```

---

## Notes for using the designs in the app
- The splash must match the launch screen exactly (same background color and logo position). The app
  fades the name in under the logo after launch.
- Text in the designs is final copy. The current introduction's second page still describes the TV
  setup, which the App Store version no longer has: screens 3 and 4 above replace it.
- Icons go in `GameTranslator/Resources/Assets.xcassets` as Symbol Images (SVG from the SF Symbols app
  template) so they can be tinted and sized like system symbols.
