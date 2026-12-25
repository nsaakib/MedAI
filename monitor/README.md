# Med.ai Activity Monitor

Open [the activity monitor](https://medai-api-14ev.onrender.com/monitor) and sign in with the same Med.ai account used on the phone. The page refreshes every three seconds. For a presentation, select **এই সেশন** before scanning or chatting. The [Bangla walkthrough](DEMO_BN.md) covers model calls, RAG and Arogga activity.

The existing Render service ships the web files from backend/static/monitor using its regular Docker build. The existing APK uses the same API URL. For local testing, run the usual FastAPI server and open http://127.0.0.1:8000/monitor with a local test account.

The dashboard shows up to 500 requests for the signed-in account across its sessions. Running activity is process-local. Completed events use the shared database. The browser keeps its session token in memory.

Token counts come from provider responses. A dash means a count was unavailable. Retries are separate calls. Collection begins when the monitored server version starts. The stored fields include route templates, step labels, model names, counts, status and timings. Offline phone actions and third-party WebView interactions are outside server visibility.
