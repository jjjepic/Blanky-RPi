import importlib
import os
import sys
import tempfile
import types
import unittest
from unittest.mock import patch

from blanky import openai_activity
from blanky.command_parser import interpret_online_items
from blanky.communication_logs import openai_rows


class OpenAiActivityTests(unittest.TestCase):
    def setUp(self):
        importlib.reload(openai_activity)

    def test_success_and_failure_are_reported_without_probe(self):
        self.assertEqual(openai_activity.activity_snapshot(), {"active": 0, "last": None})
        with openai_activity.measure_request("STT"):
            self.assertEqual(openai_activity.activity_snapshot()["active"], 1)
        self.assertEqual(openai_activity.activity_snapshot()["last"]["operation"], "STT")
        self.assertTrue(openai_activity.activity_snapshot()["last"]["ok"])
        with self.assertRaises(ValueError):
            with openai_activity.measure_request("TTS"):
                raise ValueError("private API detail")
        result = openai_activity.activity_snapshot()
        self.assertEqual(result["active"], 0)
        self.assertEqual(result["last"]["operation"], "TTS")
        self.assertFalse(result["last"]["ok"])
        self.assertNotIn("private API detail", str(result))
        history = openai_activity.request_history()
        self.assertEqual([(row["operation"], row["status"]) for row in history], [("STT", "ok"), ("TTS", "failed")])
        self.assertTrue(all(row["duration_ms"] >= 0 for row in history))
        self.assertNotIn("private API detail", str(history))

    def test_interpretation_pairs_request_and_validated_result_in_one_row(self):
        content = '{"items": [{"type":"command","name":"MODE_FAST"}, {"type":"command","name":"INVENTED"}]}'
        response = types.SimpleNamespace(choices=[types.SimpleNamespace(message=types.SimpleNamespace(content=content))])
        client = types.SimpleNamespace(chat=types.SimpleNamespace(completions=types.SimpleNamespace(
            create=lambda **kwargs: response)))
        with patch.dict(sys.modules, {"openai": types.SimpleNamespace(OpenAI=lambda: client)}):
            self.assertEqual([item["name"] for item in interpret_online_items("Novo rápido", "pt")], ["MODE_FAST"])
        row, = openai_rows(openai_activity.request_history(), "pt")
        self.assertEqual(row["transcript"], "Novo rápido")
        self.assertEqual(row["action"], "Interpretação: modo rápido")
        self.assertEqual(row["detail"], "Pedido: Novo rápido · Interpretação: modo rápido")

    def test_failed_interpretation_keeps_input_without_key_or_exception(self):
        def fail(**kwargs):
            raise RuntimeError("private API detail")

        client = types.SimpleNamespace(chat=types.SimpleNamespace(completions=types.SimpleNamespace(create=fail)))
        with patch.dict(sys.modules, {"openai": types.SimpleNamespace(OpenAI=lambda: client)}):
            with self.assertRaises(RuntimeError):
                interpret_online_items("Novo rápido sk-example-secret-token", "pt")
        row, = openai_rows(openai_activity.request_history(), "pt")
        self.assertEqual(row["status"], "Falhou")
        self.assertEqual(row["transcript"], "Novo rápido [redacted]")
        self.assertNotIn("private API detail", str(row))

    def test_tts_uses_selected_speed_and_natural_pt_instructions(self):
        fake_openai = types.ModuleType("openai")
        fake_openai.OpenAI = object
        with patch.dict(sys.modules, {"openai": fake_openai}):
            sys.modules.pop("blanky.speech_service", None)
            speech_service = importlib.import_module("blanky.speech_service")

        calls = []
        fake_client = types.SimpleNamespace(
            audio=types.SimpleNamespace(
                speech=types.SimpleNamespace(
                    create=lambda **kwargs: (calls.append(kwargs), types.SimpleNamespace(read=lambda: b"wave"))[1]
                )
            )
        )
        with tempfile.TemporaryDirectory() as folder, patch.object(speech_service, "_get_client", return_value=fake_client):
            target = os.path.join(folder, "voice.wav")
            speech_service.tts_speak_to_wav("Sistema pronto.", target, speed=0.8, lang="pt")
            with open(target, "rb") as audio_file:
                self.assertEqual(audio_file.read(), b"wave")
        self.assertEqual(calls[0]["speed"], 0.8)
        self.assertIn("português europeu", calls[0]["instructions"])


if __name__ == "__main__":
    unittest.main()
