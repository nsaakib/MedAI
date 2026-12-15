"""Live showcase, encrypted drafts and explicit server-enforced publishing."""

import io
import json
import os
import re
from datetime import datetime, timezone, timedelta
from html import escape
from html.parser import HTMLParser
from pathlib import Path
from typing import Literal
from urllib.parse import urlsplit

from fastapi import Depends, HTTPException, UploadFile, File, Response
from fastapi.responses import FileResponse, HTMLResponse
from pydantic import Field, field_validator, model_validator
from PIL import Image, ImageOps, UnidentifiedImageError
from .schemas import Strict
from .core import now, uid
from . import dbcompat

WEB = Path(__file__).parent / "docs_web"
TZ = timezone(timedelta(hours=6), "Asia/Dhaka")
VERSION = "live-docs-8"


class CleanHTML(HTMLParser):
    allowed = {
        "p",
        "br",
        "strong",
        "b",
        "em",
        "i",
        "ul",
        "ol",
        "li",
        "h3",
        "h4",
        "blockquote",
        "a",
    }

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out = []

    def handle_starttag(self, tag, attrs):
        if tag not in self.allowed:
            return
        attributes = ""
        if tag == "a":
            href = dict(attrs).get("href", "")
            if re.match(r"^(https://|mailto:|/(?!/))", href) and not any(
                c in href for c in "\r\n"
            ):
                attributes = (
                    ' href="' + escape(href, quote=True) + '" rel="noopener noreferrer"'
                )
        self.out.append("<" + tag + attributes + ">")

    def handle_endtag(self, tag):
        if tag in self.allowed and tag != "br":
            self.out.append("</" + tag + ">")

    def handle_data(self, data):
        self.out.append(escape(data))


def clean_html(value):
    parser = CleanHTML()
    parser.feed(value)
    parser.close()
    return "".join(parser.out)


class Diagram(Strict):
    nodes: list[str] = Field(min_length=2, max_length=8)
    edges: list[tuple[int, int]] = Field(default_factory=list, max_length=20)

    @model_validator(mode="after")
    def valid(self):
        if any(not n.strip() or len(n) > 90 for n in self.nodes):
            raise ValueError("Use short, nonempty diagram labels.")
        if any(
            a < 0 or b < 0 or a >= len(self.nodes) or b >= len(self.nodes)
            for a, b in self.edges
        ):
            raise ValueError("Invalid diagram connection.")
        return self


class Section(Strict):
    id: str = Field(pattern=r"^[a-z][a-z0-9-]{0,45}$")
    title: str = Field(min_length=2, max_length=90)
    group: Literal["Pitch", "Product", "Engineering", "Operations"]
    body: str = Field(default="", max_length=20000)
    source: Literal[
        "editorial",
        "features",
        "apis",
        "stack",
        "analytics",
        "architecture",
        "data-flow",
        "team",
    ] = "editorial"
    diagram: Diagram | None = None

    @field_validator("body")
    @classmethod
    def sanitize(cls, value):
        return clean_html(value)


class Member(Strict):
    id: str = Field(pattern=r"^[a-zA-Z0-9_-]{1,50}$")
    name: str = Field(min_length=2, max_length=100)
    role: str = Field(min_length=2, max_length=120)
    email: str = Field(max_length=180)
    avatar: str | None = Field(default=None, pattern=r"^[a-f0-9]{32}$")

    @field_validator("email")
    @classmethod
    def email_ok(cls, value):
        if not re.fullmatch(r"[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+", value):
            raise ValueError("Enter a public contact email.")
        return value


class Document(Strict):
    title: str = Field(min_length=2, max_length=100)
    tagline: str = Field(min_length=2, max_length=300)
    team_name: str = Field(default="", max_length=100)
    demo_url: str | None = Field(default=None, max_length=1000)
    sections: list[Section] = Field(min_length=1, max_length=40)
    members: list[Member] = Field(default_factory=list, max_length=20)

    @field_validator("demo_url")
    @classmethod
    def safe_demo(cls, value):
        if not value:
            return None
        parsed = urlsplit(value)
        if (
            parsed.scheme != "https"
            or not parsed.hostname
            or parsed.username
            or parsed.password
        ):
            raise ValueError(
                "Use a public HTTPS demo URL without embedded credentials."
            )
        return value

    @model_validator(mode="after")
    def unique(self):
        if len({s.id for s in self.sections}) != len(self.sections):
            raise ValueError("Section IDs must be unique.")
        if len({s.source for s in self.sections if s.source != "editorial"}) != len(
            [s for s in self.sections if s.source != "editorial"]
        ):
            raise ValueError("Each live block may occur once.")
        required = {
            "features",
            "apis",
            "stack",
            "analytics",
            "architecture",
            "data-flow",
            "team",
        }
        if not required <= {s.source for s in self.sections}:
            raise ValueError("Keep all live documentation blocks.")
        if len({m.id for m in self.members}) != len(self.members):
            raise ValueError("Team member IDs must be unique.")
        return self


