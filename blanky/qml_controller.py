import os
import csv
import threading
import logging
import html
import textwrap
import re
from datetime import datetime

from PySide6.QtCore import QCoreApplication, QObject, Property, QSettings, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontMetricsF

from blanky.audio_service import (
    apply_audio_input_preset,
    audio_info,
    close_audio_output,
    get_audio_input_preset,
    get_audio_input_settings,
    get_audio_output_volume,
    is_audio_output_enabled,
    play_beep,
    play_wav_interruptible,
    set_audio_output_enabled,
    set_audio_output_volume,
    update_audio_input_settings,
)
from blanky.config import (
    AUDIO_GROUP_WINDOW_SECONDS,
    AUDIO_GROUP_MAX_WAIT_SECONDS,
    AUDIO_TTS_CACHE_ENTRIES,
    MQTT_BROKER_HOST,
    MQTT_BROKER_PORT,
    MQTT_TOPIC_PREFIX,
    OPCUA_URL,
    WAKEWORD_ENABLED,
)
from blanky.mqtt_service import get_mqtt_bridge
from blanky.speech_service import (
    get_tts_voice_options,
    set_openai_api_key,
    set_tts_voice,
    tts_speak_to_wav,
)
from blanky.voice_worker import VoiceWorker
from blanky.wakeword_service import get_wakeword_service
from blanky.command_parser import interpret_online_items, parse_offline_items
from blanky.openai_activity import activity_snapshot, request_history
from blanky.communication_logs import (
    CHANNELS, LOG_LIMIT, SessionActivity, csv_value, log_columns, microphone_rows, mqtt_rows,
    opcua_observation_rows, opcua_rows, openai_rows, status_label,
)
from blanky.color_vision_profiles import get_profile_tokens
from blanky.command_messages import plc_observation_message, rejection_for_event, rejection_message
from blanky.audio_coordinator import AudioCoordinator
from blanky.audio_messages import command_group_key, operational_speech
from blanky.operator_events import (
    compact_events, event_color_command, operator_event_rows, operator_message, pending_message, summarize_events,
)
from blanky.preference_intents import handle_preference
from blanky.event_columns import DESCRIPTION_WIDTH, event_divider, event_header, event_prefix


_LOG = logging.getLogger(__name__)


