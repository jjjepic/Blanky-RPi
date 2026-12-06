import unittest

from blanky.operator_events import (
    compact_events, event_color_command, operator_event_rows, operator_message, pending_message, summarize_events,
)


def event(number, reason, *, request_id=None, command="MOTOR_1_OFF", source="opcua", **fields):
    return {"id": number, "time": f"10:00:{number:02}", "request_id": request_id,
            "command": command, "source": source, "reason": reason, **fields}


def red_light(number, value, *, stopped=True, **fields):
    return event(number, "state_change", command="PLC_STATE", source="plc", plc_key="light_red",
                 plc_value=value, system_stopped=stopped, **fields)


class OperatorEventTests(unittest.TestCase):
    def test_blink_group_uses_latest_actual_state_without_changing_the_history(self):
        events = [red_light(1, 1), red_light(2, 0), red_light(3, 1), red_light(4, 0)]
        for rows in (operator_event_rows(events), compact_events(events)):
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]["id"], 4)
            self.assertEqual(event_color_command(rows[0]), "RED_ON")
            self.assertEqual(operator_message(rows[0], "pt"),
                             "Luz vermelha intermitente (4 alterações). Último estado observado: apagada.")
        self.assertEqual(summarize_events(events), events)
        self.assertTrue(all("red_blink_count" not in item for item in events))

    def test_does_not_group_single_pulses_unsafe_assumptions_or_requested_light_changes(self):
        events = [
            red_light(1, 1), red_light(2, 0),
            red_light(3, 1, request_pending=True),
            red_light(4, 0, stopped=False),
            red_light(5, 1, stopped=None),
            red_light(6, 0, plc_epoch=1), red_light(7, 1, plc_epoch=1),
            red_light(8, 0, plc_epoch=2),
        ]
        self.assertEqual(operator_event_rows(events), events)
        self.assertEqual(operator_message(events[1], "pt"), "Luz vermelha apagada.")

    def test_fast_mode_confirmation_uses_the_short_operator_text(self):
        row = event(12, "state_observed", command="MODE_FAST", source="plc",
                    detail_pt="O PLC comunica o modo rápido ativo.")
        self.assertEqual(operator_message(row, "pt"), "Modo rápido ativo.")

    def test_external_plc_event_uses_the_equivalent_command_color(self):
        checks = [("start", 0, "STOP"), ("mode_fast", 1, "MODE_FAST"),
                  ("motor_1", 1, "MOTOR_1_ON"), ("motor_2", 0, "MOTOR_2_OFF"),
                  ("light_green", 1, "GREEN_ON"), ("light_red", 0, "RED_OFF"),
                  ("cyl_c", 1, "CYL_C_EXTEND"), ("cyl_d", 0, "CYL_D_RETRACT"),
                  ("robot_nonmetal", 1, "ROBOT_TO_NONMETAL")]
        for key, value, command in checks:
            row = event(1, "state_change", command="PLC_STATE", plc_key=key, plc_value=value, source="plc")
            self.assertEqual(event_color_command(row), command)
            self.assertEqual(row["source"], "plc")

    def test_auto_return_cylinders_do_not_claim_retraction_confirmation(self):
        for letter in ("C", "D"):
            confirmed = event(2, "state_observed", command=f"CYL_{letter}_EXTEND")
            observed = event(3, "state_change", command="PLC_STATE", plc_key=f"cyl_{letter.lower()}", plc_value=1)
            self.assertEqual(operator_message(confirmed, "pt"), f"Cilindro {letter} avançado, com recuo automático.")
            self.assertEqual(operator_message(observed, "pt"), f"Cilindro {letter} avançado.")
            falling = {**observed, "plc_value": 0, "plc_quality": "position_unknown"}
            self.assertEqual(operator_message(falling, "pt"), f"Cilindro {letter} saiu da posição de avanço.")
            self.assertEqual(operator_message({**falling, "plc_quality": "confirmed"}, "pt"),
                             f"Cilindro {letter} recolhido.")
        self.assertEqual(operator_message(event(4, "state_observed", command="CYL_A_EXTEND"), "pt"),
                         "Cilindro A avançado.")

    def test_technical_stages_are_collapsed_without_mutating_history(self):
        queued = event(1, "queued", request_id=7, source="button")
        written = event(2, "written", request_id=7)
        raw_return = event(3, "state_change", request_id=7, command="PLC_STATE", source="plc",
                           plc_key="motor_1", plc_value=0)
        confirmation = event(4, "state_observed", request_id=7, source="plc")
        self.assertEqual(summarize_events([queued, written])[0]["reason"], "written")
        history = [queued, written, raw_return, confirmation]
        rows = summarize_events(history)
        self.assertEqual(len(rows), 1)
        self.assertEqual((rows[0]["time"], rows[0]["source"]), (queued["time"], "button"))
        self.assertEqual(operator_message(rows[0], "pt"), "Motor 1 desligado.")
        self.assertEqual([item["reason"] for item in history], ["queued", "written", "state_change", "state_observed"])

    def test_timeout_does_not_consume_later_plc_change_or_new_request(self):
        history = [event(1, "queued", request_id=1), event(2, "timeout", request_id=1),
                   event(3, "state_change", command="PLC_STATE", plc_key="motor_1", plc_value=0),
                   event(4, "queued", request_id=2)]
        rows = summarize_events(history)
        self.assertEqual([item["reason"] for item in rows], ["timeout", "state_change", "queued"])
        self.assertEqual(operator_message(rows[0], "pt"), "Sem confirmação: desligar o motor 1.")
        self.assertEqual(operator_message(rows[1], "en"), "Motor 1 off.")

    def test_no_physical_claim_for_robot_or_failed_write(self):
        robot = event(1, "state_observed", command="ROBOT_TO_METAL")
        self.assertEqual(operator_message(robot, "pt"), "Pedido de recolha ativo no tapete 2.")
        self.assertEqual(operator_message(event(1, "write_error"), "en"), "Send not completed: turn off motor 1.")
        self.assertEqual(pending_message("CYL_A_RETRACT", "pt"), "Recuar o cilindro A · A confirmar")

    def test_compact_keeps_unsolicited_component_changes_with_plc_origin(self):
        events = [
            event(1, "queued", request_id=8, source="button"),
            event(2, "state_change", command="PLC_STATE", source="plc", plc_key="motor_2", plc_value=1),
            event(3, "state_observed", request_id=8, source="plc"),
            event(4, "state_change", command="PLC_STATE", source="plc", plc_key="mode_fast", plc_value=1),
            event(5, "system_error", command="PLC_STATE", source="plc", plc_key="system_error", plc_value=1),
            event(6, "state_change", command="PLC_STATE", source="plc", plc_key="system_error", plc_value=0),
            event(7, "timeout", request_id=9),
            event(8, "state_change", command="PLC_STATE", source="plc", plc_key="mode_fast", plc_value=0),
        ]
        rows = compact_events(events)
        self.assertEqual([item["id"] for item in rows], [1, 2, 4, 5, 6, 7])
        self.assertEqual((rows[0]["reason"], rows[0]["source"]), ("state_observed", "button"))
        self.assertEqual((rows[1]["source"], operator_message(rows[1], "pt")), ("plc", "Motor 2 ligado."))
        self.assertEqual(len(events), 8)
