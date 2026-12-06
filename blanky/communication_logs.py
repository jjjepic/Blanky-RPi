"""Bounded session diagnostics and localized rows shared by the UI and exports."""

import threading
from collections import deque
from datetime import datetime

from blanky.command_messages import command_label


LOG_LIMIT = 500
CHANNELS = ("microphone", "openai", "opcua", "mqtt_phone")
METRICS = {
    "microphone": ("capture_ms", "duration_ms"),
    "openai": ("duration_ms",),
    "opcua": ("queue_ms", "write_ms", "return_ms"),
    "mqtt_phone": ("mqtt_processing_ms",),
}


class SessionActivity:
    def __init__(self):
        self._rows = deque(maxlen=LOG_LIMIT)
        self._lock = threading.Lock()

    def record(self, operation, status, **fields):
        row = dict(time=datetime.now().isoformat(timespec="milliseconds"), operation=operation,
                   status=status, **fields)
        with self._lock:
            self._rows.append(row)

    def snapshot(self):
        with self._lock:
            return [row.copy() for row in self._rows]


def _label(lang, pt, en):
    return pt if lang == "pt" else en


def log_columns(channel, lang):
    labels = {
        "time": ("Data e hora", "Date and time"),
        "operation": ("Operação", "Operation"),
        "status": ("Resultado", "Result"),
        "capture_ms": ("Captação (ms)", "Capture (ms)"),
        "duration_ms": ("Duração (ms)", "Duration (ms)"),
        "queue_ms": ("Fila (ms)", "Queue (ms)"),
        "write_ms": ("Escrita (ms)", "Write (ms)"),
        "return_ms": ("Retorno (ms)", "Return (ms)"),
        "mqtt_processing_ms": ("Tratamento (ms)", "Handling (ms)"),
        "detail": ("Descrição", "Description"),
    }
    return [(key, _label(lang, *labels[key])) for key in
            ("time", "operation", "status", *METRICS[channel], "detail")]


def status_label(status, lang):
    labels = {
        "ok": ("Concluído", "Completed"),
        "accepted": ("Pedido aceite", "Request accepted"),
        "captured": ("Frase captada", "Speech captured"),
        "discarded": ("Descartada", "Discarded"),
        "received": ("Recebido", "Received"),
        "queued": ("Em fila", "Queued"),
        "pending": ("A aguardar retorno", "Awaiting return"),
        "state_observed": ("Retorno observado", "Return observed"),
        "state_change": ("Estado recebido", "State received"),
        "system_error": ("Erro do PLC", "PLC error"),
        "timeout": ("Sem retorno no prazo", "Return timed out"),
        "feedback_lost": ("Retorno indisponível", "Feedback lost"),
        "no_fresh_transition": ("Sem nova transição", "No new transition"),
        "write_error": ("Falha de escrita", "Write failed"),
        "reset_error": ("Falha ao terminar o pulso", "Failed to end pulse"),
        "disconnected": ("Ligação interrompida", "Disconnected"),
        "endpoint_changed": ("Destino alterado", "Endpoint changed"),
        "stale_or_endpoint_changed": ("Pedido expirado ou destino alterado", "Request expired or endpoint changed"),
        "superseded": ("Pedido substituído", "Request superseded"),
        "superseded_by_stop": ("Substituído por paragem", "Superseded by stop"),
        "connected": ("Ligado", "Connected"),
        "partial": ("Retorno parcial", "Partial feedback"),
        "not_ready": ("Indisponível", "Unavailable"),
        "failed": ("Falhou", "Failed"),
        "rejected": ("Recusado", "Rejected"),
        "local_only": ("Apenas local", "Local only"),
        "local_sent": ("Processado em teste local", "Processed in local test"),
    }
    return _label(lang, *labels.get(status, ("Estado não identificado", "Unknown status")))


