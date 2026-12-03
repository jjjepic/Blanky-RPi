"""Thread-safe diagnostics for actual OpenAI requests, without probe traffic."""

import threading
import time
from contextlib import contextmanager

from blanky.communication_logs import SessionActivity

_lock = threading.Lock()
_active = 0
_last_result = None
_history = SessionActivity()


@contextmanager
def measure_request(operation: str, **details):
    global _active, _last_result
    started = time.perf_counter()
    with _lock:
        _active += 1
    ok = False
    try:
        yield details
        ok = True
    finally:
        elapsed = round((time.perf_counter() - started) * 1000)
        with _lock:
            _last_result = {"operation": operation, "ok": ok, "ms": elapsed}
            _history.record(operation, "ok" if ok else "failed", duration_ms=elapsed, **details)
            _active -= 1


def activity_snapshot() -> dict:
    with _lock:
        return {"active": _active, "last": dict(_last_result) if _last_result else None}


def request_history() -> list[dict]:
    return _history.snapshot()
