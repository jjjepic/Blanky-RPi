import json
import os
import re
import unicodedata
from difflib import SequenceMatcher
from typing import Tuple

from blanky.openai_activity import measure_request
from blanky.command_messages import rejection_message
from blanky.natural_intents import parse_group_question, parse_preference
from blanky.intent_diagnostics import record_interpretation

BASE_DIR = os.path.dirname(__file__)
JSON_PATH = os.path.join(BASE_DIR, "commands.json")

with open(JSON_PATH, "r", encoding="utf-8") as f:
    DATA = json.load(f)

VALID_COMMANDS = frozenset({
    "START", "STOP", "MODE_FAST", "MODE_IDEAL", "MODE_MANUAL", "MODE_UNSPEC",
    "MOTOR_1_ON", "MOTOR_1_OFF", "MOTOR_2_ON", "MOTOR_2_OFF", "MOTOR_3_ON", "MOTOR_3_OFF",
    "CYL_A_EXTEND", "CYL_A_RETRACT", "CYL_B_EXTEND", "CYL_B_RETRACT",
    "CYL_C_EXTEND", "CYL_C_RETRACT", "CYL_D_EXTEND", "CYL_D_RETRACT",
    "GREEN_ON", "GREEN_OFF", "RED_ON", "RED_OFF", "ROBOT_TO_METAL", "ROBOT_TO_NONMETAL",
})

VALID_QUERIES = frozenset({
    "QUERY_SYSTEM", "QUERY_MODE", "QUERY_COMPONENT", "QUERY_MQTT", "QUERY_OPCUA",
    "QUERY_OPENAI", "QUERY_CONNECTIONS", "QUERY_ERRORS", "QUERY_LAST_EVENT",
    "QUERY_OPTIONS", "QUERY_COMPONENT_GROUP", "QUERY_ACTIVE", "QUERY_SETTING", "QUERY_CLARIFY", "REPEAT",
})
VALID_COMPONENTS = frozenset({
    "motor_1", "motor_2", "motor_3", "cyl_a", "cyl_b", "cyl_c", "cyl_d",
    "light_green", "light_red", "lights", "robot",
})
VALID_GROUPS = frozenset({"motors", "cylinders", "lights", "robot", "all"})
VALID_SETTINGS = frozenset({
    "voice", "speech_speed", "volume", "language", "appearance", "color_profile",
    "audio_profile", "text_scale", "animations", "display_scale", "textbot_mode", "voices",
})
VALID_SETTING_VALUES = frozenset({
    "increase", "decrease", "next", "on", "off", "pt", "en", "slow", "normal", "fast",
    "dark", "light", "high_contrast", "colorblind", "monochrome", "custom",
    "universal", "protan", "deutan", "tritan", "simple", "balanced", "noisy",
    "auto", "compact_1280", "hd_1366", "large_1600", "full_hd", "online", "offline",
    "alloy", "nova", "shimmer", "sage", "coral", "fable",
} | {str(n) for n in range(201)})
VALID_FILTERS = frozenset({"", "on", "off", "extended", "retracted"})
MIN_CONFIDENCE = 0.55


def _item(kind: str, name: str, target: str = "", value: str = "", confidence: float = 1.0) -> dict:
    item = {"type": kind, "name": name, "target": target, "value": value,
            "confidence": confidence}
    if kind == "query" and name == "QUERY_COMPONENT":
        item["component"] = target
    return item