def _intent_summary(intents, lang):
    queries = {
        "QUERY_SYSTEM": ("consultar o estado do sistema", "check system status"),
        "QUERY_MODE": ("consultar o modo ativo", "check the active mode"),
        "QUERY_COMPONENT": ("consultar componente", "check component"),
        "QUERY_COMPONENT_GROUP": ("consultar componentes", "check components"),
        "QUERY_ACTIVE": ("consultar componentes ativos", "check active components"),
        "QUERY_CONNECTIONS": ("consultar as ligações", "check connections"),
        "QUERY_MQTT": ("consultar MQTT", "check MQTT"),
        "QUERY_OPCUA": ("consultar OPC UA", "check OPC UA"),
        "QUERY_OPENAI": ("consultar OpenAI", "check OpenAI"),
        "QUERY_ERRORS": ("consultar erros", "check faults"),
        "QUERY_LAST_EVENT": ("consultar o último evento", "check the last event"),
        "QUERY_OPTIONS": ("consultar as opções disponíveis", "check available actions"),
        "REPEAT": ("repetir a resposta", "repeat the reply"),
    }
    labels = []
    for _, name, target, value in intents:
        description = _label(lang, *queries[name]) if name in queries else command_label(name, lang)
        if target:
            parts = (target.replace("_", " "), value)
            description += f" ({': '.join(part for part in parts if part)})"
        labels.append(description)
    return "; ".join(labels) or _label(lang, "Nenhuma intenção identificada.", "No intent identified.")


def openai_rows(records, lang):
    names = {"STT": ("Transcrição", "Transcription"),
             "IA": ("Interpretação", "Interpretation"),
             "TTS": ("Síntese de voz", "Speech synthesis")}
    rows = []
    for row in records:
        ok = row["status"] == "ok"
        detail = (_label(lang, "Resposta recebida do serviço.", "Response received from the service.")
                  if ok else _label(lang, "O pedido não foi concluído.", "The request did not complete."))
        request = row.get("request_text", "")
        result = ""
        if request:
            result = detail
            if ok and "interpretation" in row:
                result = (_label(lang, "Interpretação", "Interpretation") + ": "
                          + _intent_summary(row["interpretation"], lang))
                if "used_interpretation" in row:
                    result += (" · " + _label(lang, "Usado pelo Blanky", "Used by Blanky") + ": "
                               + _intent_summary(row["used_interpretation"], lang))
            detail = f"{_label(lang, 'Pedido', 'Input')}: {request} · {result}"
        rows.append(dict(time=row["time"], operation=_label(lang, *names.get(row["operation"], ("Pedido", "Request"))),
                         status=status_label(row["status"], lang), duration_ms=row["duration_ms"],
                         detail=detail, transcript=request, action=result))
    return rows


def opcua_rows(records, lang, source_label, describe_return):
    rows = []
    for row in records:
        command = row["command"]
        status = row["ack_status"]
        origin = source_label(row["source"])
        detail = f"{_label(lang, 'Origem', 'Source')}: {origin} | Node ID: {row['node']}"
        if status == "state_observed":
            detail += " · " + describe_return(command, lang)
        rows.append(dict(time=row["time"], operation=command, status=status_label(status, lang),
                         queue_ms=row["queue_ms"], write_ms=row["write_ms"], return_ms=row["ack_ms"],
                         detail=detail))
    return rows


def opcua_observation_rows(events, lang, describe_event):
    """Unsolicited PLC observations have no write or response timing."""
    return [
        dict(time=event.get("timestamp", event["time"]),
             operation=_label(lang, "Retorno PLC", "PLC return"),
             status=status_label(event["reason"], lang),
             detail=_label(lang, "Origem: PLC", "Source: PLC") + " · " + describe_event(event))
        for event in events
        if event["source"] == "plc" and event["command"] == "PLC_STATE"
        and event["reason"] in {"state_change", "system_error"}
    ]