class Settings(Strict):
    enabled: bool = False
    mode: Literal["immediate", "window", "duration"] = "window"
    start: datetime = datetime(2027, 6, 10, tzinfo=TZ)
    end: datetime = datetime(2027, 6, 14, 23, 59, 59, tzinfo=TZ)
    duration_minutes: int = Field(default=60, ge=1, le=525600)
    public_analytics: bool = False

    @model_validator(mode="after")
    def window(self):
        if self.start.tzinfo is None or self.end.tzinfo is None:
            raise ValueError("Include a time-zone offset.")
        if self.mode == "window" and self.end <= self.start:
            raise ValueError("End must follow start.")
        return self


class SaveDraft(Strict):
    base_revision: int = Field(ge=0)
    document: Document


class Publish(Strict):
    base_revision: int = Field(ge=0)


class SaveSettings(Strict):
    base_revision: int = Field(ge=0)
    settings: Settings


def seed():
    sections = []

    def add(id, title, group, body, source="editorial", diagram=None):
        sections.append(
            dict(
                id=id,
                title=title,
                group=group,
                body=body,
                source=source,
                diagram=diagram,
            )
        )

    add(
        "problem",
        "The problem",
        "Pitch",
        "<p>Health information in Bangladesh is scattered. A family keeps a paper prescription in hard-to-read handwriting, checks medicine prices at several pharmacies, forgets doses, cannot read its own lab reports, and in an emergency does not know which ambulance to call. When someone needs blood, the family posts on social media and hopes.</p>"
        "<p>Each of these needs has its own app or phone number, mostly in English. Elderly patients and their caregivers end up managing care from memory.</p>",
    )
    add(
        "solution",
        "One app for everyday family health",
        "Pitch",
        "<p>Med.ai brings the scattered pieces into one Bangla–English app:</p>"
        "<ul><li><strong>Scan a prescription</strong>: AI reads Bangla and English handwriting and lists each medicine, dose, meal timing and duration as a draft the user checks.</li>"
        "<li><strong>Reminders</strong>: the prescription becomes a schedule, with a full-screen alarm at dose time.</li>"
        "<li><strong>Live prices and one-tap cart</strong>: prices for the full course on Arogga, cheaper brands with the same ingredient and strength, and a filled cart the user reviews and pays.</li>"
        "<li><strong>AI health assistant</strong>: answers in Bangla, English or Banglish from MedlinePlus, with sources for every answer.</li>"
        "<li><strong>Reports and health numbers</strong>: report explanations with evidence, blood pressure, sugar, weight and pulse, and a doctor directory.</li>"
        "<li><strong>Blood donation</strong>: a request alerts only nearby donors with a matching blood group.</li>"
        "<li><strong>Emergency ambulance</strong>: one button sends the user's location to a partner ambulance center, which dispatches a driver through the Med.ai Driver app.</li></ul>",
    )
    add(
        "why-now",
        "Why now",
        "Pitch",
        "<p>Most Bangladeshi families now have an Android phone with mobile data. Vision language models can read handwriting that classic OCR could not, and free inference tiers make it possible to run an AI product at almost no cost. Online pharmacies such as Arogga already deliver nationwide, but nothing connects the prescription to the purchase and the reminder.</p>",
    )
    add(
        "demo",
        "See the product",
        "Pitch",
        "<p>The 2.5-minute promo video shows the Med.ai app, the Driver app and the operator portal, then the architecture and the RAG pipeline.</p>"
        "<ol><li><strong>Med.ai app</strong> (Android): download <em>MedAI.apk</em> from <a href=\"https://github.com/nsaakib/MedAI/releases/latest\">GitHub Releases</a>.</li>"
        "<li><strong>Med.ai Driver</strong> (Android): <em>MedAI-Driver.apk</em> from the same page.</li>"
        "<li><strong>Operator portal</strong> (web): <a href=\"https://medai-api-14ev.onrender.com/sos/portal\">medai-api-14ev.onrender.com/sos/portal</a>.</li></ol>"
        "<p>The server runs on a free plan. After a quiet period the first request can take up to a minute.</p>",
    )
    add(
        "market",
        "Who we serve",
        "Pitch",
        "<p>Our first users are families in Bangladesh who manage medicines for a parent or a chronic condition, and who prefer Bangla. The ambulance and blood features also serve ambulance centers and voluntary donors.</p>"
        "<p>We have not yet measured market size or willingness to pay independently; we will not quote numbers we have not verified.</p>",
    )
    add(
        "business",
        "Business model (proposed)",
        "Pitch",
        "<p>The patient app stays free. Possible revenue, not yet validated:</p>"
        "<ul><li>Referral partnerships with online pharmacies for completed orders.</li>"
        "<li>A paid dispatch dashboard for ambulance centers with larger fleets.</li>"
        "<li>Sponsored, clearly labelled health programmes with hospitals or NGOs.</li></ul>"
        "<p>No partnership, price or revenue has been agreed yet.</p>",
    )
    add(
        "traction",
        "Evidence so far",
        "Pitch",
        "<ul><li>Three working apps (Med.ai, Med.ai Driver, operator portal) connected to one live backend.</li>"
        "<li>Prescription reader measured on 80 annotated real prescriptions: it finds 77% of medicines; every result is a draft the user checks.</li>"
        "<li>177 Flutter tests and 329 backend tests run on every change.</li>"
        "<li>Health assistant grounded in 1,016 MedlinePlus topics (4,517 passages).</li></ul>"
        "<p>These are engineering results, not user adoption, revenue or clinical outcomes. We make no such claim.</p>",
    )
    add(
        "competition",
        "Alternatives and positioning",
        "Pitch",
        "<p>Families use pharmacy apps (Arogga, MedEasy), telemedicine apps, generic reminder apps, general AI chatbots, Facebook blood groups and ambulance hotlines. Each solves one step, mostly in English.</p>"
        "<p>Med.ai connects the steps: the scanned prescription feeds the reminders, the price check and the cart, and the same app handles blood and ambulance requests, in Bangla.</p>",
    )
    add(
        "advantage",
        "Our approach",
        "Pitch",
        "<ul><li><strong>Bangla first</strong>: Bangla, English and Banglish input everywhere, including the AI assistant.</li>"
        "<li><strong>Grounded AI</strong>: answers cite MedlinePlus sources; without a source the answer is labelled general information.</li>"
        "<li><strong>Human in the loop</strong>: prescriptions are drafts, ambulance autopilot hands hard cases to a person, payments stay with the user.</li>"
        "<li><strong>৳0 to run</strong>: free hosting and free inference tiers, so a pilot costs nothing.</li></ul>",
    )
    add(
        "go-to-market",
        "Go-to-market (planned)",
        "Pitch",
        "<ol><li>Pilot with families and caregivers we know; collect usability and reading-accuracy feedback.</li>"
        "<li>Onboard one or two ambulance centers to the portal and run supervised trips.</li>"
        "<li>Partner with blood donor groups and student organisations for donor sign-ups.</li>"
        "<li>Approach pharmacies and hospitals once usage data exists.</li></ol>",
    )
    add(
        "team",
        "The team",
        "Pitch",
        "<p>The people building Med.ai.</p>",
        "team",
    )
    add(
        "vision",
        "Vision",
        "Pitch",
        "<p>Every family in Bangladesh should be able to understand its medicines, never miss a dose, find blood or an ambulance in minutes, and get trustworthy health answers in its own language, while doctors stay in charge of medical decisions.</p>",
    )
    add(
        "overview",
        "Product overview",
        "Product",
        "<h3>What it does</h3><p>Med.ai is a family health companion: prescription scanning, reminders, medicine prices and cart, an AI health assistant with sources, report explanations, health numbers, blood requests and emergency ambulance.</p>"
        "<h3>Users</h3><ul><li><strong>Patients and caregivers</strong>: the Med.ai app (Android; iPhone build from CI).</li>"
        "<li><strong>Ambulance drivers</strong>: the Med.ai Driver app. Offers ring like an alarm; the trip runs with live GPS.</li>"
        "<li><strong>Ambulance centers</strong>: the web operator portal with requests, live map, fleet, drivers and an autopilot.</li></ul>"
        "<h3>What it is not</h3><p>Med.ai does not diagnose or prescribe. It supports care coordination and points urgent symptoms to emergency help.</p>",
    )
    add(
        "features",
        "Feature matrix",
        "Product",
        "<p>Read from this running server at every refresh. A configured feature means its provider is set up, not that every request succeeds.</p>",
        "features",
    )
    add(
        "architecture",
        "System architecture",
        "Engineering",
        "<p>Three clients talk to one FastAPI backend on Render. User data is encrypted before it is stored in Turso. AI calls go to Groq; prices and the cart go to Arogga; maps and routes use OpenStreetMap and OSRM; blood alerts use Firebase Cloud Messaging.</p>",
        "architecture",
        {
            "nodes": [
                "Med.ai app · Driver app · Operator portal",
                "FastAPI backend on Render (Docker)",
                "Prescription reader · RAG assistant · prices · blood · dispatch",
                "Groq · Arogga · OSRM / OpenStreetMap · Firebase",
                "Turso (libSQL), encrypted records",
            ],
            "edges": [[0, 1], [1, 2], [2, 3], [2, 4]],
        },
    )
    add(
        "data-flow",
        "Data flow: from question to grounded answer",
        "Engineering",
        "<p>The health assistant uses one model call per question, which fits the Groq free tier. Prescriptions follow a similar path: photo → Groq vision → brand-list suggestions → user review → reminders.</p>",
        "data-flow",
        {
            "nodes": [
                "Question in Bangla, English or Banglish",
                "Glossary rewrite into medical search phrases",
                "BM25 over 4,517 MedlinePlus passages + rank fusion",
                "Best topics as sources [M1], [M2]",
                "Answer with citations, or labelled general information",
                "User follow-up",
            ],
            "edges": [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5]],
        },
    )
    add(
        "stack",
        "Technology stack",
        "Engineering",
        "<p>Read from this running server. Credentials, database addresses and patient information are never shown.</p>",
        "stack",
    )
    add(
        "apis",
        "API inventory",
        "Engineering",
        "<p><strong>Exposed:</strong> generated from the registered routes of this server. Most endpoints need a bearer session; ambulance-center and driver endpoints add organisation and role checks.</p>"
        "<p><strong>Used:</strong> Groq chat completions (vision and text), Arogga public product pages and cart, OSRM routing, OpenStreetMap tiles, Firebase Cloud Messaging.</p>",
        "apis",
    )
    add(
        "data",
        "Data layer and privacy",
        "Engineering",
        "<ul><li><strong>Sources</strong>: user photos and entries, MedlinePlus health topics (bundled), Arogga product sitemap and pages, a doctor directory, OpenStreetMap.</li>"
        "<li><strong>Parsing</strong>: Groq vision for prescriptions and report images, local OCR where available, brand-list matching for medicine names.</li>"
        "<li><strong>Storage</strong>: Turso (libSQL). Records are encrypted with a server key before storage and scoped to the account.</li>"
        "<li><strong>Privacy</strong>: a prescription photo goes to the AI provider only after the user agrees. Ambulance offers show patient details to a driver only after acceptance. Blood alerts carry the blood group, bag count and hospital, never phone numbers.</li></ul>",
    )
    add(
        "ai",
        "AI layer",
        "Engineering",
        "<ul><li><strong>Models</strong>: Groq-hosted <em>qwen/qwen3.8-27b</em> (vision) reads prescriptions and report images; <em>openai/gpt-oss-20b</em> writes answers and report explanations. A custom detector + TrOCR pipeline exists for self-hosted use.</li>"
        "<li><strong>Retrieval</strong>: BM25 with query rewriting, multi-query rank fusion and parent-child topics over MedlinePlus; the same ranking over the user's own report chunks. No embeddings or vector database, to stay at ৳0 within 512 MB.</li>"
        "<li><strong>Personalisation</strong>: answers use the conversation and the user's own reports; the language of a thread is kept.</li>"
        "<li><strong>Explainability</strong>: every answer cites its sources; report explanations quote the report lines they use.</li></ul>",
    )
    add(
        "roadmap",
        "Roadmap",
        "Product",
        "<h3>Short term</h3><ul><li>Pilot with families; improve frequency and duration reading on prescriptions.</li><li>Test blood alerts end to end with real donors.</li></ul>"
        "<h3>Mid term</h3><ul><li>Onboard partner ambulance centers; signed iPhone build.</li><li>Bangla voice input for elderly users.</li></ul>"
        "<h3>Long term</h3><ul><li>Pharmacy and hospital partnerships; on-device reading for offline use.</li></ul>",
    )
    add(
        "performance",
        "Performance and scalability",
        "Operations",
        "<ul><li>One model call per health question; recognised report text is cached so images are not read twice.</li>"
        "<li>Model context and output lengths are bounded; requests have timeouts and retries.</li>"
        "<li>The MedlinePlus index is kept in memory and searched in milliseconds.</li>"
        "<li>Limits today: Render free plan (sleeps when idle, 512 MB) and the Groq free tier (about 100 requests a day per model). Scaling means a paid plan; no load test has been run yet.</li></ul>",
    )
    add(
        "security",
        "Security",
        "Operations",
        "<ul><li>Bearer sessions; passwords are hashed; drivers start with a one-time password they must change.</li>"
        "<li>Role checks for patients, ambulance-center operators, drivers and documentation admins.</li>"
        "<li>Records encrypted at rest; secrets only in server environment variables.</li>"
        "<li>This page has its own admin permission, draft/publish flow, version history and a scheduled publishing window.</li></ul>",
    )
    add(
        "analytics",
        "Live system view",
        "Operations",
        "<p>Read from real server state at every refresh. Record counts appear only if an administrator chooses to publish them, and include test accounts.</p>",
        "analytics",
    )
    add(
        "changelog",
        "Changelog",
        "Operations",
        "<h3>December 2026</h3><ul><li>AI health assistant answers from MedlinePlus with sources.</li><li>Blood requests with Firebase push alerts to matching nearby donors.</li><li>Medicine reminders grouped by meal; fixes for quantity and lab misreads.</li><li>Med.ai Driver app and operator portal with autopilot; backend moved to Render + Turso.</li><li>Release v1.0 with both Android APKs; promo video.</li></ul>"
        "<h3>November 2026</h3><ul><li>Live documentation module; report identification and source-grounded report explanations.</li></ul>",
    )
    return Document(
        title="Med.ai: a family health companion for Bangladesh",
        tagline="Scan prescriptions, never miss a dose, check prices, get answers with sources, and reach blood or an ambulance fast, in Bangla and English.",
        team_name="Med.ai",
        demo_url="https://youtu.be/tkO6Cqo9Dmg",
        sections=sections,
    ).model_dump()