_ONLINE_INTENT_GUIDES = {
    "pt": """
Mapeia o significado do pedido, não apenas palavras exatas. O utilizador pode usar frases naturais,
formas coloquiais, tempos verbais diferentes e pequenas imperfeições de transcrição.

Comandos e intenções:
- START: iniciar, arrancar, começar ou pôr o sistema a trabalhar.
- STOP: parar, interromper, terminar ou desligar o sistema.
- MODE_FAST: escolher o modo rápido, acelerado ou de alta velocidade. "Ativa o modo rápido"
  é um comando do sistema; só muda a velocidade da fala quando a frase se refere à fala ou à voz,
  por exemplo "fala mais rápido", "fala mais depressa" ou "fala mais devagar".
- MODE_IDEAL: escolher o modo ideal, automático, normal ou otimizado.
- MODE_MANUAL: escolher operação ou controlo manual.
- MODE_UNSPEC: pedir para trocar, mudar, alterar, selecionar outro ou escolher o modo sem indicar
  qual. Inclui "trocar modo", "mudar de modo", "vamos mudar de modo" e transcrições aproximadas como
  "trocar molde" ou "mudar móvel" quando o contexto é a troca de modo.
  Só usa QUERY_MODE para perguntas sobre o modo atual, como "Qual é o modo ativo?".
- MOTOR_1_ON/OFF, MOTOR_2_ON/OFF, MOTOR_3_ON/OFF: ligar, ativar, parar ou desligar o motor
  indicado. O número do motor e a ação têm de estar claros.
- CYL_A/B_EXTEND/RETRACT: avançar ou recuar A/B. CYL_C/D_EXTEND: pedir avanço de C/D.
  Se o utilizador pedir explicitamente recuo de C/D, devolve CYL_C/D_RETRACT para que o
  Blanky explique a indisponibilidade, nunca como ação executada.
- GREEN_ON/OFF e RED_ON/OFF: acender/ligar ou apagar/desligar a luz verde ou vermelha.
- ROBOT_TO_METAL: "pede recolha no Tapete 2" ou "envia o robô para metal".
- ROBOT_TO_NONMETAL: "pede recolha no Tapete 3" ou "envia o robô para não metal".
  "Robô" e "recolha" são formas alternativas de pedir a mesma ação. Sem destino, não envies comando.

Pedidos de grupo claros devem ser expandidos para os comandos individuais, pela ordem indicada:
- "todos os motores" liga/desliga MOTOR_1, MOTOR_2 e MOTOR_3.
- "todos os cilindros" avança A/B/C/D; recuo em grupo aplica-se apenas a A/B.
- "todas as luzes" liga/desliga GREEN e RED.
- "tudo" ou "todos os componentes", exceto o robô, inclui os três motores, quatro cilindros e
  duas luzes. Para ligar, cilindros usam EXTEND; para desligar, só A/B usam RETRACT.
- Pedidos de subconjuntos como "motor 1 e 3" ou "cilindro B e D" devolvem uma ação por cada
  componente mencionado. Nunca incluas o robô num pedido de "tudo" sem destino explícito.

Preserva a ordem de várias ações. Não devolvas nada para pedidos ambíguos, conversa,
ou quando faltar o componente, destino ou direção necessários para uma ação segura.
""",
    "en": """
Map the user's meaning, not exact keywords. The user may use natural phrasing, colloquial wording,
different verb forms and minor transcription mistakes.

Commands and intents:
- START: start, begin, launch or put the system into operation.
- STOP: stop, halt, interrupt, finish or shut down the system.
- MODE_FAST: select fast, quick, accelerated or high-speed mode. "Activate fast mode" sets
  the system mode; only explicit speech requests such as "speak faster" change speech speed.
- MODE_IDEAL: select ideal, automatic, normal or optimized mode.
- MODE_MANUAL: select manual operation or manual control.
- MODE_UNSPEC: request to change, switch, alter, select another or choose a mode without stating
  which one. This includes "change mode", "let's change mode", "switch mode" and close transcription variants.
  Only use QUERY_MODE to ask about the current mode, such as "Which mode is active?".
- MOTOR_1_ON/OFF, MOTOR_2_ON/OFF, MOTOR_3_ON/OFF: turn on, enable, stop or turn off the named
  motor. The motor number and action must be clear.
- CYL_A/B_EXTEND/RETRACT: extend or retract A/B. CYL_C/D_EXTEND requests extension.
  If C/D retraction is explicitly requested, return CYL_C/D_RETRACT so Blanky can explain
  that it is unavailable, never as a completed action.
- GREEN_ON/OFF and RED_ON/OFF: turn on or turn off the green or red light.
- ROBOT_TO_METAL: "request pickup on Conveyor 2" or "send the robot to metal".
- ROBOT_TO_NONMETAL: "request pickup on Conveyor 3" or "send the robot to non-metal".
  "Robot" and "pickup" are aliases for the same request. Do not infer a missing destination.

Clear group requests must expand into individual commands in the stated order:
- "all motors" turns MOTOR_1, MOTOR_2 and MOTOR_3 on or off.
- "all cylinders" extends A/B/C/D; group retraction applies only to A/B.
- "all lights" turns GREEN and RED on or off.
- "everything" or "all components", except the robot, includes the three motors, four cylinders
  and two lights. Turning on cylinders uses EXTEND; turning them off uses RETRACT only for A/B.
- Subsets such as "motors 1 and 3" or "cylinders B and D" return one action for each named
  component. Never include the robot in an "everything" request without an explicit destination.

Preserve the order of multiple actions. Return nothing for ambiguous requests, conversation,
or when a safe action is missing its required component, destination or direction.
""",
}


