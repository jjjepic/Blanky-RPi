"""Shared playback diagnostics; no speech text or audio is logged."""

import threading
from dataclasses import dataclass


_CANCEL_LOCK = threading.Lock()


def request_cancel(event: threading.Event, reason: str) -> bool:
    """Keep the first reason when different parts of the app cancel the same job."""
    with _CANCEL_LOCK:
        if event.is_set():
            return False
        event.audio_cancel_reason = reason
        event.set()
        return True


def cancel_reason(event: threading.Event) -> str:
    return getattr(event, "audio_cancel_reason", "external_event" if event.is_set() else "-")


@dataclass
class PlaybackReport:
    backend: str
    device: str
    api: str
    sample_rate: int
    channels: int
    expected_s: float
    speech_s: float
    lead_s: float
    fallback: bool = False
    elapsed_s: float = 0.0
    played_s: float | None = None
    underflows: int = 0
    duration_anomaly: str = "-"
    result: str = "error"
    cancel_reason: str = "-"
    error: str = ""