def microphone_rows(records, lang):
    rows = []
    for row in records:
        result = row.get("result")
        status = {"ERROR": "failed", "REJECT": "rejected", "OK": "accepted"}.get(result, "captured")
        operation = _label(lang, "Interação por voz", "Voice interaction")
        detail = []
        transcript = ""
        action = ""
        if row.get("end") in {"audio_error", "stale"}:
            is_synthesis = str(row.get("text", "")).startswith("TTS:")
            operation = (_label(lang, "Síntese de voz", "Speech synthesis") if is_synthesis
                         else _label(lang, "Reprodução de áudio", "Audio playback"))
            if result == "STALE":
                status = "discarded"
                detail.append(_label(lang, "Resposta substituída por informação mais recente.",
                                     "Response superseded by newer information."))
            else:
                detail.append(_label(lang, "Não foi possível preparar ou reproduzir a resposta.",
                                     "The response could not be prepared or played."))
        elif result == "ERROR":
            detail.append(_label(lang, "Falha na interação por voz.", "Voice interaction failed."))
        elif row.get("text"):
            transcript = row["text"]
            detail.append(f"{_label(lang, 'Transcrição', 'Transcript')}: {transcript}")
        if row.get("command") not in {None, "", "--"}:
            detail.append(f"{_label(lang, 'Comando', 'Command')}: {row['command']}")
            if transcript:
                action = command_label(row["command"], lang)
                action = action[:1].upper() + action[1:]
        if row.get("stt"):
            detail.append(f"STT: {round(row['stt'] * 1000)} ms")
        interpretation = row.get("interpretation")
        if isinstance(interpretation, dict):
            kinds = {"command": ("Comando", "Command"), "query": ("Consulta", "Query"), "setting": ("Definição", "Setting")}
            kind = interpretation.get("type")
            if kind in kinds:
                intent = " ".join(str(interpretation[key]) for key in ("target", "value") if interpretation.get(key))
                detail.append(f"{_label(lang, 'Tipo', 'Type')}: {_label(lang, *kinds[kind])}"
                              + (f" ({intent})" if intent else ""))
        if row.get("confidence") is not None:
            detail.append(f"{_label(lang, 'Confiança da interpretação', 'Interpretation confidence')}: {row['confidence']:.2f}")
        capture_ends = {"silence_after_speech": ("Pausa após a fala", "Pause after speech"),
                        "max_record_reached": ("Limite da gravação", "Recording limit")}
        if row.get("end") in capture_ends:
            detail.append(f"{_label(lang, 'Fim da captação', 'Capture ended')}: "
                          f"{_label(lang, *capture_ends[row['end']])}")
        rows.append(dict(time=row.get("timestamp", row.get("time", "")), operation=operation, status=status_label(status, lang),
                         capture_ms=round(row["capture"] * 1000) if row.get("capture") else None,
                         duration_ms=round(row["duration"] * 1000) if row.get("duration") else None,
                         detail=" · ".join(detail), transcript=transcript, action=action))
    return rows


def mqtt_rows(records, events, lang, describe_event):
    operations = {"broker": ("Ligação ao broker", "Broker connection"),
                  "sync": ("Sincronização de estados", "State synchronisation"),
                  "text_online": ("Texto recebido (Online)", "Text received (Online)"),
                  "text_offline": ("Texto recebido (Offline)", "Text received (Offline)")}
    rows = []
    for row in records:
        detail = row.get("topic") or ""
        if row.get("code") is not None:
            detail = f"{_label(lang, 'Código', 'Code')}: {row['code']}"
        rows.append(dict(time=row.get("mqtt_received_at") or row["time"], operation=_label(lang, *operations[row["operation"]]),
                         status=status_label(row["status"], lang), detail=detail,
                         mqtt_processing_ms=row.get("mqtt_processing_ms")))
    for event in events:
        status = event["reason"]
        if status == "written":
            status = "pending"
        if status not in {"queued", "pending", "state_observed", "timeout", "write_error", "reset_error",
                          "disconnected", "feedback_lost", "endpoint_changed", "stale_or_endpoint_changed",
                          "superseded", "superseded_by_stop", "no_fresh_transition", "local_only", "local_sent"}:
            status = "ok" if event["accepted"] else "rejected"
        rows.append(dict(time=event.get("mqtt_received_at") or event.get("timestamp", event["time"]),
                         operation=event["command"], status=status_label(status, lang),
                         detail=describe_event(event), mqtt_processing_ms=event.get("mqtt_processing_ms")))
    return rows


def csv_value(value):
    if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")):
        return "'" + value
    return value
