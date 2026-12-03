# MQTT and IoT MQTT Panel

[Português](MQTT_PANEL_SETUP_PT.md) | [English](MQTT_PANEL_SETUP_EN.md)

This guide connects Blanky to the Mosquitto broker and configures a mobile phone in IoT MQTT Panel. Every MQTT command is subject to the same safety rules as local controls.

## 1. Prepare the Mosquitto broker

On the Raspberry Pi:

```bash
sudo apt update
sudo apt install mosquitto mosquitto-clients
sudo systemctl enable --now mosquitto
sudo systemctl status mosquitto
```

By default, Blanky uses:

| Field | Value |
| --- | --- |
| Broker on the Raspberry Pi | `localhost` |
| Port | `1883` |
| Topic prefix | `blanky` |

On the phone, `localhost` does not refer to the Raspberry Pi. Use the Raspberry Pi's local network IP address, for example `192.168.1.50`, and port `1883`.

You can change the broker address, port and prefix in `Settings` > `Communications and AI`. MQTT reconnects automatically after changes.

## 2. Command topics

### Action buttons

Configure each as a button in IoT MQTT Panel. Send payload `1`.

| Action | Topic |
| --- | --- |
| Start | `blanky/mqtt_start` |
| Stop | `blanky/mqtt_stop` |
| Fast mode | `blanky/mqtt_mode_fast` |
| Ideal mode | `blanky/mqtt_mode_ideal` |
| Manual mode | `blanky/mqtt_mode_manual` |
| Change mode | `blanky/mqtt_mode_change` |
| Request pickup on Conveyor 2 | `blanky/mqtt_robot_to_metal` |
| Request pickup on Conveyor 3 | `blanky/mqtt_robot_to_nonmetal` |

### Level switches

Configure each item as a switch. Payload `1` turns on/extends, and `0` turns off/retracts.

| Component | Topic | `1` | `0` |
| --- | --- | --- | --- |
| Motor 1 | `blanky/mqtt_motor_1` | Turn on | Turn off |
| Motor 2 | `blanky/mqtt_motor_2` | Turn on | Turn off |
| Motor 3 | `blanky/mqtt_motor_3` | Turn on | Turn off |
| Cylinder A | `blanky/mqtt_cyl_a` | Extend | Retract |
| Cylinder B | `blanky/mqtt_cyl_b` | Extend | Retract |
| Cylinder C | `blanky/mqtt_cyl_c` | Request extension | Ignored; does not request retraction |
| Cylinder D | `blanky/mqtt_cyl_d` | Request extension | Ignored; does not request retraction |
| Green light | `blanky/mqtt_green` | Turn on | Turn off |
| Red light | `blanky/mqtt_red` | Turn on | Turn off |

`on`, `true`, `high` and `pulse` are also accepted to turn on; `off`, `false` and `low` turn off.
For C/D, use a **momentary button** with payload `1`, not a switch: payload `0` is rejected and does not retract. Do not retain MQTT command messages.

## 3. Safe operating sequence

1. Send `mqtt_start`.
2. Select a mode: fast, ideal or manual.
3. Before controlling individual components, select manual mode.
4. To change mode, send `mqtt_mode_change`, then select the new mode.
5. Use `mqtt_stop` to request a stop; the UI shows stopped only after the PLC reports it.

If a request does not follow this sequence, Blanky publishes a rejected event and does not send the action to the PLC.

## 4. Phone monitoring

The following state topics use `retain=true`, so they show the latest state immediately when the panel connects:

```text
blanky/state/start
blanky/state/mode_fast
blanky/state/mode_ideal
blanky/state/mode_manual
blanky/state/mode_change
blanky/state/motor_1 ... blanky/state/motor_3
blanky/state/cyl_a ... blanky/state/cyl_d
blanky/state/light_green
blanky/state/light_red
blanky/state/robot_metal
blanky/state/robot_nonmetal
blanky/state/system_error
```

These legacy topics remain available and reflect PLC-reported state, **not** the last request. They may contain `unknown` when unconfirmed. Each has a companion `blanky/state_quality/<key>` topic with `confirmed`, `unavailable`, `inconsistent` or `position_unknown`. Pair binary LEDs with a quality/status Text Output; `unknown` must not be displayed as `OFF`. For **read-only** dashboards, use `blanky/monitor/*`. Never publish to `monitor/*`.

