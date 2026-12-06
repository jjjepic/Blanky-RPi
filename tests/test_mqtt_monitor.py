import types
import threading
import unittest
from unittest.mock import patch

from blanky.mqtt_monitor import health_monitor_updates, state_monitor_updates
from blanky.communication_logs import SessionActivity
from blanky.mqtt_topics import COMMAND_TO_TOPIC

try:
    from blanky.mqtt_service import MQTTBridge
except ImportError:
    MQTTBridge = None


def _state(**changes):
    state = dict.fromkeys((
        "start", "mode_fast", "mode_ideal", "mode_manual", "mode_change",
        "motor_1", "motor_2", "motor_3", "cyl_a", "cyl_b", "cyl_c", "cyl_d",
        "light_green", "light_red", "robot_metal", "robot_nonmetal",
    ), 0)
    state.update(changes)
    return state


class MonitorPayloadTests(unittest.TestCase):
    def test_mode_has_one_stable_value_and_two_readable_values(self):
        cases = (
            ({}, "stopped", "Sistema parado"),
            ({"start": 1}, "choose_mode", "Escolhe um modo"),
            ({"start": 1, "mode_manual": 1}, "manual", "Modo manual"),
            ({"start": 1, "mode_change": 1}, "changing", "Escolhe o novo modo"),
        )
        for changes, code, label in cases:
            with self.subTest(code=code):
                state = _state(**changes)
                updates = state_monitor_updates(state, "start")
                self.assertEqual(updates["monitor/mode"], code)
                self.assertEqual(updates["monitor/pt/mode"], label)
                self.assertIn("monitor/en/mode", updates)

    def test_component_text_is_localized_and_separate_from_commands(self):
        state = _state(motor_1=1, cyl_c=1, light_green=1, robot_metal=1)
        expected = {
            "motor_1": "Ligado", "cyl_c": "Avançado", "light_green": "Acesa",
            "robot_metal": "Pedido de recolha no Tapete 2",
        }
        for key, label in expected.items():
            with self.subTest(key=key):
                updates = state_monitor_updates(state, key)
                topic = "monitor/pt/robot" if key.startswith("robot_") else f"monitor/pt/{key}"
                self.assertEqual(updates[topic], label)
                self.assertTrue(all(name.startswith("monitor/") for name in updates))
                self.assertFalse(set(updates) & set(COMMAND_TO_TOPIC.values()))
        state["robot_metal"] = 0
        self.assertEqual(state_monitor_updates(state, "robot_metal")["monitor/pt/robot"], "Sem pedido de recolha")

    def test_test_mode_monitor_text_is_marked_local(self):
        updates = state_monitor_updates(_state(start=1, motor_1=1), "motor_1", local=True)
        self.assertEqual(updates["monitor/pt/motor_1"], "Local: Ligado")
        self.assertEqual(updates["monitor/en/motor_1"], "Local: On")

    def test_opcua_connection_and_feedback_are_not_conflated(self):
        topics = health_monitor_updates({"opcua_connected": True, "opcua_feedback_active": False})
        self.assertEqual(topics["monitor/opcua"], "connected")
        self.assertEqual(topics["monitor/opcua_feedback"], "unavailable")
        self.assertEqual(topics["monitor/pt/opcua_ack_time"], "Sem confirmação")
        measured = health_monitor_updates({
            "opcua_connected": True, "opcua_feedback_active": True,
            "opcua_last_write_ms": 12.5, "opcua_last_ack_ms": 28.34,
        })
        self.assertEqual(measured["monitor/pt/opcua_write_time"], "12.50 ms")
        self.assertEqual(measured["monitor/en/opcua_ack_time"], "28.34 ms")


class FakeClient:
    def __init__(self):
        self.messages = []
        self.subscriptions = []
        self.will = None
        self.disconnected = False
        self.stopped = False

    def will_set(self, *args, **kwargs):
        self.will = (args, kwargs)

    def publish(self, topic, payload, **kwargs):
        self.messages.append((topic, payload, kwargs))
        return types.SimpleNamespace(wait_for_publish=lambda timeout: None)

    def subscribe(self, topic, **kwargs):
        self.subscriptions.append(topic)

    def disconnect(self):
        self.disconnected = True

    def loop_stop(self):
        self.stopped = True


