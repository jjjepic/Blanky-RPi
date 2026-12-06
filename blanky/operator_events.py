"""Operator-facing summaries without changing the technical event history."""

from blanky.command_messages import command_label, component_signal_message, plc_change_message, plc_observation_message
from blanky.opcua_nodes import COMMAND_TO_NODE
from blanky.plc_state import SINGLE_ADVANCE_CYLINDERS, command_target


_COMMAND_BY_STATE = {command_target(command): command for command in COMMAND_TO_NODE}
for key in SINGLE_ADVANCE_CYLINDERS:
    _COMMAND_BY_STATE[key, 0] = f"CYL_{key[-1].upper()}_RETRACT"


def event_color_command(event: dict) -> str:
    if event.get("red_blink_count"):
        return "RED_ON"
    command = str(event.get("command") or "")
    if command == "PLC_STATE":
        return _COMMAND_BY_STATE.get((event.get("plc_key"), event.get("plc_value")), command)
    return command


def pending_message(command: str, lang: str) -> str:
    action = command_label(command, lang)
    action = action[:1].upper() + action[1:]
    return f"{action} · {'A confirmar' if lang == 'pt' else 'Awaiting confirmation'}"


def _state_message(key: str, value: int, lang: str) -> str:
    pt = lang == "pt"
    if key == "start":
        return ("Sistema ligado." if value else "Sistema parado.") if pt else ("System on." if value else "System stopped.")
    if key == "system_error":
        return ("Erro no sistema." if value else "Erro do sistema limpo.") if pt else ("System error." if value else "System error cleared.")
    modes = {"mode_fast": ("rápido", "Fast"), "mode_ideal": ("ideal", "Ideal"),
             "mode_manual": ("manual", "Manual"), "mode_change": ("de mudança", "Change")}
    if key in modes:
        return (f"Modo {modes[key][0]} {'ativo' if value else 'inativo'}." if pt else
                f"{modes[key][1]} mode {'active' if value else 'inactive'}.")
    if key.startswith("motor_") or key in {"light_green", "light_red"}:
        return component_signal_message(key, value, lang)
    if key in {"robot_metal", "robot_nonmetal"}:
        number = 2 if key == "robot_metal" else 3
        return (f"Pedido de recolha {'ativo' if value else 'inativo'} no tapete {number}." if pt else
                f"Pickup request {'active' if value else 'inactive'} on conveyor {number}.")
    return "Estado atualizado." if pt else "State updated."


def operator_message(event: dict, lang: str, fallback: str = "") -> str:
    pt = lang == "pt"
    command, reason = str(event.get("command") or ""), event.get("reason")
    if count := event.get("red_blink_count"):
        on = event["plc_value"] == 1
        if pt:
            return (f"Luz vermelha intermitente ({count} alterações). "
                    f"Último estado observado: {'acesa' if on else 'apagada'}.")
        return (f"Red light blinking ({count} changes). "
                f"Last observed state: {'on' if on else 'off'}.")
    if reason in {"queued", "written"}:
        return pending_message(command, lang)
    if reason == "system_error":
        return _state_message("system_error", 1, lang)
    if command == "PLC_STATE" and event.get("plc_value") is not None:
        key, value = event.get("plc_key", ""), event["plc_value"]
        if key.startswith("cyl_"):
            return plc_change_message(key, value, lang, quality=event.get("plc_quality", "confirmed"))
        return _state_message(key, value, lang)
    target = command_target(command)
    if reason == "state_observed" and target is not None:
        if target[0] in SINGLE_ADVANCE_CYLINDERS:
            return plc_observation_message(command, lang)
        if target[0].startswith("cyl_"):
            return plc_change_message(*target, lang)
        return _state_message(*target, lang)
    action = command_label(command, lang)
    if reason in {"timeout", "feedback_lost", "no_fresh_transition"}:
        return f"Sem confirmação: {action}." if pt else f"No confirmation: {action}."
    if reason in {"write_error", "disconnected", "endpoint_changed", "stale_or_endpoint_changed", "opcua_unavailable"}:
        return f"Envio não concluído: {action}." if pt else f"Send not completed: {action}."
    if reason == "reset_error":
        return f"Falha ao terminar o envio: {action}." if pt else f"Failed to finish sending: {action}."
    if reason in {"superseded", "superseded_by_stop"}:
        return f"Pedido substituído: {action}." if pt else f"Request superseded: {action}."
    return fallback


def summarize_events(events: list[dict]) -> list[dict]:
    confirmed = {event.get("request_id") for event in events
                 if event.get("reason") == "state_observed" and event.get("request_id") is not None}
    rows = []
    request_rows = {}
    for event in events:
        request_id, reason = event.get("request_id"), event.get("reason")
        if reason == "state_change":
            if request_id not in confirmed:
                rows.append(event)
            continue
        if request_id is None:
            rows.append(event)
        elif request_id not in request_rows:
            request_rows[request_id] = len(rows)
            rows.append(event)
        else:
            index = request_rows[request_id]
            first = rows[index]
            rows[index] = {**event, "id": first["id"], "time": first["time"], "source": first["source"]}
            for field in ("timestamp", "mqtt_received_at", "mqtt_processing_ms"):
                if field in first:
                    rows[index][field] = first[field]
    return rows


def operator_event_rows(events: list[dict]) -> list[dict]:
    """Fold consecutive stopped-system red light changes for display only."""
    rows = []
    run = []

    def flush():
        if len(run) >= 3:
            rows.append({**run[-1], "red_blink_count": len(run)})
        else:
            rows.extend(run)
        run.clear()

    for event in summarize_events(events):
        red_change = (event.get("command") == "PLC_STATE" and event.get("source") == "plc"
                      and event.get("reason") == "state_change" and event.get("plc_key") == "light_red"
                      and event.get("system_stopped") is True
                      and event.get("plc_value") in (0, 1)
                      and event.get("request_id") is None and not event.get("request_pending"))
        if not red_change:
            flush()
            rows.append(event)
            continue
        if run and any(event.get(key) != run[-1].get(key) for key in ("generation", "plc_epoch")):
            flush()
        if run and event["plc_value"] == run[-1]["plc_value"]:
            flush()
        run.append(event)
    flush()
    return rows


def compact_events(events: list[dict]) -> list[dict]:
    """Keep unsolicited PLC changes, but omit redundant mode deactivations."""
    return [
        event for event in operator_event_rows(events)
        if event.get("command") != "PLC_STATE"
        or not event.get("plc_key", "").startswith("mode_")
        or event.get("plc_value") == 1
    ]