def initialize(store):
    with store.db() as db:
        db.executescript(
            """
CREATE TABLE IF NOT EXISTS docs_admins(user_id TEXT PRIMARY KEY REFERENCES users(id),role TEXT NOT NULL CHECK(role IN ('admin','super_admin')));
CREATE TABLE IF NOT EXISTS docs_state(id INTEGER PRIMARY KEY CHECK(id=1),revision INTEGER NOT NULL,draft BLOB NOT NULL,published BLOB,settings BLOB NOT NULL,updated INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS docs_versions(id INTEGER PRIMARY KEY AUTOINCREMENT,actor TEXT NOT NULL,created INTEGER NOT NULL,kind TEXT NOT NULL,payload BLOB NOT NULL);
"""
        )
        db.execute(
            "INSERT OR IGNORE INTO docs_state VALUES(1,0,?,NULL,?,?)",
            (
                store.encrypt(seed()),
                store.encrypt(Settings().model_dump(mode="json")),
                now(),
            ),
        )
        # A draft nobody has saved or published yet follows the current seed,
        # so new content reaches a fresh install; any admin edit is kept.
        db.execute(
            "UPDATE docs_state SET draft=? WHERE id=1 AND revision=0 AND published IS NULL",
            (store.encrypt(seed()),),
        )


