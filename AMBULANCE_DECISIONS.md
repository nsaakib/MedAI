# Ambulance dispatch: approved decisions

Decided by the project owner on 2026-12-03. Change an entry only with a new decision.

| Topic | Decision |
| --- | --- |
| Foundation | Extend the existing FastAPI dispatch engine. Owner delegated the choice. The in-memory ambulance simulator was removed. |
| Voice | No voice or microphone feature in the ambulance section. Voice input elsewhere, including AI Chat, stays. |
| Budget | ৳0 (2026-12-03). Only genuinely free resources. No paid trials, payment details, domains or paid services without asking the owner first. |
| Maps | `flutter_map` with free OpenStreetMap tiles for development. Stadia Maps stays an option only if a free tier fits. No account or payment. |
| Routing and ETA | OSRM on the owner's PC for development only, with OpenStreetMap Bangladesh data. The backend calls any OSRM-format URL, so it can be deployed later. Never show a made-up road ETA. The patient sees road distance only, never minutes: OSRM assumes empty roads and badly underestimates Dhaka traffic (owner chose this on 2026-12-03). Road times are still used to compare ambulances for the operator. Without routing, the app shows a straight-line distance labelled as such. |
| Address search | Map pin plus a Bangla address or landmark note. No paid search API. |
| GPS | Hybrid. Driver phone GPS first, dedicated vehicle trackers later. |
| Driver management | Hybrid. PWA/website first, then an Android driver app when needed. Background GPS is the expected reason. |
| Ambulance UI | Full redesign inspired by ride-hailing apps: Bangla first, large controls, few steps, 999 always reachable. Main navigation and unrelated features stay as they are. |
| Clinic website | Paused by the owner on 2026-12-06; only the ambulance part continues. A draft is kept on the branch `draft/clinic-website`. |
| Patient UI (Phase 1) | Approved by the owner on 2026-12-03 after testing on a Samsung A52. |
| Requests without an account | Planned for Phase 5: phone OTP verification and abuse protection (rate limits, repeat-number checks). Not built, and OTP is not available, until a real verification service exists. No paid SMS service now. |

## Not decided yet

- SMS gateway, hosting, production database and AI provider for dispatch.

## Status on 2026-12-03

Built and covered by automated tests: the patient screens, the animated marker, and road distance and time when a routing service is configured.

Not done yet:

- Stadia routing. The backend currently speaks the OSRM URL format without a key. Tiles with an `api_key` are supported.
- A separate "operator opened the request" event. The app shows "operator has seen it" once the operator reserves a vehicle.
- A structured emergency type. It is sent as the first line of the note.
- Testing with elderly users.

Tested on a Samsung A52 (Android 14) with the local sandbox on 2026-12-03: GPS, request, assignment, tracking, stale GPS, server outage and recovery, app restart, completion and cancellation. Driver movement was scripted test data. After their fixes, the owner confirmed 999 opens the dialer directly, and "Turn on location" was tested on the phone with location off and with the permission permanently denied. Not yet checked on the phone: address search, road ETA and calling a driver.

## Phase 2 (approved, commit ce10add)

Built and covered by automated tests:

- The emergency type is its own request field (`emergency`), shown to the operator and, after acceptance, to the driver.
- The patient sees "Now on the center's screen" once an operator of the current center has the request on their board. It still says no ambulance is confirmed.
- Straight-line distance, shown only while the ambulance position is live, and labelled as straight-line.
- Separate messages for location switched off and for the location permission refused.
- Clearer wording for the address and landmark note.

## Phase 3 (approved)

Decisions made by the owner on 2026-12-03:

| Topic | Decision |
|---|---|
| Fleet verification | Ambulances and drivers added by a **Med.ai-verified** organization can receive emergencies immediately. An unverified organization still receives nothing. Every add, edit, reset and (de)activation is written to the audit log. |
| Driver sign-in | The operator creates the driver's login with the driver's mobile number. The portal shows a one-time password once. The driver must choose their own password before any dispatch work, and a password reset signs the driver out. |
| Portal language | Bangla first, with an English switch. |
| Portal design | Redesigned in the style of the owner's example: a sidebar, a top bar with search (Ctrl K), a light, system or dark theme, the bell and an avatar menu, a greeting card and status cards. |