def validate_items(items) -> list[dict]:
    """Validate every model field before it can reach commands or settings."""
    if not isinstance(items, list):
        return []
    validated = []
    for item in items:
        if not isinstance(item, dict):
            continue
        kind = item.get("type")
        name = str(item.get("name") or "").upper()
        target = str(item.get("target") or item.get("component") or "").lower()
        value = str(item.get("value") or "").lower()
        try:
            confidence = float(item.get("confidence", 1.0))
        except (TypeError, ValueError):
            continue
        if not MIN_CONFIDENCE <= confidence <= 1.0:
            continue
        if kind == "command" and name in VALID_COMMANDS:
            if not target and not value:
                validated.append(_item(kind, name, confidence=confidence))
        elif kind == "query" and name in VALID_QUERIES:
            if name == "QUERY_COMPONENT" and target in VALID_COMPONENTS and not value:
                validated.append(_item(kind, name, target, confidence=confidence))
            elif name == "QUERY_COMPONENT_GROUP" and target in VALID_GROUPS and value in VALID_FILTERS:
                validated.append(_item(kind, name, target, value, confidence))
            elif name in {"QUERY_SETTING", "QUERY_CLARIFY"} and target in VALID_SETTINGS and not value:
                validated.append(_item(kind, name, target, confidence=confidence))
            elif name not in {"QUERY_COMPONENT", "QUERY_COMPONENT_GROUP", "QUERY_SETTING", "QUERY_CLARIFY"} and not target and not value:
                validated.append(_item(kind, name, confidence=confidence))
        elif kind == "setting" and name == "SET_SETTING" and target in VALID_SETTINGS - {"voices"} and value in VALID_SETTING_VALUES:
            validated.append(_item(kind, name, target, value, confidence))
    return validated