def state(store, db=None):
    if db is None:
        with store.db() as connection:
            return state(store, connection)
    row = db.execute("SELECT * FROM docs_state WHERE id=1").fetchone()
    return dict(
        revision=row["revision"],
        draft=store.decrypt(row["draft"]),
        published=store.decrypt(row["published"]) if row["published"] else None,
        settings=store.decrypt(row["settings"]),
        updated=row["updated"],
    )


def visible(data, clock=None):
    config = data["settings"]
    t = now() if clock is None else clock
    if not config["enabled"] or data["published"] is None:
        return False
    if config["mode"] == "immediate":
        return True
    start = datetime.fromisoformat(config["start"]).timestamp()
    end = (
        start + config["duration_minutes"] * 60
        if config["mode"] == "duration"
        else datetime.fromisoformat(config["end"]).timestamp()
    )
    return start <= t <= end


def registry(app):
    from . import report_rag
    from .sos_dispatch import enabled
    from .map_policy import map_config

    sandbox = bool(app.state.sos_sandbox)
    status = report_rag.status()
    models = (
        app.state.prescription_model_status()
        if callable(getattr(app.state, "prescription_model_status", None))
        else {}
    )
    adapter = os.getenv("MEDAI_OCR_ADAPTER", "")
    groq_key = bool(os.getenv("GROQ_API_KEY", "").strip())
    if "groq_rx" in adapter:
        rx_status = "Configured (Groq vision)" if groq_key else "Provider setup required"
    elif models and all(models.values()):
        rx_status = "Local models present"
    else:
        rx_status = "Model setup required"
    market = getattr(app.state, "market", None)
    products = (getattr(market, "status", lambda: {})() or {}).get("product_list", 0)
    try:
        from .rag import library

        data, chunks, _ = library()
        topics, passages = len(data["topics"]), len(chunks)
    except Exception:
        topics = passages = 0
    try:
        from .blood_push import enabled as push_enabled

        push = push_enabled()
    except Exception:
        push = False
    features = [
        {
            "name": "Prescription scan",
            "status": rx_status,
            "basis": "Measured on 80 annotated prescriptions: finds 77% of medicines. Every field is a draft the user checks; the photo leaves the server only after consent.",
        },
        {
            "name": "Medicine reminders",
            "status": "Implemented",
            "basis": "On-device alarms grouped by meal time; needs notification and alarm permissions on the phone.",
        },
        {
            "name": "Live prices and one-tap cart (Arogga)",
            "status": (
                f"Catalog loaded ({products:,} products)" if products else "Catalog not loaded"
            ),
            "basis": "Public Arogga product pages; the user reviews the cart and pays on Arogga.",
        },
        {
            "name": "AI health assistant (MedlinePlus RAG)",
            "status": (
                "Configured" if status["generation_configured"] else "Provider setup required"
            ),
            "basis": (
                f"{topics:,} MedlinePlus topics, {passages:,} passages; answers cite sources or are labelled general information."
                if topics
                else "MedlinePlus library not loaded on this server."
            ),
        },
        {
            "name": "Report explanations",
            "status": (
                "Configured" if status["generation_configured"] else "Provider setup required"
            ),
            "basis": "Account-scoped retrieval over the user's own reports; explanations quote the lines they use.",
        },
        {
            "name": "Report identification",
            "status": "Implemented",
            "basis": "Report headings and result markers; unreadable images can stay unidentified.",
        },
        {
            "name": "Health numbers and doctor directory",
            "status": "Implemented",
            "basis": "Blood pressure, sugar, weight, pulse and lab trends; directory matching is not a diagnosis.",
        },
        {
            "name": "Blood donation",
            "status": "Push alerts on" if push else "In-app only",
            "basis": "Alerts go to nearby donors with a matching group; they carry no phone numbers.",
        },
        {
            "name": "Ambulance dispatch",
            "status": "Sandbox" if sandbox else "Enabled" if enabled() else "Disabled",
            "basis": "Needs a verified partner center with available ambulances; no arrival time is promised.",
        },
        {
            "name": "Driver app and operator portal",
            "status": "Implemented",
            "basis": "Offers ring like an alarm; portal autopilot hands hard cases to a person.",
        },
        {
            "name": "Map basemap",
            "status": "Configured" if map_config()["tiles"] else "Not configured",
            "basis": "OpenStreetMap tiles set by the deployer; not a GPS accuracy claim.",
        },
        {
            "name": "Signed iPhone app",
            "status": "Planned",
            "basis": "An unsigned build is produced by CI; App Store release needs a paid Apple account.",
        },
        {
            "name": "Offline on-device AI",
            "status": "Planned",
            "basis": "Not part of the current deployment.",
        },
    ]
    apis = []
    schema = app.openapi()
    for route in app.routes:
        path = getattr(route, "path", "")
        if not path.startswith("/api/") or path.startswith("/api/docs"):
            continue
        for method in sorted(getattr(route, "methods", []) or []):
            if method in ("HEAD", "OPTIONS"):
                continue
            access = (
                "Public / input validation"
                if path in ("/api/auth/register", "/api/auth/login", "/api/sos/config")
                else "Authenticated; endpoint-specific ownership / role checks"
            )
            operation = schema.get("paths", {}).get(path, {}).get(method.lower(), {})
            request_schema = (
                operation.get("requestBody", {})
                .get("content", {})
                .get("application/json", {})
                .get("schema", {})
            )
            if "$ref" in request_schema:
                request_schema = (
                    schema.get("components", {})
                    .get("schemas", {})
                    .get(request_schema["$ref"].split("/")[-1], request_schema)
                )
            apis.append(
                {
                    "parameters": operation.get("parameters", []),
                    "request_schema": request_schema,
                    "responses": operation.get("responses", {}),
                    "method": method,
                    "path": path,
                    "summary": getattr(route, "summary", None)
                    or (getattr(route, "name", "").replace("_", " ")),
                    "access": access,
                }
            )
    return {
        "features": features,
        "apis": apis,
        "stack": {
            "mobile apps": "Flutter / Dart: Med.ai (Android, iPhone CI build) and Med.ai Driver (Android)",
            "web": "Operator portal and this documentation: plain HTML, CSS and JavaScript served by the backend",
            "backend": "FastAPI / Python in Docker",
            "storage": (
                "Turso (libSQL), records encrypted before storage"
                if dbcompat.turso_settings()
                else "SQLite, records encrypted before storage"
            ),
            "deployment": "Render free web service" if os.getenv("RENDER") else "Self-hosted",
            "ai provider": status["provider"],
            "text model": status["model"],
            "vision model": status["vision_model"],
            "health retrieval": "BM25 + glossary query rewriting + rank fusion over MedlinePlus",
            "report retrieval": status["retrieval"],
            "integrations": "Arogga, OSRM / OpenStreetMap, Firebase Cloud Messaging",
        },
        "system": {
            "docs_revision": VERSION,
            "dispatch_mode": (
                "sandbox" if sandbox else "live" if enabled() else "disabled"
            ),
            "ai_configured": status["generation_configured"],
            "api_endpoints": len(apis),
            "feature_entries": len(features),
            "sampled_at": now(),
        },
    }


