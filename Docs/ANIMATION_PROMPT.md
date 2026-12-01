# برومبت Claude Design: رسوم متحركة (Lottie JSON) لشرح الإعداد

انسخ القسم الإنجليزي كاملًا في Claude Design. الأداة تتبع الإنجليزية أفضل، والنصوص العربية مكتوبة داخله كما هي.
أرسل الطلب على دفعات (3 أو 4 رسوم في كل مرة) إن كانت النتيجة طويلة.

عند الاستلام: ضع الملفات في `GameTranslator/Resources/Animations/` بالأسماء نفسها. التطبيق يعرضها في صفحة الشرح «؟» وفي معالج الإعداد، ويكتب النص تحت كل رسم من ملف الترجمة، فلا نص داخل الرسوم.

---

```
Create a set of 12 short looping explainer animations, exported as Lottie JSON (bodymovin), for an
iPhone app called "مترجم الألعاب" (Game Translator). The app helps Arabic-speaking gamers: the phone
reads the English subtitles of a console game and shows the Arabic translation on the TV.
Each animation explains ONE setup step to a beginner, with no words: the app shows the caption
under it. Think of Apple's own setup animations: calm, clear, one idea at a time.

TECHNICAL RULES (lottie-ios must play them perfectly)
- Lottie JSON, version 5.x, 30 fps, 6–8 seconds, seamless loop (last frame = first frame).
- Artboard 720 × 480 (3:2). Keep important content inside a 640 × 400 safe area.
- Transparent background.
- Shape layers only: no image assets, no fonts or text layers, no expressions, no effects, no
  masks with feathering, no 3D layers, no blend modes. Simple trim paths, position, scale,
  rotation, opacity and shape morphs are fine.
- Each file under 120 KB. Name layers in English (e.g. "tv", "phone", "highlight").
- Text on screens (menus, codes, subtitles) is drawn as abstract rounded bars and dots, never letters.
  Digits for codes may be simple drawn shapes, not a font.
- Right-to-left reading: lists and menus are aligned right; things progress from right to left.

COLORS (must read well on both dark #0A1020 and light #F4F6FB app backgrounds)
- Device bodies (TV, phone, remote, controller): #1D2743 with a 2 px stroke #2C385A
- Device screens: #0F1529; content bars on screens: #A7B1CF (secondary) and #F4F6FF (primary)
- Highlight / focus / finger tap: brand gradient #3D63F5 → #7C4DEB → #EC4899 (or solid #7C4DEB)
- Success check: #34D399. Waves / connection lines: #9A8CFF
- Arabic subtitle box: #0A1020 at 85 % opacity, with bright bars inside; English subtitle bars: #A7B1CF

STYLE
Flat, rounded, friendly, premium. Generous spacing, soft ease-in-out motion (no bounces over 10 %),
subtle shadows as darker shapes. Hands appear as a simple rounded finger or a soft circular tap ripple.
NO real brands: no PlayStation, Xbox, Samsung, LG, Google, Apple logos or button symbols (no △○×□),
no real games or characters. The console is a generic rounded box with a light strip; the controller is
a generic rounded gamepad; the TV is a thin bezel screen on a small stand; the phone is a modern
rounded phone without a notch shape that copies a real model.

THE 12 ANIMATIONS (file name — what happens, second by second)

1. 01-choose-tv.json — Which TV do you have?
   Three TVs side by side. 0–2 s they appear one by one (right to left). 2–4 s the right TV shows a
   generic app-store bag icon (Android TV), the middle TV shows a screen-with-waves icon (any AirPlay TV),
   the left TV shows a phone icon only (no TV needed). 4–7 s a highlight ring moves across them, resting
   briefly on each. Loop.

2. 02-console-remote-play.json — Turn on remote play on the console
   A TV shows a settings menu (right-aligned rows of bars with small square icons). 0–3 s a focus
   highlight moves down: row "settings" → opens a sub-list → row "system" → row "remote play".
   3–5 s a toggle on that row slides on and turns gradient. 5–7 s a small success check pops. Loop.

3. 03-second-account.json — Add a second account
   On the TV: one round avatar (filled). 0–2 s a dashed avatar with "+" appears next to it. 2–4 s it fills
   in with a different color. 4–6 s a thin line connects the new avatar to a phone that slides in from
   the side, showing the same avatar. Loop.

4. 04-link-console.json — Sign in and enter the link code
   Left: TV showing 8 large digit shapes in two groups of 4. Right: phone. 0–2 s phone shows a sign-in
   card that turns into a check. 2–5 s the phone shows 8 empty boxes filling one by one (right to left)
   while matching digits on the TV pulse. 5–7 s both show a success check, a soft link line between them.

5. 05-install-tv-app.json — Install the TV app (Downloader)
   A TV with an address bar on top and a TV remote in front. 0–3 s the remote's D-pad presses (ripple)
   and bars appear in the address bar one by one. 3–5 s a download progress bar fills. 5–7 s an app tile
   with the brand gradient and a "⇄" mark pops into the TV's app row. Loop.

6. 06-allow-overlay.json — Allow "show over other apps"
   TV shows our app screen with one large toggle row. 0–2 s focus highlight lands on the row.
   2–4 s the toggle slides on (gradient). 4–7 s a translucent window layer slides over a dimmed
   "game" rectangle behind it, to show the app can appear over the game. Loop.

7. 07-scan-tv-code.json — Scan the code on the TV
   TV shows a QR-like square pattern (abstract blocks). 0–2 s a phone rises in front, camera frame
   corners appear on its screen. 2–4 s a scan line sweeps, the corners lock onto the code. 4–6 s phone
   and TV both show a success check, connection waves between them. Loop.

8. 08-airplay-mirror.json — Samsung / LG: mirror with AirPlay
   A phone and a TV. 0–2 s a finger swipes down from the phone's top-right corner; a panel of rounded
   tiles drops in. 2–3 s the tile with two overlapping screens is tapped (ripple). 3–4 s a small list
   with a TV icon row appears; it is tapped. 4–7 s waves travel from phone to TV, the TV lights up with
   a game scene and an Arabic subtitle box at the bottom. Loop.

9. 09-turn-on-subtitles.json — Turn on English subtitles in the game
   TV shows a game options menu: rows with switches. 0–3 s focus moves to the "subtitles" row (it has
   a small speech-bubble icon). 3–5 s its switch turns on; at the bottom of the TV a subtitle bar appears.
   5–7 s the subtitle bar gently pulses. Loop.

10. 10-set-subtitle-box.json — Place the box over the English subtitles
   A phone held sideways showing a game scene with a subtitle bar near the bottom. 0–2 s a dashed
   rectangle appears in the middle of the scene. 2–5 s a finger drags it down and resizes it until it
   snugly covers the subtitle bar. 5–7 s the dashed border turns solid gradient and a check appears.

11. 11-arabic-on-tv.json — The result: Arabic over the English (hero, used most)
   A TV with an invented night game scene (simple hills, moon, a figure silhouette). 0–2 s an English
   subtitle (grey bars) appears at the bottom. 2–3 s a soft gradient sparkle sweeps across it.
   3–6 s it is replaced in place by a dark rounded box with bright bars, aligned right (the Arabic).
   6–8 s the box fades out and the loop restarts with a new line length.

12. 12-test-on-tv.json — Test on the TV
   A TV and its remote. 0–2 s the remote presses an input button; a small input list (3 rows with a
   plug icon) shows; the second row is chosen. 2–4 s the TV shows a game scene. 4–7 s a test subtitle box
   with bright bars slides up over the game, and a success check appears on a phone in the corner.

DELIVERABLES
- 12 Lottie JSON files with the exact names above.
- A contact sheet (one PNG) showing a key frame of each, on the dark background and on the light one.
- Optional: the same 12 as 1080p MP4 on the dark background, for a YouTube / TikTok tutorial.
```

---

## بعد الاستلام
- **التشغيل في التطبيق:** يحتاج مكتبة `lottie-ios` من Airbnb، برخصة Apache 2.0، وهي خفيفة ولا تتصل بالإنترنت. أضيفها عند وصول الملفات.
- **الربط بالخطوات:** كل رسم يظهر فوق خطوته في صفحة الشرح وفي معالج الإعداد، والنص العربي والإنجليزي تحته من ملف الترجمة.
- **الفحص:** قبل الإضافة أتحقق من كل ملف: حجمه، وخلوّه من النصوص والصور، وأنه يتكرر بلا قفزة.