def interpret_online_items(raw_text: str, lang: str) -> list[dict[str, str]]:
    """Map natural text to an ordered, validated list without executing it."""
    local = parse_offline_items(raw_text, lang)
    if any(item.get("name") == "BLOCKED_SETTING" for item in local):
        record_interpretation(raw_text, local, "online-blocked")
        return local

    # Keep exact operational aliases deterministic in both interpreter modes.
    explicit = [_explicit_command(normalize(clause), lang) for clause in _clauses(raw_text)]
    if local and len(local) == len(explicit) and all(item["name"] == name for item, name in zip(local, explicit)):
        record_interpretation(raw_text, local, "online-local")
        return local

    from openai import OpenAI

    language = "Portuguese" if lang == "pt" else "English"
    allowed = ", ".join(sorted(VALID_COMMANDS))
    queries = ", ".join(sorted(VALID_QUERIES))
    components = ", ".join(sorted(VALID_COMPONENTS))
    targets = sorted(VALID_COMPONENTS | VALID_GROUPS | VALID_SETTINGS | {""})
    names = sorted(VALID_COMMANDS | VALID_QUERIES | {"SET_SETTING"})
    values = sorted(VALID_SETTING_VALUES | VALID_FILTERS)
    guide = _ONLINE_INTENT_GUIDES.get(lang, _ONLINE_INTENT_GUIDES["en"])
    instructions = (
        "You are a strict industrial intent interpreter. Return only the schema. "
        "Extract commands and read-only questions in the user's order. A query must never be a command. "
        "Use target for a named component or setting; value for a group filter or setting value. "
        "Use empty strings for unused target/value. Confidence is a number from 0 to 1. "
        "Tolerate small spelling and transcription errors; choose the most likely meaning within this vocabulary. "
        "If uncertain, return no item rather than an unsafe command. Multiple questions produce multiple query items. "
        "Do not treat negative instructions as requests to execute an action. "
        "Do not execute anything or invent names. "
        f"The user language is {language}. Commands: {allowed}. Queries: {queries}. "
        f"Components: {components}. Settings: {', '.join(sorted(VALID_SETTINGS))}. "
        "SET_SETTING changes only accessible interface/audio preferences; never communications, MQTT, OPC UA or API keys. "
        "For speech speed use slow/normal/fast; for relative changes use increase/decrease; "
        "for another voice use next. A numeric volume or text size uses a decimal string. "
        "Appearance values are dark/light/high_contrast/colorblind/monochrome/custom; "
        "color profiles are universal/protan/deutan/tritan. "
        "QUERY_COMPONENT_GROUP targets motors/cylinders/lights/robot/all; filter on/off/extended/retracted in value. "
        "QUERY_ACTIVE asks what components are active; QUERY_SETTING asks the current value of a setting. "
        "Examples: 'o motor 1 está ligado?' -> QUERY_COMPONENT target motor_1; "
        "'liga o motor 1 e diz-me se o MQTT está ligado' -> MOTOR_1_ON then QUERY_MQTT; "
        "'diz-me o estado do OPC UA e da OpenAI' -> QUERY_OPCUA then QUERY_OPENAI. "
        "QUERY_SYSTEM covers start/stop/error and active mode; QUERY_MODE asks the active mode; "
        "QUERY_COMPONENT asks for a named motor, cylinder, light or robot; QUERY_MQTT, QUERY_OPCUA "
        "and QUERY_OPENAI ask each service; QUERY_CONNECTIONS summarizes all services; "
        "QUERY_ERRORS asks for an active error; QUERY_LAST_EVENT asks for the latest event; "
        "QUERY_OPTIONS asks what is currently allowed; REPEAT asks to repeat the previous answer. "
        "Settings and queries work even when the system is stopped.\n\n"
        f"{guide}"
    )
    client = OpenAI()
    request_text = re.sub(r"\bsk-[a-zA-Z0-9_-]{12,}\b", "[redacted]", raw_text)
    if key := os.getenv("OPENAI_API_KEY", "").strip():
        request_text = request_text.replace(key, "[redacted]")
    with measure_request("IA", request_text=request_text[:1000]) as log:
        response = client.chat.completions.create(
            model=os.getenv("BLANKY_TEXTBOT_MODEL", "gpt-4o-mini"),
            messages=[
                {"role": "system", "content": instructions},
                {"role": "user", "content": raw_text},
            ],
            response_format={"type": "json_schema", "json_schema": {
                "name": "blanky_intents", "strict": True,
                "schema": {"type": "object", "additionalProperties": False, "required": ["items"],
                           "properties": {"items": {"type": "array", "items": {
                               "type": "object", "additionalProperties": False,
                               "required": ["type", "name", "target", "value", "confidence"],
                               "properties": {
                                   "type": {"type": "string", "enum": ["command", "query", "setting"]},
                                   "name": {"type": "string", "enum": names},
                                   "target": {"type": "string", "enum": targets},
                                   "value": {"type": "string", "enum": values},
                                   "confidence": {"type": "number"},
                               }}}}}}},
            temperature=0,
        )
        content = response.choices[0].message.content or "{}"
        payload = json.loads(content)
        items = validate_items(payload.get("items"))
        log["interpretation"] = _intent_log_items(items)
        guarded = local and all(item["type"] == "query" for item in local) and any(item["type"] == "command" for item in items)
        if guarded:
            items = local
            log["used_interpretation"] = _intent_log_items(items)
    record_interpretation(raw_text, items, "online-question-guard" if guarded else "online")
    return items


def _intent_log_items(items: list[dict]) -> tuple:
    return tuple((item["type"], item["name"], item["target"], item["value"]) for item in items)


def interpret_online_commands(raw_text: str, lang: str) -> list[str]:
    """Compatibility wrapper for callers that only need action commands."""
    return [item["name"] for item in interpret_online_items(raw_text, lang) if item["type"] == "command"]


def normalize(text: str) -> str:
    text = (text or "").lower().strip()
    text = unicodedata.normalize("NFD", text)
    text = "".join(c for c in text if unicodedata.category(c) != "Mn")  # remove acentos
    text = re.sub(r"[^a-z0-9\s\-]", " ", text)  # mantém hífen para "nao-metal"
    text = re.sub(r"\s+", " ", text).strip()
    return text