def metrics(store):
    with store.db() as db:
        result = {
            name: db.execute("SELECT COUNT(*) FROM " + table).fetchone()[0]
            for name, table in [
                ("accounts", "users"),
                ("uploaded_documents", "documents"),
                ("care_cases", "cases"),
            ]
        }
        result["audit_actions_24h"] = db.execute(
            "SELECT COUNT(*) FROM audits WHERE created>=?", (now() - 86400,)
        ).fetchone()[0]
        tables = {
            r[0]
            for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")
        }
        for name, table in [
            ("ambulance_requests", "sos_requests"),
            ("registered_organizations", "sos_orgs"),
            ("registered_vehicles", "sos_vehicles"),
        ]:
            result[name] = (
                db.execute("SELECT COUNT(*) FROM " + table).fetchone()[0]
                if table in tables
                else 0
            )
    return result


def register_live_docs(app, store, auth):
    initialize(store)

    def admin(user=Depends(auth)):
        with store.db() as db:
            grant = db.execute(
                "SELECT role FROM docs_admins WHERE user_id=?", (user["id"],)
            ).fetchone()
        if not grant:
            raise HTTPException(403, "Documentation administrator permission required.")
        return {**user, "docs_role": grant["role"]}

    def public_state():
        data = state(store)
        if not visible(data):
            raise HTTPException(
                403, "Documentation is not available in the current publishing window."
            )
        return data

    def payload(data, private=False):
        live = registry(app)
        live["metrics"] = (
            metrics(store) if private or data["settings"]["public_analytics"] else None
        )
        return {
            "document": data["draft"] if private else data["published"],
            "live": live,
            "revision": data["revision"],
            "updated": data["updated"],
        }

    def write_snapshot(db, user, data, kind):
        db.execute(
            "INSERT INTO docs_versions(actor,created,kind,payload) VALUES(?,?,?,?)",
            (user["id"], now(), kind, store.encrypt(data["draft"])),
        )
        db.execute(
            "DELETE FROM docs_versions WHERE id NOT IN (SELECT id FROM docs_versions ORDER BY id DESC LIMIT 40)"
        )
        store.audit(db, user["id"], "docs." + kind, "showcase")

    def check_revision(body, data):
        if body.base_revision != data["revision"]:
            raise HTTPException(
                409,
                "Another administrator changed this document. Reload before saving.",
            )

    def save_state(db, data):
        db.execute(
            "UPDATE docs_state SET revision=revision+1,draft=?,published=?,settings=?,updated=? WHERE id=1",
            (
                store.encrypt(data["draft"]),
                store.encrypt(data["published"]) if data["published"] else None,
                store.encrypt(data["settings"]),
                now(),
            ),
        )

    @app.get("/docs", include_in_schema=False)
    def page():
        if not visible(state(store)):
            return HTMLResponse(
                '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Med.ai — Not available</title><link rel="stylesheet" href="/docs/assets/docs.css"></head><body><main class="unavailable"><p class="brand">Med.ai</p><h1>Not available</h1><p>Documentation is not available in the current publishing window.</p></main></body></html>',
                status_code=403,
            )
        return FileResponse(WEB / "index.html")

    @app.get("/docs/admin", include_in_schema=False)
    def editor():
        return FileResponse(WEB / "admin.html")

    @app.get("/docs/assets/{name}", include_in_schema=False)
    def assets(name: str):
        if name not in ("docs.css", "docs.js", "admin.js"):
            raise HTTPException(404)
        return FileResponse(WEB / name)

    @app.get("/api/docs/public")
    def published():
        return payload(public_state())

    @app.get("/api/docs/admin")
    def draft(user=Depends(admin)):
        data = state(store)
        return {
            **payload(data, True),
            "settings": data["settings"],
            "published": data["published"],
            "visible": visible(data),
            "role": user["docs_role"],
        }

    @app.put("/api/docs/admin/draft")
    def save(body: SaveDraft, user=Depends(admin)):
        with store.db() as db:
            db.execute("BEGIN IMMEDIATE")
            data = state(store, db)
            check_revision(body, data)
            data["draft"] = body.document.model_dump()
            write_snapshot(db, user, data, "draft_saved")
            save_state(db, data)
        return {"revision": data["revision"] + 1}

    @app.post("/api/docs/admin/publish")
    def publish(body: Publish, user=Depends(admin)):
        with store.db() as db:
            db.execute("BEGIN IMMEDIATE")
            data = state(store, db)
            check_revision(body, data)
            data["published"] = Document.model_validate(data["draft"]).model_dump()
            write_snapshot(db, user, data, "published")
            save_state(db, data)
        return {"revision": data["revision"] + 1, "visible": visible(data)}

    @app.put("/api/docs/admin/settings")
    def configure(body: SaveSettings, user=Depends(admin)):
        with store.db() as db:
            db.execute("BEGIN IMMEDIATE")
            data = state(store, db)
            check_revision(body, data)
            data["settings"] = body.settings.model_dump(mode="json")
            if body.settings.mode == "duration":
                data["settings"]["start"] = datetime.fromtimestamp(
                    now(), timezone.utc
                ).isoformat()
            save_state(db, data)
            store.audit(db, user["id"], "docs.visibility_changed", "showcase")
        return {"revision": data["revision"] + 1, "visible": visible(data)}

    @app.get("/api/docs/admin/versions")
    def versions(user=Depends(admin)):
        with store.db() as db:
            return [
                dict(r)
                for r in db.execute(
                    "SELECT id,created,kind FROM docs_versions ORDER BY id DESC LIMIT 40"
                )
            ]

    @app.post("/api/docs/admin/versions/{identifier}/restore")
    def restore(identifier: int, body: Publish, user=Depends(admin)):
        with store.db() as db:
            db.execute("BEGIN IMMEDIATE")
            data = state(store, db)
            check_revision(body, data)
            row = db.execute(
                "SELECT payload FROM docs_versions WHERE id=?", (identifier,)
            ).fetchone()
            if not row:
                raise HTTPException(404, "Version not found")
            data["draft"] = Document.model_validate(
                store.decrypt(row["payload"])
            ).model_dump()
            write_snapshot(db, user, data, "draft_restored")
            save_state(db, data)
        return {"revision": data["revision"] + 1}

    @app.post("/api/docs/admin/avatar", status_code=201)
    def avatar(file: UploadFile = File(...), user=Depends(admin)):
        raw = file.file.read(6 * 1024 * 1024 + 1)
        if len(raw) > 6 * 1024 * 1024:
            raise HTTPException(413, "Choose a team image smaller than 6 MB.")
        try:
            with Image.open(io.BytesIO(raw)) as im:
                if im.width * im.height > 25000000:
                    raise HTTPException(413, "Image dimensions too large.")
                im = ImageOps.fit(
                    ImageOps.exif_transpose(im).convert("RGB"), (256, 256)
                )
                out = io.BytesIO()
                im.save(out, format="JPEG", quality=87)
        except (OSError, UnidentifiedImageError, Image.DecompressionBombError):
            raise HTTPException(415, "Choose a valid JPG or PNG team image.") from None
        identifier = uid()
        store.save_file("docs_avatars/" + identifier, out.getvalue())
        with store.db() as db:
            store.audit(db, user["id"], "docs.avatar_uploaded", identifier)
        return {"id": identifier, "width": 256, "height": 256}

    def image(identifier):
        if not re.fullmatch(r"[a-f0-9]{32}", identifier):
            raise HTTPException(404)
        try:
            data = store.load_file("docs_avatars/" + identifier)
        except FileNotFoundError:
            raise HTTPException(404)
        return Response(data, media_type="image/jpeg")

    @app.get("/docs/team/{identifier}", include_in_schema=False)
    def public_avatar(identifier: str):
        data = public_state()
        if identifier not in {m.get("avatar") for m in data["published"]["members"]}:
            raise HTTPException(404)
        return image(identifier)

    @app.get("/api/docs/admin/avatar/{identifier}")
    def private_avatar(identifier: str, user=Depends(admin)):
        return image(identifier)

    @app.get("/api/docs/export")
    def export():
        data = payload(public_state())
        doc = data["document"]
        live = data["live"]
        parts = [
            "# " + doc["title"],
            doc["tagline"],
            "Demo: " + (doc.get("demo_url") or "Not published"),
            "Sampled at: "
            + datetime.fromtimestamp(
                live["system"]["sampled_at"], timezone.utc
            ).isoformat(),
        ]
        for section in doc["sections"]:
            parts += ["## " + section["title"], re.sub("<[^>]+>", " ", section["body"])]
            source = section["source"]
            if source == "features":
                parts += [
                    f"- {f['name']}: {f['status']} — {f['basis']}"
                    for f in live["features"]
                ]
            if source == "apis":
                parts += [
                    f"- {a['method']} {a['path']} — {a['access']}" for a in live["apis"]
                ]
            if source in ("architecture", "data-flow") and section["diagram"]:
                parts += [
                    "```json",
                    json.dumps(section["diagram"], ensure_ascii=False, indent=2),
                    "```",
                ]
            if source == "stack":
                parts += [f"- {k}: {v}" for k, v in live["stack"].items()]
            if source == "analytics":
                parts += [
                    "```json",
                    json.dumps(
                        {"system": live["system"], "metrics": live["metrics"]}, indent=2
                    ),
                    "```",
                ]
            if source == "team":
                parts += [
                    f"- {m['name']} — {m['role']} — {m['email']}"
                    for m in doc["members"]
                ]
        return Response(
            "\n\n".join(parts),
            media_type="text/markdown; charset=utf-8",
            headers={
                "Content-Disposition": 'attachment; filename="MedAI-documentation.md"'
            },
        )