Built and tested (backend tests and a headless browser run in the sandbox):

- Organization profile: view and edit the name, address, phone and location.
- Drivers: add, reset password, deactivate and reactivate. A driver on an active trip can't be deactivated.
- Ambulances: add and edit the registration, category, equipment, driver and notes. A new ambulance starts offline, each driver drives one ambulance, a registration can't be enrolled twice, and an ambulance on a trip can't be edited.
- Driver sign-in with a mobile number, and the first-sign-in password change.
- The existing dispatch board, request actions, maps, history, availability and driver trip flow inside the new design.

Not done:

- Messages coming from the server (errors) are still in English.
- Not yet checked on the phone's browser.

## Phase 4 (approved)

Decisions made by the owner on 2026-12-04:

| Topic | Decision |
|---|---|
| Ambulance with no driver signal | An "available" ambulance goes offline automatically after 10 minutes without a location from its driver (`MEDAI_SOS_SIGNAL_TIMEOUT`). The audit log records it and the operator sees "No signal · automatically offline". Marking it available again starts a new 10 minutes. |
| Ranking | The operator's recommendations are ranked by road distance from the free local OSRM, shown as "X km by road". If routing is off or fails, the straight-line distance is shown and labelled as such. Minutes are never shown. "Notify best driver" uses the same road distance. |
| Higher category | A Basic request can be offered an Advanced (ICU) ambulance only after all exact matches, never picked automatically, and only after the operator confirms they agreed the fare with the patient by phone. The audit log records it. Advanced and Neonatal requests stay exact. If only an upgrade is free nearby, the request goes to that partner instead of "no ambulance", but a partner with an exact match always comes first. |
| Operator alerts | A new or returning request plays an alert sound, flashes the tab title, shows a red banner and (if allowed) a desktop notification that contains no patient details. The alert continues until the operator opens or clicks in the request list. Mute silences only the sound and is shown clearly. |

Built and tested (backend tests and a headless browser run in the sandbox with local OSRM).

Known limits:

- Browsers slow down timers in a tab that has been hidden for more than 5 minutes, so the alert and the 4-second refresh can be delayed by up to a minute. Keep the portal tab visible. A dependable alert on a hidden tab or a locked phone needs push or SMS (Phase 5).
- Partner selection still uses straight-line distance. Road distance is used inside the partner, for choosing the vehicle.

## Phase 5 (approved)

Decisions made by the owner on 2026-12-04:

| Topic | Decision |
|---|---|
| Driver alert | Free Web Push (VAPID keys made on our own server, encrypted in the database; library `pywebpush`). The message says only "New ambulance offer" and contains no patient details. The operator sees "push sent (delivery not confirmed)", "driver has no alerts turned on" or "push failed", always followed by "phone the driver". Paid SMS stays ready for when it is funded. |
| Staying signed in | The portal remembers the sign-in on the device for up to 7 days (the existing session length). Sign-out, a password reset or deactivation ends it. Sign-out and a password reset also remove the phone's push registration. |
| Accepting | Tapping the alert opens the offer in the portal. The page rings and vibrates until the driver taps, and the driver accepts or rejects there. The server confirms before anything shows as accepted. |
| Requests without an account and OTP | Deferred until a verification service is funded. An account is still required, and the 999 button stays. |

Built and tested:

- Backend tests, plus real encryption and signing checked by decrypting a message.
- In a headless browser.
- On the Samsung A52 over USB on 2026-12-04: the test alert, then a real sandbox offer on the closed phone. The notification arrived, opened the offer, and the driver accepted. The audit log shows `push.sent` then `driver.accept`.

Known limits:

- Push needs HTTPS in production. Over USB it works because the portal is opened through `127.0.0.1`.
- Push is not reliable on iPhone unless the portal is installed to the home screen.
- Push delivery is not guaranteed by Google's or the phone's services. That is why the operator's phone call stays the fallback.

## Phase 6 (committed as dda10bd; the alarm ring still needs a phone test)

Decisions made by the owner on 2026-12-04:

| Topic | Decision |
|---|---|
| Background GPS | A small separate Android app, **Med.ai Driver** (`driver_app/`), installed as an APK. The patient app is unchanged. Publishing on the Play Store ($25) needs the owner's approval first. |
| When the location is shared | About every 60 seconds while the driver is on duty, about every 5 seconds during a trip, and never while off duty. An Android notification is always visible while the location is being shared. |
| Extras | An operator fleet map in the portal, and a GPS jump filter on the server. No trip location history. |

Built:

- Driver duty switch, `POST /api/sos/driver/{org}/duty`. On duty makes an offline vehicle available, and off duty takes it offline. The switch is refused during an active trip, and it can't override a status the operator set, such as maintenance.
- `GET /api/sos/driver/{org}/vehicle` shows the driver their own vehicle only.
- GPS filter: fixes vaguer than 200 m are not stored as live, and neither are fixes that would mean moving faster than 150 km/h since the last fix (allowing for both accuracies).
- Portal **Live map** (Dispatch section) shows pickups, the vehicle on a trip and on-duty vehicles. Each one says how old its position is. Vehicles without a recent position are listed as "no live position" and are not drawn.
- The driver app: phone-number sign-in, the one-time password change, duty switch, offers with a ringing notification, accept or reject with a reason, trip steps, calling the patient, directions in Google Maps, Bangla by default.
- After a completed trip the ambulance is "busy" until the driver turns duty back on. The driver can clear only a "busy" that came from their own finished trip, not one the operator set.
- When the server takes the ambulance off duty (an unanswered offer, the operator, or no signal for 10 minutes), the app stops sharing and tells the driver why, instead of still showing "on duty".
- A new offer uses a full-screen notification, like an incoming call, to wake a locked phone. The notification says only "New ambulance offer"; the app itself never opens over the lock screen, so trip details stay behind the PIN. Android 14 also needs **Full screen notifications** allowed for the app: the app asks once when the driver first goes on duty, and a tip with a button stays on screen.

Tests: backend duty, after-trip and GPS filter tests in `tests/test_matching.py` (8 pass, 33 across the ambulance test files); 3 unit tests and `flutter analyze` in `driver_app/`; the fleet map in a headless browser.

Phone test on the Samsung A52 over USB, 2026-12-04:

- Sign-in with the phone number, the forced password change, and location permission.
- Live trip tracking started by itself. With the screen locked for 70 seconds, the server kept getting fixes no more than 12 seconds old, with 9–36 m accuracy.
- The portal live map showed the phone's ambulance as "live · 0–1 s ago". This found a bug: the map zoomed in too far to show both pins. Fixed.
- Every trip step from accepted to completed, and the duty switch on and off.
- An offer reached the locked phone within about 5 seconds, but only as a small icon. That led to the full-screen alert above.

Re-test of the full-screen alert on the same phone, 2026-12-06:

- With the phone locked and dozing, the screen turned on by itself about 15 seconds after the operator reserved the ambulance. The phone stayed locked, and the lock screen showed only "New ambulance offer · open the app to accept or reject", with no patient details. Android reported the full-screen permission as allowed and the alert as a call-category notification.
- The first offer expired unanswered and went back to the operator queue, as intended. A second offer was accepted in the app, and live trip tracking started immediately (latest fix 2 seconds old, 11 m accuracy).
- The phone was on silent, so the alert only vibrated once, and the owner did not notice the screen turn on (it was lit only briefly).

Owner's decision on 2026-12-06: a new offer **rings like an alarm, even on silent**. It uses the alarm sound, repeats the sound and vibration until the offer is opened, answered or expires (about 90 seconds), and keeps the locked screen lit while it rings. The ring stops as soon as the offer is accepted, rejected, expired or given to someone else. This is built and installed, but **not yet tested on the phone**. The owner will test it later. Do Not Disturb may still silence it, depending on the phone's settings.

Known limits:

- The app is sideloaded, so Android warns when it is installed.
- Samsung may stop the app in the background. Set its battery use to **Unrestricted**, and don't swipe it away from recent apps.
- The release APK talks only to HTTPS servers, or to `127.0.0.1` over USB for testing. Field use needs a public HTTPS backend, which is not funded yet.

## Phase 7 (in progress): driver app redesign only