### Recommended IoT MQTT Panel layout

Set the dashboard prefix to `blanky` and enter only the suffix below in Topic, for example `state/start`. Alternatively, enter `blanky/state/start` and check **Disable dashboard prefix topic**. Do not combine a dashboard prefix with a full topic path, which could subscribe to `blanky/blanky/state/start`.

| Group | Widget | Topic (with dashboard prefix `blanky`) | Setup |
| --- | --- | --- | --- |
| Availability | Multi-State Indicator | `monitor/availability` | `online` = Blanky available; `offline` = Blanky unavailable. Subscribe-only widget, without a sync request. |
| System | LED Indicator | `state/start` | Payload on `1`, off `0`; fixed panel name `System`. The LED does not change its name dynamically. |
| System | Text Output | `monitor/en/system` | Displays `Started` or `Stopped`; place next to the LED. |
| Current mode | Multi-State Indicator | `monitor/mode` | `stopped` = Stopped; `choose_mode` = Choose mode; `fast` = Fast; `ideal` = Ideal; `manual` = Manual; `changing` = Choose new mode. |
| Current mode | Text Output (alternative) | `monitor/en/mode` | Readable text if Multi-State cannot show labels. |
| Motors | LED Indicator + Text Output | `state/motor_1` + `monitor/en/motor_1` (also `_2`, `_3`) | `0` = Off; `1` = On. |
| Cylinders | Text Output | `monitor/en/cyl_a` (also `_b`, `_c`, `_d`) | A/B: sensor-reported position; C/D: confirmed extension or unconfirmed position. Do not configure C/D as retraction LEDs. |
| Lights | LED Indicator + Text Output | `state/light_green` + `monitor/en/light_green` (also `light_red`) | `0` = Off; `1` = On. |
| Pickup | Text Output | `monitor/en/robot` | Request on Conveyor 2/3; does not prove physical robot action. |
| Communications | Multi-State Indicator | `monitor/opcua` | `connected` / `disconnected`: OPC UA connection, not actuator confirmation. |
| Communications | Text Output | `monitor/en/opcua_feedback` | `Active` or `Unavailable`: OPC UA feedback reception. |
| Inter-PLC path | Text Output | `monitor/en/plc_path` | Explains that a heartbeat/diagnostic is missing to prove the Machine → Send&Receive link. |
| PLC error | Text Output | `monitor/en/system_error` | `Error active`, `No active error` or `Unconfirmed`. |
| OPC UA timings | Text Output | `monitor/en/opcua_write_time`, `monitor/en/opcua_ack_time` | Latest write and observed signal transition in ms; legacy `ack_time` is not an individual ACK. |
| Latest event: description | Text Output | `monitor/en/last_message` | Description of the latest Event, whether from voice, button, Text-Bot or phone. Not a full event history. |
| Latest event: status | Multi-State Indicator | `monitor/last_event_status` | `none` = No events; `ok` = Accepted (OK); `rejected` = Rejected (REJECT). This does not confirm PLC actuation. |
| Latest stage | Text Output | `monitor/last_event_stage` | `queued`, `written`, `state_observed`, `timeout` or error; distinguish request from return. |

Portuguese equivalents are available under `monitor/pt/...`. The outgoing `monitor/*` topics are retained. Use text, symbols and position in addition to color; do not rely only on red/green for critical states. A subscribe-only Multi-State Indicator on `monitor/availability` shows **Blanky's presence on the broker**, not that the system has started or that the PLC is connected. Never publish to this topic, as doing so may overwrite its retained value. A clean exit publishes `offline`, and the Last Will publishes it after an unexpected disconnect; the broker may take some time to detect a lost connection. Disregard retained state values while availability is `offline`.

While connected to the broker, Blanky republishes state, feedback quality and switch positions every 10 seconds, so a connected dashboard that missed an update can recover without a refresh button. For an immediate refresh, a regular **Button** can publish `sync` to `monitor/sync` (or `blanky/monitor/sync` without a dashboard prefix), with **Retain off**. If your app version supports **Node Status**, you can configure it to publish the same request on load and subscribe to `monitor/availability`. A refresh does not send actuator commands.

