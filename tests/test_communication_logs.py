import unittest

from blanky.command_messages import plc_observation_message
from blanky.communication_logs import (
    LOG_LIMIT, SessionActivity, csv_value, log_columns, microphone_rows, mqtt_rows, opcua_observation_rows, opcua_rows,
    openai_rows,
)


TIMING = {
    "time": "2026-12-01T10:15:00", "command": "CYL_D_EXTEND", "source": "button",
    "node": "ns=4;i=14", "queue_ms": 0.0, "write_ms": 104.25, "ack_ms": None, "ack_status": "timeout",
}


class CommunicationLogTests(unittest.TestCase):
    def test_openai_distinguishes_empty_intents_and_locally_protected_queries(self):
        record = {"time": "10:00:00", "operation": "IA", "status": "ok",
                  "duration_ms": 150, "request_text": "Qual é o modo ativo?"}
        empty, guarded = openai_rows([
            dict(record, interpretation=()),
            dict(record, interpretation=(("command", "MODE_FAST", "", ""),),
                 used_interpretation=(("query", "QUERY_MODE", "", ""),)),
        ], "pt")
        self.assertIn("Nenhuma intenção identificada", empty["detail"])
        self.assertIn("Interpretação: modo rápido", guarded["detail"])
        self.assertIn("Usado pelo Blanky: consultar o modo ativo", guarded["detail"])

    def test_opcua_separates_write_from_observation(self):
        rows = opcua_rows([TIMING, {**TIMING, "ack_ms": 1900, "ack_status": "state_observed"}],
                          "pt", str.upper, plc_observation_message)
        self.assertEqual((rows[0]["queue_ms"], rows[0]["write_ms"], rows[0]["return_ms"]), (0.0, 104.25, None))
        self.assertEqual(rows[0]["status"], "Sem retorno no prazo")
        self.assertNotIn("recuo", rows[0]["detail"])
        self.assertEqual(rows[1]["return_ms"], 1900)
        self.assertIn("Cilindro D avançado, com recuo automático.", rows[1]["detail"])

    def test_unsolicited_plc_observation_has_no_write_or_return_durations(self):
        events = [{"time": "10:00:00", "source": "plc", "command": "PLC_STATE", "reason": "state_change"}]
        rows = opcua_observation_rows(events, "pt", lambda event: "Motor 1 ligado.")
        self.assertEqual(rows, [{"time": "10:00:00", "operation": "Retorno PLC",
                                "status": "Estado recebido", "detail": "Origem: PLC · Motor 1 ligado."}])
        self.assertIn(("return_ms", "Retorno (ms)"), log_columns("opcua", "pt"))

    def test_microphone_does_not_export_exception_text(self):
        rows = microphone_rows([{"result": "ERROR", "text": "raw exception containing a secret"},
                                {"result": "OK", "text": "Liga a luz", "capture": 1.5}], "pt")
        self.assertNotIn("secret", str(rows))
        self.assertIsNone(rows[0]["capture_ms"])
        self.assertEqual(rows[1]["capture_ms"], 1500)
        self.assertEqual(rows[1]["status"], "Pedido aceite")
        self.assertEqual(rows[1]["transcript"], "Liga a luz")

    def test_mqtt_does_not_treat_a_successful_write_as_confirmation(self):
        rows = mqtt_rows([], [{"command": "START", "time": "10:00:00", "reason": "written", "accepted": True}],
                         "pt", lambda event: "")
        self.assertEqual(rows[0]["status"], "A aguardar retorno")

    def test_mqtt_rows_use_receipt_time_and_keep_unmeasured_values_blank(self):
        received_at = "2026-12-03T10:00:00.123"
        receipt = {"mqtt_received_at": received_at, "mqtt_processing_ms": 1.65}
        records = [
            {"operation": "broker", "status": "connected", "time": "10:00:00"},
            {"operation": "text_offline", "status": "received", "time": "10:00:01", **receipt},
        ]
        events = [{"command": "START", "time": "10:00:01", "reason": "queued", "accepted": True, **receipt}]
        broker, text, command = mqtt_rows(records, events, "pt", lambda event: "")
        self.assertIsNone(broker["mqtt_processing_ms"])
        for row in (text, command):
            self.assertEqual(row["time"], received_at)
            self.assertEqual(row["mqtt_processing_ms"], 1.65)
        self.assertIn(("mqtt_processing_ms", "Tratamento (ms)"), log_columns("mqtt_phone", "pt"))

    def test_history_is_limited_and_returns_a_copy(self):
        activity = SessionActivity()
        for seq in range(LOG_LIMIT + 1):
            activity.record("sample", "ok", seq=seq)
        snapshot = activity.snapshot()
        self.assertEqual(len(snapshot), LOG_LIMIT)
        self.assertEqual(snapshot[0]["seq"], 1)
        snapshot[0]["seq"] = -1
        self.assertEqual(activity.snapshot()[0]["seq"], 1)

    def test_csv_values_cannot_start_spreadsheet_formulas(self):
        self.assertEqual(csv_value("  =1+2"), "'  =1+2")
        self.assertEqual(csv_value("@value"), "'@value")
        self.assertEqual(csv_value(10.5), 10.5)