The owner reviewed interactive UI samples on 2026-12-06 ([canvas](https://claude.ai/artifact/SAs8Y7hZ73naYG6NoaFwT3)) and asked for them to be built.

Later the same day the owner **paused the clinic website**: doctor schedules and the other clinic content aren't feasible now, so for now only the ambulance part is kept. The clinic website work (the public page, the portal's Website section, and "this clinic first" routing) is saved on the local branch `draft/clinic-website` (commit `e8a1adc`) and is not part of this branch. Choices made for it before the pause, in case it returns: the address `/clinic/<short-name>`, the clinic asked first, sign-in to a Med.ai account instead of OTP, and the operator editing the content in the portal.

Built (2026-12-06, not yet tested on the phone or approved):

- **Driver app redesign** (`driver_app/lib/views.dart`): a large pulsing duty button; a full-screen offer with a countdown ring that turns amber in the last 20 seconds; the trip on an OpenStreetMap map with the four steps and one big next-step button; a finish screen with "back on duty" or "take a break". Phone setup tips are folded into one panel.
- **Offer distance**: before accepting, the driver sees only a straight-line distance rounded to 0.5 km, labelled as straight-line, and the type and equipment. The server works it out when the ambulance is reserved and never reveals the pickup itself. During a trip the app shows the straight-line distance to the pickup or hospital, never minutes.

Tests: an offer-distance test in `tests/test_matching.py`; 7 driver app tests (`flutter test`), including the four new screens.

Phone test on the Samsung A52 (on silent), 2026-12-06:

- The new trip screen, map, steps, finish screen and "back on duty" worked. The phone sent its location during the trip, and position sharing resumed after going back on duty.
- With the phone locked, an offer was posted on the alarm channel with the repeat flag, and the owner confirmed that the alert works. The offer was accepted on the new countdown screen and completed.
- The screen did not stay on while the offer rang: it went dark again within about 13 seconds, because Android 14 ignores the old "turn the screen on" wake lock for an app in the background.

Owner's decision on 2026-12-06: add a **lock-screen alarm screen**, like an incoming call. A small native screen (`OfferAlarmActivity`) is shown over the lock screen. It has only "New ambulance offer", a countdown and an "unlock to view" button that asks for the PIN, then opens the app. The app itself still never opens over the lock screen. The offer notification is now posted natively, so that its full-screen part opens this screen. The ring stops when the driver has had the offer open in the app for 2 seconds, or when it is answered, expires or goes to someone else.

Re-test on the same phone (locked, on silent), 2026-12-06: the phone woke 3 seconds after the operator reserved the ambulance and showed the alarm screen. The screen stayed on. The owner unlocked it, the app opened on the offer, and the offer was accepted; live tracking started. After accepting, only the location-sharing notification remained.

## Phase 8 (approved 2026-12-06, in progress): production readiness

The owner chose the recommended plan on 2026-12-06:

| Topic | Decision |
|---|---|
| Hosting | A ৳0 pilot: an Oracle Cloud "Always Free" server if the owner agrees to its card check (the owner signs up personally; Claude never enters card details), otherwise the owner's PC behind a free Cloudflare Tunnel. A paid server only with the owner's approval. |
| Address and HTTPS | The fixed `*.ts.net` HTTPS address that Tailscale Funnel gives, with its certificate. An own domain comes later, when funded. |
| Driver app | Sideloaded APK for now. Play Store ($25) when funded. |
| Maps and routing | OSRM on the pilot PC (WSL), as now. OpenStreetMap tiles within their usage policy for the pilot only. |
| SMS and OTP | Not yet. Accounts, operator phone calls and Web Push as now. |
| Hosting, confirmed | The owner has no card, so Oracle is out. Render's free tier was considered on 2026-12-06 and rejected: it sleeps after 15 minutes idle (about a minute to wake), its disk is wiped on restart or redeploy (the SQLite store would be lost), and OSRM does not fit its memory. On 2026-12-06 the owner chose **the owner's PC behind Tailscale Funnel**: free sign-in with Google or GitHub, no card, a fixed HTTPS address. The PC must stay on and online while the pilot runs. The owner signs up personally. |
| Data retention | **90 days.** A live GPS fix is deleted when the trip ends. Trip records (times, status, partner) and their events are deleted 90 days after the trip ends. |
| Free safety work | Encrypted daily backups with a tested restore, uptime monitoring, a privacy policy and data retention, a security review, Bangla onboarding guides, and fixing the 10 failing tests in other features. |

### Phase 8 work done (2026-12-06, commit 9e2c312)

- **Retention:** `purge_old_trips` in the dispatch module, run hourly by the worker. Tested.
- **Backups:** `backend/tools/backup.py`, encrypted with a separate backup key and verified after writing; restore only into a new folder. Tested on a copy of the sandbox: 30 of 30 organization records opened with the original key.
- **Pilot server:** `app/pilot_server.py` plus `START_AMBULANCE_PILOT.ps1`. Ambulance routes only, its own settings and data, `127.0.0.1:8020`, proxy headers trusted from `127.0.0.1` only.
- **Security review findings:**
  - Behind Funnel all traffic comes from `127.0.0.1`, so without proxy headers the 10-per-minute login limit would be shared by every user. Fixed with uvicorn proxy headers and verified: one address is blocked after 10 tries, another is not.
  - Live dispatch refuses plain HTTP. Verified through the proxy.
  - OCR scanning is not switched off by `MEDAI_OCR_ENABLED`, and report uploads have no per-user count limit. Both are kept off the internet by the pilot's route filter; the main app code is unchanged.
  - The dev `.env` (with an AI key) is not read by the pilot. Verified: provider "off".
- **Privacy:** a Bangla and English policy at `/sos/privacy`, linked from the portal sign-in. It needs the owner's contact details before go-live.
- **Onboarding:** Bangla guides in `ambulance_guides/`.
- **Failing tests:** all 10 were out-of-date tests, not broken code. The app had been redesigned after they were written:
  - Report chat now falls back to the report's own text instead of returning an error.
  - Multi-test reports are labelled "multiple".
  - The default title is "Medical report".
  - The same listing found twice is one product.

  The tests were updated to the current behaviour, and an ambiguity test with two different products was added. Full backend suite: 257 passed, 2 skipped.

## Autopilot (2026-12-06, owner approved the design)

The owner asked for automatic handling of requests. A design was approved (canvas: claude.ai/artifact/WDg46RSRtiRjT9pJCnmnpp) and then built.

| Topic | Decision |
|---|---|
| What it is | Fixed rules on our own server, not a language model: free, instant, explainable, and no patient data leaves the server. |
| Modes, per partner | **Off** (default, as before); **Backup**: the autopilot assigns if no operator acts within 15, 30, 45 or 60 s (default 30); **Full auto**: it assigns as soon as a request arrives. |
| Rules, in order | Exact category, never a higher one; all requested equipment; an available driver with a fix from the last 2 minutes; nearest by road (local OSRM, km), else straight line, and the log says which; within a maximum of 5, 10, 15 or 25 km (default 10). |
| Always a person | Only a higher category is free; nothing suitable is free or near enough; the patient cancels; two drivers in a row did not take it. The request stays with the operator, and the board says why. |
| Operator control | "I'll take it" on any waiting request stops the autopilot for that request. |
| Staffing | A partner with the autopilot on counts as staffed even when no operator is online. |
| Driver refuses | The autopilot offers the next vehicle at once, up to two refusals. |
| Log | Each decision is stored with its reason (vehicle, km, road or straight line, other options), shown on the request card and deleted with the trip after 90 days. |
| Not built from the design | The notification toggles (alert sound per decision, daily summary). The board's existing new-request alerts still sound. The "unclear pickup" rule was dropped, because every request already carries a map pin. |

## Free now, or needs funding

| Works at ৳0 | Needs funding or free hosting later |
|---|---|
| Patient app, dispatch backend and partner portal on this PC | A public server, so phones outside this PC can reach the backend |
| OpenStreetMap tiles for development | A tile service within its usage rules, once there are real users |
| OSRM routing on this PC | OSRM on a server, for a road ETA in the field |
| Map pin and landmark note | Address search |
| Driver app as a sideloaded APK | Play Store listing ($25 one-time) |
| Operator calls the driver by phone (manual notice) | SMS alerts to drivers and OTP for requests without an account |
| 999 button and the dialer | |

