import re
import unittest
from unittest.mock import Mock

from PySide6.QtCore import QObject

from blanky.qml_controller import BlankyController


ALARM = {
    "id": 8, "source": "plc", "command": "PLC_STATE", "reason": "system_error",
    "plc_key": "system_error", "plc_value": 1, "time": "10:20:30", "accepted": True,
    "detail_pt": "Erro no sistema.",
}


class PlcAlarmNoticeTests(unittest.TestCase):
    def setUp(self):
        self.controller = BlankyController.__new__(BlankyController)
        QObject.__init__(self.controller)
        self.controller._bridge = Mock()
        self.controller._plc_alarm_notice_time = ""
        self.controller._plc_alarm_state = "unconfirmed"
        self.controller._language = "pt"
        self.controller._appearance_mode = "dark"
        self.controller._dark_mode = True
        self.controller._appearance_text_scale = 1.25

    def test_acknowledgement_is_local_and_next_error_can_reopen_notice(self):
        controller = self.controller
        active = {"plc_available": True, "plc_received": {"system_error": True}}
        controller._update_plc_alarm_state(active)
        controller._show_plc_alarm_notice(ALARM)
        self.assertEqual(controller.plcAlarmNoticeTime, "10:20:30")
        controller.dismissPlcAlarmNotice()
        controller._update_plc_alarm_state(active)
        self.assertEqual(controller.plcAlarmNoticeTime, "")
        self.assertEqual(controller.plcAlarmState, "active")
        self.assertEqual(controller._bridge.mock_calls, [])
        controller._show_plc_alarm_notice(dict(ALARM, time="10:21:30"))
        self.assertEqual(controller.plcAlarmNoticeTime, "10:21:30")

    def test_clear_or_loss_of_feedback_changes_status_without_dismissing(self):
        controller = self.controller
        controller._show_plc_alarm_notice(ALARM)
        controller._update_plc_alarm_state({"plc_available": True, "plc_received": {"system_error": False}})
        self.assertEqual(controller.plcAlarmState, "cleared")
        controller._update_plc_alarm_state({"plc_available": False, "plc_received": {"system_error": False}})
        self.assertEqual(controller.plcAlarmState, "unconfirmed")
        self.assertEqual(controller.plcAlarmNoticeTime, ALARM["time"])

    def test_command_refusal_and_red_light_are_not_plc_alarms(self):
        for event in (dict(ALARM, source="button", command="START", accepted=False),
                      dict(ALARM, plc_key="light_red", reason="state_change")):
            self.controller._show_plc_alarm_notice(event)
            self.assertEqual(self.controller.plcAlarmNoticeTime, "")

    def test_fault_uses_error_color_and_bold_in_all_views(self):
        red_light = dict(ALARM, id=9, reason="state_change", plc_key="light_red",
                         detail_pt="Luz vermelha acesa.")
        snapshot = {"events": [ALARM, red_light]}
        renderers = (self.controller._build_monitor_events_summary,
                     lambda snapshot: self.controller._build_monitor_events_rich_text(snapshot, compact=True),
                     self.controller._build_monitor_events_rich_text)
        for theme, color in (("dark", "#ff6b6b"), ("light", "#b32635"), ("monochrome", "#ffffff")):
            self.controller._appearance_mode = theme
            self.controller._dark_mode = theme != "light"
            for render in renderers:
                html = render(snapshot)
                self.assertRegex(html, re.escape(f"color:{color};font-weight:bold;") + r"[^\n]*?Erro no sistema")
                self.assertEqual(html.count("font-weight:bold;"), 1)