def contains_any_substring(text: str, items: list[str]) -> bool:
    # Match robusto por fronteiras para reduzir falsos positivos por substring.
    padded = f" {text} "
    for it in items:
        token = (it or "").strip().lower()
        if not token:
            continue
        if " " in token or "-" in token:
            if f" {token} " in padded:
                return True
            continue
        if re.search(rf"\b{re.escape(token)}\b", text):
            return True
    return False


def motor_number(text: str):
    # aceita 1/2/3 e um/dois/tres e one/two/three
    m = re.search(r"\bmotor\b.*\b(1|2|3|um|dois|tres|one|two|three)\b", text)
    if not m:
        return None
    val = m.group(1)
    mapping = {"um": 1, "one": 1, "dois": 2, "two": 2, "tres": 3, "three": 3}
    if val.isdigit():
        return int(val)
    return mapping.get(val)


def cylinder_letter(text: str):
    m = re.search(r"\b(?:cilindro|cilindros|cylinder|cylinders|valvula|valve)\s+(a|b|be|bee|c|d)\b", text)
    return ("B" if m.group(1) in {"be", "bee"} else m.group(1).upper()) if m else None


def resolve_mode_command(text: str, data: dict) -> str:
    """Recognise an explicit mode request, including small STT spelling changes."""
    tokens = text.split()
    direct_mode_request = len(tokens) <= 3 or "modo" in text or "mode" in text
    if not direct_mode_request:
        return ""

    mode_sets = (
        ("MODE_FAST", data.get("mode_fast_ph", []) + data.get("mode_fast_words", [])),
        ("MODE_IDEAL", data.get("mode_ideal_ph", []) + data.get("mode_ideal_words", [])),
        ("MODE_MANUAL", data.get("mode_manual_ph", []) + data.get("mode_manual_words", [])),
    )
    for command, variants in mode_sets:
        if contains_any_substring(text, variants):
            return command

    # Restrict fuzzy matching to very short requests so ordinary speech is not a command.
    if not 1 <= len(tokens) <= 3:
        return ""
    for token in tokens:
        if len(token) < 5:
            continue
        for command, variants in mode_sets:
            for variant in variants:
                candidate = normalize(variant)
                if " " in candidate or len(candidate) < 5:
                    continue
                if SequenceMatcher(None, token, candidate).ratio() >= 0.84:
                    return command
    return ""


def resolve_change_mode_request(text: str, data: dict) -> bool:
    """Recognise short spoken variants of the safe mode-change request."""
    variants = data.get("change_mode_ph", []) + data.get("change_mode_words", [])
    if contains_any_substring(text, variants):
        return True

    tokens = text.split()
    if not 1 <= len(tokens) <= 3:
        return False
    candidates = list(tokens)
    if len(tokens) > 1:
        candidates.append("".join(tokens))
    for token in candidates:
        if len(token) < 5:
            continue
        for variant in variants:
            candidate = normalize(variant)
            if " " in candidate or len(candidate) < 5:
                continue
            if SequenceMatcher(None, token, candidate).ratio() >= 0.80:
                return True
    return False


def _pickup_command(text: str, lang: str) -> str:
    """Require an explicit, single pickup destination."""
    if lang == "pt":
        text = re.sub(r"^(?:(?:podes|pode|por favor) )+", "", text)
        pickup = r"(?:(?:pede|pedir|peco|solicita|solicitar|solicito|quero|queria|faz|fazer) (?:(?:a|uma) )?)?recolha "
        robot = r"(?:(?:envia|enviar|manda|mandar|move|mover) )?(?:o )?robo(?: (?:vai|ir|trabalha|trabalhar))? "
        conveyor = r"(?:no |do |em |de |para (?:o )?)?tapete (2|dois|3|tres)"
        material = r"(?:para |no |nas |com )?(?:(?:o|as) )?(?:pecas )?(nao[ -]?)?metal(?:ica?s?|ico?s?|is)?"
    else:
        text = re.sub(r"^(?:(?:can you|could you|please) )+", "", text)
        pickup = r"(?:(?:request|ask for) (?:(?:a|the) )?)?pick[ -]?up "
        robot = r"(?:(?:send|move|advance|run) )?(?:the )?robot(?: (?:go|work))? "
        conveyor = r"(?:(?:on|at|from|to) (?:the )?)?conveyor (2|two|3|three)"
        material = r"(?:(?:to|for|with) (?:the )?)?(non[ -]?)?metal(?:lic)?(?: pieces)?"
    text = re.sub(r" (?:por favor|please)$", "", text)
    belt = re.fullmatch(rf"(?:{pickup}|{robot}){conveyor}", text)
    if belt:
        return "ROBOT_TO_METAL" if belt[1] in {"2", "dois", "two"} else "ROBOT_TO_NONMETAL"
    destination = re.fullmatch(robot + material, text)
    if destination:
        return "ROBOT_TO_NONMETAL" if destination[1] else "ROBOT_TO_METAL"
    return ""


