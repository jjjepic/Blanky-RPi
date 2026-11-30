import tempfile
import unittest
from pathlib import Path
from threading import Event
from types import SimpleNamespace
from unittest.mock import Mock, patch

try:
    import numpy as np
    from blanky import audio_service
except ImportError:
    audio_service = None


@unittest.skipIf(audio_service is None, "Audio dependencies are not installed")
class AudioPlaybackTests(unittest.TestCase):
    def setUp(self):
        volume = audio_service.get_audio_output_volume()
        self.addCleanup(audio_service.set_audio_output_volume, volume)
        audio_service.set_audio_output_volume(1.0)

    def test_quiet_speech_is_raised_without_clipping_and_respects_volume(self):
        samples = np.array([0.0, 0.06, -0.06, 0.06], dtype=np.float32)
        normal, _ = audio_service._normalize_audio_for_playback((24000, samples))
        speech, _ = audio_service._normalize_audio_for_playback((24000, samples), speech=True)
        self.assertGreater(np.max(np.abs(speech)), 2 * np.max(np.abs(normal)))
        audio_service.set_audio_output_volume(0.5)
        reduced, _ = audio_service._normalize_audio_for_playback((24000, samples), speech=True)
        np.testing.assert_allclose(reduced, speech / 2)
        loud, _ = audio_service._normalize_audio_for_playback(
            (24000, np.array([0.02] * 150 + [1.0, -1.0], dtype=np.float32)), speech=True)
        self.assertLess(np.max(np.abs(loud)), 0.5)

    def test_lead_in_preserves_mono_and_stereo_speech_samples(self):
        for shape in ((240,), (240, 2)):
            samples = np.full(shape, 0.2, dtype=np.float32)
            primed = audio_service._prime_speech_output(samples, 24000)
            lead = round(24000 * audio_service._SPEECH_LEAD_SECONDS)
            np.testing.assert_array_equal(primed[lead:], samples)
            self.assertEqual(primed.shape[1:], samples.shape[1:])
            self.assertLessEqual(np.max(np.abs(primed[:lead])), 0.011)
            self.assertGreater(np.max(np.abs(primed[:lead])), 0.0)

    def test_unstarted_primary_uses_fallback_with_the_same_primed_audio(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "speech.wav"
            audio_service.wav.write(path, 24000, np.full(2400, 1500, dtype=np.int16))
            started = Mock()

            def fallback(audio, rate, cancel, announce, *, lead_seconds):
                self.assertEqual(rate, 24000)
                self.assertEqual(len(audio), 2400 + round(rate * lead_seconds))
                started.assert_not_called()
                announce()
                return True

            with (patch.object(audio_service, "sd") as sd,
                  patch.object(audio_service, "_play_with_system_fallback", side_effect=fallback) as alt):
                sd.get_stream.return_value = SimpleNamespace(active=False)
                self.assertTrue(audio_service.play_wav_interruptible(str(path), Event(), started))
                self.assertEqual(sd.play.call_args.kwargs["latency"], "high")
                np.testing.assert_array_equal(sd.play.call_args.args[0], alt.call_args.args[0])
            started.assert_called_once()
