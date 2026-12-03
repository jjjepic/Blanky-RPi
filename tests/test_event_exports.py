import csv
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from PySide6.QtCore import QObject

from blanky.qml_controller import BlankyController


def event(event_id, reason, *, source="plc", command="MODE_FAST", **fields):
    return {
        "id": event_id, "time": f"10:00:{event_id:02d}", "reason": reason,
        "accepted": True, "source": source, "command": command, **fields,
    }


def sample_history():
    return [
        event(4, "queued", source="button", request_id=1, detail_pt="Pedido em fila."),
        event(5, "written", source="opcua", request_id=1, detail_pt="Escrita concluída."),
        event(6, "state_observed", request_id=1),
        event(9, "state_change", command="PLC_STATE", plc_key="mode_change", plc_value=0,
              detail_pt="Modo de mudança inativo."),
        *[event(i, "state_change", command="PLC_STATE", plc_key="light_red",
                plc_value=value, system_stopped=True,
                detail_pt="Luz vermelha acesa." if value else "Luz vermelha apagada.")
          for i, value in [(13, 1), (14, 0), (15, 1)]],
    ]


class EventExportTests(unittest.TestCase):
    def setUp(self):
        self.controller = BlankyController.__new__(BlankyController)
        QObject.__init__(self.controller)
        self.controller._language = "pt"
        self.controller._event_view_mode = "technical"
        self.controller._appearance_mode = "high_contrast"
        self.controller._appearance_text_scale = 1.0
        self.events = sample_history()

    def test_csv_and_pdf_use_the_selected_view(self):
        expected = {
            "simple": (["Hora", "Descrição"], None,
                       ["Modo rápido ativo.", "PLC · Modo de mudança inativo.",
                        "PLC · Luz vermelha intermitente (3 alterações). Último estado observado: acesa."]),
            "compact": (["ID", "Hora", "Origem", "Comando", "Estado", "Descrição"], ["001", "002"],
                        ["Modo rápido ativo.",
                         "Luz vermelha intermitente (3 alterações). Último estado observado: acesa."]),
            "technical": (["ID", "Hora", "Origem", "Comando", "Estado", "Descrição"],
                          ["004", "005", "006", "009", "013", "014", "015"],
                          ["Pedido em fila.", "Escrita concluída.", "Modo rápido ativo.",
                           "Modo de mudança inativo.", "Luz vermelha acesa.", "Luz vermelha apagada.",
                           "Luz vermelha acesa."]),
        }
        with tempfile.TemporaryDirectory() as directory:
            for mode, (headers, ids, descriptions) in expected.items():
                with self.subTest(mode=mode):
                    csv_path = Path(directory, f"{mode}.csv")
                    pdf_path = Path(directory, f"{mode}.pdf")
                    self.controller._write_events_export(self.events, "csv", str(csv_path), mode=mode)
                    with csv_path.open(encoding="utf-8-sig", newline="") as stream:
                        reader = csv.DictReader(stream, delimiter=";")
                        rows = list(reader)
                        self.assertEqual(reader.fieldnames, headers)
                    self.assertEqual([row["Descrição"] for row in rows], descriptions)
                    if ids is not None:
                        self.assertEqual([row["ID"] for row in rows], ids)
                    if mode == "technical":
                        self.assertEqual([row["Estado"] for row in rows[:3]], ["Fila", "Escrita", "Retorno"])
                    with patch.object(self.controller, "_write_events_pdf") as write_pdf:
                        self.controller._write_events_export(self.events, "pdf", str(pdf_path), mode=mode)
                        write_pdf.assert_called_once_with(str(pdf_path), rows, headers)

    def test_display_has_consecutive_compact_ids_without_renumbering_history(self):
        snapshot = {"events": self.events}
        compact = self.controller._build_monitor_events_rich_text(snapshot, compact=True)
        technical = self.controller._build_monitor_events_rich_text(snapshot)
        self.assertIn("[001]", compact)
        self.assertIn("[002]", compact)
        self.assertNotIn("[004]", compact)
        self.assertNotIn("[003]", compact)
        self.assertIn("[004]", technical)
        self.assertIn("[015]", technical)
        self.assertEqual(self.events, sample_history())

    def test_export_respects_view_captured_by_the_dialog(self):
        self.controller._bridge = Mock()
        self.controller._bridge.get_snapshot.return_value = {"events": self.events}
        with patch.object(self.controller, "_write_events_export", return_value="events.csv") as write, \
                patch.object(self.controller, "_set_status"), patch.object(self.controller, "_enqueue_tts"):
            self.controller.exportEventsTo("csv", "events.csv", "simple")
            write.assert_called_once_with(self.events, "csv", "events.csv", mode="simple")
            write.reset_mock()
            self.controller.exportEventsTo("csv", "events.csv")
            write.assert_called_once_with(self.events, "csv", "events.csv", mode="technical")


if __name__ == "__main__":
    unittest.main()
