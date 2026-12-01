import tempfile
import unittest
from pathlib import Path
from threading import Event
from types import SimpleNamespace
from unittest.mock import Mock, patch
from blanky.audio_diagnostics import PlaybackReport, cancel_reason, request_cancel

try:
    import numpy as np
    from blanky import audio_service
except ImportError:
    audio_service = None


@unittest.skipIf(audio_service is None, "Audio dependencies are not installed")
class AudioPlaybackTests(unittest.TestCase):
    def setUp(self):
        volume = audio_service.get_audio_output_volume()
        enabled = audio_service.is_audio_output_enabled()
        self.addCleanup(audio_service.set_audio_output_volume, volume)
        self.addCleanup(audio_service.set_audio_output_enabled, enabled)
        audio_service.set_audio_output_volume(1.0)
        audio_service.set_audio_output_enabled(True)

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

            def fallback(audio, cancel, announce, report):
                self.assertEqual(report.sample_rate, 48000)
                self.assertEqual(audio.shape, (4800 + round(48000 * (report.lead_s + 0.12)), 2))
                self.assertEqual(report.device, "default")
                started.assert_not_called()
                announce()
                return True

            with (patch.object(audio_service.sys, "platform", "linux"),
                  patch.object(audio_service, "_PORTAUDIO") as primary,
                  patch.object(audio_service, "_resolve_output_device", return_value=(2, "2: default", "ALSA")),
                  patch.object(audio_service, "_play_aplay", side_effect=fallback) as alt):
                primary.play.side_effect = OSError("no output")
                reports = []
                self.assertTrue(audio_service.play_wav_interruptible(
                    str(path), Event(), started, backend="portaudio", alsa_device="default", on_report=reports.append))
                np.testing.assert_array_equal(primary.play.call_args.args[0], alt.call_args.args[0])
                self.assertEqual([(r.backend, r.result, r.fallback) for r in reports],
                                 [("portaudio", "error", False), ("aplay", "played", True)])
            started.assert_called_once()

    def test_persistent_stream_reuses_a_fixed_device_and_does_not_drop_samples(self):
        output = audio_service._PersistentOutput()
        data = np.arange(960, dtype=np.float32).reshape(-1, 2) / 1000
        callback_samples = []
        stream = Mock(active=True, latency=0.1)
        clock = SimpleNamespace(outputBufferDacTime=1.0, currentTime=1.0)
        flags = SimpleNamespace(output_underflow=True)
        started = Mock()

        class Pump(Event):
            def wait(self, timeout=None):
                if output.buffer.cursor == 0:
                    out = np.empty_like(data)
                    output._callback(out, len(data), clock, flags)
                    callback_samples.append(out.copy())
                return super().wait(timeout)

        try:
            with patch.object(audio_service.sd, "OutputStream", return_value=stream) as factory:
                for _ in range(2):
                    report = PlaybackReport("portaudio", "2: default", "ALSA", 48000, 2, 0.01, 0.01, 0.0)
                    self.assertTrue(output.play(data, 2, Pump(), started, report))
                    self.assertEqual(report.underflows, 1)
                    self.assertAlmostEqual(report.played_s, 0.01, places=4)
                factory.assert_called_once()
                self.assertEqual(factory.call_args.kwargs["device"], 2)
                self.assertEqual(factory.call_args.kwargs["samplerate"], 48000)
                self.assertEqual(factory.call_args.kwargs["channels"], 2)
                stream.close.assert_not_called()
        finally:
            output.close("test")
        for samples in callback_samples:
            np.testing.assert_array_equal(samples, data)
        stream.close.assert_called_once()

    def test_aplay_uses_explicit_pcm_and_detects_alsa_underrun(self):
        report = PlaybackReport("aplay", "default", "ALSA PCM", 48000, 2, 0.5, 0.5, 0.0)

        def popen(argv, **kwargs):
            self.assertEqual(argv[:3], ["aplay", "-D", "default"])
            rate, samples = audio_service.wav.read(argv[-1])
            self.assertEqual((rate, samples.shape, samples.dtype), (48000, (24000, 2), np.dtype("int16")))
            kwargs["stderr"].write(b"underrun!!! (at least 0.230 ms long)\n")
            return Mock(returncode=0, **{"poll.return_value": 0})

        with (patch.object(audio_service.subprocess, "Popen", side_effect=popen),
              patch.object(audio_service.time, "monotonic", side_effect=[10.0, 10.51])):
            self.assertTrue(audio_service._play_aplay(np.zeros((24000, 2)), Event(), Mock(), report))
        self.assertEqual(report.underflows, 1)
        self.assertAlmostEqual(report.played_s, 0.51)

    def test_no_fallback_after_speech_may_have_started(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "speech.wav"
            audio_service.wav.write(path, 24000, np.full(2400, 1500, dtype=np.int16))

            def aplay(samples, cancel, announce, report):
                announce()
                raise OSError("lost device")

            with (patch.object(audio_service.sys, "platform", "linux"),
                  patch.object(audio_service, "_PORTAUDIO") as alternative,
                  patch.object(audio_service, "_play_aplay", side_effect=aplay)):
                with self.assertRaisesRegex(OSError, "lost device"):
                    audio_service.play_wav_interruptible(str(path), backend="aplay")
                alternative.play.assert_not_called()

    def test_aplay_early_success_exit_is_reported_as_a_cut(self):
        report = PlaybackReport("aplay", "default", "ALSA PCM", 48000, 2, 0.5, 0.5, 0.0)
        process = Mock(returncode=0, **{"poll.return_value": 0})
        started = Mock()
        with (patch.object(audio_service.subprocess, "Popen", return_value=process),
              patch.object(audio_service.time, "monotonic", side_effect=[10.0, 10.02])):
            with self.assertRaisesRegex(RuntimeError, "before the expected end"):
                audio_service._play_aplay(np.zeros((24000, 2)), Event(), started, report)
        started.assert_not_called()

    def test_stop_playback_does_not_call_the_global_sounddevice_stop(self):
        cancel = Event()
        with (patch.object(audio_service, "_ACTIVE_PLAY_CANCEL", cancel),
              patch.object(audio_service, "sd") as sd,
              self.assertLogs("blanky.audio_service", level="INFO") as logs):
            audio_service.stop_playback()
            request_cancel(cancel, "later_reason")
            sd.stop.assert_not_called()
        self.assertEqual(cancel_reason(cancel), "stop_playback")
        self.assertIn("reason=stop_playback", logs.output[0])

    def test_capture_releases_the_output_without_changing_portaudio_defaults(self):
        actions = []
        with (patch.object(audio_service, "_ACTIVE_INPUT_DEVICE", 2),
              patch.object(audio_service, "_ACTIVE_FS", 48000),
              patch.object(audio_service, "_PORTAUDIO") as output,
              patch.object(audio_service, "_record_wav_once", side_effect=lambda *a: actions.append("capture")),
              patch.object(audio_service, "sd") as sd):
            output.close.side_effect = lambda reason: actions.append(reason)
            audio_service.record_wav("ignored.wav")
            self.assertEqual(actions, ["release_usb_before_capture", "capture"])
            sd.stop.assert_not_called()
