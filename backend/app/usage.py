"""Account-scoped request traces. Never persist request bodies, URLs or model text."""
from contextvars import ContextVar
from contextlib import contextmanager
import logging
import os
import time
import httpx
from fastapi import Depends, Query
from fastapi.responses import RedirectResponse
from threading import Lock
from .core import now, uid

_trace = ContextVar("usage_trace", default=None)
_stage = ContextVar("usage_stage", default=None)


def bind(owner):
    if (trace := _trace.get()) is not None:
        trace["owner"] = owner


@contextmanager
def stage(label):
    token = _stage.set(label)
    try:
        yield
    finally:
        _stage.reset(token)


def mark(label, count=None):
    if (trace := _trace.get()) is not None:
        trace["steps"].append({"label": label, "count": count})


def counts(data):
    usage = data.get("usage") or data.get("usageMetadata") or data
    def number(*keys):
        for key in keys:
            n = usage.get(key)
            if type(n) is int and n >= 0:
                return n
    prompt = number("prompt_tokens", "promptTokenCount", "prompt_eval_count")
    output = number("completion_tokens", "candidatesTokenCount", "eval_count")
    total = number("total_tokens", "totalTokenCount")
    if total is None and prompt is not None and output is not None:
        total = prompt + output + (number("thoughtsTokenCount") or 0)
    return {"input": prompt, "output": output, "total": total}


def model_post(provider, model, label, *args, **kwargs):
    trace = _trace.get()
    if trace is None:
        return httpx.post(*args, **kwargs)
    step = dict(provider=provider, model=model, label=_stage.get() or label,
                status=None, input=None, output=None, total=None)
    trace["steps"].append(step)
    start = time.monotonic()
    try:
        response = httpx.post(*args, **kwargs)
        try:
            step["status"] = response.status_code
            step.update(counts(response.json()))
        except Exception:
            pass  # Missing counters must not change the original response.
        return response
    finally:
        step["ms"] = round((time.monotonic() - start) * 1000)


def configured_models(app):
    from . import report_rag, grok_education
    config = report_rag.status()
    models = []
    def add(task, provider, model):
        models.append({"task": task, "provider": provider, "model": model})
    adapter = getattr(app.state, "ocr_adapter", None)
    if getattr(adapter, "__module__", "") == "app.groq_rx" and os.getenv("GROQ_API_KEY", "").strip():
        add("Prescription vision", "groq", os.getenv("GROQ_VISION_MODEL", "qwen/qwen3.8-27b"))
    if config["generation_configured"]:
        add("AI chat · RAG · reports", config["provider"], config["model"])
        if config["vision_model"]:
            add("Report vision", "groq", config["vision_model"])
    glossary = grok_education.settings()
    if glossary:
        add("Education glossary", glossary[0], glossary[1])
    if os.getenv("GEMINI_API_KEY", "").strip():
        add("App guide", "gemini", os.getenv("GEMINI_MODEL", "gemini-2.5-flash"))
    return models


def register_usage(app, store, auth):
    active = {}
    lock = Lock()

    @app.get("/monitor", include_in_schema=False)
    def dashboard():
        return RedirectResponse("/static/monitor/index.html")

    with store.db() as db:
        db.execute("""CREATE TABLE IF NOT EXISTS ai_usage (
            id TEXT PRIMARY KEY, owner TEXT REFERENCES users(id) ON DELETE CASCADE,
            created INTEGER NOT NULL, payload BLOB NOT NULL)""")
        db.execute("CREATE INDEX IF NOT EXISTS usage_owner ON ai_usage(owner,created DESC)")

    @app.middleware("http")
    async def capture(request, call_next):
        if not request.url.path.startswith("/api/") or request.url.path.startswith(("/api/ai-usage", "/api/auth/")):
            return await call_next(request)
        trace = {"steps": [], "id": uid(), "created": now(), "method": request.method}
        with lock:
            active[trace["id"]] = (trace, request.scope)
        token = _trace.set(trace)
        start = time.monotonic()
        response = None
        try:
            response = await call_next(request)
            return response
        finally:
            _trace.reset(token)
            with lock:
                active.pop(trace["id"], None)
            owner = trace.pop("owner", None)
            route = getattr(request.scope.get("route"), "path", "")
            if owner and route:
                trace.update(route=route, status=response.status_code if response else 500,
                             ms=round((time.monotonic() - start) * 1000))
                try:
                    from starlette.concurrency import run_in_threadpool
                    await run_in_threadpool(save, owner, trace)
                    if response is not None:
                        response.headers["X-Usage-Id"] = trace["id"]
                except Exception:
                    logging.getLogger(__name__).warning("Usage trace could not be saved")

    def save(owner, trace):
        with store.db() as db:
            db.execute("INSERT INTO ai_usage VALUES(?,?,?,?)",
                       (trace["id"], owner, trace["created"], store.encrypt(trace)))
            db.execute("""DELETE FROM ai_usage WHERE id IN (
                SELECT id FROM ai_usage WHERE owner=? ORDER BY created DESC,rowid DESC
                LIMIT -1 OFFSET 500)""", (owner,))

    @app.get("/api/ai-usage")
    def history(after: str = Query("", max_length=32), user=Depends(auth)):
        with lock:
            running = [{"id": t["id"], "created": t["created"], "method": t["method"],
                        "route": getattr(scope.get("route"), "path", ""),
                        "steps": [step["label"] for step in t["steps"]]}
                       for t, scope in active.values() if t.get("owner") == user["id"]]
        with store.db() as db:
            cursor = db.execute("SELECT rowid AS seq FROM ai_usage WHERE owner=? AND id=?",
                                (user["id"], after)).fetchone() if after else None
            rows = db.execute("""SELECT payload FROM ai_usage WHERE owner=? AND rowid>?
                ORDER BY rowid DESC LIMIT 500""", (user["id"], cursor["seq"] if cursor else 0)).fetchall()
        return {"events": [store.decrypt(r["payload"]) for r in rows],
                "reset": not cursor, "running": running,
                "configured": configured_models(app)}
