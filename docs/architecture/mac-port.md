# macOS port (branch `mac`)

Status (2026-11-29): the owner ran 4.1.5 on a physical Mac and it works. Polish from that test is
listed under "4.1.6 polish" below.

Earlier status (2026-11-22): works end to end on a real Mac (GitHub runner, macOS 26) with the real edclub
test account: login from a saved session, license check, plan/free mode, star targets (2-5,
platinum), standard lessons, tutorials, hold-key levels, video levels, premium skip, Balloon and
Monster games on target, Google sign-in reaches the password step (not blocked). Not released.
The owner has no Mac; the next real-world check is a friend's Mac.

## Status 2026-11-25 (4.0.8, merged with v4)
- All v4 fixes 4.0.1-4.0.8 merged. Mute via private `_setPageMuted:`; `memInfo` returns [] (log skipped).
- Background: `keepAwake` = beginActivity(userInitiated+latencyCritical) while the bot runs (no App Nap);
  `_setHiddenPageDOMTimerThrottlingEnabled:`/`_setPageVisibilityBasedProcessSuppressionEnabled:` off,
  `_setWindowOcclusionDetectionEnabled:` off (all checked with respondsTo). `hiddenRunJs` keeps Phaser
  games running when the app is hidden.
- Live runs with the app hidden (Cmd+H): 16 min lessons + videos at normal pace; Monster game played to
  target. Ads blocked with WKContentRuleList.
- `ui/tool/mactest/live.env` on the mac-live branch sets DETIK/LEVEL/AKHIR/BINTANG/SEMBUNYI.
- Hidden/minimised: webviews are parked in an invisible window (alpha 0, canHide=false) so WebKit never
  freezes CSS animations (post-game Pro modal / results screen used to hang). Live run fully hidden:
  2 Monster games, modal + Move on in seconds, no stalls.
- .dmg (TypingBot + Applications link) built next to the zip; MoveToApps (AppDelegate.swift) offers to
  move from /Volumes, AppTranslocation, Downloads or Desktop to /Applications (~/Applications if not
  admin), strips quarantine, trashes the original / detaches the DMG, relaunches. CI "Uji pindah dari .dmg"
  checks it. The updater refuses with a clear message from /Volumes or AppTranslocation.
- Login sentinel: netWatchJs (edclub/typingclub frames only) reports 401/403 fetch/XHR via `tbnet`;
  wk_cdp turns it into Network.responseReceived.
- macOS 12-13: one nonPersistent store per account; the edclub session comes back from tb_sesi.json
  (live-tested with TB_LEGACY_STORE=1). Google/Cloudflare cookies are lost when the app quits there.

## 4.1.0 merge (2026-11-28)
v4 merged: Manual mode (speed + accuracy, stars = estimate) and Rencana star rules (Tetap/Pola/Acak,
balloon/monster game rules, wide editor sheet). Pure Dart/Flutter, nothing Mac-specific. The editor sheet
is a WebHole like the Rencana panel, so on Mac it relies on the same `TBWebView.holeRects` pass-through.
Not run live on a Mac yet.
Second merge (same day): redesigned editor (level map squares, new/edit/running feels, 1 star..platinum
scale), game rules only while a plan runs, course-wide level catalog. The engine hooks `levelKind` /
`levelKnown` sit in shared Dart (stars, video, tutorial, hold key), so the Mac engine records kinds too.

## 4.1.6 polish (owner's first physical-Mac run, 2026-11-29)
- App icon: Finder and Dock showed the Flutter logo. `AppIcon.appiconset` now holds the keycap logo
  (rendered by `ui/tool/render_icon_test.dart`, "ikon mac").
- Menus closed by themselves while the bot ran: each bot key calls `ensureFocus` ->
  `makeFirstResponder(webview)` -> `TBWebView.becomeFirstResponder` -> 'focus' event, which Popover reads
  as a click on the page. Now `quietFocus` keeps that focus silent, and the shared engine holds bot keys and
  clicks while a popover is open or an app text field has focus (`Page.inputHold`, set on macOS only).
- Cursor kept vanishing: AppKit/WebKit hide the cursor on keyDown. `NSCursor.setHiddenUntilMouseMoves(false)`
  after each bot key and when the page acks it.
- edclub's own sound menu still closes while a lesson runs (the engine refocuses the lesson on purpose, same
  on Windows); the app's mute button is the way to silence it.