@unittest.skipUnless(MQTTBridge is not None, "MQTT bridge dependencies are not installed")
class MonitorBridgeTests(unittest.TestCase):
    def _bridge(self):
        bridge = object.__new__(MQTTBridge)
        bridge._mqtt_activity = SessionActivity()
        bridge.enabled = True
        bridge._connected = True
        bridge._topic_prefix = "blanky"
        bridge._broker_host = "localhost"
        bridge._broker_port = 1883
        bridge._client_id = "test"
        bridge._username = ""
        bridge._password = ""
        bridge._monitor_health_cache = {}
        bridge._echo_suppression = {}
        bridge._mobile_text_handler = None
        bridge._events = []
        bridge._lock = threading.Lock()
        bridge._next_event_id = 1
        bridge._event_generation = 0
        bridge._last_mqtt_panel_rx = 0.0
        bridge._last_monitor_sync = float("-inf")
        bridge._last_phone_state_publish = float("-inf")
        bridge._control_mode = "plc"
        bridge._pending_commands = {}
        bridge._test_pulses = {}
        bridge._opcua = types.SimpleNamespace(health=lambda: {"connected": False}, enqueue_command=lambda *a, **k: None)
        bridge.state = _state()
        bridge.state_quality = {key: "confirmed" for key in bridge.state}
        bridge._synchronize_plc = lambda: None
        bridge.client = FakeClient()
        return bridge

    def test_legacy_state_still_publishes_and_adds_read_only_text(self):
        bridge = self._bridge()
        bridge.state["start"] = 1
        bridge._publish("state/start", 1)
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/state/start"], "1")
        self.assertEqual(published["blanky/monitor/pt/system"], "Iniciado")
        self.assertEqual(published["blanky/monitor/mode"], "choose_mode")
        self.assertTrue(all(options["retain"] for _, _, options in bridge.client.messages))

    def test_last_message_is_readable_and_localized(self):
        bridge = self._bridge()
        bridge._add_event("MOTOR_1_ON", "mqtt_panel", False, "Primeiro, inicie o sistema.", "before_start")
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/monitor/pt/last_message"], "Primeiro, inicie o sistema.")
        self.assertEqual(published["blanky/monitor/en/last_message"], "First, start the system.")
        self.assertEqual(published["blanky/monitor/last_event_status"], "rejected")

        bridge._add_event("START", "voice", True, "Iniciado.")
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertIn("colocado na fila", published["blanky/monitor/pt/last_message"])
        self.assertEqual(published["blanky/monitor/last_event_status"], "ok")

    def test_connect_publishes_presence_and_subscribes_to_monitor_sync(self):
        bridge = self._bridge()
        bridge._connected = False
        bridge._on_connect(bridge.client, None, None, 0)
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/monitor/availability"], "online")
        self.assertEqual(published["blanky/monitor/pt/last_message"], "Sem atividade.")
        self.assertEqual(published["blanky/monitor/last_event_status"], "none")
        self.assertEqual(published["blanky/monitor/opcua"], "disconnected")
        self.assertTrue(all(topic.startswith(("blanky/mqtt_", "blanky/textbot/")) or topic == "blanky/monitor/sync"
                            for topic in bridge.client.subscriptions))
        self.assertIn("blanky/textbot/online", bridge.client.subscriptions)
        self.assertIn("blanky/textbot/offline", bridge.client.subscriptions)
        self.assertIn("blanky/monitor/sync", bridge.client.subscriptions)
        self.assertEqual(bridge.mqtt_activity_records()[-1]["status"], "connected")
        bridge._on_disconnect(bridge.client, None, 1)
        self.assertEqual(bridge.mqtt_activity_records()[-1]["status"], "disconnected")

    def test_late_phone_sync_republishes_current_retained_state_without_commands(self):
        bridge = self._bridge()
        bridge.state.update(start=1, mode_manual=1, motor_1=1, cyl_a=None)
        bridge.state_quality["cyl_a"] = "unavailable"
        bridge.process_command = lambda *args, **kwargs: self.fail("Sync must never dispatch a command")
        bridge.publish_monitor_health(bridge.health())
        bridge.client.messages.clear()
        message = types.SimpleNamespace(topic="blanky/monitor/sync", payload=b"sync", retain=False)
        bridge._on_message(bridge.client, None, message)
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/state/start"], "1")
        self.assertEqual(published["blanky/state/motor_1"], "1")
        self.assertEqual(published["blanky/state/cyl_a"], "unknown")
        self.assertEqual(published["blanky/state_quality/cyl_a"], "unavailable")
        self.assertEqual(published["blanky/monitor/mode"], "manual")
        self.assertEqual(published["blanky/monitor/pt/motor_1"], "Ligado")
        self.assertEqual(published["blanky/monitor/opcua"], "disconnected")
        self.assertEqual(published["blanky/monitor/availability"], "online")
        self.assertTrue(all(options["retain"] for _, _, options in bridge.client.messages))
        self.assertFalse(any(topic.startswith("blanky/mqtt_") for topic in published))

        bridge.client.messages.clear()
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(bridge.client.messages, [])
        self.assertEqual([row["operation"] for row in bridge.mqtt_activity_records()], ["sync"])
        bridge._last_monitor_sync = float("-inf")
        message.retain = True
        bridge._on_message(bridge.client, None, message)
        message.retain = False
        message.payload = b"1"
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(bridge.client.messages, [])

    def test_phone_returning_without_a_sync_request_gets_current_state_periodically(self):
        bridge = self._bridge()
        bridge.process_command = lambda *args, **kwargs: self.fail("Refresh must not dispatch a command")
        bridge.state.update(start=1, mode_manual=1, motor_1=1)
        with patch("blanky.mqtt_service.time.monotonic", return_value=100.0):
            bridge._on_connect(bridge.client, None, None, 0)
        bridge.client.messages.clear()
        # The dashboard missed a state change while in the background.
        bridge.state["motor_1"] = 0
        bridge._pending_commands["motor_2"] = {"target": 1}
        with patch("blanky.mqtt_service.time.monotonic", return_value=109.9):
            self.assertFalse(bridge.refresh_phone_state())
        self.assertEqual(bridge.client.messages, [])
        with patch("blanky.mqtt_service.time.monotonic", return_value=110.0):
            self.assertTrue(bridge.refresh_phone_state())
            self.assertFalse(bridge.refresh_phone_state())

        published = {topic: payload for topic, payload, _ in bridge.client.messages}
        self.assertEqual(published["blanky/monitor/availability"], "online")
        self.assertEqual(published["blanky/monitor/mode"], "manual")
        self.assertEqual(published["blanky/state/motor_1"], "0")
        self.assertEqual(published["blanky/monitor/pt/motor_1"], "Desligado")
        self.assertEqual(published["blanky/controls/motor_1"], "0")
        self.assertEqual(published["blanky/state/motor_2"], "0")
        self.assertEqual(published["blanky/controls/motor_2"], "1")
        self.assertTrue(all(options["retain"] for _, _, options in bridge.client.messages))
        self.assertTrue(all(topic.startswith(("blanky/state/", "blanky/state_quality/", "blanky/controls/",
                                              "blanky/monitor/")) for topic in published))
        bridge.client.messages.clear()
        bridge._connected = False
        with patch("blanky.mqtt_service.time.monotonic", return_value=130.0):
            self.assertFalse(bridge.refresh_phone_state())
        self.assertEqual(bridge.client.messages, [])

    def test_phone_text_is_dispatched_without_replaying_retained_requests(self):
        bridge = self._bridge()
        received = []
        bridge.set_mobile_text_handler(lambda text, mode: received.append((text, mode)))
        message = types.SimpleNamespace(topic="blanky/textbot/online", payload="iniciar".encode(), retain=False)
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(received, [("iniciar", "online")])
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/monitor/pt/phone_textbot_response"], "A interpretar...")
        self.assertGreater(bridge._last_mqtt_panel_rx, 0)
        self.assertFalse(any(topic.startswith("blanky/mqtt_") for topic in published))

        message.retain = True
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(len(received), 1)
        message.retain = False
        message.topic = "blanky/textbot/offline"
        message.payload = b"modo manual"
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(received[-1], ("modo manual", "offline"))
        message.payload = b"  "
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(len(received), 2)
        message.payload = b"\xff"
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(len(received), 2)
        message.payload = b"x" * 1001
        bridge._on_message(bridge.client, None, message)
        self.assertEqual(len(received), 2)
        self.assertEqual(bridge.client.messages[-2][1], "Escreve um pedido até 1000 caracteres.")
        history = bridge.mqtt_activity_records()
        self.assertEqual([row["status"] for row in history], ["received", "received", "rejected", "rejected", "rejected"])
        self.assertTrue(all(row["mqtt_processing_ms"] >= 0 and row["mqtt_received_at"] for row in history))
        self.assertNotIn("modo manual", str(history))

    def test_phone_route_reports_online_fallback(self):
        bridge = self._bridge()
        bridge.publish_phone_text_path("online")
        bridge.publish_phone_text_path("offline", fallback=True)
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertEqual(published["blanky/monitor/pt/phone_textbot_path"], "Online indisponível; usado Offline")

    def test_phone_event_has_its_own_response_and_does_not_replace_global_on_reconnect(self):
        bridge = self._bridge()
        bridge._add_event("MOTOR_1_ON", "mqtt_text", False, "Primeiro, inicie o sistema.", "before_start")
        bridge._add_event("START", "button", True, "Iniciado.")
        bridge.client.messages.clear()
        bridge._on_connect(bridge.client, None, None, 0)
        published = {topic: value for topic, value, _ in bridge.client.messages}
        self.assertIn("colocado na fila", published["blanky/monitor/pt/last_message"])
        self.assertEqual(published["blanky/monitor/last_event_status"], "ok")
        self.assertEqual(published["blanky/monitor/pt/phone_textbot_response"], "Primeiro, inicie o sistema.")

    def test_health_updates_only_when_changed(self):
        bridge = self._bridge()
        health = {"opcua_connected": False, "opcua_feedback_active": False}
        bridge.publish_monitor_health(health)
        count = len(bridge.client.messages)
        bridge.publish_monitor_health(health)
        self.assertEqual(len(bridge.client.messages), count)
        bridge.publish_monitor_health({"opcua_connected": True, "opcua_feedback_active": False})
        self.assertEqual(len(bridge.client.messages), count + 3)

    def test_will_and_graceful_exit(self):
        bridge = self._bridge()
        bridge._mqtt = types.SimpleNamespace(Client=lambda **kwargs: FakeClient())
        client = bridge._create_client()
        self.assertEqual(client.will, (("blanky/monitor/availability",), {"payload": "offline", "qos": 1, "retain": True}))
        bridge.close()
        self.assertIn(("blanky/monitor/availability", "offline", {"qos": 1, "retain": True}), bridge.client.messages)
        self.assertTrue(bridge.client.disconnected)
        self.assertTrue(bridge.client.stopped)


if __name__ == "__main__":
    unittest.main()
