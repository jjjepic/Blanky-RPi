import io
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

try:
    from tools import diagnose_audio_output as tool
except ImportError:
    tool = None


@unittest.skipIf(tool is None, "Audio dependencies are not installed")
class DiagnoseAudioOutputTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.path = Path(scratch.name) / "six-seconds.wav"
        tool.audio.wav.write(self.path, 24000, tool.np.zeros(24000 * 6, dtype=tool.np.int16))
        self.options = SimpleNamespace(mode="compare", repeats=10, with_mic=False, listen=False,
                                       gap_seconds=0, alsa_device="default", portaudio_device="pulse",
                                       lead_seconds=None)

    def test_compare_runs_ten_per_route_without_silent_fallback(self):
        with (redirect_stdout(io.StringIO()) as output,
              patch.object(tool.audio, "close_audio_output"),
              patch.object(tool.audio, "play_wav_interruptible", return_value=True) as play):
            self.assertEqual(tool._run(self.path, self.options), 0)
        self.assertIn("0 de 20", output.getvalue())
        self.assertEqual([call.kwargs["backend"] for call in play.call_args_list], ["portaudio"] * 10 + ["aplay"] * 10)
        self.assertTrue(all(not call.kwargs["allow_fallback"] for call in play.call_args_list))

    def test_app_mode_detects_underflow_and_exercises_the_microphone(self):
        self.options.mode = "app"
        self.options.with_mic = True
        self.options.repeats = 1

        def play(path, **options):
            options["on_report"](tool.PlaybackReport("aplay", "default", "ALSA PCM", 48000, 2,
                                                     6.62, 6, 0.5, played_s=6.62,
                                                     underflows=1, result="played"))
            return True

        with (redirect_stdout(io.StringIO()) as output,
              patch.object(tool.audio, "close_audio_output"),
              patch.object(tool.audio, "probe_audio_input", return_value=0) as mic,
              patch.object(tool.audio, "play_wav_interruptible", side_effect=play)):
            self.assertEqual(tool._run(self.path, self.options), 1)
        mic.assert_called_once()
        self.assertIn("underflows=1", output.getvalue())
        self.assertIn("1 de 1", output.getvalue())