## 4.1.7 (second physical-Mac report, 2026-11-29 17:29)
- Bot stopped typing while a menu was open (4.1.6 held keys for any popover): now only an app text field holds
  keys, and `Popover._show` no longer blurs the page on macOS. Stalls call `Engine.refocusPage` (native focus).
- Flutter icon after updating: the 4.1.6 bundle had the new icon (AppIcon.icns 21 KB -> 43 KB) but macOS kept
  the cached one. `macInstallScript` now `touch`es the app and runs `lsregister -f` before reopening, and
  `AppDelegate` sets `NSApp.applicationIconImage` from the bundle so the Dock shows it at once. An app that was
  already updated to 4.1.6 still needs its Dock entry removed and re-added (or a restart) once.
- Cursor still flickered: un-hiding after each key lost the race with WebKit, which hides the cursor
  asynchronously once the page handles the key. `CursorGuard` swizzles `+[NSCursor setHiddenUntilMouseMoves:]`
  and ignores `YES` for 1 s after each bot key. If it still flickers, WebKit hides it some other way (to check).
- Score screen: click continue/next instead of Enter (`clickToAdvance`); Enter could reach the next lesson.

## 4.1.8 (third physical-Mac report, 2026-11-29 19:37 + owner notes)
- Popup partly see-through when hovering its trigger: the trigger's Tip is its own WebHole, overlapping the open
  popover, and the mask used evenOdd, so overlapping holes cancelled out. `applyMask` now unions the holes
  (`CGPath.union` / `subtracting`, macOS 13+; older: overlapping holes merged into their bounding box).
- Icon still Flutter after updating 4.1.6 -> 4.1.7: the refresh step lives in the install script, which is
  written by the OLD app, so it only helps from the next update on. `IconRefresh.atLaunch` now does it from the
  new app, once per version (`touch` + `lsregister -f`), and sets the Dock icon from `AppIcon.icns` directly
  (`NSImage(named: "AppIcon")` is nil for an app icon set, so the 4.1.7 line did nothing).
- Cursor still flashing (worse): the 4.1.7 un-hide after every key probably fought the hide at key rate.
  Removed. `CursorGuard` now also swallows `+hide` (and its matching `+unhide`) for 1 s after a bot key, and logs
  `[Mac] kursor 20 dtk: ...` counts (hiddenUntil/hide ignored or passed, `-set` by cursor kind) plus which
  swizzles installed, so the next report shows the real mechanism.

