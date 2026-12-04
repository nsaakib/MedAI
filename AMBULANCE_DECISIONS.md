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
| Clinic website | Not started. Needs separate approval. |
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

## Free now, or needs funding

| Works at ৳0 | Needs funding or free hosting later |
|---|---|
| Patient app, dispatch backend and partner portal on this PC | A public server, so phones outside this PC can reach the backend |
| OpenStreetMap tiles for development | A tile service within its usage rules, once there are real users |
| OSRM routing on this PC | OSRM on a server, for a road ETA in the field |
| Map pin and landmark note | Address search |
| Operator calls the driver by phone (manual notice) | SMS alerts to drivers and OTP for requests without an account |
| 999 button and the dialer | |