def _explicit_mode_change(text: str, lang: str) -> bool:
    if lang == "pt":
        pattern = (r"(?:(?:vamos|quero|podes|pode) )?(?:mud(?:a|ar|e)|troc(?:a|ar|e)|alter(?:a|ar|e)) "
                   r"(?:(?:de|o) )?modo")
    else:
        pattern = r"(?:(?:let s|can you|could you) )?(?:change|switch) (?:the )?mode"
    return bool(re.fullmatch(rf"(?:por favor |please )?{pattern}(?: por favor| please)?", text))


def _explicit_command(text: str, lang: str) -> str:
    if _explicit_mode_change(text, lang):
        return "MODE_UNSPEC"
    fast = (r"(?:(?:ativa|ativar|seleciona|selecionar|escolhe|escolher|liga|ligar|muda para|podes ativar) (?:o )?)?modo rapido"
            if lang == "pt" else r"(?:(?:activate|enable|select|choose|switch to|turn on|can you activate) (?:the )?)?fast mode")
    return "MODE_FAST" if re.fullmatch(fast, text) else _pickup_command(text, lang)


def _offline_query_items(raw_text: str, lang: str) -> list[dict[str, str]]:
    text = normalize(re.sub(r"\b(?:b[eê]|bee)\b", "b", raw_text, flags=re.IGNORECASE))
    if _explicit_mode_change(text, lang):
        return []
    d = DATA.get(lang, DATA["pt"])
    q = d["queries"]

    def query(name: str, component: str = "") -> dict[str, str]:
        return _item("query", name, component)

    preference = parse_preference(raw_text, lang)
    if preference and preference["type"] == "query":
        return [preference]
    group = parse_group_question(raw_text, lang)
    if group:
        return [group]

    for key, name in (("repeat", "REPEAT"), ("options", "QUERY_OPTIONS"),
                      ("last_event", "QUERY_LAST_EVENT"), ("errors", "QUERY_ERRORS")):
        if contains_any_substring(text, q[key]):
            return [query(name)]

    question_words = contains_any_substring(text, q["question"])
    action_words = (d["start"] + d["stop"] + d["activate"] + d["deactivate"]
                    + d.get("activate_ph", []) + d.get("deactivate_ph", []))
    polite_pickup = re.match(r"^(podes|pode|can you|could you)\b", text) and _pickup_command(text, lang)
    question = question_words or ("?" in raw_text and not polite_pickup and not contains_any_substring(text, action_words))
    if not question:
        return []

    components = []
    for number, words in ((1, "um|one"), (2, "dois|two"), (3, "tres|three")):
        match = re.search(rf"\bmotor(?:es|s)?\s+(?:{number}|{words})\b", text)
        if match:
            components.append((match.start(), f"motor_{number}"))
    for letter in "abcd":
        match = re.search(rf"\b(?:cilindro|cilindros|cylinder|cylinders|valvula|valve)\s+{letter}\b", text)
        if match:
            components.append((match.start(), f"cyl_{letter}"))
    if contains_any_substring(text, d["light_green"]):
        components.append((text.find("verde" if lang == "pt" else "green"), "light_green"))
    if contains_any_substring(text, d["light_red"]):
        components.append((text.find("vermelha" if lang == "pt" else "red"), "light_red"))
    if not any(component.startswith("light_") for _, component in components) and contains_any_substring(text, ["luzes", "lights"]):
        components.append((text.find("luzes" if lang == "pt" else "lights"), "lights"))
    robot = re.search(r"\b(?:robo|robot|recolha|pick[ -]?up)\b", text)
    if robot:
        components.append((robot.start(), "robot"))
    if components:
        return [query("QUERY_COMPONENT", component) for _, component in sorted(components)]

    service_items = []
    for term, name in (("mqtt", "QUERY_MQTT"), ("opc ua", "QUERY_OPCUA"),
                       ("opcua", "QUERY_OPCUA"), ("openai", "QUERY_OPENAI")):
        if contains_any_substring(text, [term]) and name not in [item["name"] for _, item in service_items]:
            service_items.append((text.index(term), query(name)))
    if service_items:
        return [item for _, item in sorted(service_items, key=lambda pair: pair[0])]
    if contains_any_substring(text, q["connections"]):
        return [query("QUERY_CONNECTIONS")]
    if contains_any_substring(text, q["mode"]):
        return [query("QUERY_MODE")]
    if re.search(r"\b(?:o que(?: e que)?|what)\b.*\b(?:ligado|ativo|on|active)\b", text):
        return [query("QUERY_ACTIVE")]
    if contains_any_substring(text, ["modo", "mode"]):
        return [query("QUERY_MODE")]
    if contains_any_substring(text, q["system"]) or contains_any_substring(text, ["sistema", "system"]):
        return [query("QUERY_SYSTEM")]
    return []


