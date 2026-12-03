# Ambulance dispatch: approved decisions

Decided by the project owner on 2026-12-03. Change an entry only with a new decision.

| Topic | Decision |
| --- | --- |
| Foundation | Extend the existing FastAPI dispatch engine. Owner delegated the choice. The in-memory ambulance simulator was removed. |
| Voice | No voice or microphone feature in the ambulance section. Voice input elsewhere, including AI Chat, stays. |
| Maps | Owner delegated the choice. Selected: Stadia Maps with the existing `flutter_map` widget. No account or payment yet. Check Dhaka routes and ETAs before launch. |
| GPS | Hybrid. Driver phone GPS first, dedicated vehicle trackers later. |
| Driver management | Hybrid. PWA/website first, then an Android driver app when needed. Background GPS is the expected reason. |
| Ambulance UI | Full redesign inspired by ride-hailing apps: Bangla first, large controls, few steps, 999 always reachable. Main navigation and unrelated features stay as they are. |
| Clinic website | Not started. Needs separate approval. |
| Patient UI (Phase 1) | Approved by the owner on 2026-12-03 after testing on a Samsung A52. |
| Requests without an account | Planned for Phase 5: phone OTP verification and abuse protection (rate limits, repeat-number checks). Not built yet. |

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
