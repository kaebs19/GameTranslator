# App Review notes

## Add for version 1.2 (small window)

```
BACKGROUND MODE "audio": used only for Picture in Picture. While the user watches their console's picture in the Play tab, leaving the app keeps that live video in the standard system Picture in Picture window. Closing the window ends the video session. It needs the user's own console, so it cannot be shown in the simulator.
```

## Version 1.1 (paste into App Store Connect → App Review Information → Notes)

About 2,450 of the 4,000 characters allowed. Before sending: create the yearly plan and its free trial, attach screenshots of the TV overlay and the game screen if possible.

```
Version 1.1 adds Arabic subtitles on the TV while playing, a beginner setup guide, and a yearly plan. Demo video (real iPhone, from launch): https://youtube.com/shorts/WiyjCt8Qtrw

HOW TO REVIEW (no login, no console needed)
1. Translate tab > Latest Screenshot or Pick a Picture: any image with English text. The Arabic is drawn over it.
2. Translate tab > Camera: point at any screen with English text.
3. Translate tab > Phone Games > Start Broadcast, confirm, open any app with English text, return: translated lines are listed. The user starts the broadcast explicitly; nothing is recorded or uploaded.
4. Play tab > crown button or Pro card: subscription screen with weekly, monthly and yearly plans, free trial for eligible users, Restore Purchases, Terms and Privacy. Sandbox purchases work.
5. Play tab > "?" opens the step-by-step setup guide with animations and photos of real screens.

NEW IN 1.1 (optional, needs the user's own devices)
- Play tab: the user links their own game console on their home network with a second account (signing in on the console maker's own page; the app keeps only the account ID). The game picture is shown inside the app, the subtitle area is read on device and the Arabic is sent as text only to:
  - our free Android TV app on the same network (pairing by QR code or 6 digits), or
  - a page the user opens in their LG TV's browser (pairing by 6 digits); the text passes encrypted through our server, which has no key and keeps nothing, or
  - any AirPlay TV, using the standard external display.
- The game screen has a screenshot button: it saves one picture with the translation to Photos only when tapped (Add Photos permission).
- My Corrections, a Control Center button, a common-problems page and a share link.
This part needs the reviewer's own console and cannot run in the simulator; everything else works without it. We can send a longer video if needed.

PRIVACY
No account, ads, analytics or tracking. Images and frames stay in memory and are never stored unless the user saves a picture. Optional features, off by default and text only: Enhanced Translation (our server, anonymous token) and Cloud Translation (user's own key, after consent).

The app contains no game content, names, logos or trademarks. Remote play uses the open-source chiaki-ng library (AGPL-3.0); full source: https://github.com/kaebs19/GameTranslator

Subscriptions: com.gametranslator.pro.weekly, .monthly, .yearly (auto-renewable). They remove the 30-minute daily limit on live translation and unlock the optional "Improve PlayStation games too" switch (Settings > Enhanced Translation, off by default, sends subtitle text only); instant translation stays free.

Support: kaebs19@gmail.com, https://subgg.app/contact/
```

---

# Version 1.0 (approved 2026-12-01, kept for reference)

Paste the English block into **App Store Connect → App Review Information → Notes**.
Replace every `<...>` first.

---

## Reply in App Review (paste as the reply, attach the screenshots)