## 4.1.12 (slow typing on an older, low-RAM Mac, 2026-12-01 report)
- Report (4.1.10, Manual 400 wpm): 441 chars took ~3.5 min (~0.45 s per char) with 65 / 48 wrong chars and
  "koreksi mundur tidak mempan"; the friend then saw ~50 wpm on the same Mac. Every `key` call waited for a
  page ack (`tbkey`, sent from the frame's keydown AND keyup listeners) with a 0.4 s cap, so each letter
  cost two WebContent round trips; on a slow machine that is ~50 wpm, and acks slower than 0.4 s let the
  bot read stale text (wrong retypes).
- Now only keydown acks: the host answers a keyUp right after sending it (WebKit keeps event order and the
  text changes on keydown); `insertText` waits one ack. Ack latency is logged every 20 s when slow:
  `[Mac] tombol 20 dtk: N dijawab halaman (rata2 X ms), Y lewat batas 0.4 dtk` (only if avg >= 60 ms or
  any timed out).

## Approach
- The Flutter UI, the Dart bot engine and the license/account code are shared with Windows.
- Windows hosts the edclub page in WebView2 and drives it over CDP. WKWebView has no CDP, so:
  - `ui/macos/Runner/WebHost.swift` implements the same `typingbot/web_host` method channel as
    `ui/windows/runner/web_host.cpp`, plus Mac-only primitives: `evalFrame`, `key`,
    `insertText`, `mouse`, `cookies`, `setCookie`, `clearCookies`, `clearData`, `snapshot`,
    `history`. `Keys.swift` maps DOM codes to Mac key codes.
  - `ui/lib/src/web/wk_cdp.dart` emulates the CDP subset the engine uses (frame tree, execution
    contexts, Runtime.evaluate, Input.*, Network cookies, DOM.getBoxModel for iframe offsets).
    `WebView.cdp()` routes there when `WebHost.emulateCdp` (macOS). `page.dart` is unchanged.
  - Frames: a user script in every frame (including cross-origin iframes) reports
    hello/bye/hash with a random per-document id; Swift keeps the `WKFrameInfo` for
    `callAsyncJavaScript(in: frame, in: .page)`. All frames live in session ''.
  - Keys and clicks are real `NSEvent`s sent to the WKWebView, so the page sees
    `isTrusted = true`.
  - **Key ack**: WebKit queues key events per web process; an evaluate can overtake queued
    keys, so the engine read stale text and retyped (duplicates like "youngn", run 3). Every
    frame acks each keydown/keyup via `webkit.messageHandlers.tbkey`; the `key` call returns
    only after the ack (0.4 s timeout).
  - **Focus**: only grab first responder when it is not the webview or a subview (grabbing per
    key blurred the page; only the first letter landed).
  - Holes for Flutter popups: `CAShapeLayer` mask on the webview (even-odd).
  - Per-account cookie jars: `WKWebsiteDataStore(forIdentifier:)` (macOS 14+), UUID from the
    profile folder path (CI checks isolation); older macOS falls back to the default store.
  - Safari user agent (`WebHost.safariUA`), otherwise Google refuses embedded sign-in.
  - `ApplePressAndHoldEnabled = false` for the app (hold-key levels).
- Shared engine changes made for Mac (also active on Windows, Windows CI runs on this branch):
  - hold-key levels focus the lesson input before pressing the held key (on WebKit the first
    keydown landed on BODY and counted as a wrong 'j');
  - decorative `<video>` (loop, tiny/0x0, hidden) is no longer treated as a video level (on
    WebKit the balloon page has one; the skipper interrupted the game, 2 stars instead of 4).
- Data folder: `~/Library/Application Support/TypingBot`. App sandbox off (direct download).
  Machine code uses IOPlatformUUID.
- Auto-update: GitHub releases. `Api.latestMacRelease` picks the highest non-prerelease release
  with a `TypingBot-mac.zip` asset (sha256 from the asset digest). Install = bash script
  (`macInstallScript`): wait for the app pid, unzip, move old bundle to `.lama`, swap, roll back
  on failure, strip quarantine, reopen. CI tests a real swap.

## CI (`.github/workflows/mac.yml`)
- Push to `mac`: gen_js check, analyze, tests, `flutter build macos`, self-test against
  `ui/tool/mactest` (cross-origin iframe: eval, trusted typing incl. fast typing read back
  immediately, trusted clicks, cookies, per-account jar isolation, reload), real app
  screenshots, update-swap test, artifact `typingbot-mac` (zipped TypingBot.app, unsigned).
- Push to `mac-live`: live run with the edclub test account. The session (rt cookie) never
  appears readable in the repo or logs: the job makes a one-time RSA key and uploads the
  public half; the owner side (`~/.config/typingbot/mac_live.sh kirim <run>` on the VPS)
  encrypts the session (+ test email for the Google check) to it and pushes it to branch
  `mac-live-sesi`; at the end the rotated session is encrypted to
  `ui/tool/mactest/kunci_penerima.pem` (private key only on the VPS) and fetched with
  `mac_live.sh terima <run>`. Always run `terima` after a live run: the cookie rotates.
  Env knobs: `TB_SELFTEST_LEVEL`, `TB_SELFTEST_STARS`, `TB_SELFTEST_RUN`, `TB_KEYLOG=1`
  (logs page key events at problem points).
- The GitHub token here cannot set secrets or dispatch workflows, hence the branch triggers.

## Releasing a Mac build (owner decision)
Attach the `typingbot-mac` artifact's `TypingBot-mac.zip` to the GitHub release (same tag as
Windows). The Mac app finds it by asset name. Unsigned: first open needs right-click > Open
(or `xattr -dr com.apple.quarantine TypingBot.app`). Updates installed by the app itself are
not quarantined.

## Not done / unknown
- Never run on a physical Mac by a real user; Intel Macs untested (runner is Apple Silicon;
  Flutter builds universal by default).
- Google sign-in verified only up to the password page (no password on CI).
- `Network.responseReceived` (401/403 login sentinel) not emulated.
- Nested iframes: parent assumed to be the main frame; iframe offset matched by origin.
- Some top-frame videos still get the "skip to end" treatment during games (harmless now).
- macOS < 14 shares one cookie jar for all accounts.