def _clauses(raw_text: str) -> list[str]:
    parts = re.split(
        r"[\n;]+|\s+(?:e\s+(?=(?:diz[ -]?me|liga|desliga|acende|apaga|avança|avanca|recua|inicia|para|como|qual|"
        r"ativa|seleciona|fala|pede|solicita|recolha|envia|manda|(?:vamos )?mudar? (?:de |o )?modo)\b)"
        r"|and\s+(?=(?:tell\s+me|turn|switch|start|stop|how|what|which|activate|select|speak|request|send|change mode)\b))",
        raw_text or "", flags=re.IGNORECASE,
    )
    return [part for part in parts if part.strip()]


def parse_offline_items(raw_text: str, lang: str) -> list[dict[str, str]]:
    """Parse ordered local clauses, giving explicit questions priority over actions."""
    items = []
    for clause in _clauses(raw_text):
        preference = parse_preference(clause, lang)
        if preference and preference["type"] == "setting":
            if preference["name"] == "BLOCKED_SETTING":
                items.append(preference)
                continue
            validated = validate_items([preference])
            if validated:
                items.extend(validated)
                continue
        questions = _offline_query_items(clause, lang)
        if questions:
            items.extend(questions)
        else:
            command, _ = parse_command(clause, lang)
            items.append(_item("command", command, confidence=0.0 if command == "UNKNOWN" else 1.0))
    record_interpretation(raw_text, items, "offline")
    return items