Hello, thank you for the review. We added all requested information and the screen recording link (https://youtube.com/shorts/WiyjCt8Qtrw) to the App Review Information notes. Screenshots of live translation and of the subscription screen are attached, because iOS cannot screen-record while a broadcast is running. Please let us know if you need anything else.

---

## Notes for the reviewer (English)

Answers follow the order of the Guideline 2.1 request.

**1. Screen recording**
Recorded on a physical iPhone, starting from launching the app: https://youtube.com/shorts/WiyjCt8Qtrw
It shows launching the app, the introduction and the main translation flow.
Two parts are shown with screenshots attached to this reply instead of the video:
- *Live translation while playing*: iOS cannot run a screen recording and a broadcast at the same time (both use ReplayKit), so the live mode during a game could not be recorded on the same device. The attached screenshots show the broadcast running and the translated lines.
- *Linking a PlayStation and a TV*: linking a console (Sony sign-in, console PIN) and pairing the TV takes several minutes and would make the video too long. It is optional, and everything else in the app works without a console. The steps are described in section 3 (item 6).
- *Subscription*: the attached screenshots show the Pro screen with both plans, prices, auto-renewal terms, Restore Purchases, Terms of Use and Privacy Policy.
We can send a separate longer recording of these parts if needed.
- No account registration or login exists in the app, so there is no account deletion flow.
- There is no user-generated content: nothing is shared between users.
- Paid feature: "Game Translator Pro" (auto-renewable, weekly `com.gametranslator.pro.weekly` or monthly `com.gametranslator.pro.monthly`) removes the 30-minute daily limit on live translation. Both are submitted with this version.

**2. Purpose and audience**
Many games and game-related apps are only available in English and other languages. Arabic-speaking players, including those who do not read English well, cannot follow menus, missions, dialogue or subtitles. The app reads text that is visible on the screen (on-device OCR with Vision) and translates it into Arabic (Apple's Translation framework, on device). It does not modify, inject into or access any other app or game file. Audience: Arabic-speaking players aged 12+.

**3. How to use the main features (no login, no sample files needed)**
1. Open the app and finish the 3-page introduction.
2. *Translate* tab → *Latest Screenshot* or *Pick a Picture* → choose any image with English text. Accept the language download if iOS asks. The Arabic is drawn over the original text.
3. *Translate* tab → *Camera* → point at any screen with English text; the translation appears below the box.
4. *Translate* tab → *Phone Games* → *Start Broadcast* → confirm in the system sheet. Open any app with English text (for example Safari), scroll for 20 seconds, return: the translated lines are listed. Tap *Stop Broadcast*. The user explicitly starts the broadcast; nothing is recorded or uploaded. About one frame per second is read in memory and discarded.
5. Subscription screen without waiting 30 minutes: *Translate* tab → the Pro card at the top, or *Settings* → the Pro card. Sandbox purchases work normally.
6. *Play* tab (optional): PlayStation Remote Play on the home network and an Android TV companion app. This needs the reviewer's own PS5 and PSN account, so it is shown in the video. Everything else works without a console.

**4. External services**
- Apple Vision (OCR) and Apple Translation framework: on device, the core of the app.
- Apple StoreKit: subscriptions.
- Optional, off by default, text only (never images):
  - *Settings → Enhanced Translation*: our server api.subgg.app translates the recognized text with an AI language model (Anthropic Claude). Anonymous random device token, no personal data.
  - *Settings → Cloud Translation*: Google Cloud Translation, only with the user's own API key, after a consent dialog, and only when on-device translation fails.
- Optional *Play* tab: Sony's PlayStation sign-in page is used once to read the user's PSN account ID needed to link their own console; the video stream stays inside the home network.
- No analytics, ads, or tracking SDKs. Privacy policy: https://subgg.app/privacy/

**5. Regional differences**
The app works the same in all regions. Translation uses languages that Apple's Translation framework supports on the device; the PlayStation feature needs the user's own console on the same home network wherever they are.

**6. Third-party material**
The app contains no game content, names, logos or trademarks. It only processes what the user's own screen shows, on the user's request, and nothing is stored or uploaded. The app does not operate in a regulated industry. The Remote Play part uses the open-source chiaki-ng library (AGPL-3.0); source code: <PUBLIC REPO LINK>.
The optional *Play* tab connects only to the user's own console on their home network, like other Remote Play clients already on the App Store. The user signs in on Sony's own sign-in page with their own account; the app never sees the password and keeps only the account ID needed to link the console. No PlayStation software, game content or trademarks are included in the app.

**Contact:** <NAME, EMAIL, PHONE> · Support: https://subgg.app/contact/

---

## Demo video script (60–90 seconds, recorded on a real iPhone)

Record with a second camera, or with a Mac through QuickTime: iOS cannot run a screen recording and a broadcast together.

Apple requires the recording to start with launching the app (tap the icon on the Home Screen), on the latest iOS.

1. Open the app from the Home Screen; show the introduction, including the page about the broadcast.
2. Instant mode: choose a screenshot → translated image → switch to the list → Save.
3. Camera mode: point at a screen with text; move the box; the translation appears below.
4. Live mode: *Start Broadcast* → show the system confirmation and the recording indicator.
5. Switch to a game or web page with text; play or scroll.
6. Return: show the translated transcript.
7. Stop the broadcast; the state becomes "stopped".
8. Pro card → subscription screen: prices, terms, Restore Purchases (no need to buy).
9. Optional: *Play* tab with a real PS5 (link console, choose subtitle area, translation on the phone or TV).
10. Settings: enhanced and cloud translation off by default, privacy policy.

Use a game or page you have the right to show.

