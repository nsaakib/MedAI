# Med.ai ambulance operations

Approved architecture choices are in [AMBULANCE_DECISIONS.md](AMBULANCE_DECISIONS.md).

## Samsung USB and desktop portal

Unlock the phone, enable USB debugging, connect a data cable, and authorize the PC. Stop any older process occupying port 8000 from its own terminal. Run these commands in separate Windows PowerShell terminals.

```powershell
cd D:\med_ai_flutter
.\START_AMBULANCE_SANDBOX.ps1
```

```powershell
cd D:\med_ai_flutter
.\RUN_SAMSUNG_USB.ps1 -Sandbox
```

The launcher checks the sandbox API, locates the authorized Android device, and runs the equivalent of the following. Keep the cable attached and enable phone internet for street tiles.

```powershell
adb devices
adb reverse tcp:18000 tcp:8000
adb reverse --list
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:18000
```

Open [Partner Operations](http://127.0.0.1:8000/sos/portal) on the PC. Use separate fictional patient, operator, and driver sessions. The sandbox partner form can provision a test driver. Operators add more drivers under **চালক / Drivers**: a sandbox driver's mobile number must be `0170000000X`, and the one-time password is shown only once. The driver signs in with that mobile number and must choose a new password first. Add ambulances under **অ্যাম্বুলেন্স / Ambulances**. They start offline. Sign in with a driver in a second browser profile or tab. Requests only reach an organization whose operator has had the portal open within the last 90 seconds. An available ambulance whose driver sends no location for 10 minutes goes offline automatically: the driver must keep **অবস্থান শেয়ার / Location sharing** on. Keep the operator tab visible for alerts, and click once on the page after signing in so the browser allows the alert sound. Drivers turn on offer alerts once per phone under **আমার ট্রিপ → এই ফোনে অফার অ্যালার্ট** (My trips → Offer alerts on this phone) and can send themselves a test alert. Web Push needs the portal opened over HTTPS or through `127.0.0.1` (USB with `adb reverse tcp:18000 tcp:8000`). The server needs internet to reach the browsers' push services. On a USB-connected phone, the portal is at [the reversed loopback address](http://127.0.0.1:18000/sos/portal). The sandbox launcher requires its existing database key and starts with OCR disabled. If the phone had a session against a different backend, sign in against the sandbox.

Check the PC health endpoints before reinstalling. The config response should show `mode=sandbox`, `ambulance_flow=2`, and a tile source.

```powershell
Invoke-RestMethod http://127.0.0.1:8000/health
Invoke-RestMethod http://127.0.0.1:8000/api/sos/config
```

A reachable API and a working basemap are independent. The ambulance screen checks the API every five seconds and shows a notice when it is offline. Use **মানচিত্র আবার আনুন / Reload map** for the map. If the phone shows a USB backend error, verify the serial and reverse mapping. `10.0.2.2` is an emulator address. Use the URL of your own trusted HTTPS origin for a networked build. The loopback commands provide local access.

## Providers and live deployment

Merge the SOS entries in [the backend environment template](backend/.env.example) into the existing private configuration. Live dispatch requires verified partner accounts, driver assignments, a trusted HTTPS reverse proxy, and a deployed backend. Use a tile provider approved for the expected traffic. The sandbox tile fallback is OpenStreetMap. Configure a Nominatim-compatible endpoint for address search and OSRM for route geometry and road-duration ranking. With those providers unavailable, booking still accepts a confirmed map/GPS pin, and tracking still displays fresh GPS fixes. Provider requests carry their relevant coordinates or search text. The optional SMS adapter accepts an HTTPS POST and returns `{"accepted":true}` upon acceptance. A gateway receipt indicates submission. The offer link requires sign-in and only resolves for an authorized active driver offer.

To run the existing backend behind the trusted proxy with the current configuration:

```powershell
cd D:\med_ai_flutter\backend
.\.venv\Scripts\python.exe -m uvicorn app.server:app --host 127.0.0.1 --port 8000 --proxy-headers --forwarded-allow-ips 127.0.0.1 --no-access-log
```

The SOS worker runs with the API lifespan when live dispatch is enabled or in the sandbox. Each request goes to one verified staffed partner at a time. The operator response window defaults to 90 seconds, and fallback is bounded by both a retry count and a total time budget. Verified staff authorize vehicle reservation. The assigned driver accepts separately. Where configured and comparable, road-duration estimates rank suitable vehicles with usable GPS. GPS freshness, accuracy, distance, and fleet capacity provide the fallback.

For a device acceptance run, verify pickup search or map pin, destination, booking, operator approval, driver acceptance, pickup GPS, route, patient on board and completion. Also test decline, expiry with screens closed, cancellation, and a phone network interruption. The driver browser publishes foreground GPS and may pause when backgrounded or locked. Background tracking uses the Med.ai Driver app (see below). Live provider access, operational onboarding, and phone testing are prerequisites for a production launch.

## Driver app (Med.ai Driver)

The driver app lives in [driver_app/](driver_app/). Build it with the server address baked in. Over USB, use the phone's own loopback:

```powershell
cd D:\med_ai_flutter\driver_app
flutter build apk --release --dart-define=API_BASE_URL=http://127.0.0.1:18000
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb install -r build\app\outputs\flutter-apk\app-release.apk
& $adb reverse tcp:18000 tcp:8000
```

For a real deployment, use the HTTPS address of the backend instead. Any other plain `http` address is refused. The app's Gradle settings turn off Kotlin incremental builds, because the project (D:) and the pub cache (C:) are on different drives.

On the phone: allow location and notifications, allow **Full screen notifications** (the app opens that page the first time the driver goes on duty), and set Battery to **Unrestricted** (Settings → Apps → Med.ai Driver → Battery). After reconnecting the USB cable, run the `adb reverse` line again, or the app shows "Cannot reach the server". The driver signs in with their phone number and the password the operator gave them.

## Pilot on this PC (Tailscale Funnel, ৳0)

The owner's choice on 2026-12-06: the pilot runs on this PC, and the internet reaches it through Tailscale Funnel (no card, fixed HTTPS address). The PC must stay on and online while the pilot runs.

**What is exposed.** The pilot server ([backend/app/pilot_server.py](backend/app/pilot_server.py)) serves only sign-in, the app's own sync, the ambulance API, the partner portal and `/sos/privacy`. Everything else returns 404: uploads, OCR, report AI, price lookup and the documents admin. It reads only `backend/.env.pilot`, never the development `.env`, and keeps its data in `backend/pilot-data`, apart from the dev data and the sandbox.

**First time:**

1. Create the settings file and new keys:
   ```powershell
   cd D:\med_ai_flutterackend
   .\.venv\Scripts\python.exe tools\pilot_setup.py
   ```
   Write the two printed keys down and keep them OFF this PC. Without `MEDAI_ENCRYPTION_KEY` the pilot data cannot be read, and without `MEDAI_BACKUP_KEY` no backup can be opened.
2. Fill in the contact line in [backend/app/sos_web/privacy.html](backend/app/sos_web/privacy.html).
3. Build the driver app with the pilot address, for example `flutter build apk --release --dart-define=API_BASE_URL=https://<name>.ts.net`. The patient app takes the same `--dart-define`.

**Each time:**

1. Run [START_AMBULANCE_PILOT.ps1](START_AMBULANCE_PILOT.ps1) and keep its window open. It starts local OSRM, then the server on `127.0.0.1:8020`.
2. Turn the public address on: `tailscale funnel --bg --https=443 http://127.0.0.1:8020`.
3. Check it from a phone on mobile data: `https://<name>.ts.net/sos/privacy`.
4. To take the pilot off the internet: `tailscale funnel --https=443 off`.

**Backups.** [BACKUP_AMBULANCE_PILOT.ps1](BACKUP_AMBULANCE_PILOT.ps1) writes an encrypted backup to `backend\pilot-backups`, opens it again to verify it, and keeps the last 14. Schedule it daily in Windows Task Scheduler. Regularly copy the folder off this PC, to a USB drive or your Google Drive folder. To check a backup: `python toolsackup.py verify <file>`. To restore: stop the server, run `python toolsackup.py restore <file> --to <new empty folder>`, then point `MEDAI_DATA_DIR` in `.env.pilot` at that folder. A restore never overwrites the live folder.

**Data retention.** The worker deletes trips 90 days after they end, with their assignments, alerts and history, plus driver duty and location events older than 90 days. It runs about once an hour. The live GPS fix is already removed at trip end and after 3 minutes without a signal.

**Uptime monitoring.** Use a free external monitor (for example UptimeRobot) on `https://<name>.ts.net/health` every 5 minutes, with alerts to the owner's email or phone app. The owner signs up personally. Check the free plan's current terms, including any commercial-use limits, before relying on it. A monitor on this same PC is useless when the PC is down.

**Onboarding.** Bangla guides for partners: [operators](ambulance_guides/OPERATOR_GUIDE_BN.md) and [drivers](ambulance_guides/DRIVER_GUIDE_BN.md).

## Local road routing (free, development only)

Road distance and arrival time come from OSRM running on this PC in WSL Ubuntu, using OpenStreetMap Bangladesh data. [backend/tools/osrm_local.sh](backend/tools/osrm_local.sh) installs it, prepares the map and starts it. Close Chrome before `setup`. WSL is capped in `%USERPROFILE%\.wslconfig` at 3 GB of RAM.

After the restart, run [backend/tools/START_LOCAL_ROUTING.ps1](backend/tools/START_LOCAL_ROUTING.ps1). WSL powers Ubuntu off when no Windows session is attached, so the script keeps a hidden one open.

Measured on this PC (8 GB RAM, i3-6006U, 2026-12-03): about 13 minutes of preprocessing; peak RAM 2.65 GB for extract and 0.54 GB each for partition and customize; 960 MB of map files; the routing server uses about 0.7 GB.

Start the backend with `MEDAI_SOS_SANDBOX_ROUTING_URL=http://127.0.0.1:5000`. Plain `http` is accepted only for loopback addresses. When OSRM is not running, the app shows no arrival time.

## Reference research

The implementation is original Med.ai source. These projects supplied interaction and architecture references.

| Repository and inspected revision | Applicable pattern and decision |
| --- | --- |
| [ankurdotio/uber-video at ef0ef76](https://github.com/ankurdotio/uber-video/tree/ef0ef76) | Map under staged booking panels, plus distinct request and driver acceptance states. Its React and Node stack stays out of Med.ai. The repository root did not show a license. |
| [Taluxi at 68ac321](https://github.com/sitatec/Taluxi-Open-Source/tree/68ac321) | Flutter map-based passenger flow and separate driver location publishing. Used as a workflow reference. |
| [Traccar Web at 2c9a1dd](https://github.com/traccar/traccar-web/tree/2c9a1dd) | Operational map and fleet/latest-position views. The existing same-origin Med.ai portal renders the dashboard without Traccar dependencies. |
| [Traccar Client at 5062bc6](https://github.com/traccar/traccar-client/tree/5062bc6) | Apache-2.0 native GPS publishing reference. Native background GPS remains separate from the current web workflow. |

Other discovery sources included the [Uber open-source organization](https://github.com/uber), [Uber-clone](https://github.com/topics/uber-clone), [ride-sharing](https://github.com/topics/ride-sharing), and [ride-hailing](https://github.com/topics/ride-hailing) topics. [OSRM API](https://project-osrm.org/docs/v5.24.0/api/) and the [OpenStreetMap tile policy](https://operations.osmfoundation.org/policies/tiles/) informed the provider integration.
