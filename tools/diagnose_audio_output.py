"""Play a speech WAV repeatedly without Qt, OPC UA, MQTT or OpenAI."""

import argparse
import logging
import math
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

import numpy as np
from scipy.signal import resample_poly

from blanky import audio_service as audio
from blanky.audio_diagnostics import PlaybackReport


_SAMPLE = (
    "Esta \u00e9 uma mensagem de teste do Blanky. "
    "O in\u00edcio, o meio e o fim devem ouvir-se por inteiro."
)


def _speech_file(directory: Path) -> Path:
    if not shutil.which("espeak-ng"):
        raise RuntimeError("Instala espeak-ng ou indica um ficheiro WAV de fala com 5 a 8 segundos.")
    source = directory / "espeak.wav"
    speed = 165
    for _ in range(5):
        subprocess.run(["espeak-ng", "-v", "pt", "-s", str(speed), "-w", str(source), _SAMPLE], check=True)
        rate, samples = audio.wav.read(source)
        duration = len(samples) / rate
        if 5 <= duration <= 8:
            divisor = math.gcd(rate, 24000)
            samples = resample_poly(samples.astype(np.float32), 24000 // divisor, rate // divisor)
            output = directory / "blanky-test-24000-mono.wav"
            audio.wav.write(output, 24000, samples.clip(-32768, 32767).astype(np.int16))
            return output
        speed = round(speed * duration / 6.5)
    raise RuntimeError("Nao foi possivel gerar uma amostra de 5 a 8 segundos.")


def _legacy_attempt(path: Path, selector: str | None, lead: float | None) -> PlaybackReport:
    """Reproduce the previous per-WAV path for comparison, never used by Blanky."""
    data, rate = audio._normalize_audio_for_playback(audio.wav.read(path), speech=True)
    lead = 0.22 if lead is None else lead
    primed = audio._prime_speech_output(data, rate, lead)
    report = PlaybackReport("legacy", selector or "system output", "PortAudio",
                            rate, 1 if data.ndim == 1 else data.shape[1], len(primed) / rate,
                            len(data) / rate, lead)
    start = time.monotonic()
    try:
        index, report.device, report.api = audio._resolve_output_device(selector or "")
        audio.sd.stop()
        audio.sd.play(primed, device=index, samplerate=rate, blocking=True, latency="high")
        flags = audio.sd.get_status()
        report.underflows = int(bool(flags and flags.output_underflow))
        report.result = "played"
    except Exception as exc:
        report.error = str(exc)
    finally:
        report.elapsed_s = report.played_s = time.monotonic() - start
    if report.played_s < report.expected_s - 0.25:
        report.duration_anomaly = "short"
    elif report.played_s > report.expected_s + max(0.65, report.expected_s * 0.15):
        report.duration_anomaly = "long"
    return report


def _print_devices():
    print("PortAudio (indice, nome, API, entradas, saidas, taxa nativa):")
    apis = audio.sd.query_hostapis()
    for index, info in enumerate(audio.sd.query_devices()):
        print(f"  {index}: {info['name']} | {apis[info['hostapi']]['name']} | "
              f"in={info['max_input_channels']} out={info['max_output_channels']} | "
              f"{info['default_samplerate']:.0f} Hz")
    if shutil.which("aplay"):
        print("\nDispositivos ALSA (aplay -l):", flush=True)
        subprocess.run(["aplay", "-l"], check=False)
        print("\nNomes PCM ALSA (aplay -L):", flush=True)
        subprocess.run(["aplay", "-L"], check=False)


def _check_path(path: Path):
    rate, samples = audio.wav.read(path)
    duration = len(samples) / rate
    if not 5 <= duration <= 8:
        raise ValueError(f"O WAV deve durar 5 a 8 s. Este dura {duration:.2f} s.")
    return duration


def _run(path: Path, args) -> int:
    duration = _check_path(path)
    modes = ("portaudio", "aplay") if args.mode == "compare" else (args.mode,)
    print(f"Amostra: {path} | {duration:.2f} s | {args.repeats} repeticoes por via", flush=True)
    failures = 0
    for mode in modes:
        audio.close_audio_output()
        print(f"\n=== {mode} ===", flush=True)
        for index in range(1, args.repeats + 1):
            reports = []
            error = ""
            mic_overflows = 0
            print(f"[{index:02d}/{args.repeats:02d}] A reproduzir", flush=True)
            try:
                if args.with_mic:
                    mic_overflows = audio.probe_audio_input()
                if mode == "legacy":
                    reports.append(_legacy_attempt(path, args.portaudio_device, args.lead_seconds))
                    played = reports[-1].result == "played"
                else:
                    played = audio.play_wav_interruptible(
                        str(path), backend=None if mode == "app" else mode,
                        portaudio_device=args.portaudio_device, alsa_device=args.alsa_device,
                        lead_seconds=args.lead_seconds, allow_fallback=mode == "app", on_report=reports.append,
                    )
            except Exception as exc:
                played, error = False, str(exc)
            for report in reports:
                actual = "-" if report.played_s is None else f"{report.played_s:.3f}s"
                print(f"  {report.backend} [{report.api} / {report.device}] "
                      f"{report.sample_rate}Hz/{report.channels}ch "
                      f"esperado={report.expected_s:.3f}s real={actual} "
                      f"underflows={report.underflows} anomalia={report.duration_anomaly} "
                      f"fallback={report.fallback} resultado={report.result}"
                      + (f" erro={report.error}" if report.error else ""), flush=True)
            heard_cut = args.listen and input("  Ouviste algum corte ou perdeste o inicio? [s/N] ").strip().lower() == "s"
            problem = (not played or heard_cut or mic_overflows
                       or any(r.underflows or r.duration_anomaly != "-" for r in reports))
            failures += bool(problem)
            print(f"  {'Problema detetado' if problem else 'Sem cortes detetados pelo software'}"
                  + (f" | overflows do microfone: {mic_overflows}" if mic_overflows else "")
                  + (f" | {error}" if error else ""), flush=True)
            if args.gap_seconds and index < args.repeats:
                time.sleep(args.gap_seconds)
    print(f"\nResultado: {failures} de {len(modes) * args.repeats} repeticoes com problemas.")
    print("Os contadores e os tempos nao detetam cortes analogicos. Ouve o inicio e o fim de cada repeticao.")
    return int(bool(failures))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wav", nargs="?", type=Path, help="WAV de fala de 5 a 8 s (sem ficheiro, usa espeak-ng)")
    parser.add_argument("--mode", choices=("compare", "app", "aplay", "portaudio", "legacy"), default="compare",
                        help="compare: funcao do Blanky com PortAudio persistente e aplay direto; app: via configurada")
    parser.add_argument("--repeats", type=int, default=10)
    parser.add_argument("--alsa-device", help="Nome PCM de aplay -L (predefinicao: default)")
    parser.add_argument("--portaudio-device", help="Indice ou nome exato de uma saida em --list-devices")
    parser.add_argument("--lead-seconds", type=float, help="Duracao do sinal inicial; por omissao, usa a configuracao")
    parser.add_argument("--gap-seconds", type=float, default=0.0, help="Pausa entre repeticoes")
    parser.add_argument("--with-mic", action="store_true", help="Testa o microfone antes de cada reproducao, sem gravar")
    parser.add_argument("--listen", action="store_true", help="Pede confirmacao auditiva apos cada repeticao")
    parser.add_argument("--list-devices", action="store_true", help="Lista dispositivos PortAudio e ALSA e sai")
    args = parser.parse_args()
    if args.repeats < 1 or not 0 <= args.gap_seconds <= 60:
        parser.error("--repeats deve ser positivo e --gap-seconds deve estar entre 0 e 60")
    if args.lead_seconds is not None and not 0 <= args.lead_seconds <= 2:
        parser.error("--lead-seconds deve estar entre 0 e 2")
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    if args.list_devices:
        _print_devices()
        return 0
    try:
        with tempfile.TemporaryDirectory(prefix="blanky-audio-test-") as directory:
            path = args.wav or _speech_file(Path(directory))
            return _run(path, args)
    except (OSError, ValueError, RuntimeError) as exc:
        parser.error(str(exc))
    finally:
        audio.close_audio_output()


if __name__ == "__main__":
    raise SystemExit(main())
