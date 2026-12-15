<div align="center">

<img src="assets/medai_brand_mark.png" width="110" alt="Med.ai logo" />

# Med.ai

**A family health companion for Bangladesh, in Bangla and English.**

Prescription scanning · medicine reminders · live prices · AI health answers with sources · blood donation · emergency ambulance

[![Download Android app](https://img.shields.io/badge/Download-Android%20APK-3557ff?style=for-the-badge&logo=android&logoColor=white)](https://github.com/nsaakib/MedAI/releases/latest)
[![Watch the video](https://img.shields.io/badge/Watch-Promo%20video-e5484d?style=for-the-badge&logo=youtube&logoColor=white)](https://youtu.be/tkO6Cqo9Dmg)

![Flutter](https://img.shields.io/badge/Flutter-3.35-02569B?logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-Python%203.11-009688?logo=fastapi&logoColor=white)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iPhone%20%7C%20Web-8b3dff)

<img src="docs/images/cover.jpg" width="820" alt="Med.ai" />

</div>

---

## Contents

- [What Med.ai does](#what-medai-does)
- [Three connected apps](#three-connected-apps)
- [Screenshots](#screenshots)
- [Demo video](#demo-video)
- [How it works](#how-it-works)
- [Download and install](#download-and-install)
- [Run it yourself](#run-it-yourself)
- [Project structure](#project-structure)
- [Testing](#testing)
- [Privacy and safety](#privacy-and-safety)
- [More documentation](#more-documentation)

## What Med.ai does

Health information in Bangladesh is scattered: paper prescriptions, medicine prices, reminders, lab reports, doctors and emergency numbers all live in different places. Med.ai brings them into one app.

| Feature | What it does |
|---|---|
| **Prescription scanning** | Reads Bangla and English handwriting from a photo and lists each medicine with dose, meal timing and duration. The user checks every field before saving. |
| **Reminders** | Turns the prescription into a schedule. At dose time a full-screen alarm appears, even over other apps. |
| **Today at a glance** | The home screen shows today's medicines and the next alarm. |
| **Live prices** | Checks prices on Arogga for the full course and suggests cheaper brands with the same ingredient and strength. |
| **One-tap cart** | Fills the Arogga cart with the right quantities. The user reviews and pays on Arogga. |
| **AI health assistant** | Answers questions in Bangla, English or Banglish from MedlinePlus, and shows the sources for every answer. |
| **Health numbers** | Blood pressure, sugar, weight and pulse, lab report trends, and a doctor directory. |
| **Blood donation** | A blood request alerts only nearby donors with a matching blood group. |
| **Emergency ambulance** | One button sends a request with the user's location to a partner ambulance center. |

## Three connected apps

| App | For | Where |
|---|---|---|
| **Med.ai** | Patients and families | Android APK ([Releases](https://github.com/nsaakib/MedAI/releases/latest)), iPhone build from CI |
| **Med.ai Driver** | Ambulance drivers. The offer rings like an alarm, then the driver runs the trip with live GPS. | Android APK ([Releases](https://github.com/nsaakib/MedAI/releases/latest)), source in [`driver_app/`](driver_app) |
| **Operator portal** | Ambulance centers. Shows requests, a live map, the fleet, drivers and an autopilot. | Web, served by the backend at [`/sos/portal`](https://medai-api-14ev.onrender.com/sos/portal) |

## Screenshots

<table>
  <tr>
    <td><img src="docs/images/scan.jpg" alt="Scan a prescription" /></td>
    <td><img src="docs/images/alarm.jpg" alt="Full-screen medicine alarm" /></td>
  </tr>
  <tr>
    <td><img src="docs/images/prices.jpg" alt="Live prices and cheaper brands" /></td>
    <td><img src="docs/images/chat.jpg" alt="AI health assistant with sources" /></td>
  </tr>
  <tr>
    <td><img src="docs/images/driver.jpg" alt="Med.ai Driver app" /></td>
    <td><img src="docs/images/portal.jpg" alt="Operator portal" /></td>
  </tr>
</table>

Personal details (patient information, names, phone numbers and home locations) are blurred in all screenshots and videos.

## Demo video

**Promo video:** the Med.ai app, the Driver app and the operator portal, then the architecture and the RAG pipeline (2.5 minutes).

[![Watch the Med.ai promo video](https://img.youtube.com/vi/tkO6Cqo9Dmg/hqdefault.jpg)](https://youtu.be/tkO6Cqo9Dmg)

**Idea to Unicorn 2026: official competition demo.** A 3-minute walkthrough in English.

[![Watch the Med.ai demo](https://img.youtube.com/vi/M9BDn0C7zi4/hqdefault.jpg)](https://youtu.be/M9BDn0C7zi4)

## How it works

### System architecture

<img src="docs/images/architecture.jpg" alt="System architecture" />

| Part | Technology |
|---|---|
| Mobile apps | Flutter (Android and iPhone), `flutter_local_notifications` for alarms, `flutter_map` with OpenStreetMap |
| Backend | Python FastAPI in Docker, hosted on Render (free plan) |
| Database | Turso (libSQL). User data is encrypted with a server key before it is stored. |
| AI | Groq: a vision model reads prescriptions, a chat model writes answers |
| Health knowledge | MedlinePlus topics, bundled with the backend |
| Integrations | Arogga (prices and cart), OSRM / OpenStreetMap (routes and maps), Firebase Cloud Messaging (blood alerts) |

### How the AI answers (RAG)

<img src="docs/images/rag.jpg" alt="Retrieval-augmented generation pipeline" />

1. **Question:** in Bangla, English or Banglish, for example *"matha betha korche"*.
2. **Rewrite:** an offline glossary turns it into medical terms, such as *"headache"*.
3. **Search:** BM25 search over 4,517 MedlinePlus passages, with rank fusion.
4. **Context:** only the best-matching topics are passed on.
5. **Answer:** the model must cite its sources as `[M1]`, `[M2]`.

**Corrective check:** if no source supports an answer, it is labelled as general information and no sources are shown. Each question uses a single model call, which fits the Groq free tier.

## Download and install

The latest APKs are on the [Releases page](https://github.com/nsaakib/MedAI/releases/latest).

1. Download `MedAI.apk` (patients and families) or `MedAI-Driver.apk` (ambulance drivers) on an Android phone.
2. Open the file. If Android asks, allow installing apps from this source.
3. Both apps connect to the hosted backend. Nothing else needs to be set up.

The operator portal needs no install: open [`/sos/portal`](https://medai-api-14ev.onrender.com/sos/portal) in a browser and sign in with a partner account.

> The hosted backend runs on a free plan. After a quiet period the first request can take up to a minute while the server wakes up.

## Run it yourself

### Backend

Requires Python 3.11 or 3.12.

```powershell
./START_BACKEND.ps1          # Windows: creates the venv, installs, initialises and starts the API
```

or by hand:

```bash
cd backend
python -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
python -m app.manage init
uvicorn app.server:app --host 0.0.0.0 --port 8000
```

Main settings are environment variables. [`render.yaml`](render.yaml) lists them with comments. Secrets are never stored in this repository.

| Variable | Purpose |
|---|---|
| `MEDAI_ENCRYPTION_KEY` | Encrypts stored user data. Keep a private copy. |
| `MEDAI_TURSO_URL`, `MEDAI_TURSO_TOKEN` | Database |
| `GROQ_API_KEY` | AI answers and prescription reading |
| `MEDAI_FCM_SERVICE_ACCOUNT` | Optional: blood request push alerts |

### Med.ai app

Requires Flutter 3.35 or later.

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://<your-pc-ip>:8000
```

Release build against the hosted backend:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://medai-api-14ev.onrender.com
```

Blood alerts also need `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID` and `FIREBASE_PROJECT_ID` as `--dart-define` values.

### Driver app

```bash
cd driver_app
flutter pub get
flutter build apk --release --dart-define=API_BASE_URL=https://medai-api-14ev.onrender.com
```

### iPhone

The [iPhone build workflow](.github/workflows/ios.yml) builds an unsigned `.ipa` on GitHub Actions. It can be installed with a free Apple ID through a sideloading tool. Push notifications need a paid Apple Developer account, so blood alerts do not reach sideloaded iPhone builds.

## Project structure

```text
lib/                 Med.ai Flutter app
  screens/           Screens: scan, medicines, prices, chat, health, blood, SOS ...
  services/          API client, reminders, blood alerts
driver_app/          Med.ai Driver Flutter app
backend/
  app/               FastAPI app: extraction, RAG, prices, blood, ambulance dispatch
  app/sos_web/       Operator portal (web)
  tests/             Backend tests (pytest)
test/                Flutter tests
docs/images/         README images
render.yaml          Render deployment blueprint
```

## Testing

```bash
flutter analyze && flutter test        # app: 177 tests
cd backend && python -m pytest -q      # backend: 329 tests
```

## Privacy and safety

- Med.ai does not replace a doctor. Answers show their sources, and urgent symptoms point to emergency help.
- Prescription photos are read by AI only after the user agrees, and every medicine is a draft the user checks before saving.
- User data is encrypted before it is stored.
- Ambulance offers show patient details to the driver only after the driver accepts.
- Blood alerts carry only the blood group, bag count and hospital, never phone numbers.

## More documentation

| Document | Topic |
|---|---|
| [backend/API.md](backend/API.md) | Backend API |
| [AMBULANCE_OPERATIONS.md](AMBULANCE_OPERATIONS.md) | Running the ambulance service |
| [AMBULANCE_DECISIONS.md](AMBULANCE_DECISIONS.md) | Dispatch design decisions |
| [AROGGA_INTEGRATION.md](AROGGA_INTEGRATION.md) | Prices and cart |
| [OCR_MODEL_INTEGRATION.md](OCR_MODEL_INTEGRATION.md) | Prescription reading |
| [PHARMACY_MAP.md](PHARMACY_MAP.md) | Pharmacy map |
| [VALIDATION.md](VALIDATION.md) | Validation notes |

---

<div align="center">
Built for Bangladesh · Idea to Unicorn 2026
</div>