If the switch widget supports a separate read topic, publish to `mqtt_*` with **Retain off** and subscribe to `controls/<component>`. For example, publish to `blanky/mqtt_motor_1` and read `blanky/controls/motor_1`. The control shows the requested value while the request is pending and reverts to the known state on failure. Process indicators still use `state/*` or `monitor/*`, not the requested value.

`controls/cyl_c` and `controls/cyl_d` reset to `0` once the wait for feedback ends, without sending a retract command. If the widget has only one topic for both directions, use a momentary button that sends `1` to `mqtt_cyl_c` or `mqtt_cyl_d`. A visual reset is not proof of physical retraction.

`monitor/last_event_status` is language-independent and accompanies `monitor/en/last_message`. Configure both widgets as subscribe-only; do not publish to these topics.

For advanced diagnostics, the existing topics remain available:

| Topic | Content |
| --- | --- |
| `blanky/events/last_command` | Latest command and origin, as JSON |
| `blanky/events/rejected` | Rejected command and reason, as JSON |

The `MQTT Phone` card in Blanky's interface shows activity for 30 seconds after receiving a valid message. `events/last_command` contains the latest attempt even if rejected; `events/rejected` is not a substitute for the accessible `monitor/en/last_message`.

The card logs and CSV/PDF exports show when requests reached Blanky and how long it took to handle and log them. IoT MQTT Panel does not send its publication timestamp on these topics, so network transit time is not measured.

### Text-Bot on the phone

IoT MQTT Panel can send complete phrases rather than only button codes. Add a **Text Input** for each mode you want to use:

| Widget | Publish topic (with dashboard prefix `blanky`) | Behavior |
| --- | --- | --- |
| Text Input: Text-Bot Online | `textbot/online` | AI interprets natural language; if unavailable, it falls back to the Offline parser. |
| Text Input: Text-Bot Offline | `textbot/offline` | Uses local phrase variants directly, without AI. |
| Text Output: Response | `monitor/en/phone_textbot_response` | Shows only the latest response to a phone text request. |
| Text Output: Route used | `monitor/en/phone_textbot_path` | Online, Offline or Online-to-Offline fallback. |

In Text Input, publish **plain text**, with JSON off, `retain` **off** and QoS `0`. The topic selects the mode; interpretation uses Blanky's active UI language. Separate multiple requests with semicolons, for example `start; manual mode; turn on motor 1`. Retained input messages are never executed, even if saved by mistake. Messages are limited to 1000 characters.

The phone Text-Bot follows the same safety rules, Events and TTS flow as the local Text-Bot; audio plays on the Raspberry Pi, **not on the phone speaker**. It also accepts status questions such as `how is the system?` or `is MQTT connected?` without sending commands to the PLC. Events identify the source as `PHONE`, just like the app buttons. The aggregated phone response has its own topic so voice and button activity does not overwrite it. Protect the broker: an accepted action phrase can operate real actuators.

## 5. Test the connection

On the Raspberry Pi, open two terminals:

```bash
mosquitto_sub -h localhost -v -t 'blanky/#'
```

In the other terminal, send a command:

```bash
mosquitto_pub -h localhost -t blanky/mqtt_start -m 1
```

You should see the command in Blanky Events and in `blanky/events/last_command` and `blanky/state/*` topics.
To inspect only the new presentation topics, run `mosquitto_sub -h localhost -v -t 'blanky/monitor/#'`.
To test phone Text-Bot without operating the machine, run `mosquitto_pub -h localhost -t blanky/textbot/offline -m 'hello'`. An unrecognized-request response should appear in `blanky/monitor/en/phone_textbot_response` and Events, without sending a command to the PLC. Only then test operational commands under safe conditions.

## 6. Common issues

- `MQTT Base` offline: confirm the Mosquitto service is active and the host/port in Settings match the broker.
- `MQTT Phone` inactive: confirm the Raspberry Pi IP address, the `blanky` prefix and that the phone is on the same network.
- Command rejected: confirm the safety sequence and active mode before controlling individual components.
- No state updates: subscribe to `blanky/state/#` and confirm the panel prefix matches Blanky's configured prefix.

For installations outside a controlled local network, enable Mosquitto authentication and protect network access before exposing the MQTT port.