class BlankyController(QObject):
    statusTextChanged = Signal()
    recognizedTextChanged = Signal()
    commStatusCompactChanged = Signal()
    commDetailsCompactChanged = Signal()
    dateTimeTextChanged = Signal()
    darkModeChanged = Signal()
    appearanceModeChanged = Signal()
    colorVisionProfileChanged = Signal()
    appearanceTextScaleChanged = Signal()
    displayScaleProfileChanged = Signal()
    hoverAnimationsEnabledChanged = Signal()
    eventViewModeChanged = Signal()
    customAppearanceChanged = Signal()
    monitorEventsTextChanged = Signal()
    listeningChanged = Signal()
    languageChanged = Signal()
    ttsVoiceChanged = Signal()
    ttsVoiceOptionsChanged = Signal()
    ttsSpeedChanged = Signal()
    canRepeatTtsChanged = Signal()
    soundEnabledChanged = Signal()
    soundVolumeChanged = Signal()
    audioInputPresetChanged = Signal()
    micSensitivityChanged = Signal()
    micWaitForSpeechChanged = Signal()
    micMinCommandChanged = Signal()
    micSilenceHoldChanged = Signal()
    micMaxGainChanged = Signal()
    micHighpassEnabledChanged = Signal()
    micNoiseGateEnabledChanged = Signal()
    micNoiseReductionEnabledChanged = Signal()
    audioSettingsModeChanged = Signal()
    audioSelectedProfileChanged = Signal()
    audioDiagnosticLogTextChanged = Signal()
    stateCompactChanged = Signal()
    plcAlarmStateChanged = Signal()
    plcAlarmNoticeTimeChanged = Signal()
    communicationSettingsChanged = Signal()
    controlModeChanged = Signal()
    openAiKeyConfiguredChanged = Signal()
    textCommandsResolved = Signal(object, str, str, str)
    textCommandsFailed = Signal(str, str, str)
    mobileTextReceived = Signal(str, str)
    textOnlineFallbackRequested = Signal()
    textBotModeChanged = Signal()
    audioStateReported = Signal(str, str)
    audioDelivered = Signal(object)
    audioPlaybackStateChanged = Signal()

    _SENSITIVITY_FACTOR_MIN = 1.20
    _SENSITIVITY_FACTOR_MAX = 2.60
    _STATE_ORDER = [
        "start",
        "mode_fast",
        "mode_ideal",
        "mode_manual",
        "mode_change",
        "motor_1",
        "motor_2",
        "motor_3",
        "cyl_a",
        "cyl_b",
        "cyl_c",
        "cyl_d",
        "light_green",
        "light_red",
        "robot_metal",
        "robot_nonmetal",
        "system_error",
    ]
    _TEXT = {
        "pt": {
            "language_status": "🇵🇹 Pronto — Português (PT)",
            "language_status_en": "🇬🇧 Pronto — Inglês (EN)",
            "text_status": "Comando por texto",
            "text_offline_status": "Modo Offline",
            "text_online_interpreting": "A perceber...",
            "text_no_commands": "Não percebi",
            "text_online_error": "Não percebi",
            "text_online_fallback": "Online indisponível. Foi usado o modo Offline.",
            "button_status": "Botão selecionado",
            "mqtt_status": "Comando pelo telemóvel",
            "voice_command_status": "Comando por voz",
            "voice_no_speech_status": "Não ouvi nada",
            "voice_listening": "A ouvir...",
            "voice_recognizing": "A perceber...",
            "voice_error": "Ocorreu um erro",
            "awaiting_interaction": "Pode começar.",
            "text_received_response": "A perceber...",
            "voice_prompt": "Fale agora.",
            "system_reset_status": "Sistema reiniciado",
            "shutting_down_status": "A desligar...",
            "starting_status": "A preparar...",
            "export_error": "Erro ao exportar: {error}",
            "exported": "Eventos exportados: {path}",
            "exported_tts": "Eventos exportados.",
            "audio_exported": "Registos de áudio exportados: {path}",
            "audio_exported_tts": "Registos de áudio exportados.",
            "no_audio": "(sem áudio detetado)",
            "error": "Erro: {error}",
            "connected": "Ligado",
            "offline": "Offline",
            "idle": "Sem movimento",
            "microphone": "Microfone",
            "phone": "MQTT Telemóvel",
            "audio_diagnostic": "Diagnóstico de áudio",
            "components_state": "Estado dos Componentes",
            "error_opcua": "Erro OPCUA",
            "error_wakeword": "Erro WakeWord",
            "simple": "Simples",
            "balanced": "Equilibrado",
            "noisy": "Ruidoso",
            "custom": "Personalizado",
            "events_title": "Eventos Blanky",
            "event_report_title": "Relat\u00f3rio de eventos Blanky",
            "voice_preview": "Ol\u00e1, eu sou {voice}.",
            "system_reset": "Sessão reiniciada; o PLC não foi alterado.",
            "system_shutdown": "A desligar.",
        },
        "en": {
            "language_status": "🇬🇧 Ready — English (EN)",
            "language_status_en": "🇵🇹 Ready — Portuguese (PT)",
            "text_status": "Text command",
            "text_offline_status": "Offline mode",
            "text_online_interpreting": "Understanding...",
            "text_no_commands": "I did not understand",
            "text_online_error": "I did not understand",
            "text_online_fallback": "Online is unavailable. Offline mode was used.",
            "button_status": "Button selected",
            "mqtt_status": "Command by phone",
            "voice_command_status": "Voice command",
            "voice_no_speech_status": "I did not hear anything",
            "voice_listening": "Listening...",
            "voice_recognizing": "Understanding...",
            "voice_error": "An error occurred",
            "awaiting_interaction": "You can start.",
            "text_received_response": "Understanding...",
            "voice_prompt": "Speak now.",
            "system_reset_status": "System reset",
            "shutting_down_status": "Shutting down...",
            "starting_status": "Getting ready...",
            "export_error": "Export error: {error}",
            "exported": "Events exported: {path}",
            "exported_tts": "Events exported.",
            "audio_exported": "Audio logs exported: {path}",
            "audio_exported_tts": "Audio logs exported.",
            "no_audio": "(no audio detected)",
            "error": "Error: {error}",
            "connected": "Connected",
            "offline": "Offline",
            "idle": "No traffic",
            "microphone": "Microphone",
            "phone": "MQTT Phone",
            "audio_diagnostic": "Audio diagnostic",
            "components_state": "Component state",
            "error_opcua": "OPCUA error",
            "error_wakeword": "WakeWord error",
            "simple": "Simple",
            "balanced": "Balanced",
            "noisy": "Noisy",
            "custom": "Custom",
            "events_title": "Blanky Events",
            "event_report_title": "Blanky event report",
            "voice_preview": "Hello, I am {voice}.",
            "system_reset": "Session restarted; PLC state unchanged.",
            "system_shutdown": "Shutting down.",
        },
    }

    def __init__(self):
        super().__init__()
        self._status_text = self._language_status("pt")
        self._recognized_text = self._tr("awaiting_interaction", lang="pt")
        self._comm_status_compact = ""
        self._comm_details_compact = ""
        self._datetime_text = ""
        self._settings = QSettings("Blanky", "Blanky")
        self._mqtt_broker_host = str(self._settings.value("mqttBrokerHost", MQTT_BROKER_HOST) or MQTT_BROKER_HOST)
        self._mqtt_broker_port = self._saved_port_value("mqttBrokerPort", MQTT_BROKER_PORT)
        self._mqtt_topic_prefix = str(self._settings.value("mqttTopicPrefix", MQTT_TOPIC_PREFIX) or MQTT_TOPIC_PREFIX).strip("/")
        self._opcua_url = str(self._settings.value("opcuaUrl", OPCUA_URL) or OPCUA_URL)
        self._openai_key_configured = bool(os.environ.get("OPENAI_API_KEY"))
        self._last_capture_duration_s = None
        saved_appearance = str(self._settings.value("appearanceMode", "dark") or "dark").lower()
        legacy_large_readability = saved_appearance == "large_readability"
        self._appearance_mode = saved_appearance if saved_appearance in {
            "dark", "light", "high_contrast", "colorblind", "monochrome", "custom"
        } else "dark"
        saved_color_vision_profile = str(
            self._settings.value("colorVisionProfile", "universal") or "universal"
        ).lower()
        self._color_vision_profile = saved_color_vision_profile if saved_color_vision_profile in {
            "universal", "protan", "deutan", "tritan"
        } else "universal"
        self._appearance_text_scale = self._saved_appearance_value(
            "appearanceTextScale", 1.18 if legacy_large_readability else 1.0, 1.0, 1.25
        )
        saved_display_profile = str(
            self._settings.value("displayScaleProfile", "auto") or "auto"
        ).lower()
        self._display_scale_profile = saved_display_profile if saved_display_profile in {
            "auto", "compact_1280", "hd_1366", "large_1600", "full_hd"
        } else "auto"
        self._hover_animations_enabled = bool(
            self._settings.value("hoverAnimationsEnabled", True, type=bool)
        )
        old_event_mode = "technical" if self._settings.value("technicalEventsEnabled", False, type=bool) else "simple"
        self._event_view_mode = self._settings.value("eventViewMode", old_event_mode, type=str)
        if self._event_view_mode not in {"simple", "compact", "technical"}:
            self._event_view_mode = old_event_mode
        self._custom_hue = self._saved_appearance_value("customHue", 205.0, 0.0, 360.0)
        self._custom_brightness = self._saved_appearance_value("customBrightness", 46.0, 20.0, 80.0)
        self._custom_contrast = self._saved_appearance_value("customContrast", 88.0, 60.0, 100.0)
        self._dark_mode = self._appearance_mode != "light"
        self._monitor_events_rich_text = ""
        self._monitor_events_summary = ""
        self._monitor_events_compact = ""
        self._event_render_key = None
        self._language = "pt"
        self._tts_voice = set_tts_voice("", self._language)
        self._tts_speed = 1.0
        self._textbot_mode = "online"
        self._last_tts_text = ""
        self._last_tts_localized: dict[str, str] = {}
        self._audio_playback_state = "idle"
        self._interaction_generation = 0
        self._sound_enabled = is_audio_output_enabled()
        self._sound_volume = get_audio_output_volume()
        self._audio_input_preset = ""
        self._audio_settings_mode = "auto"
        self._audio_selected_profile = "simple"
        self._audio_diagnostic_entries: list[dict] = []
        self._opcua_link_log = SessionActivity()
        self._opcua_link_state = None
        self._opcua_state_events = []
        self._mqtt_request_events = []
        self._mic_sensitivity = 50.0
        self._mic_wait_for_speech = 0.70
        self._mic_min_command = 0.55
        self._mic_silence_hold = 0.35
        self._mic_max_gain = 4.50
        self._mic_highpass_enabled = False
        self._mic_noise_gate_enabled = False
        self._mic_noise_reduction_enabled = False
        self._state_compact = ""
        self._plc_alarm_state = "unconfirmed"
        self._plc_alarm_notice_time = ""
        self._listening = False
        self._sync_audio_input_state(force=True)
        self._audio_selected_profile = get_audio_input_preset()

        self._bridge = get_mqtt_bridge()
        self.mobileTextReceived.connect(self._on_mobile_text)
        self._bridge.set_mobile_text_handler(self.mobileTextReceived.emit)
        self._bridge.configure_connection(
            self._mqtt_broker_host, self._mqtt_broker_port, self._mqtt_topic_prefix
        )
        self._bridge.configure_opcua_connection(self._opcua_url)
        self._bridge.set_ui_lang(self._language)
        self._wakeword = get_wakeword_service()
        self._wakeword.start()
        self._worker = None
        self._last_event_id_seen = 0

        self.audioStateReported.connect(self._on_audio_state)
        self.audioDelivered.connect(self._remember_tts_text)
        self._audio = AudioCoordinator(
            self._synthesize_audio, play_wav_interruptible,
            self.audioStateReported.emit, self.audioDelivered.emit,
            group_window=AUDIO_GROUP_WINDOW_SECONDS,
            max_group_wait=AUDIO_GROUP_MAX_WAIT_SECONDS,
            cache_entries=AUDIO_TTS_CACHE_ENTRIES,
        )
        self._text_command_queue: list[tuple[dict, str, str, int, bool]] = []
        self._text_request_id = 0
        self._text_response_parts: dict[int, dict[str, list[str]]] = {}
        self._text_command_timer = QTimer(self)
        self._text_command_timer.setSingleShot(True)
        self._text_command_timer.timeout.connect(self._execute_next_text_command)
        self.textCommandsResolved.connect(self._queue_text_commands)
        self.textCommandsFailed.connect(self._handle_text_online_error)

        self._timer = QTimer(self)
        self._timer.setInterval(500)
        self._timer.timeout.connect(self._refresh)
        self._timer.start()
        self._refresh()

    def _saved_appearance_value(self, key: str, default: float, minimum: float, maximum: float) -> float:
        try:
            return max(minimum, min(maximum, float(self._settings.value(key, default))))
        except (TypeError, ValueError):
            return default

    def _saved_port_value(self, key: str, default: int) -> int:
        try:
            return max(1, min(65535, int(self._settings.value(key, default))))
        except (TypeError, ValueError):
            return default

    def _set_custom_appearance_value(self, key: str, value: float, minimum: float, maximum: float):
        value = max(minimum, min(maximum, float(value)))
        attribute = {
            "customHue": "_custom_hue",
            "customBrightness": "_custom_brightness",
            "customContrast": "_custom_contrast",
        }[key]
        if abs(getattr(self, attribute) - value) < 0.001:
            return
        setattr(self, attribute, value)
        self._settings.setValue(key, value)
        self._settings.sync()
        self.customAppearanceChanged.emit()

    # ---------- QML Properties ----------
    @Property(str, notify=statusTextChanged)
    def statusText(self):
        return self._status_text

    @Property(str, notify=recognizedTextChanged)
    def recognizedText(self):
        return self._recognized_text

    @Property(str, notify=commStatusCompactChanged)
    def commStatusCompact(self):
        return self._comm_status_compact

    @Property(str, notify=commDetailsCompactChanged)
    def commDetailsCompact(self):
        return self._comm_details_compact

    @Property(str, notify=dateTimeTextChanged)
    def dateTimeText(self):
        return self._datetime_text

    @Property(bool, notify=darkModeChanged)
    def darkMode(self):
        return self._dark_mode

    @Property(str, notify=appearanceModeChanged)
    def appearanceMode(self):
        return self._appearance_mode

    @Property(str, notify=colorVisionProfileChanged)
    def colorVisionProfile(self):
        return self._color_vision_profile

    @Property(float, notify=appearanceTextScaleChanged)
    def appearanceTextScale(self):
        return self._appearance_text_scale

    @Property(str, notify=displayScaleProfileChanged)
    def displayScaleProfile(self):
        return self._display_scale_profile

    @Property(bool, notify=hoverAnimationsEnabledChanged)
    def hoverAnimationsEnabled(self):
        return self._hover_animations_enabled

    @Property(str, notify=eventViewModeChanged)
    def eventViewMode(self):
        return self._event_view_mode

    @Property(float, notify=customAppearanceChanged)
    def customHue(self):
        return self._custom_hue

    @Property(float, notify=customAppearanceChanged)
    def customBrightness(self):
        return self._custom_brightness

    @Property(float, notify=customAppearanceChanged)
    def customContrast(self):
        return self._custom_contrast

    @Property(str, notify=monitorEventsTextChanged)
    def monitorEventsRichText(self):
        return self._monitor_events_rich_text

    @Property(str, notify=monitorEventsTextChanged)
    def monitorEventsSummary(self):
        return self._monitor_events_summary

    @Property(str, notify=monitorEventsTextChanged)
    def monitorEventsCompact(self):
        return self._monitor_events_compact

    @Property(str, notify=languageChanged)
    def monitorEventsHeader(self):
        return event_header(self._language) + "\n" + event_divider()

    @Property(bool, notify=listeningChanged)
    def listening(self):
        return self._listening

    @Property(str, notify=languageChanged)
    def language(self):
        return self._language

    @Property(str, notify=ttsVoiceChanged)
    def ttsVoice(self):
        return self._tts_voice

    @Property(str, notify=ttsVoiceOptionsChanged)
    def ttsVoiceOptions(self):
        return "|".join(get_tts_voice_options(self._language))

    @Property(str, notify=textBotModeChanged)
    def textBotMode(self):
        return self._textbot_mode

    @Property(float, notify=ttsSpeedChanged)
    def ttsSpeed(self):
        return self._tts_speed

    @Property(bool, notify=canRepeatTtsChanged)
    def canRepeatTts(self):
        return bool(self._last_tts_text)

    @Property(str, notify=audioPlaybackStateChanged)
    def audioPlaybackState(self):
        return self._audio_playback_state

    @Property(QUrl, constant=True)
    def defaultExportFolder(self):
        """Expose the project's exports folder as the initial folder-dialog location."""
        export_dir = os.path.abspath(os.path.join(os.getcwd(), "exports"))
        os.makedirs(export_dir, exist_ok=True)
        return QUrl.fromLocalFile(export_dir)

    @Property(bool, notify=soundEnabledChanged)
    def soundEnabled(self):
        return self._sound_enabled

    @Property(float, notify=soundVolumeChanged)
    def soundVolume(self):
        return float(self._sound_volume)

    @Property(str, notify=audioInputPresetChanged)
    def audioInputPreset(self):
        return self._audio_input_preset

    @Property(float, notify=micSensitivityChanged)
    def micSensitivity(self):
        return float(self._mic_sensitivity)

    @Property(float, notify=micWaitForSpeechChanged)
    def micWaitForSpeech(self):
        return float(self._mic_wait_for_speech)

    @Property(float, notify=micMinCommandChanged)
    def micMinCommand(self):
        return float(self._mic_min_command)

    @Property(float, notify=micSilenceHoldChanged)
    def micSilenceHold(self):
        return float(self._mic_silence_hold)

    @Property(float, notify=micMaxGainChanged)
    def micMaxGain(self):
        return float(self._mic_max_gain)

    @Property(bool, notify=micHighpassEnabledChanged)
    def micHighpassEnabled(self):
        return self._mic_highpass_enabled

    @Property(bool, notify=micNoiseGateEnabledChanged)
    def micNoiseGateEnabled(self):
        return self._mic_noise_gate_enabled

    @Property(bool, notify=micNoiseReductionEnabledChanged)
    def micNoiseReductionEnabled(self):
        return self._mic_noise_reduction_enabled

    @Property(str, notify=audioSettingsModeChanged)
    def audioSettingsMode(self):
        return self._audio_settings_mode

    @Property(str, notify=audioSelectedProfileChanged)
    def audioSelectedProfile(self):
        return self._audio_selected_profile

    @Property(str, notify=communicationSettingsChanged)
    def mqttBrokerHost(self):
        return self._mqtt_broker_host

    @Property(int, notify=communicationSettingsChanged)
    def mqttBrokerPort(self):
        return self._mqtt_broker_port

    @Property(str, notify=communicationSettingsChanged)
    def mqttTopicPrefix(self):
        return self._mqtt_topic_prefix

    @Property(str, notify=communicationSettingsChanged)
    def opcuaUrl(self):
        return self._opcua_url

    @Property(bool, notify=openAiKeyConfiguredChanged)
    def openAiKeyConfigured(self):
        return self._openai_key_configured

    @Property(str, notify=audioDiagnosticLogTextChanged)
    def audioDiagnosticLogText(self):
        if not self._audio_diagnostic_entries:
            return ""

        return "\n".join(line for line, _ in self._build_audio_diagnostic_lines())

    @Property(str, notify=audioDiagnosticLogTextChanged)
    def audioDiagnosticRichText(self):
        rows = self._build_audio_diagnostic_lines()
        if not rows:
            return ""
        rich_rows = [
            f"<span style='color:{color};'>{html.escape(line)}</span>"
            for line, color in rows
        ]
        return "<pre style='font-family:Consolas; font-size:11px;'>" + "\n".join(rich_rows) + "</pre>"

    def _build_audio_diagnostic_lines(self) -> list[tuple[str, str]]:
        """Format voice diagnostics once for both plain and coloured views."""

        id_w = 5
        time_w = 8
        capture_w = 8
        transcript_w = 28
        command_w = 14
        result_w = 9
        duration_w = 7
        lines: list[tuple[str, str]] = []
        for index, entry in enumerate(self._audio_diagnostic_entries, start=1):
            command = str(entry["command"])
            result = str(entry.get("result", "--")).upper()
            result_label = (
                "✓ OK" if result == "OK" else
                "✕ REJECT" if result == "REJECT" else
                "○ " + result
            )
            line_color = self._event_visual_color(command, result == "OK")
            transcript_lines = textwrap.wrap(
                str(entry["text"]), width=transcript_w,
                break_long_words=True, break_on_hyphens=False,
            ) or [""]
            prefix = (
                f"[{index:03d}]".ljust(id_w) + " | "
                + str(entry["time"]).ljust(time_w) + " | "
                + f"{float(entry['capture']):.2f}s".rjust(capture_w) + " | "
                + transcript_lines[0].ljust(transcript_w) + " | "
                + command.ljust(command_w) + " | "
                + result_label.ljust(result_w) + " | "
                + f"{float(entry.get('duration', 0.0)):.2f}s".rjust(duration_w)
            )
            lines.append((prefix, line_color))
            interpretation = entry.get("interpretation") or {}
            if interpretation:
                confidence = float(entry.get("confidence", 1.0))
                target = interpretation.get("target") or interpretation.get("component") or ""
                value = interpretation.get("value") or ""
                summary = f"Intenção: {interpretation.get('type', '')} {interpretation.get('name', '')} {target} {value} | confiança {confidence:.2f}"
                lines.append((" " * 27 + summary.strip(), line_color))

            continuation_prefix = (
                " ".ljust(id_w) + " | " + " ".ljust(time_w) + " | "
                + " ".ljust(capture_w) + " | "
            )
            continuation_suffix = (
                " | " + " ".ljust(command_w) + " | "
                + " ".ljust(result_w) + " | " + " ".ljust(duration_w)
            )
            for transcript_line in transcript_lines[1:]:
                lines.append((continuation_prefix + transcript_line.ljust(transcript_w) + continuation_suffix, line_color))
        return lines

    @Property(str, notify=audioDiagnosticLogTextChanged)
    def audioDiagnosticHeaderText(self):
        headers = (
            ("ID", "Hora", "Capta\u00e7\u00e3o", "Transcri\u00e7\u00e3o", "Comando", "Resultado", "Dura\u00e7\u00e3o")
            if self._language == "pt"
            else ("ID", "Time", "Capture", "Transcript", "Command", "Result", "Duration")
        )
        widths = (5, 8, 8, 28, 14, 9, 7)
        return " | ".join(value.ljust(width) for value, width in zip(headers, widths))

    @Property(str, notify=audioDiagnosticLogTextChanged)
    def audioDiagnosticDividerText(self):
        return " | ".join("-" * width for width in (5, 8, 8, 28, 14, 9, 7))

    @Property(str, notify=stateCompactChanged)
    def stateCompact(self):
        return self._state_compact

    @Property(str, notify=plcAlarmStateChanged)
    def plcAlarmState(self):
        return self._plc_alarm_state

    @Property(str, notify=plcAlarmNoticeTimeChanged)
    def plcAlarmNoticeTime(self):
        return self._plc_alarm_notice_time

    @Slot()
    def dismissPlcAlarmNotice(self):
        if self._plc_alarm_notice_time:
            self._plc_alarm_notice_time = ""
            self.plcAlarmNoticeTimeChanged.emit()

    def _update_plc_alarm_state(self, snapshot: dict) -> None:
        value = snapshot.get("plc_received", {}).get("system_error") if snapshot.get("plc_available") else None
        state = "unconfirmed" if value is None else "active" if value else "cleared"
        if state != self._plc_alarm_state:
            self._plc_alarm_state = state
            self.plcAlarmStateChanged.emit()

    @staticmethod
    def _is_plc_alarm(event: dict) -> bool:
        return (event.get("source") == "plc" and event.get("command") == "PLC_STATE"
                and event.get("reason") == "system_error")

    def _show_plc_alarm_notice(self, event: dict) -> None:
        if self._is_plc_alarm(event):
            self._plc_alarm_notice_time = str(event.get("time") or datetime.now().strftime("%H:%M:%S"))
            self.plcAlarmNoticeTimeChanged.emit()

    @Property(str, notify=controlModeChanged)
    def controlMode(self):
        return self._bridge.control_mode

    @Slot(bool, result=bool)
    def setTestMode(self, enabled: bool) -> bool:
        changed = self._bridge.set_control_mode("test" if enabled else "plc")
        if changed:
            self.controlModeChanged.emit()
            self._refresh()
        return changed

    # ---------- QML Slots ----------
    @Slot()
    def toggleTheme(self):
        self.setAppearanceMode("light" if self._dark_mode else "dark")

    @Slot(str)
    def setAppearanceMode(self, mode: str):
        mode = (mode or "").strip().lower()
        if mode not in {"dark", "light", "high_contrast", "colorblind", "monochrome", "custom"}:
            return
        if self._appearance_mode == mode:
            return
        previous_dark = self._dark_mode
        self._appearance_mode = mode
        self._dark_mode = mode != "light"
        self._settings.setValue("appearanceMode", mode)
        self._settings.sync()
        self.appearanceModeChanged.emit()
        self.monitorEventsTextChanged.emit()
        self.audioDiagnosticLogTextChanged.emit()
        if previous_dark != self._dark_mode:
            self.darkModeChanged.emit()

    @Slot(str)
    def setColorVisionProfile(self, profile: str):
        profile = (profile or "universal").strip().lower()
        if profile not in {"universal", "protan", "deutan", "tritan"}:
            return
        changed = self._color_vision_profile != profile
        self._color_vision_profile = profile
        self._settings.setValue("colorVisionProfile", profile)
        self._settings.sync()
        if self._appearance_mode != "colorblind":
            self.setAppearanceMode("colorblind")
        if changed:
            self.colorVisionProfileChanged.emit()
            self.monitorEventsTextChanged.emit()
            self.audioDiagnosticLogTextChanged.emit()

    @Slot(float)
    def setAppearanceTextScale(self, value: float):
        scale = max(1.0, min(1.25, float(value)))
        if abs(self._appearance_text_scale - scale) < 0.001:
            return
        self._appearance_text_scale = scale
        self._settings.setValue("appearanceTextScale", scale)
        self._settings.sync()
        self.appearanceTextScaleChanged.emit()
        self.monitorEventsTextChanged.emit()

    @Slot(str)
    def setDisplayScaleProfile(self, profile: str):
        profile = (profile or "auto").strip().lower()
        if profile not in {"auto", "compact_1280", "hd_1366", "large_1600", "full_hd"}:
            return
        if self._display_scale_profile == profile:
            return
        self._display_scale_profile = profile
        self._settings.setValue("displayScaleProfile", profile)
        self._settings.sync()
        self.displayScaleProfileChanged.emit()

    @Slot(bool)
    def setHoverAnimationsEnabled(self, enabled: bool):
        enabled = bool(enabled)
        if self._hover_animations_enabled == enabled:
            return
        self._hover_animations_enabled = enabled
        self._settings.setValue("hoverAnimationsEnabled", enabled)
        self._settings.sync()
        self.hoverAnimationsEnabledChanged.emit()

    @Slot(str)
    def setEventViewMode(self, mode: str):
        if mode in {"simple", "compact", "technical"} and mode != self._event_view_mode:
            self._event_view_mode = mode
            self._settings.setValue("eventViewMode", mode)
            self._settings.sync()
            self.eventViewModeChanged.emit()

    @Slot(float)
    def setCustomHue(self, value: float):
        self._set_custom_appearance_value("customHue", value, 0.0, 360.0)

    @Slot(float)
    def setCustomBrightness(self, value: float):
        self._set_custom_appearance_value("customBrightness", value, 20.0, 80.0)

    @Slot(float)
    def setCustomContrast(self, value: float):
        self._set_custom_appearance_value("customContrast", value, 60.0, 100.0)

    @Slot(str, int, str, str)
    def saveCommunicationSettings(self, mqtt_host: str, mqtt_port: int, mqtt_prefix: str, opcua_url: str):
        host = (mqtt_host or MQTT_BROKER_HOST).strip()
        prefix = (mqtt_prefix or MQTT_TOPIC_PREFIX).strip().strip("/")
        endpoint = (opcua_url or OPCUA_URL).strip()
        try:
            port = max(1, min(65535, int(mqtt_port)))
        except (TypeError, ValueError):
            port = MQTT_BROKER_PORT

        self._mqtt_broker_host = host
        self._mqtt_broker_port = port
        self._mqtt_topic_prefix = prefix
        self._opcua_url = endpoint
        self._settings.setValue("mqttBrokerHost", host)
        self._settings.setValue("mqttBrokerPort", port)
        self._settings.setValue("mqttTopicPrefix", prefix)
        self._settings.setValue("opcuaUrl", endpoint)
        self._settings.sync()
        self._bridge.configure_connection(host, port, prefix)
        self._bridge.configure_opcua_connection(endpoint)
        self.communicationSettingsChanged.emit()

    @Slot()
    def resetCommunicationSettings(self):
        self.saveCommunicationSettings(MQTT_BROKER_HOST, MQTT_BROKER_PORT, MQTT_TOPIC_PREFIX, OPCUA_URL)

    @Slot(str)
    def setOpenAiApiKey(self, key: str):
        key = (key or "").strip()
        if not key:
            return
        os.environ["OPENAI_API_KEY"] = key
        set_openai_api_key(key)
        if not self._openai_key_configured:
            self._openai_key_configured = True
            self.openAiKeyConfiguredChanged.emit()
        self._refresh()

    @Slot(str)
    def setLanguage(self, lang: str):
        if lang not in {"pt", "en"}:
            return
        if self._language == lang:
            return
        self._language = lang
        self._bridge.set_ui_lang(self._language)
        self._tts_voice = set_tts_voice(self._tts_voice, self._language)
        self.languageChanged.emit()
        self.ttsVoiceOptionsChanged.emit()
        self.ttsVoiceChanged.emit()
        self.audioDiagnosticLogTextChanged.emit()

        if not self._listening:
            self._set_status(self._language_status(self._language))
            awaiting_values = {
                self._tr("awaiting_interaction", lang="pt"),
                self._tr("awaiting_interaction", lang="en"),
            }
            if self._recognized_text in awaiting_values:
                self._set_recognized(self._tr("awaiting_interaction"))
        self._refresh()

    @Slot(str)
    def setTtsVoice(self, voice: str):
        selected = set_tts_voice(voice, self._language)
        if selected != self._tts_voice:
            self._tts_voice = selected
            self.ttsVoiceChanged.emit()

    @Slot(str)
    def previewTtsVoice(self, voice: str):
        if voice not in get_tts_voice_options(self._language):
            return
        preview = self._tr("voice_preview", voice=voice.capitalize())
        self._audio.submit(preview, voice=voice, speed=self._tts_speed,
                           language=self._language, priority="requested", remember=False)

    @Slot(float)
    def setTtsSpeed(self, speed: float):
        options = (0.80, 1.00, 1.20)
        selected = min(options, key=lambda item: abs(item - float(speed)))
        if abs(selected - self._tts_speed) > 1e-6:
            self._tts_speed = selected
            self.ttsSpeedChanged.emit()

    @Slot(str)
    def setTextBotMode(self, mode: str):
        if mode in {"online", "offline"} and mode != self._textbot_mode:
            self._textbot_mode = mode
            self.textBotModeChanged.emit()

    @Slot()
    def repeatLastTts(self):
        if self._last_tts_text:
            text = self._last_tts_localized.get(self._language, self._last_tts_text)
            self._audio.submit(text, voice=self._tts_voice, speed=self._tts_speed,
                               language=self._language, priority="requested",
                               localized=self._last_tts_localized)

    @Slot()
    def clearInteraction(self):
        self._set_recognized(self._tr("awaiting_interaction"))
        if not self._listening:
            self._set_status(self._language_status(self._language))

    @Slot()
    def toggleSound(self):
        self._sound_enabled = not self._sound_enabled
        set_audio_output_enabled(self._sound_enabled)
        self.soundEnabledChanged.emit()

    @Slot(float)
    def setSoundVolume(self, value: float):
        set_audio_output_volume(float(value))
        new_v = get_audio_output_volume()
        if abs(float(new_v) - float(self._sound_volume)) > 1e-6:
            self._sound_volume = float(new_v)
            self.soundVolumeChanged.emit()

    @Slot()
    def testBeep(self):
        if not self._listening:
            threading.Thread(target=play_beep, name="blanky-test-beep", daemon=True).start()

    @Slot(str)
    def setAudioInputPreset(self, preset: str):
        apply_audio_input_preset(preset)
        self._audio_selected_profile = get_audio_input_preset()
        self._audio_settings_mode = "auto"
        self.audioSelectedProfileChanged.emit()
        self.audioSettingsModeChanged.emit()
        self._sync_audio_input_state()

    @Slot(str)
    def setAudioSettingsMode(self, mode: str):
        target = "manual" if mode == "manual" else "auto"
        if target == "auto":
            apply_audio_input_preset(self._audio_selected_profile)
            self._sync_audio_input_state()
        if self._audio_settings_mode != target:
            self._audio_settings_mode = target
            self.audioSettingsModeChanged.emit()

    @Slot()
    def resetAudioInputSettings(self):
        apply_audio_input_preset("simple")
        self._audio_selected_profile = "simple"
        self._audio_settings_mode = "auto"
        self.audioSelectedProfileChanged.emit()
        self.audioSettingsModeChanged.emit()
        self._sync_audio_input_state()

    @Slot(float)
    def setMicSensitivity(self, value: float):
        update_audio_input_settings(trigger_factor=self._sensitivity_to_trigger_factor(value))
        self._sync_audio_input_state()

    @Slot(float)
    def setMicWaitForSpeech(self, value: float):
        update_audio_input_settings(wait_for_speech_seconds=float(value))
        self._sync_audio_input_state()

    @Slot(float)
    def setMicMinCommand(self, value: float):
        update_audio_input_settings(min_record_seconds=float(value))
        self._sync_audio_input_state()

    @Slot(float)
    def setMicSilenceHold(self, value: float):
        update_audio_input_settings(silence_hold_seconds=float(value))
        self._sync_audio_input_state()

    @Slot(float)
    def setMicMaxGain(self, value: float):
        update_audio_input_settings(max_gain=float(value))
        self._sync_audio_input_state()

    @Slot(bool)
    def setMicHighpassEnabled(self, enabled: bool):
        update_audio_input_settings(highpass_enabled=bool(enabled))
        self._sync_audio_input_state()

    @Slot(bool)
    def setMicNoiseGateEnabled(self, enabled: bool):
        update_audio_input_settings(noise_gate_enabled=bool(enabled))
        self._sync_audio_input_state()

    @Slot(bool)
    def setMicNoiseReductionEnabled(self, enabled: bool):
        update_audio_input_settings(noise_reduction_enabled=bool(enabled))
        self._sync_audio_input_state()

    def _stop_and_flush_audio(self, reason: str, *, interrupt: bool = False):
        self._interaction_generation += 1
        self._audio.cancel_pending(reason=f"_stop_and_flush_audio:{reason}", interrupt=interrupt)

    def _trigger_factor_to_sensitivity(self, factor: float) -> float:
        clamped = max(self._SENSITIVITY_FACTOR_MIN, min(self._SENSITIVITY_FACTOR_MAX, float(factor)))
        span = self._SENSITIVITY_FACTOR_MAX - self._SENSITIVITY_FACTOR_MIN
        if span <= 0:
            return 50.0
        return ((self._SENSITIVITY_FACTOR_MAX - clamped) / span) * 100.0

    def _sensitivity_to_trigger_factor(self, sensitivity: float) -> float:
        clamped = max(0.0, min(100.0, float(sensitivity)))
        span = self._SENSITIVITY_FACTOR_MAX - self._SENSITIVITY_FACTOR_MIN
        return self._SENSITIVITY_FACTOR_MAX - ((clamped / 100.0) * span)

    def _sync_audio_input_state(self, force: bool = False):
        settings = get_audio_input_settings()
        preset = get_audio_input_preset()

        new_sensitivity = self._trigger_factor_to_sensitivity(float(settings.get("trigger_factor", 1.65)))
        new_wait = float(settings.get("wait_for_speech_seconds", 0.70))
        new_min = float(settings.get("min_record_seconds", 0.55))
        new_silence = float(settings.get("silence_hold_seconds", 0.35))
        new_gain = float(settings.get("max_gain", 4.50))
        new_highpass = bool(settings.get("highpass_enabled", False))
        new_noise_gate = bool(settings.get("noise_gate_enabled", False))
        new_noise_reduction = bool(settings.get("noise_reduction_enabled", False))

        if force or self._audio_input_preset != preset:
            self._audio_input_preset = preset
            self.audioInputPresetChanged.emit()
        if force or abs(self._mic_sensitivity - new_sensitivity) > 1e-6:
            self._mic_sensitivity = new_sensitivity
            self.micSensitivityChanged.emit()
        if force or abs(self._mic_wait_for_speech - new_wait) > 1e-6:
            self._mic_wait_for_speech = new_wait
            self.micWaitForSpeechChanged.emit()
        if force or abs(self._mic_min_command - new_min) > 1e-6:
            self._mic_min_command = new_min
            self.micMinCommandChanged.emit()
        if force or abs(self._mic_silence_hold - new_silence) > 1e-6:
            self._mic_silence_hold = new_silence
            self.micSilenceHoldChanged.emit()
        if force or abs(self._mic_max_gain - new_gain) > 1e-6:
            self._mic_max_gain = new_gain
            self.micMaxGainChanged.emit()
        if force or self._mic_highpass_enabled != new_highpass:
            self._mic_highpass_enabled = new_highpass
            self.micHighpassEnabledChanged.emit()
        if force or self._mic_noise_gate_enabled != new_noise_gate:
            self._mic_noise_gate_enabled = new_noise_gate
            self.micNoiseGateEnabledChanged.emit()
        if force or self._mic_noise_reduction_enabled != new_noise_reduction:
            self._mic_noise_reduction_enabled = new_noise_reduction
            self.micNoiseReductionEnabledChanged.emit()

    @Slot(str)
    def submitTextCommand(self, text: str):
        self.submitTextCommands(text, "offline")

    @Slot(str, str)
    def submitTextCommands(self, text: str, mode: str):
        self._submit_text_commands(text, mode, "text")

    @Slot(str, str)
    def _on_mobile_text(self, text: str, mode: str):
        self._submit_text_commands(text, mode, "mqtt_text")

    def _submit_text_commands(self, text: str, mode: str, source: str):
        raw = (text or "").strip()
        if not raw:
            return
        self._set_recognized(self._tr("text_received_response"))
        language = self._language
        selected_mode = "online" if (mode or "offline").strip().lower() == "online" else "offline"
        if source == "mqtt_text":
            self._bridge.publish_phone_text_path(selected_mode)

        if selected_mode == "online":
            self._set_status(self._tr("text_online_interpreting"))
            threading.Thread(target=self._resolve_online_text, args=(raw, language, source), daemon=True).start()
            return

        items = []
        for phrase in re.split(r"[\n;]+", raw):
            phrase = phrase.strip()
            if phrase:
                items.extend(parse_offline_items(phrase, language))
        self._queue_text_commands(items, raw, source, language)

    def _resolve_online_text(self, raw: str, language: str, source: str):
        try:
            items = interpret_online_items(raw, language)
        except Exception:
            self.textCommandsFailed.emit(raw, source, language)
            return
        if not items:
            self.textCommandsFailed.emit(raw, source, language)
            return
        self.textCommandsResolved.emit(items, raw, source, language)

    @Slot(str, str, str)
    def _handle_text_online_error(self, raw: str, source: str, language: str):
        items = []
        for phrase in re.split(r"[\n;]+", raw or ""):
            phrase = phrase.strip()
            if phrase:
                items.extend(parse_offline_items(phrase, language))
        self._queue_text_commands(items, raw, source, language)
        # Keep the fallback notice without replacing a command rejection.
        self._set_status(self._tr("text_online_fallback"))
        if source == "mqtt_text":
            self._bridge.publish_phone_text_path("offline", fallback=True)
        self.textOnlineFallbackRequested.emit()

    @Slot(object, str, str, str)
    def _queue_text_commands(self, items, raw: str, source: str, language: str):
        if not items:
            _, response = self._bridge.process_command("UNKNOWN", language, source=source)
            self._set_status(self._tr("text_no_commands"))
            self._set_recognized(response)
            other = "en" if language == "pt" else "pt"
            self._enqueue_tts(response, localized={language: response,
                                                   other: self._bridge.last_event_message(other)})
            return

        self._set_recognized(self._tr("text_received_response"))
        self._text_request_id += 1
        request_id = self._text_request_id
        self._text_response_parts[request_id] = {"pt": [], "en": [],
                                                 "spoken_pt": [], "spoken_en": []}
        self._text_command_queue.extend(
            (item, source, language, request_id, index == len(items) - 1)
            for index, item in enumerate(items)
        )
        if not self._text_command_timer.isActive():
            self._execute_next_text_command()

    def _execute_next_text_command(self):
        if not self._text_command_queue:
            return

        item, source, language, request_id, is_last = self._text_command_queue.pop(0)
        other_language = "en" if language == "pt" else "pt"
        other_response = None
        if item["type"] == "setting" or item["name"] in {"QUERY_SETTING", "QUERY_CLARIFY"}:
            try:
                answers = handle_preference(self, item, language)
                self._bridge.record_preference_event(
                    source, answers, accepted=item["name"] != "BLOCKED_SETTING",
                    kind="setting" if item["type"] == "setting" else "query"
                )
                response = answers[language]["detail"]
                speech = answers[language]["speech"]
                other_speech = answers[other_language]["speech"]
            except (ValueError, TypeError):
                response = "Não percebi. Podes repetir?" if language == "pt" else "I didn't understand. Can you repeat?"
                speech = response
                other_speech = "I didn't understand. Can you repeat?" if language == "pt" else "Não percebi. Podes repetir?"
            self._set_status("Definição atualizada." if language == "pt" else "Preference updated.")
        elif item["type"] == "query":
            parts = self._bridge.answer_status_query_parts(
                item["name"], item.get("target") or item.get("component", ""), language,
                source, item.get("value", ""))
            response, speech = parts["detail"], parts["speech"]
            other_speech = parts["localized_speech"][other_language]
            self._set_status("Consulta respondida." if language == "pt" else "Question answered.")
        else:
            command = item["name"]
            accepted, response = self._bridge.process_command(command, language, source=source)
            if accepted and response is None:
                response = pending_message(command, language)
                other_response = pending_message(command, other_language)
                speech = other_speech = ""
            else:
                speech = operational_speech(command, accepted, response, language)
                other_detail = self._bridge.last_event_message(other_language)
                other_speech = operational_speech(command, accepted, other_detail, other_language)
            if command in {"UNKNOWN", "NO_AUDIO"}:
                self._set_status(self._tr("text_no_commands"))
            else:
                self._set_command_interaction("text_status", command)
        if response:
            self._text_response_parts[request_id][language].append(response)
            self._text_response_parts[request_id][f"spoken_{language}"].append(speech)
            self._text_response_parts[request_id][f"spoken_{other_language}"].append(other_speech)
            self._text_response_parts[request_id][other_language].append(other_response or self._bridge.last_event_message(other_language))
        if is_last:
            responses = self._text_response_parts.pop(request_id)
            effective_language = self._language
            combined = " ".join(responses[effective_language])
            localized = {lang: " ".join(filter(None, responses[f"spoken_{lang}"])) for lang in ("pt", "en")}
            spoken = localized[effective_language]
            if combined:
                self._set_recognized(combined)
                self._enqueue_tts(spoken, localized=localized)
                if source == "mqtt_text":
                    self._bridge.publish_phone_interaction_response(
                        " ".join(responses["pt"]), " ".join(responses["en"])
                    )
        if self._text_command_queue:
            self._text_command_timer.start(300)

    @Slot(str)
    def submitButtonCommand(self, command: str):
        command = (command or "").strip().upper()
        if not command:
            return
        accepted, mqtt_message = self._bridge.process_command(
            command,
            self._language,
            source="button",
        )
        self._set_command_interaction("button_status", command)
        if accepted and mqtt_message is None:
            self._set_recognized(pending_message(command, self._language))
            return
        response = mqtt_message or ""
        if not accepted and response:
            self._set_recognized(response)
        if response:
            spoken = operational_speech(command, accepted, response, self._language)
            other = "en" if self._language == "pt" else "pt"
            other_detail = self._bridge.last_event_message(other)
            localized = {self._language: spoken,
                         other: operational_speech(command, accepted, other_detail, other)}
            self._enqueue_tts(spoken, priority="operational" if accepted else "requested",
                              group=accepted, group_key=command_group_key(command), localized=localized)

    @Slot()
    def resetSystem(self):
        self._stop_and_flush_audio("reset")
        _, response = self._bridge.reset_system(self._language, source="button")
        self._set_recognized(self._tr("system_reset"))
        self._set_status(self._tr("system_reset_status"))
        self._enqueue_tts(response, localized={lang: self._tr("system_reset", lang=lang)
                                               for lang in ("pt", "en")})

    @Slot()
    def shutdownApplication(self):
        self._stop_and_flush_audio("shutdown", interrupt=True)
        self._bridge.shutdown_system(self._language, source="button")
        self._set_recognized(self._tr("system_shutdown"))
        self._set_status(self._tr("shutting_down_status"))
        # The QML transition already gives the operator a three-second shutdown notice.
        QTimer.singleShot(80, QCoreApplication.quit)

    @Slot(str)
    def exportEvents(self, fmt: str):
        self.exportEventsTo(fmt, "")

    @Slot(str, str)
    @Slot(str, str, str)
    def exportEventsTo(self, fmt: str, folder: str, mode: str | None = None):
        fmt = (fmt or "csv").strip().lower()
        events = self._bridge.get_snapshot().get("events", [])
        if mode not in {"simple", "compact", "technical"}:
            mode = self._event_view_mode
        try:
            path = self._write_events_export(events, fmt, folder, mode=mode)
        except Exception as exc:
            self._set_status(self._tr("export_error", error=exc))
            return

        self._set_status(self._tr("exported", path=path))
        self._enqueue_tts(self._tr("exported_tts"), localized={
            lang: self._tr("exported_tts", lang=lang) for lang in ("pt", "en")
        })

    @Slot(str, str)
    def exportAudioDiagnosticsTo(self, fmt: str, folder: str):
        fmt = (fmt or "csv").strip().lower()
        try:
            path = self._write_audio_diagnostics_export(fmt, folder)
        except Exception as exc:
            self._set_status(self._tr("export_error", error=exc))
            return

        self._set_status(self._tr("audio_exported", path=path))
        self._enqueue_tts(self._tr("audio_exported_tts"), localized={
            lang: self._tr("audio_exported_tts", lang=lang) for lang in ("pt", "en")
        })

    @Slot(str, result="QVariantList")
    def communicationLogRows(self, channel: str):
        return list(reversed(self._communication_log_rows(channel)))

    def _communication_log_rows(self, channel: str):
        lang = self._language
        if channel == "microphone":
            rows = microphone_rows(self._audio_diagnostic_entries[-LOG_LIMIT:], lang)
        elif channel == "openai":
            rows = openai_rows(request_history(), lang)
        elif channel == "opcua":
            rows = opcua_rows(self._bridge.opcua_timing_records(), lang, self._source_label, plc_observation_message)
            rows.extend(opcua_observation_rows(
                self._opcua_state_events, lang,
                lambda event: operator_message(event, lang) or self._localized_event_detail(event),
            ))
            for entry in self._opcua_link_log.snapshot():
                rows.append(dict(time=entry["time"], operation="Ligação OPC UA" if lang == "pt" else "OPC UA connection",
                                 status=status_label(entry["status"], lang), detail=entry[f"detail_{lang}"]))
        elif channel == "mqtt_phone":
            rows = mqtt_rows(self._bridge.mqtt_activity_records(), self._mqtt_request_events, lang,
                            lambda event: operator_message(event, lang) or self._localized_event_detail(event))
        else:
            return []
        return sorted(rows, key=lambda row: row["time"])[-LOG_LIMIT:]

    @Slot(str, str, str, result=bool)
    def exportCommunicationLogsTo(self, channel: str, fmt: str, destination: str):
        if channel not in CHANNELS or fmt not in {"csv", "pdf"}:
            return False
        try:
            columns = log_columns(channel, self._language)
            headers = [label for _, label in columns]
            rows = [{label: row.get(key) for key, label in columns}
                    for row in self._communication_log_rows(channel)]
            path = self._export_path(destination, f"blanky_comunicacoes_{channel}", fmt)
            if fmt == "csv":
                with open(path, "w", encoding="utf-8-sig", newline="") as stream:
                    writer = csv.DictWriter(stream, fieldnames=headers, delimiter=";")
                    writer.writeheader()
                    writer.writerows({key: csv_value(value) for key, value in row.items()} for row in rows)
            else:
                pt = self._language == "pt"
                names = {"microphone": ("Microfone", "Microphone"), "openai": ("OpenAI", "OpenAI"),
                         "opcua": ("OPC UA", "OPC UA"), "mqtt_phone": ("MQTT telemóvel", "Phone MQTT")}
                title = ("Registos de comunicações" if pt else "Communication logs")
                title += " | " + names[channel][0 if pt else 1]
                metric_help = {
                    "opcua": ("Fila: até ao início do envio. Escrita e retorno: medidos desde o início do envio.",
                              "Queue: until send starts. Write and return: measured from the start of sending."),
                    "openai": ("Duração de cada pedido ao serviço, não da interação completa.",
                               "Duration of each service request, not the full interaction."),
                    "microphone": ("Captação e duração registadas para cada pedido identificado na interação por voz.",
                                   "Capture and duration recorded for each request identified in the voice interaction."),
                    "mqtt_phone": ("Tratamento: da chegada ao registo no Blanky. Não mede o tempo de envio pela rede.",
                                   "Handling: from arrival to logging in Blanky. It does not measure network transit time."),
                }
                self._write_events_pdf(path, rows, headers, title,
                                       log_note=metric_help[channel][0 if pt else 1],
                                       log_widths=(154, 118, 112, 82) if channel == "mqtt_phone" else None)
        except Exception as exc:
            self._set_status(self._tr("export_error", error=exc))
            return False
        return True

    @Slot()
    def startVoice(self):
        if self._listening:
            return

        try:
            self._interaction_generation += 1
            self._audio.begin_capture(reason="startVoice")
            self._wakeword.set_paused(True)
            self._set_listening(True)
            self._set_recognized(self._tr("voice_prompt"))
            self._set_status(self._tr("starting_status"))
            self._worker = VoiceWorker(lang=self._language, tts_speed=self._tts_speed,
                                       audio_coordinator=self._audio,
                                       session_id=self._interaction_generation)
            self._worker.status.connect(self._on_voice_status)
            self._worker.recognized.connect(self._on_voice_recognized)
            self._worker.commandRecognized.connect(self._on_voice_command_payload)
            self._worker.diagnostic.connect(self._append_audio_diagnostic)
            self._worker.spoken.connect(self._on_voice_speech)
            self._worker.detailReady.connect(self._on_voice_detail)
            self._worker.preferenceRequested.connect(self._handle_voice_preference)
            self._worker.finished.connect(self._on_done)
            self._worker.start()
        except Exception as exc:
            self._audio.end_capture()
            self._worker = None
            self._set_listening(False)
            self._wakeword.set_paused(False)
            self._set_status(self._tr("error", error=exc))

    @Slot(object)
    def _handle_voice_preference(self, request: dict):
        try:
            item = request["item"]
            answers = handle_preference(self, item, request["language"])
            self._bridge.record_preference_event(
                "voice", answers, accepted=item["name"] != "BLOCKED_SETTING",
                kind="setting" if item["type"] == "setting" else "query"
            )
            request["answers"] = answers[request["language"]]
            request["all_answers"] = answers
            request["speed"] = self._tts_speed
        except (ValueError, TypeError):
            message = "Não percebi. Podes repetir?" if request["language"] == "pt" else "I didn't understand. Can you repeat?"
            request["answers"] = {"speech": message, "detail": message}
        finally:
            request["done"].set()

    @Slot(object)
    def _on_voice_status(self, payload: dict):
        if payload.get("session") == self._interaction_generation:
            self._set_status(payload.get("text", ""))

    @Slot(object)
    def _on_voice_recognized(self, payload: dict):
        if payload.get("session") == self._interaction_generation:
            self._on_recognized(payload.get("text", ""))

    @Slot(object)
    def _on_voice_command_payload(self, payload: dict):
        if payload.get("session") == self._interaction_generation:
            self._on_voice_command(payload.get("command", ""))

    @Slot(object)
    def _on_voice_speech(self, payload: dict):
        if payload.get("session") != self._interaction_generation:
            return
        localized = payload.get("localized") or {}
        text = localized.get(self._language, "")
        self._enqueue_tts(text, localized=localized)

    @Slot(object)
    def _on_voice_detail(self, payload: dict):
        if payload.get("session") == self._interaction_generation:
            self._set_recognized(payload.get("detail", ""))

    # ---------- Internal ----------
    def _set_status(self, text: str):
        if self._status_text != text:
            self._status_text = text
            self.statusTextChanged.emit()

    def _set_recognized(self, text: str):
        if self._recognized_text != text:
            self._recognized_text = text
            self.recognizedTextChanged.emit()

    def _set_comm_status_compact(self, text: str):
        if self._comm_status_compact != text:
            self._comm_status_compact = text
            self.commStatusCompactChanged.emit()

    def _set_comm_details_compact(self, text: str):
        if self._comm_details_compact != text:
            self._comm_details_compact = text
            self.commDetailsCompactChanged.emit()

    def _set_datetime(self, text: str):
        if self._datetime_text != text:
            self._datetime_text = text
            self.dateTimeTextChanged.emit()

    def _set_monitor_events_rich_text(self, rich_text: str, summary: str, compact: str):
        if (self._monitor_events_rich_text, self._monitor_events_summary, self._monitor_events_compact) != (
            rich_text, summary, compact
        ):
            self._monitor_events_rich_text = rich_text
            self._monitor_events_summary = summary
            self._monitor_events_compact = compact
            self.monitorEventsTextChanged.emit()

    def _set_listening(self, value: bool):
        if self._listening != value:
            self._listening = value
            self.listeningChanged.emit()

    def _tr(self, key: str, lang: str | None = None, **values) -> str:
        table = self._TEXT.get(lang or self._language, self._TEXT["pt"])
        text = table.get(key, self._TEXT["pt"].get(key, key))
        return text.format(**values)

    def _language_status(self, lang: str) -> str:
        return self._tr("language_status", lang=lang)

    def _friendly_command_request(self, command: str, lang: str | None = None) -> str:
        """Translate internal command identifiers into safe, user-facing requests."""
        is_pt = (lang or self._language) == "pt"
        canonical = (command or "").strip().upper()
        direct = {
            "START": ("Iniciar sistema.", "Start system."),
            "STOP": ("Parar sistema.", "Stop system."),
            "MODE_FAST": ("Modo rápido escolhido.", "Fast mode selected."),
            "MODE_IDEAL": ("Modo ideal escolhido.", "Ideal mode selected."),
            "MODE_MANUAL": ("Modo manual escolhido.", "Manual mode selected."),
            "MODE_UNSPEC": ("Escolha outro modo.", "Choose another mode."),
            "MODE_CHANGE": ("Escolha outro modo.", "Choose another mode."),
            "GREEN_ON": ("Acender luz verde.", "Turn on green light."),
            "GREEN_OFF": ("Apagar luz verde.", "Turn off green light."),
            "RED_ON": ("Acender luz vermelha.", "Turn on red light."),
            "RED_OFF": ("Apagar luz vermelha.", "Turn off red light."),
            "ROBOT_TO_METAL": ("Pedir recolha no Tapete 2.", "Request pickup on Conveyor 2."),
            "ROBOT_TO_NONMETAL": ("Pedir recolha no Tapete 3.", "Request pickup on Conveyor 3."),
        }
        if canonical in direct:
            return direct[canonical][0 if is_pt else 1]

        motor = re.fullmatch(r"MOTOR_(\d+)_(ON|OFF)", canonical)
        if motor:
            number, action = motor.groups()
            if is_pt:
                return f"{'Ligar' if action == 'ON' else 'Desligar'} Motor {number}."
            return f"Turn {'on' if action == 'ON' else 'off'} Motor {number}."

        cylinder = re.fullmatch(r"CYL_([A-D])_(EXTEND|RETRACT)", canonical)
        if cylinder:
            letter, action = cylinder.groups()
            if is_pt:
                return f"{'Avançar' if action == 'EXTEND' else 'Recuar'} Cilindro {letter}."
            return f"{'Extend' if action == 'EXTEND' else 'Retract'} Cylinder {letter}."

        return rejection_message("unknown", lang or self._language)

    def _set_command_interaction(self, status_key: str, command: str):
        self._set_status(self._tr(status_key))
        self._set_recognized(self._friendly_command_request(command))

    def _on_voice_command(self, command: str):
        canonical = (command or "").strip().upper()
        if canonical == "NO_AUDIO":
            self._set_status(self._tr("voice_no_speech_status"))
            self._set_recognized(rejection_message("no_audio", self._language))
            return
        if canonical in {"UNKNOWN", ""}:
            self._set_status(self._tr("text_no_commands"))
            self._set_recognized(rejection_message("unknown", self._language))
            return
        self._set_command_interaction("voice_command_status", canonical)

    def _on_recognized(self, text: str):
        if text:
            self._set_recognized(self._repair_display_text(text))

    @staticmethod
    def _repair_display_text(value: str) -> str:
        """Repair UTF-8 text that was incorrectly decoded as Latin-1 upstream."""
        text = str(value or "")
        if not any(marker in text for marker in ("Ã", "Â", "â")):
            return text
        try:
            return text.encode("latin-1").decode("utf-8")
        except (UnicodeEncodeError, UnicodeDecodeError):
            return text

    def _append_audio_diagnostic(self, entry: dict):
        item = dict(entry or {})
        now = datetime.now()
        item.setdefault("time", now.strftime("%H:%M:%S"))
        item.setdefault("timestamp", now.isoformat(timespec="milliseconds"))
        item.setdefault("language", self._language)
        item.setdefault("capture", 0.0)
        item.setdefault("stt", 0.0)
        item.setdefault("end", "--")
        item.setdefault("command", "--")
        item.setdefault("text", self._tr("no_audio"))
        item.setdefault("result", "--")
        item.setdefault("duration", 0.0)
        item["text"] = self._repair_display_text(item["text"])
        self._audio_diagnostic_entries.append(item)
        if item["capture"]:
            self._last_capture_duration_s = float(item["capture"])
        self.audioDiagnosticLogTextChanged.emit()
        self._refresh()

    def _on_done(self):
        self._worker = None
        self._set_listening(False)
        self._wakeword.set_paused(False)

    @staticmethod
    def _synthesize_audio(text: str, path: str, voice: str, speed: float, language: str):
        tts_speak_to_wav(text, path, voice=voice, speed=speed, lang=language)

    @Slot(str, str)
    def _on_audio_state(self, state: str, message: str):
        if state != self._audio_playback_state:
            self._audio_playback_state = state
            self.audioPlaybackStateChanged.emit()
        if state in {"error", "stale"}:
            if state == "error":
                _LOG.error("Audio unavailable: %s", message)
                self._set_status("Áudio indisponível. Podes tentar novamente." if self._language == "pt"
                                 else "Audio unavailable. You can try again.")
            else:
                _LOG.warning("Stale speech discarded: %s", message)
            self._append_audio_diagnostic({
                "time": datetime.now().strftime("%H:%M:%S"), "language": self._language,
                "capture": 0.0, "stt": 0.0, "end": "audio_error" if state == "error" else "stale",
                "command": "AUDIO", "text": message,
                "result": "ERROR" if state == "error" else "STALE", "duration": 0.0,
            })

    @Slot(object)
    def _remember_tts_text(self, delivered: dict):
        text = delivered.get("text", "")
        language = delivered.get("language", self._language)
        if not text:
            return
        self._last_tts_text = str(text)
        self._last_tts_localized = dict(delivered.get("localized") or {language: text})
        for locale, spoken in self._last_tts_localized.items():
            self._bridge.remember_interaction_response(spoken, locale, spoken)
        self.canRepeatTtsChanged.emit()

    def _enqueue_tts(self, text: str, *, priority: str = "requested", group: bool = False,
                     group_key: str = "", localized: dict[str, str] | None = None):
        if not text:
            return
        self._audio.submit(str(text), voice=self._tts_voice, speed=self._tts_speed,
                           language=self._language, priority=priority, group=group,
                           group_key=group_key, localized=localized)

    def _comm_badge(self, label: str, state: str) -> str:
        palette = {
            "ok": ("#48d66b", self._tr("connected")),
            "off": ("#ff6b6b", self._tr("offline")),
            "idle": ("#f8c25d", self._tr("idle")),
        }
        color, text = palette.get(state, ("#8fa8b8", state))
        return (
            f"<span style='color:{color}; font-weight:700;'>●</span> "
            f"<span><b>{html.escape(label)}</b> {html.escape(text)}</span>"
        )

    def _build_comm_status_compact(self, health: dict) -> str:
        wake = self._wakeword.health()
        states = {
            "microphone": "connected" if health.get("microphone_ready") else "offline",
            "openai": self._openai_card_state(health),
            "mqtt_phone": "communicating" if health.get("mqtt_panel_active") else "silent",
            "opcua": "connected" if health.get("opcua_connected") else "offline",
        }
        if WAKEWORD_ENABLED:
            states["wakeword"] = "connected" if wake.get("enabled") and wake.get("running") else "offline"
        return "|".join(f"{key}={value}" for key, value in states.items())

    def _openai_card_state(self, health: dict) -> str:
        if not self._openai_key_configured:
            return "offline"
        activity = health.get("openai_activity") or {}
        if activity.get("active"):
            return "communicating"
        last = activity.get("last")
        if not last:
            return "standby"
        return "completed" if last.get("ok") else "error"

    def _build_comm_details_compact(self, health: dict) -> str:
        is_pt = self._language == "pt"
        seconds = health.get("mqtt_panel_last_rx_seconds")
        if seconds is None:
            mqtt_phone = "A aguardar mensagens" if is_pt else "Waiting for messages"
        elif seconds < 1:
            mqtt_phone = "Última mensagem agora" if is_pt else "Last message now"
        else:
            whole_seconds = int(seconds)
            mqtt_phone = (
                f"Última mensagem há {whole_seconds} s"
                if is_pt
                else f"Last message {whole_seconds} s ago"
            )
        details = {
            "microphone": (
                (f"Última gravação: {self._last_capture_duration_s:.2f} s" if is_pt
                 else f"Last recording: {self._last_capture_duration_s:.2f} s")
                if self._last_capture_duration_s is not None
                else ("A aguardar voz" if is_pt else "Waiting for voice")
            ),
            "openai": self._openai_card_detail(health, is_pt),
            "mqtt_phone": mqtt_phone,
            "opcua": self._opcua_card_detail(health, is_pt),
        }
        return "|".join(f"{key}={value}" for key, value in details.items())

    def _openai_card_detail(self, health: dict, is_pt: bool) -> str:
        if not self._openai_key_configured:
            return "Configura a chave em Definições" if is_pt else "Set the key in Settings"
        activity = health.get("openai_activity") or {}
        if activity.get("active"):
            return "A processar pedido" if is_pt else "Processing request"
        last = activity.get("last")
        if not last:
            return "À espera do primeiro pedido" if is_pt else "Waiting for first request"
        if not last.get("ok"):
            return "Último pedido falhou" if is_pt else "Last request failed"
        return f"{last['operation']}: {last['ms']} ms"

    def _opcua_card_detail(self, health: dict, is_pt: bool) -> str:
        if not health.get("opcua_connected"):
            return "Sem ligação ao PLC" if is_pt else "No PLC connection"
        if not health.get("opcua_feedback_active"):
            if health.get("opcua_feedback_null_count"):
                return "Servidor ligado; retorno sem valores" if is_pt else "Server connected; no return values"
            return "Servidor ligado; estados indisponíveis" if is_pt else "Server connected; states unavailable"
        count, total = health.get("opcua_feedback_count", 0), health.get("opcua_feedback_total", 0)
        if count < total:
            return f"Retorno parcial: {count}/{total} sinais" if is_pt else f"Partial feedback: {count}/{total} signals"
        ack_ms = health.get("opcua_last_ack_ms")
        if ack_ms is not None and health.get("opcua_feedback_active"):
            return (f"Retorno observado: {ack_ms:.0f} ms" if is_pt else f"Observed return: {ack_ms:.0f} ms")
        write_ms = health.get("opcua_last_write_ms")
        if write_ms is not None:
            return (f"Escrita OPC UA: {write_ms:.0f} ms" if is_pt else f"OPC UA write: {write_ms:.0f} ms")
        return "Estados OPC UA disponíveis" if is_pt else "OPC UA states available"

    def _record_opcua_link(self, health: dict):
        connected, has_feedback = health.get("opcua_connected"), health.get("opcua_feedback_active")
        count, total = health.get("opcua_feedback_count", 0), health.get("opcua_feedback_total", 0)
        if not connected:
            status = "disconnected" if self._opcua_link_state else "not_ready"
            if self._opcua_link_state in {"disconnected", "not_ready"}:
                return
            pt, en = "Sem ligação ao servidor OPC UA.", "No connection to the OPC UA server."
        elif not has_feedback:
            status = "feedback_lost"
            pt, en = "Servidor ligado, sem dados de retorno.", "Server connected, no feedback data."
        elif count < total:
            status = "partial"
            pt, en = f"{count}/{total} sinais disponíveis.", f"{count}/{total} signals available."
        else:
            status = "connected"
            pt, en = "Retorno do PLC disponível.", "PLC feedback is available."
        if self._opcua_link_state != status:
            self._opcua_link_state = status
            self._opcua_link_log.record("link", status, detail_pt=pt, detail_en=en)

    def _event_visual_color(self, command: str, accepted: bool) -> str:
        if self._appearance_mode == "high_contrast":
            colors = {
                "normal": "#ffffff", "inactive": "#c0c0c0", "error": "#ff8a65",
                "start": "#00e5ff", "fast": "#ffd740", "ideal": "#00e5ff",
                "manual": "#00e5ff", "change": "#00e5ff", "motor": "#00e5ff",
                "green": "#00e5ff", "red": "#ff8a65", "robot": "#00e5ff",
            }
        elif self._appearance_mode == "colorblind":
            # Python renders the event and audio logs. Reuse the QML token
            # source so a profile cannot drift between those two surfaces.
            tokens = get_profile_tokens(self._color_vision_profile)
            colors = {
                "normal": tokens["textPrimary"], "inactive": tokens["inactive"],
                "error": tokens["error"], "start": tokens["success"],
                "fast": tokens["warning"], "ideal": tokens["selected"],
                "manual": tokens["success"], "change": tokens["information"],
                "motor": tokens["information"], "green": tokens["success"],
                "red": tokens["error"], "robot": tokens["selected"],
            }
        elif self._appearance_mode == "monochrome":
            colors = {
                "normal": "#f2f2f2", "inactive": "#a8a8a8", "error": "#ffffff",
                "start": "#f2f2f2", "fast": "#d8d8d8", "ideal": "#f2f2f2",
                "manual": "#f2f2f2", "change": "#ffffff", "motor": "#f2f2f2",
                "green": "#f2f2f2", "red": "#ffffff", "robot": "#f2f2f2",
            }
        else:
            colors = (
            {
                "normal": "#def2ff", "inactive": "#8fa8b8", "error": "#ff6b6b",
                "start": "#48d66b", "fast": "#f8c25d", "ideal": "#d66ad9",
                "manual": "#b7f7d4", "change": "#9dd9ff", "motor": "#63cbff",
                "green": "#48d66b", "red": "#ff5c5c", "robot": "#b7f7d4",
            }
            if self._dark_mode else {
                "normal": "#16384c", "inactive": "#526e7d", "error": "#b32635",
                "start": "#147a3d", "fast": "#8a5b00", "ideal": "#8f3f9e",
                "manual": "#13735e", "change": "#146f9e", "motor": "#126c9f",
                "green": "#147a3d", "red": "#b32635", "robot": "#13735e",
            }
        )
        if not accepted:
            return colors["error"]
        if command == "START":
            return colors["start"]
        if command == "STOP":
            return colors["inactive"]
        if command == "MODE_FAST":
            return colors["fast"]
        if command == "MODE_IDEAL":
            return colors["ideal"]
        if command == "MODE_MANUAL":
            return colors["manual"]
        if command in {"MODE_UNSPEC", "MODE_CHANGE"}:
            return colors["change"]
        if command == "GREEN_ON":
            return colors["green"]
        if command == "RED_ON":
            return colors["red"]
        if command.endswith("_OFF") or command.endswith("_RETRACT"):
            return colors["inactive"]
        if command.startswith("MOTOR_") or command.startswith("CYL_") or command == "ROBOT_TO_METAL":
            return colors["motor"]
        if command == "ROBOT_TO_NONMETAL":
            return colors["robot"]
        return colors["normal"]

    def _event_view_entries(self, events: list[dict], mode: str):
        if mode == "simple":
            for event in operator_event_rows(events):
                detail = operator_message(event, self._language) or self._localized_event_detail(event)
                if detail:
                    origin = "PLC · " if event.get("source") == "plc" and event.get("command") == "PLC_STATE" else ""
                    yield event, None, origin + detail
            return

        compact = mode == "compact"
        for index, event in enumerate(compact_events(events) if compact else events, start=1):
            detail = self._detailed_event_detail(event)
            if compact:
                detail = " ".join((operator_message(event, self._language) or detail).split())
            event_id = index if compact else int(event.get("id", 0) or 0)
            yield event, event_id, detail

    def _event_command_label(self, event: dict) -> str:
        if event.get("kind") == "query":
            return "CONSULTA" if self._language == "pt" else "QUERY"
        if event.get("kind") == "setting":
            return "DEFINIÇÃO" if self._language == "pt" else "SETTING"
        if event.get("command") == "PLC_STATE":
            return "RETORNO PLC" if self._language == "pt" else "PLC RETURN"
        return str(event.get("command") or "")

    def _build_monitor_events_rich_text(self, snapshot: dict, *, compact: bool = False) -> str:
        current_generation = int(snapshot.get("event_generation", 0) or 0)
        rich_rows = []
        events = snapshot.get("events", [])
        mode = "compact" if compact else "technical"
        for ev, event_id, detail in self._event_view_entries(events, mode):
            event_label = f"[{event_id:03d}]"
            event_time = str(ev.get("time") or "")
            source = self._source_label(str(ev.get("source") or ""))
            status = self._event_status_label(ev)
            command = self._event_command_label(ev)
            alarm = self._is_plc_alarm(ev)
            is_previous_session = int(ev.get("generation", 0) or 0) < current_generation
            color = ("#6d8290" if is_previous_session and not alarm else
                     self._event_visual_color(event_color_command(ev), bool(ev.get("accepted")) and not alarm))
            emphasis = "font-weight:bold;" if alarm else ""
            if compact:
                detail_lines = [detail]
            else:
                detail_lines = textwrap.wrap(detail, width=DESCRIPTION_WIDTH,
                                             break_long_words=False, break_on_hyphens=False) or [""]
            prefix = event_prefix(event_label, event_time, source, command, status)
            # Continuations begin under Description only; repeating separators
            # makes wrapped rows look like misaligned columns.
            continuation = " " * len(prefix)
            event_rows = [prefix + detail_lines[0]]
            event_rows.extend(continuation + line for line in detail_lines[1:])
            rich_rows.extend(
                f"<span style='color:{color};{emphasis}'>{html.escape(row)}</span>"
                for row in event_rows
            )
        event_font_size = round(12 * self._appearance_text_scale)
        return f"<pre style='font-family:DejaVu Sans Mono, monospace; font-size:{event_font_size}px;'>" + "\n".join(rich_rows) + "</pre>"

    def _build_monitor_events_summary(self, snapshot: dict) -> str:
        rows = []
        for event, _, detail in self._event_view_entries(snapshot.get("events", []), "simple"):
            alarm = self._is_plc_alarm(event)
            color = self._event_visual_color(event_color_command(event), bool(event.get("accepted")) and not alarm)
            emphasis = "font-weight:bold;" if alarm else ""
            time = html.escape(str(event.get("time") or ""))
            rows.append(f"<p style='margin:0 0 6px 0;color:{color};{emphasis}'>{time} &nbsp; {html.escape(detail)}</p>")
        return "".join(rows)

    def _event_status_label(self, event: dict) -> str:
        reason = event.get("reason")
        if reason == "queued":
            return "… FILA" if self._language == "pt" else "… QUEUED"
        if reason == "written":
            return "… ESCRITA" if self._language == "pt" else "… WRITTEN"
        if reason in {"state_observed", "state_change"}:
            return "✓ PLC"
        if reason == "timeout":
            return "! TIMEOUT"
        if reason in {"write_error", "reset_error", "disconnected", "feedback_lost",
                      "stale_or_endpoint_changed", "superseded_by_stop", "no_fresh_transition"}:
            return "✕ FALHA" if self._language == "pt" else "✕ FAILED"
        if reason == "system_error":
            return "! ERRO" if self._language == "pt" else "! ERROR"
        return "✓ OK" if event.get("accepted") else "✕ REJECT"

    def _localized_event_detail(self, event: dict) -> str:
        localized = event.get(f"detail_{self._language}")
        if localized:
            return self._repair_display_text(str(localized))
        if event.get("kind") in {"query", "setting"}:
            return str(event.get(f"detail_{self._language}") or event.get("detail") or "")
        if event.get("source") in {"plc", "opcua"}:
            return str(event.get(f"detail_{self._language}") or event.get("detail") or "")
        command = str(event.get("command") or "")
        original = self._repair_display_text(str(event.get("detail") or ""))
        if event.get("accepted"):
            if command == "SYSTEM_RESET":
                return self._tr("system_reset")
            if command == "SYSTEM_SHUTDOWN":
                return self._tr("system_shutdown")
            response = self._bridge.response_for_command(command, self._language)
            return response if response != command else original

        return rejection_for_event(event, self._language)

    def _detailed_event_detail(self, event: dict) -> str:
        if event.get("reason") == "state_observed":
            detail = operator_message(event, self._language)
            if detail:
                return detail
        return self._localized_event_detail(event)

    def _export_event_stage(self, event: dict) -> str:
        reason = event.get("reason")
        labels = {
            "queued": ("Fila", "Queued"), "written": ("Escrita", "Written"),
            "state_observed": ("Retorno", "Return"), "state_change": ("Retorno", "Return"),
            "timeout": ("Sem retorno", "Timed out"), "no_fresh_transition": ("Sem retorno", "No return"),
            "system_error": ("Erro", "Error"), "superseded": ("Substituído", "Superseded"),
            "superseded_by_stop": ("Substituído", "Superseded"),
        }
        if reason in {"write_error", "reset_error", "disconnected", "feedback_lost",
                      "endpoint_changed", "stale_or_endpoint_changed", "opcua_unavailable"}:
            label = ("Falha", "Failed")
        else:
            label = labels.get(reason, ("OK", "OK") if event.get("accepted") else ("Recusado", "Rejected"))
        return label[0 if self._language == "pt" else 1]

    def _source_label(self, source: str) -> str:
        if self._language == "en":
            labels = {
                "voice": "VOICE",
                "text": "TEXT-BOT",
                "mqtt_text": "PHONE",
                "mqtt_panel": "PHONE",
                "button": "BUTTON",
                "plc": "PLC",
                "opcua": "OPC UA",
            }
        else:
            labels = {
                "voice": "VOZ",
                "text": "TEXT-BOT",
                "mqtt_text": "TELEMOVEL",
                "mqtt_panel": "TELEMOVEL",
                "button": "BOTAO",
                "plc": "PLC",
                "opcua": "OPC UA",
            }
        return labels.get(source, source.upper())

    def _event_export_headers(self, mode: str) -> list[str]:
        if self._language == "pt":
            headers = ["ID", "Hora", "Origem", "Comando", "Estado", "Descrição"]
        else:
            headers = ["ID", "Time", "Source", "Command", "State", "Description"]
        return [headers[1], headers[-1]] if mode == "simple" else headers

    def _event_export_rows(self, events: list[dict], mode: str) -> list[dict[str, str]]:
        headers = self._event_export_headers(mode)
        rows = []
        for event, event_id, detail in self._event_view_entries(events, mode):
            time = str(event.get("time") or "")
            if mode == "simple":
                values = (time, detail)
            else:
                values = (f"{event_id:03d}", time, self._source_label(str(event.get("source") or "")),
                          self._event_command_label(event), self._export_event_stage(event), detail)
            rows.append(dict(zip(headers, values)))
        return rows

    def _export_path(self, destination: str, prefix: str, fmt: str) -> str:
        selected = QUrl(destination).toLocalFile() if destination else ""
        if not selected and os.path.isabs(destination):
            selected = destination
        extension = f".{fmt}"
        if selected and not os.path.splitext(selected)[1]:
            selected = os.path.join(selected, f"{prefix}_{datetime.now():%Y%m%d_%H%M%S}{extension}")
        elif not selected:
            selected = os.path.join(os.getcwd(), "exports", f"{prefix}_{datetime.now():%Y%m%d_%H%M%S}{extension}")
        elif not selected.lower().endswith(extension):
            selected += extension

        os.makedirs(os.path.dirname(os.path.abspath(selected)), exist_ok=True)
        return selected

    def _write_events_export(self, events: list[dict], fmt: str, destination: str, *, mode: str) -> str:
        rows = self._event_export_rows(events, mode)
        headers = self._event_export_headers(mode)

        if fmt == "pdf":
            path = self._export_path(destination, "blanky_eventos", "pdf")
            self._write_events_pdf(path, rows, headers)
            return path

        path = self._export_path(destination, "blanky_eventos", "csv")
        with open(path, "w", encoding="utf-8-sig", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=headers, delimiter=";")
            writer.writeheader()
            writer.writerows(rows)
        return path

    def _audio_diagnostic_rows(self) -> list[dict[str, str]]:
        if self._language == "pt":
            headers = ["ID", "Hora", "Captação", "Transcrição", "Comando", "Resultado", "Duração", "Interpretação", "Confiança"]
        else:
            headers = ["ID", "Time", "Capture", "Transcript", "Command", "Result", "Duration", "Interpretation", "Confidence"]

        rows = []
        for index, entry in enumerate(self._audio_diagnostic_entries, start=1):
            rows.append({
                headers[0]: f"{index:03d}",
                headers[1]: str(entry.get("time") or ""),
                headers[2]: f"{float(entry.get('capture') or 0.0):.2f} s",
                headers[3]: str(entry.get("text") or self._tr("no_audio")),
                headers[4]: str(entry.get("command") or "--"),
                headers[5]: str(entry.get("result") or "--"),
                headers[6]: f"{float(entry.get('duration') or 0.0):.2f} s",
                headers[7]: str(entry.get("interpretation") or ""),
                headers[8]: f"{float(entry.get('confidence') or 0.0):.2f}",
            })
        return rows

    def _write_audio_diagnostics_export(self, fmt: str, destination: str) -> str:
        rows = self._audio_diagnostic_rows()
        headers = list(rows[0].keys()) if rows else (
            ["ID", "Hora", "Captação", "Transcrição", "Comando", "Resultado", "Duração"]
            if self._language == "pt"
            else ["ID", "Time", "Capture", "Transcript", "Command", "Result", "Duration"]
        )

        if fmt == "pdf":
            path = self._export_path(destination, "blanky_diagnostico_audio", "pdf")
            title = "Relatório de diagnóstico de áudio" if self._language == "pt" else "Audio diagnostic report"
            self._write_events_pdf(path, rows, headers, title)
            return path

        path = self._export_path(destination, "blanky_diagnostico_audio", "csv")
        with open(path, "w", encoding="utf-8-sig", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=headers, delimiter=";")
            writer.writeheader()
            writer.writerows(rows)
        return path

    @staticmethod
    def _pdf_text(value) -> bytes:
        """Encode a PDF text string with the characters used by Portuguese labels."""
        return (
            str(value).encode("cp1252", "replace")
            .replace(b"\\", b"\\\\")
            .replace(b"(", b"\\(")
            .replace(b")", b"\\)")
        )

    def _write_events_pdf(
        self,
        path: str,
        rows: list[dict[str, str]],
        headers: list[str],
        report_title: str | None = None,
        *,
        log_note: str | None = None,
        log_widths: tuple[int, ...] | None = None,
    ) -> None:
        """Create a self-contained, cross-platform PDF report without external tools."""
        page_width, page_height = 842, 595  # A4 landscape in PDF points.
        margin = 32
        if log_note is not None:
            widths = list(log_widths) if log_widths else [132, 118, 112, *([66] * (len(headers) - 4))]
        elif len(headers) == 2:
            widths = [88]
        elif len(headers) == 6:
            widths = [40, 66, 88, 153, 99]
        else:
            widths = [38, 57, 65, 165, 111, 63]
            if len(headers) == 9:
                widths.extend([62, 151])
        widths.append(page_width - 2 * margin - sum(widths))
        columns = [margin + sum(widths[:index]) for index in range(len(widths))]
        pages: list[bytes] = []
        row_font = QFont()
        row_font.setFamilies(["Arial", "Liberation Sans", "Helvetica"])
        row_font.setPixelSize(90)
        metrics = QFontMetricsF(row_font)

        def wrap_cell(value: str, width: float) -> list[str]:
            # Measure at 10x with a safety margin for the PDF viewer's Helvetica substitute.
            limit = (width - 10) * 8
            lines, current = [], ""
            for word in value.split():
                candidate = f"{current} {word}" if current else word
                if metrics.horizontalAdvance(candidate) <= limit:
                    current = candidate
                    continue
                if current:
                    lines.append(current)
                while metrics.horizontalAdvance(word) > limit:
                    end = 1
                    while end < len(word) and metrics.horizontalAdvance(word[:end + 1]) <= limit:
                        end += 1
                    lines.append(word[:end])
                    word = word[end:]
                current = word
            if current:
                lines.append(current)
            return lines

        def add_text(commands: list[bytes], x: float, y: float, value, *, size=9, bold=False, color=(0.1, 0.18, 0.25)):
            font = b"F2" if bold else b"F1"
            red, green, blue = color
            commands.append(
                f"BT /{font.decode()} {size} Tf {red:.3f} {green:.3f} {blue:.3f} rg "
                f"1 0 0 1 {x:.1f} {y:.1f} Tm (".encode("ascii")
                + self._pdf_text(value)
                + b") Tj ET\n"
            )

        def add_rule(commands: list[bytes], y: float, *, subtle: bool = False):
            color = "0.66 0.78 0.86" if subtle else "0.20 0.48 0.68"
            width = 0.25 if subtle else 0.45
            commands.append(
                f"{color} RG {width:.2f} w {margin} {y:.1f} m "
                f"{page_width - margin} {y:.1f} l S\n".encode("ascii")
            )

        def new_page(number: int) -> tuple[list[bytes], float]:
            commands: list[bytes] = []
            add_text(
                commands,
                margin,
                page_height - 35,
                report_title or self._tr("event_report_title"),
                size=16,
                bold=True,
                color=(0.03, 0.35, 0.58),
            )
            add_text(
                commands,
                margin,
                page_height - 50,
                datetime.now().strftime("%d/%m/%Y %H:%M:%S"),
                size=8,
                color=(0.28, 0.38, 0.46),
            )
            add_text(commands, page_width - 74, page_height - 50, f"{number}", size=8, color=(0.28, 0.38, 0.46))
            offset = 14 if log_note is not None else 0
            if log_note is not None:
                add_text(commands, margin, page_height - 64, log_note, size=8)
            add_rule(commands, page_height - 58 - offset)
            for index, header in enumerate(headers):
                add_text(commands, columns[index], page_height - 73 - offset, header, size=8, bold=True, color=(0.03, 0.35, 0.58))
            add_rule(commands, page_height - 78 - offset)
            return commands, page_height - 92 - offset

        page_number = 1
        commands, y = new_page(page_number)
        page_top = y
        bottom = margin + 14
        for row in rows:
            values = [str(row[header]) if row.get(header) is not None else "" for header in headers]
            if log_note is not None:
                values[0] = values[0].replace("T", " ", 1)
            wrapped = [wrap_cell(value, width) for value, width in zip(values, widths)]
            line_count = max(1, *(len(lines) for lines in wrapped))
            needed = (line_count - 1) * 12
            if y - needed < bottom <= page_top - needed:
                pages.append(b"".join(commands))
                page_number += 1
                commands, y = new_page(page_number)
            for line_index in range(line_count):
                if y < bottom:
                    pages.append(b"".join(commands))
                    page_number += 1
                    commands, y = new_page(page_number)
                for index, lines in enumerate(wrapped):
                    if line_index < len(lines):
                        add_text(commands, columns[index], y, lines[line_index], size=9)
                y -= 12
            add_rule(commands, y + 3, subtle=True)
            y -= 7

        pages.append(b"".join(commands))

        # A minimal PDF writer keeps the report portable and avoids GUI/application dependencies.
        objects: list[bytes] = [b"", b""]

        def add_object(data: bytes) -> int:
            objects.append(data)
            return len(objects)

        regular_font = add_object(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
        bold_font = add_object(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
        page_refs: list[int] = []
        for content in pages:
            content_ref = add_object(b"<< /Length " + str(len(content)).encode("ascii") + b" >>\nstream\n" + content + b"endstream")
            page_refs.append(
                add_object(
                    f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {page_width} {page_height}] "
                    f"/Resources << /Font << /F1 {regular_font} 0 R /F2 {bold_font} 0 R >> >> "
                    f"/Contents {content_ref} 0 R >>".encode("ascii")
                )
            )

        objects[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
        children = b" ".join(f"{ref} 0 R".encode("ascii") for ref in page_refs)
        objects[1] = b"<< /Type /Pages /Kids [" + children + b"] /Count " + str(len(page_refs)).encode("ascii") + b" >>"

        document = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
        offsets = [0]
        for index, obj in enumerate(objects, start=1):
            offsets.append(len(document))
            document.extend(f"{index} 0 obj\n".encode("ascii"))
            document.extend(obj)
            document.extend(b"\nendobj\n")
        xref_offset = len(document)
        document.extend(f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode("ascii"))
        for offset in offsets[1:]:
            document.extend(f"{offset:010d} 00000 n \n".encode("ascii"))
        document.extend(
            f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref_offset}\n%%EOF\n".encode("ascii")
        )
        with open(path, "wb") as f:
            f.write(document)

    def _update_state_compact(self, state: dict, pending: dict, workflow: dict, quality: dict):
        values = [f"{key}={-1 if state.get(key) is None else int(state[key])}" for key in self._STATE_ORDER]
        values.extend(f"inactive_{key}=1" for key in ("cyl_c", "cyl_d") if quality.get(key) == "position_unknown")
        values.extend(f"pending_{key}=1" for key in pending)
        values.extend(f"workflow_{key}={-1 if value is None else int(value)}" for key, value in workflow.items())
        compact = "|".join(values)
        if compact != self._state_compact:
            self._state_compact = compact
            self.stateCompactChanged.emit()

    def _refresh(self):
        self._set_datetime(datetime.now().strftime("%d/%m/%Y  %H:%M:%S"))

        snapshot = self._bridge.get_snapshot()
        self._update_plc_alarm_state(snapshot)
        health = self._bridge.health()
        self._bridge.publish_monitor_health(health, force=self._bridge.refresh_phone_state())
        mic = audio_info()
        health["microphone_ready"] = bool(mic.get("ready"))
        health["openai_activity"] = activity_snapshot()
        self._update_state_compact(snapshot.get("state", {}), snapshot.get("pending", {}),
                                   snapshot.get("workflow", {}), snapshot.get("state_quality", {}))

        self._set_comm_status_compact(self._build_comm_status_compact(health))
        self._set_comm_details_compact(self._build_comm_details_compact(health))
        self._record_opcua_link(health)
        events = snapshot.get("events", [])
        render_key = (
            len(events), events[-1]["id"] if events else None, snapshot.get("event_generation"),
            snapshot.get("control_mode"), self._language, self._appearance_mode, self._dark_mode,
            self._color_vision_profile, self._appearance_text_scale,
        )
        if render_key != self._event_render_key:
            summarized = summarize_events(events)
            self._mqtt_request_events = [event for event in summarized
                                         if event["source"] in {"mqtt_panel", "mqtt_text"}][-LOG_LIMIT:]
            self._opcua_state_events = [event for event in summarized
                                         if event["source"] == "plc" and event["command"] == "PLC_STATE"][-LOG_LIMIT:]
            self._set_monitor_events_rich_text(self._build_monitor_events_rich_text(snapshot),
                                               self._build_monitor_events_summary(snapshot),
                                               self._build_monitor_events_rich_text(snapshot, compact=True))
            self._event_render_key = render_key

        if not self._listening:
            for ev in self._wakeword.get_events():
                self._set_recognized("Palavra de ativação detetada." if self._language == "pt" else "Wake word detected.")
                self.startVoice()
                break

        for ev in events:
            event_id = int(ev.get("id", 0))
            if event_id <= self._last_event_id_seen:
                continue
            self._last_event_id_seen = event_id

            if ev.get("source") == "mqtt_panel":
                self._set_command_interaction("mqtt_status", str(ev.get("command") or ""))
                if ev.get("reason") == "queued":
                    self._set_recognized(pending_message(str(ev.get("command") or ""), self._language))
                    continue
                detail = self._localized_event_detail(ev)
                if not ev.get("accepted"):
                    self._set_recognized(detail)
                if detail:
                    command = str(ev.get("command") or "")
                    spoken = operational_speech(command, bool(ev.get("accepted")), detail, self._language)
                    other = "en" if self._language == "pt" else "pt"
                    other_detail = (str(ev.get(f"detail_{other}") or self._bridge.response_for_command(command, other)) if ev.get("accepted")
                                    else rejection_for_event(ev, other))
                    localized = {self._language: spoken,
                                 other: operational_speech(command, bool(ev.get("accepted")), other_detail, other)}
                    self._enqueue_tts(spoken, priority="operational" if ev.get("accepted") else "requested",
                                      group=bool(ev.get("accepted")), group_key=command_group_key(command),
                                      localized=localized)
            elif ev.get("source") == "plc" and ev.get("reason") in {"state_observed", "state_change", "system_error"}:
                self._show_plc_alarm_notice(ev)
                if ev.get("reason") == "state_change" and (ev.get("request_pending") or not (
                    ev.get("plc_key") == "start" or
                    ev.get("plc_key") in {"mode_fast", "mode_ideal", "mode_manual", "mode_change"}
                    and ev.get("plc_value") == 1
                )):
                    continue
                detail = operator_message(ev, self._language) or self._localized_event_detail(ev)
                if ev.get("reason") in {"state_observed", "system_error"}:
                    self._set_recognized(detail)
                self._enqueue_tts(detail, priority="critical" if ev.get("reason") == "system_error" else "operational",
                                  group=ev.get("reason") != "system_error",
                                  group_key=str(ev.get("plc_key") or command_group_key(str(ev.get("command") or ""))),
                                  localized={lang: operator_message(ev, lang) or str(ev.get(f"detail_{lang}") or detail)
                                             for lang in ("pt", "en")})
            elif ev.get("source") == "opcua" and not ev.get("accepted"):
                detail = operator_message(ev, self._language) or self._localized_event_detail(ev)
                self._set_recognized(detail)
                if ev.get("reason") not in {"superseded", "superseded_by_stop"}:
                    self._enqueue_tts(detail, priority="critical" if ev.get("command") == "STOP" else "requested", localized={
                        lang: operator_message(ev, lang) or str(ev.get(f"detail_{lang}") or detail)
                        for lang in ("pt", "en")})

    @Slot()
    def shutdown(self):
        self._audio.close()
        close_audio_output()
        try:
            self._wakeword.stop()
        except Exception:
            pass
        self._bridge.set_mobile_text_handler(None)
        self._bridge.close()