def parse_command(raw_text: str, lang: str) -> Tuple[str, str]:
    text = normalize(raw_text)
    if not text:
        return "NO_AUDIO", rejection_message("no_audio", lang)

    if (parse_preference(raw_text, lang) or {}).get("name") == "BLOCKED_SETTING":
        return "UNKNOWN", rejection_message("unknown", lang)

    if _offline_query_items(raw_text, lang):
        return "UNKNOWN", rejection_message("unknown", lang)

    d = DATA.get(lang, DATA["pt"])
    if (re.search(r"\b(?:modo|mode)\b", text)
            and re.match(r"^(?:nao|nunca|do not|don t|dont|never)\b", text)):
        return "UNKNOWN", rejection_message("unknown", lang)

    if _explicit_mode_change(text, lang):
        return "MODE_UNSPEC", "Qual modo? Rápido, ideal ou manual." if lang == "pt" else "Which mode? Fast, ideal or manual."

    # ============ START/STOP ============
    if contains_any_substring(text, d["start"]):
        return "START", "Iniciado." if lang == "pt" else "Started."
    stop_words = [word for word in d["stop"] if lang != "pt" or word != "para"]
    if (lang == "pt" and (text == "para" or text.startswith("para "))) or contains_any_substring(text, stop_words):
        return "STOP", "Parado." if lang == "pt" else "Stopped."

    # ============ MODOS ============
    # PT: pode vir "mudar modo", ou apenas conter "modo ..."
    # EN: idem com "mode"
    change_mode = resolve_change_mode_request(text, d) or ("modo" in text if lang == "pt" else "mode" in text)
    mode_command = resolve_mode_command(text, d)
    if mode_command:
        if mode_command == "MODE_FAST":
            return mode_command, "Modo rapido ativado." if lang == "pt" else "Fast mode enabled."
        if mode_command == "MODE_IDEAL":
            return mode_command, "Modo ideal ativado." if lang == "pt" else "Ideal mode enabled."
        return mode_command, "Modo manual ativado." if lang == "pt" else "Manual mode enabled."

    if change_mode:
        fast = d.get("mode_fast_ph", []) + d.get("mode_fast_words", [])
        ideal = d.get("mode_ideal_ph", []) + d.get("mode_ideal_words", [])
        manual = d.get("mode_manual_ph", []) + d.get("mode_manual_words", [])

        if contains_any_substring(text, fast):
            return "MODE_FAST", "Modo rápido ativado." if lang == "pt" else "Fast mode enabled."
        if contains_any_substring(text, ideal):
            return "MODE_IDEAL", "Modo ideal ativado." if lang == "pt" else "Ideal mode enabled."
        if contains_any_substring(text, manual):
            return "MODE_MANUAL", "Modo manual ativado." if lang == "pt" else "Manual mode enabled."

        # pediu modo mas não disse qual
        return "MODE_UNSPEC", "Qual modo? Rápido, ideal ou manual." if lang == "pt" else "Which mode? Fast, ideal or manual."

    # ============ LUZES (OFF antes de ON) ============
    # PT
    if lang == "pt":
        is_green = contains_any_substring(text, d["light_green"])
        is_red = contains_any_substring(text, d["light_red"])
        if is_green:
            if contains_any_substring(text, d["light_off"]):
                return "GREEN_OFF", "Luz verde apagada."
            if contains_any_substring(text, d["light_on"]):
                return "GREEN_ON", "Luz verde acesa."
        if is_red:
            if contains_any_substring(text, d["light_off"]):
                return "RED_OFF", "Luz vermelha apagada."
            if contains_any_substring(text, d["light_on"]):
                return "RED_ON", "Luz vermelha acesa."
    else:
        # EN (palavras + frases)
        is_green = contains_any_substring(text, d["light_green"])
        is_red = contains_any_substring(text, d["light_red"])
        light_on = d.get("light_on_ph", []) + d.get("light_on_words", [])
        light_off = d.get("light_off_ph", []) + d.get("light_off_words", [])

        if is_green:
            if contains_any_substring(text, light_off):
                return "GREEN_OFF", "Green light off."
            if contains_any_substring(text, light_on):
                return "GREEN_ON", "Green light on."
        if is_red:
            if contains_any_substring(text, light_off):
                return "RED_OFF", "Red light off."
            if contains_any_substring(text, light_on):
                return "RED_ON", "Red light on."

    pickup = _pickup_command(text, lang)
    if pickup:
        conveyor = 2 if pickup == "ROBOT_TO_METAL" else 3
        return pickup, f"Pedido de recolha no Tapete {conveyor}." if lang == "pt" else f"Pickup request on Conveyor {conveyor}."

    # ============ MOTOR 1/2/3 ============
    if contains_any_substring(text, d["motor_word"]):
        m = motor_number(text)
        if m in (1, 2, 3):
            # prioridade OFF antes de ON
            if contains_any_substring(text, d.get("deactivate_ph", [])) or contains_any_substring(text, d["deactivate"]):
                return f"MOTOR_{m}_OFF", (f"Motor {m} desativado." if lang == "pt" else f"Motor {m} deactivated.")
            if contains_any_substring(text, d.get("activate_ph", [])) or contains_any_substring(text, d["activate"]):
                return f"MOTOR_{m}_ON", (f"Motor {m} ativado." if lang == "pt" else f"Motor {m} activated.")

    # ============ CILINDRO/VALVULA A-D ============
    if contains_any_substring(text, d["cylinder_word"]):
        letter = cylinder_letter(text)
        if letter in ("A", "B", "C", "D"):
            # retract/off prioridade
            if (
                contains_any_substring(text, d.get("deactivate_ph", []))
                or contains_any_substring(text, d["deactivate"])
                or contains_any_substring(text, d["cylinder_retract"])
            ):
                return f"CYL_{letter}_RETRACT", (
                    f"Cilindro {letter} a recuar." if lang == "pt" else f"Cylinder {letter} retracting."
                )
            if contains_any_substring(text, d.get("activate_ph", [])) or contains_any_substring(text, d["activate"]):
                return f"CYL_{letter}_EXTEND", (
                    f"Cilindro {letter} a avançar." if lang == "pt" else f"Cylinder {letter} extending."
                )

    return "UNKNOWN", rejection_message("unknown", lang)
