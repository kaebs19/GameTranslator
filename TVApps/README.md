# TV app (Android TV / Google TV)

The iPhone reads the game's English subtitles through Remote Play, translates them, and sends the Arabic
straight to this app over the home network. This app draws it over whatever the TV shows, including the
PlayStation's HDMI input, on TVs that allow it. No server, no internet, no video.

```
PS5 ──HDMI──▶ TV (player plays normally)          TV app ◀── TCP 47810 (text + position) ── iPhone
  └──Remote Play (second account)──▶ iPhone: PS Remote Play → broadcast → OCR → Arabic ──┘
```

## Build

```bash
cd TVApps/android
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
~/.gradle/wrapper/dists/gradle-9.5.0-bin/*/gradle-9.5.0/bin/gradle assembleDebug testDebugUnitTest
```

APK: `app/build/outputs/apk/debug/app-debug.apk` (debug-signed; a release key is the developer's).

## Install on a TV (sideload)

1. On the TV: Settings → System → About → press *Build* 7 times; then Developer options → USB/Network debugging on.
2. `adb connect <tv-ip>` then `adb install -r app-debug.apk` (or copy the APK with an app like *Downloader*).
3. Open *Game Translator TV* and allow *Display over other apps*. If the TV hides that screen:
   `adb shell appops set app.subgg.tv SYSTEM_ALERT_WINDOW allow`
4. The app shows a QR code and 6 digits. In the iPhone app: Play → Connect your TV → scan, or pick the TV and type the digits.
5. Switch the TV to the PlayStation input and press *Test on the TV* on the phone. **If the line shows over
   the game, that TV works.** If it doesn't, that TV model does not allow overlays over HDMI; write it in the table below.

The app starts again by itself after the TV restarts (only once the overlay permission was given).

## Protocol (v1) — same as `Shared/TVLink/TVWire.swift`

Each frame: 4-byte big-endian length, then UTF-8 JSON (max 16 KB). The TV speaks first.

| From | `t` | Fields |
|---|---|---|
| TV | `hello` | `v`, `id` (TV), `name`, `nonce` (base64, 16 bytes, new per connection) |
| phone | `pair` | `v`, `id` (phone), `name`, `mac` = HMAC-SHA256(code, "pair"+nonce+phoneId) |
| phone | `auth` | `v`, `id`, `name`, `mac` = HMAC-SHA256(secret, "auth"+nonce+phoneId) |
| TV | `ok` / `err` | `id`, `name` / `code`: `auth`, `locked`, `version` |
| phone | `show` | `s` (sequence), `g` (generation), `lines`, `originals`, `box` [x,y,w,h] in the game picture, `rtl`, `ts` |
| phone | `clear`, `style`, `ping` | `g` / `style` {scale, mask, maskOpacity, showsOriginal} / `ts` |
| TV | `shown`, `pong` | `g` (after drawing) / `ts` echoed |

- Pairing secret: HMAC-SHA256(code, "secret"+nonce+phoneId); both sides keep it. Codes change after each pairing; 5 wrong codes lock pairing for a minute.
- Latest wins: frames with an old sequence or an older generation are dropped. The TV clears the text when the phone is silent for 7 s or disconnects.
- Not encrypted (text only, inside the home network); every connection is authenticated.

## Verified

| Where | Result |
|---|---|
| Unit tests (JVM) | 19 pass: protocol, shared crypto vector with iOS, pairing/lockout, ordering, overlay geometry |
| Android emulator (phone image, 1920×1080) | pairing from the real Swift `TVConnection`, Arabic shaped and drawn over another app, stale generation dropped, drawn ack ~170 ms, ping 3–5 ms |
| Real Google TV / Android TV over HDMI | **not tried yet** |

Known limits:
- Overlay over HDMI depends on the TV maker. An external Android box (Chromecast, Shield) cannot draw over another HDMI input of the TV.
- Outside TV mode Android limits the overlay to 80% opacity (the emulator shows that); on a TV it is opaque.
- Samsung (Tizen) is not supported.

## LG TVs (page in the TV's browser, no app)

`subgg.app/lg` (source: `~/Projects/subgg/web/public/lg`) plays the console's HDMI input inside the page
(`<source type="service/webos-external" src="ext://hdmi:N">`, not documented by LG) and draws the Arabic over it.
The messages are the ones above, but a page cannot accept connections, so they pass sealed through the server:

```
iPhone (TVRelayConnection) ──POST /v1/tv/relay/send──▶ server (TVRelay, memory only) ──SSE──▶ page (tv.js)
```

- Pairing: the page shows 6 digits (10 minutes, once). Phone and page exchange P-256 public keys through the server;
  key = SHA-256("gtsub-relay-v1" ‖ shared point ‖ TV public key ‖ phone public key). Frames: AES-256-GCM,
  base64 of nonce(12) ‖ ciphertext ‖ tag(16), with the label as associated data.
- `nonce` in each message is random per phone connection; the page restarts `s` and `g` when it changes.
- Answers: `ok` (drawn), `hidden` (page not on screen), `refused` (another key). Text clears after 10 s of silence.
- The server cannot read the text, but it carries the public keys, so it is trusted not to swap them.
- Needs WebCrypto and EventSource: expected on webOS 4 (2018) and later.
- **Not tried on a real LG TV yet.** Verified: iOS simulator ↔ page in desktop Chrome, without HDMI.

| TV model | Android version | Over HDMI? |
|---|---|---|
| | | |
