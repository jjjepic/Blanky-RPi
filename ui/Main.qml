import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Window
import "Translations.js" as I18n
import "ColorVisionProfiles.js" as ColorVisionProfiles

ApplicationWindow {
    id: root
    visible: true
    width: 1540
    height: 860
    minimumWidth: 800
    minimumHeight: 480
    visibility: Window.Maximized
    title: "Blanky"

    ThemePalette {
        id: theme
        mode: blanky.appearanceMode
        colorVisionProfile: blanky.colorVisionProfile
        readabilityScale: blanky.appearanceTextScale
        customHue: blanky.customHue
        customBrightness: blanky.customBrightness
        customContrast: blanky.customContrast
    }
    readonly property bool dark: theme.dark
    readonly property color bgColor: theme.background
    readonly property color panelColor: theme.surface
    readonly property color panelAltColor: theme.surfaceSecondary
    readonly property color borderColor: theme.border
    readonly property color textColor: theme.textPrimary
    readonly property color mutedText: theme.textSecondary
    readonly property color accentColor: theme.accent
    readonly property color successColor: theme.success
    readonly property color warningColor: theme.warning
    readonly property color errorColor: theme.error
    readonly property color inactiveColor: theme.inactive
    readonly property color phoneCardColor: blanky.appearanceMode === "monochrome" ? root.textColor
        : blanky.appearanceMode === "high_contrast" ? root.warningColor
        : blanky.appearanceMode === "colorblind" || blanky.appearanceMode === "custom" ? root.warningColor
        : blanky.appearanceMode === "light" ? "#a84632" : "#ff8a65"
    readonly property color operationCardColor: blanky.appearanceMode === "monochrome" ? root.textColor : "#cf8cff"
    readonly property real textScale: theme.textScale
    readonly property real controlScale: theme.controlScale
    readonly property real spacingScale: theme.spacingScale
    readonly property real referenceWidth: 1540
    readonly property real referenceHeight: 850
    readonly property real readabilityLayoutFactor: 1.0 + (textScale - 1.0) * 0.55
    readonly property real automaticInterfaceScale: Math.min(
        1.0,
        width / (referenceWidth * readabilityLayoutFactor),
        height / (referenceHeight * readabilityLayoutFactor)
    )
    readonly property real selectedInterfaceScaleLimit: {
        if (blanky.displayScaleProfile === "compact_1280")
            return 0.80
        if (blanky.displayScaleProfile === "hd_1366")
            return 0.86
        if (blanky.displayScaleProfile === "large_1600")
            return 0.94
        return 1.0
    }
    readonly property real interfaceScale: Math.max(
        0.45,
        Math.min(automaticInterfaceScale, selectedInterfaceScaleLimit)
    )
    readonly property real logicalWidth: width / interfaceScale
    readonly property real logicalHeight: height / interfaceScale
    property var ttsVoiceModel: blanky.ttsVoiceOptions ? blanky.ttsVoiceOptions.split("|") : []
    property var stateMap: ({})
    property var commStateMap: ({})
    readonly property string eventViewMode: blanky.eventViewMode
    readonly property var eventViewModes: ["simple", "compact", "technical"]
    readonly property var eventViewNames: [t("eventViewSimple"), t("eventViewCompact"), t("eventViewTechnical")]
    readonly property bool tabularEvents: eventViewMode !== "simple"
    property bool popupBackdropVisible: false
    property bool systemTransitionActive: false
    property string systemTransitionAction: ""
    property int systemTransitionProgress: 0
    property double systemTransitionStartedAt: 0
    property string textBotMode: blanky.textBotMode
    property bool homeMenuVisible: true
    property string activeView: "general"
    property bool viewTransitionActive: false
    property bool transitionToMenu: false
    property var audioManualOverrides: ({})
    readonly property int rightPanelWidth: activeView === "operation"
        ? Math.min(760, Math.round(logicalWidth * 0.49))
        : 660
    readonly property int homeGeneralCardHeight: Math.round(134 * controlScale + (textScale - 1.0) * 44)
    readonly property int homeSecondaryCardHeight: Math.round(112 * controlScale + (textScale - 1.0) * 44)
    readonly property int homeViewPanelHeight: Math.round(
        48 * spacingScale
        + 51 * textScale
        + homeGeneralCardHeight
        + 2 * homeSecondaryCardHeight
        + 50 * spacingScale
    )

    function formatPercent(value) {
        return Math.round(Number(value) * 100) + "%"
    }

    function formatFixed(value, digits) {
        return Number(value).toFixed(digits)
    }

    function hoverForeground(accent) {
        var luminance = 0.2126 * accent.r + 0.7152 * accent.g + 0.0722 * accent.b
        return luminance > 0.62 ? "#101010" : "#ffffff"
    }

    function t(key, values) {
        return I18n.text(blanky.language, key, values)
    }

    function appearanceIcon() {
        if (blanky.appearanceMode === "light")
            return "\u2600"
        if (blanky.appearanceMode === "high_contrast")
            return "\u25D0"
        if (blanky.appearanceMode === "colorblind")
            return "\u25C9"
        if (blanky.appearanceMode === "monochrome")
            return "\u25FB"
        if (blanky.appearanceMode === "custom")
            return "\u2699"
        return "\u263E"
    }

    function logoSource() {
        if (blanky.appearanceMode === "light")
            return "../assets/blanky_logo_light.png"
        if (blanky.appearanceMode === "high_contrast")
            return "../assets/blanky_logo_high_contrast.png"
        if (blanky.appearanceMode === "colorblind")
            return "../assets/blanky_logo_colorblind.png"
        if (blanky.appearanceMode === "monochrome")
            return "../assets/blanky_logo_monochrome.png"
        // Custom keeps the dark logo as a neutral base while the interface palette is personalised.
        return "../assets/blanky_logo_dark.png"
    }

    function appearanceOptions() {
        var monochrome = blanky.appearanceMode === "monochrome"
        return [
            { id: "dark", icon: "☾", tone: monochrome ? root.inactiveColor : "#91a1b5", title: t("darkAppearance"), description: blanky.language === "pt" ? "Interface escura atual." : "Current dark interface." },
            { id: "light", icon: "☀", tone: monochrome ? root.warningColor : "#f8c25d", title: t("lightAppearance"), description: blanky.language === "pt" ? "Interface clara e equilibrada." : "Balanced light interface." },
            { id: "high_contrast", icon: "◐", tone: monochrome ? root.textColor : "#00e5ff", title: t("highContrast"), description: blanky.language === "pt" ? "Máxima legibilidade e contornos fortes." : "Maximum legibility and strong borders." },
            { id: "colorblind", icon: "◉", tone: theme.accent, title: t("colorblindUniversal"), description: t("colorVisionProfileSelected", { profile: colorVisionProfileName(blanky.colorVisionProfile) }) },
            { id: "monochrome", icon: "◻", tone: root.textColor, title: t("monochrome"), description: blanky.language === "pt" ? "Estados compreensíveis sem depender da cor." : "States that do not depend on colour." },
            { id: "custom", icon: "⚙", tone: monochrome ? root.textColor : "#cf8cff", title: t("customAppearance"), description: t("customAppearanceDescription") }
        ]
    }

    function displayProfileOptions() {
        return [
            { id: "auto", title: t("displayProfileAuto") },
            { id: "compact_1280", title: t("displayProfileCompact") },
            { id: "hd_1366", title: t("displayProfileHd") },
            { id: "large_1600", title: t("displayProfileLarge") },
            { id: "full_hd", title: t("displayProfileFullHd") }
        ]
    }

    function colorVisionProfileName(profile) {
        if (profile === "protan")
            return t("colorVisionProtan")
        if (profile === "deutan")
            return t("colorVisionDeutan")
        if (profile === "tritan")
            return t("colorVisionTritan")
        return t("colorVisionUniversal")
    }

    function colorVisionProfiles() {
        var monochrome = blanky.appearanceMode === "monochrome"
        return [
            { id: "universal", icon: "◉", tone: monochrome ? root.textColor : ColorVisionProfiles.profile("universal").information, title: t("colorVisionUniversal"), description: t("colorVisionUniversalDescription"), recommended: true },
            { id: "protan", icon: "P", tone: monochrome ? root.inactiveColor : ColorVisionProfiles.profile("protan").information, title: t("colorVisionProtan"), description: t("colorVisionProtanDescription"), recommended: false },
            { id: "deutan", icon: "D", tone: monochrome ? root.warningColor : ColorVisionProfiles.profile("deutan").information, title: t("colorVisionDeutan"), description: t("colorVisionDeutanDescription"), recommended: false },
            { id: "tritan", icon: "T", tone: monochrome ? root.successColor : ColorVisionProfiles.profile("tritan").information, title: t("colorVisionTritan"), description: t("colorVisionTritanDescription"), recommended: false }
        ]
    }

    function audioSettingIsEditable(key) {
        return blanky.audioSettingsMode === "manual" || audioManualOverrides[key] === true
    }

    function unlockAudioSetting(key) {
        var overrides = ({})
        for (var existingKey in audioManualOverrides)
            overrides[existingKey] = audioManualOverrides[existingKey]
        overrides[key] = true
        audioManualOverrides = overrides
    }

    function selectAudioProfile(profile) {
        audioManualOverrides = ({})
        blanky.setAudioInputPreset(profile)
    }

    function selectAudioMode(mode) {
        audioManualOverrides = ({})
        blanky.setAudioSettingsMode(mode)
    }

    function toggleVolumePopover() {
        if (volumePopover.opened)
            volumePopover.close()
        else
            volumePopover.open()
    }

    function openView(view) {
        if (viewTransitionActive)
            return
        root.activeView = view
        root.transitionToMenu = false
        root.viewTransitionActive = true
        viewTransitionTimer.start()
    }

    function returnToHomeMenu() {
        if (viewTransitionActive)
            return
        root.transitionToMenu = true
        root.viewTransitionActive = true
        viewTransitionTimer.start()
    }

    function activeViewLabel() {
        if (activeView === "voice")
            return blanky.language === "pt" ? "controlo por voz" : "voice control"
        if (activeView === "text")
            return "Text-Bot"
        if (activeView === "operation")
            return blanky.language === "pt" ? "painel de operação" : "operation panel"
        if (activeView === "phone")
            return blanky.language === "pt" ? "telemóvel" : "phone"
        return blanky.language === "pt" ? "modo geral" : "general mode"
    }

    function viewTransitionText() {
        if (transitionToMenu)
            return blanky.language === "pt" ? "A regressar ao Menu Inicial..." : "Returning to Main Menu..."
        if (blanky.language === "en") {
            if (activeView === "voice") return "Preparing voice control..."
            if (activeView === "text") return "Opening Text-Bot..."
            if (activeView === "operation") return "Preparing operation panel..."
            if (activeView === "phone") return "Opening phone control..."
            return "Opening general view..."
        }
        if (activeView === "voice") return "A preparar controlo por voz..."
        if (activeView === "text") return "A abrir Text-Bot..."
        if (activeView === "operation") return "A preparar painel de operação..."
        if (activeView === "phone") return "A abrir controlo por telemóvel..."
        return "A abrir vista geral..."
    }

    function beginSystemTransition(action) {
        if (systemTransitionActive)
            return

        volumePopover.close()
        ttsSpeedPopover.close()
        systemTransitionAction = action
        systemTransitionProgress = 0
        systemTransitionStartedAt = Date.now()
        systemTransitionActive = true
        systemTransitionTimer.start()
    }

    function finishSystemTransition() {
        systemTransitionProgress = 100
        systemTransitionTimer.stop()
        if (systemTransitionAction === "shutdown") {
            blanky.shutdownApplication()
            return
        }

        blanky.resetSystem()
        systemTransitionActive = false
        systemTransitionAction = ""
    }

    function ttsSpeedLabel() {
        if (blanky.ttsSpeed < 0.9)
            return t("slow")
        if (blanky.ttsSpeed > 1.1)
            return t("fast")
        return t("normal")
    }

    function ttsSpeedGlyph() {
        if (blanky.ttsSpeed < 0.9)
            return blanky.appearanceMode === "monochrome" ? "◁" : "\uD83D\uDC22"
        if (blanky.ttsSpeed > 1.1)
            return "\u26A1"
        return "\u25B6"
    }

    function voiceLabel() {
        return voiceName(blanky.ttsVoice)
    }

    function voiceName(voice) {
        voice = voice || ""
        if (!voice)
            return ""
        return voice.charAt(0).toUpperCase() + voice.slice(1).toLowerCase()
    }

    function voiceIcon(voice) {
        var key = String(voice || "").toLowerCase()
        if (key === "alloy") return "⚙"
        if (key === "nova") return "★"
        if (key === "shimmer") return "✦"
        if (key === "sage") return "❧"
        if (key === "coral") return "❀"
        if (key === "fable") return "▤"
        if (key === "ash") return "◈"
        if (key === "echo") return "◎"
        if (key === "onyx") return "◆"
        return "●"
    }

    function voiceTone(voice) {
        var key = String(voice || "").toLowerCase()
        if (key === "nova") return root.warningColor
        if (key === "shimmer") return Qt.lighter(root.accentColor, 1.22)
        if (key === "sage") return root.successColor
        if (key === "coral") return root.errorColor
        if (key === "fable") return Qt.lighter(root.warningColor, 1.16)
        if (key === "ash") return root.inactiveColor
        if (key === "echo") return Qt.darker(root.accentColor, 1.22)
        if (key === "onyx") return root.textColor
        return root.accentColor
    }

    function commandHelpGroups() {
        var pt = blanky.language === "pt"
        return [
            { title: pt ? "Sistema" : "System", commands: [
                { icon: "\u25B6", color: root.successColor, title: pt ? "Iniciar sistema" : "Start system", code: "START", input: pt ? "iniciar" : "start", description: pt ? "Inicia o funcionamento do sistema." : "Starts system operation.", examples: pt ? "iniciar · arrancar · come\u00e7ar" : "start · begin · launch" },
                { icon: "\u23F9", color: root.errorColor, title: pt ? "Parar sistema" : "Stop system", code: "STOP", input: pt ? "parar" : "stop", description: pt ? "Para o sistema e rep\u00f5e os componentes." : "Stops the system and resets components.", examples: pt ? "parar · pausar · terminar" : "stop · halt · pause" }
            ]},
            { title: pt ? "Modos" : "Modes", commands: [
                { icon: blanky.appearanceMode === "monochrome" ? "▶" : "\u26A1", color: root.warningColor, title: pt ? "Modo r\u00e1pido" : "Fast mode", code: "MODE_FAST", input: pt ? "modo r\u00e1pido" : "fast mode", description: pt ? "Seleciona a opera\u00e7\u00e3o r\u00e1pida." : "Selects fast operation.", examples: pt ? "modo r\u00e1pido · alta velocidade · acelerado" : "fast mode · quick mode · high speed" },
                { icon: blanky.appearanceMode === "monochrome" ? "◎" : "\uD83C\uDFAF", color: root.accentColor, title: pt ? "Modo ideal" : "Ideal mode", code: "MODE_IDEAL", input: pt ? "modo ideal" : "ideal mode", description: pt ? "Seleciona a opera\u00e7\u00e3o ideal." : "Selects ideal operation.", examples: pt ? "modo ideal · modo auto · modo normal" : "ideal mode · auto mode · normal mode" },
                { icon: blanky.appearanceMode === "monochrome" ? "☷" : "\uD83D\uDD79", color: root.successColor, title: pt ? "Modo manual" : "Manual mode", code: "MODE_MANUAL", input: pt ? "modo manual" : "manual mode", description: pt ? "Ativa os controlos manuais." : "Enables manual controls.", examples: pt ? "modo manual · opera\u00e7\u00e3o manual · manual" : "manual mode · operator mode · manual" },
                { icon: "\u21C4", color: root.mutedText, title: pt ? "Mudar de modo" : "Change mode", code: "MODE_UNSPEC", input: pt ? "trocar modo" : "change mode", description: pt ? "Permite escolher outro modo." : "Allows selecting another mode.", examples: pt ? "trocar modo · mudar modo · alterar modo" : "change mode · switch mode · set mode" }
            ]},
            { title: pt ? "Motores" : "Motors", commands: [
                { icon: "\u2699", color: root.accentColor, title: pt ? "Controlar motores" : "Control motors", code: "MOTOR_n_ON / MOTOR_n_OFF", input: pt ? "ligar motor 1" : "turn on motor 1", description: pt ? "Liga ou desliga o motor indicado." : "Turns the selected motor on or off.", examples: pt ? "ligar motor 1 · desligar motor 2 · ativar motor 3" : "turn on motor 1 · disable motor 2 · start motor 3" }
            ]},
            { title: pt ? "Cilindros" : "Cylinders", commands: [
                { icon: "\u25B0", color: root.accentColor, title: pt ? "Controlar cilindros" : "Control cylinders", code: "CYL_X_EXTEND / CYL_X_RETRACT", input: pt ? "ligar cilindro A" : "turn on cylinder A", description: pt ? "A/B avançam e recolhem; C/D só aceitam avanço. O recuo de C/D não é confirmado." : "A/B extend and retract; C/D only accept extension. C/D retraction is unconfirmed.", examples: pt ? "avançar cilindro A · recolher cilindro B · avançar cilindro C" : "extend cylinder A · retract cylinder B · extend cylinder C" }
            ]},
            { title: pt ? "Luzes" : "Lights", commands: [
                { icon: "\u25CF", color: root.successColor, title: pt ? "Luz verde" : "Green light", code: "GREEN_ON / GREEN_OFF", input: pt ? "ligar luz verde" : "turn on green light", description: pt ? "Liga ou desliga a luz verde." : "Turns the green light on or off.", examples: pt ? "ligar luz verde · apagar verde · ativar verde" : "turn on green light · switch green off · enable green" },
                { icon: "\u25CF", color: root.errorColor, title: pt ? "Luz vermelha" : "Red light", code: "RED_ON / RED_OFF", input: pt ? "ligar luz vermelha" : "turn on red light", description: pt ? "Liga ou desliga a luz vermelha." : "Turns the red light on or off.", examples: pt ? "ligar luz vermelha · apagar vermelha · desativar vermelho" : "turn on red light · switch red off · disable red" }
            ]},
            { title: pt ? "Rob\u00f4" : "Robot", commands: [
                { icon: blanky.appearanceMode === "monochrome" ? "▣" : "\uD83E\uDD16", color: root.successColor, title: pt ? "Robô / recolha" : "Robot / pickup", code: "ROBOT_TO_METAL / ROBOT_TO_NONMETAL", input: pt ? "pede recolha no Tapete 2" : "request pickup on Conveyor 2", description: pt ? "Pede recolha manual no Tapete 2 ou 3; não há robô físico." : "Requests manual pickup on Conveyor 2 or 3; no physical robot operates.", examples: pt ? "recolha no Tapete 3 · envia o robô para metal" : "pickup on Conveyor 3 · send the robot to metal" }
            ]}
        ]
    }

    function sendTextBot() {
        var raw = eventsTextBotEditor.text.trim()
        if (!raw)
            return
        blanky.submitTextCommands(raw, textBotMode)
        eventsTextBotEditor.text = ""
        eventsTextBotEditor.forceActiveFocus()
    }

    function prepareTextBot(commandText) {
        eventsTextBotEditor.text = commandText
        eventsTextBotEditor.cursorPosition = commandText.length
        commandsPanel.close()
        eventsTextBotEditor.forceActiveFocus()
    }

    function chooseExportDestination(kind, format) {
        exportFileDialog.exportKind = kind
        exportFileDialog.exportFormat = format
        exportFileDialog.exportEventView = root.eventViewMode
        var now = new Date()
        var stamp = now.getFullYear().toString()
            + ("0" + (now.getMonth() + 1)).slice(-2)
            + ("0" + now.getDate()).slice(-2)
            + "_" + ("0" + now.getHours()).slice(-2)
            + ("0" + now.getMinutes()).slice(-2)
            + ("0" + now.getSeconds()).slice(-2)
        var prefix = kind === "events" ? "blanky_eventos_" : "blanky_comunicacoes_" + kind + "_"
        exportFileDialog.currentFile = blanky.defaultExportFolder.toString() + "/" + prefix + stamp + "." + format
        exportFileDialog.open()
    }

    function openCommunicationLogs(channel) {
        communicationLogsPanel.openChannel(channel)
    }

    function cycleEventView() {
        var next = (eventViewModes.indexOf(eventViewMode) + 1) % eventViewModes.length
        blanky.setEventViewMode(eventViewModes[next])
    }

    function parseStateCompact(raw) {
        var out = {}
        var parts = String(raw || "").split("|")
        for (var i = 0; i < parts.length; i++) {
            var pair = parts[i].split("=")
            if (pair.length === 2)
                out[pair[0]] = Number(pair[1])
        }
        return out
    }

    function parseCommCompact(raw) {
        var out = {}
        var parts = String(raw || "").split("|")
        for (var i = 0; i < parts.length; i++) {
            var pair = parts[i].split("=")
            if (pair.length === 2)
                out[pair[0]] = pair[1]
        }
        return out
    }

    function voiceMood(voice) {
        return I18n.voiceMood(blanky.language, voice)
    }

    function voiceDescription(voice) {
        return I18n.voiceDescription(blanky.language, voice)
    }

    function restoreEventsScroll() {
        if (!eventsScroll.visible || eventsScroll.height <= 0 || eventsScroll.width <= 0)
            return
        const bottom = Math.max(0, eventsScroll.contentHeight - eventsScroll.height)
        eventsScroll.contentY = eventsScroll.followTail ? bottom : Math.max(0, Math.min(eventsScroll.contentY, bottom))
        eventsScroll.contentX = Math.max(0, Math.min(eventsScroll.contentX, eventsScroll.contentWidth - eventsScroll.width))
    }

    onEventViewModeChanged: {
        if (!eventsScroll)
            return
        eventsScroll.followTail = true
        eventsScroll.contentX = 0
        eventsAutoscrollTimer.restart()
    }

    Connections {
        target: blanky
        function onStateCompactChanged() {
            root.stateMap = root.parseStateCompact(blanky.stateCompact)
        }
        function onCommStatusCompactChanged() {
            root.commStateMap = root.parseCommCompact(blanky.commStatusCompact)
        }
        function onTtsVoiceOptionsChanged() {
            root.ttsVoiceModel = blanky.ttsVoiceOptions ? blanky.ttsVoiceOptions.split("|") : []
        }
        function onMonitorEventsTextChanged() {
            eventsAutoscrollTimer.restart()
        }
        function onTextOnlineFallbackRequested() {
            blanky.setTextBotMode("offline")
        }
    }

    Timer {
        id: eventsAutoscrollTimer
        interval: 1
        repeat: false
        onTriggered: root.restoreEventsScroll()
    }

    Timer {
        id: systemTransitionTimer
        interval: 30
        repeat: true
        onTriggered: {
            var elapsed = Date.now() - root.systemTransitionStartedAt
            root.systemTransitionProgress = Math.min(100, Math.round((elapsed / 3000) * 100))
            if (root.systemTransitionProgress >= 100)
                root.finishSystemTransition()
        }
    }

    Timer {
        id: viewTransitionTimer
        interval: 520
        repeat: false
        onTriggered: {
            root.homeMenuVisible = root.transitionToMenu
            root.viewTransitionActive = false
        }
    }

    Timer {
        id: homeMenuRelayoutTimer
        interval: 0
        repeat: false
        onTriggered: {
            homeMenuFlickable.contentY = 0
        }
    }

    Connections {
        target: blanky
        function onAppearanceTextScaleChanged() {
            homeMenuRelayoutTimer.restart()
            if (root.popupBackdropVisible)
                modalBackdrop.scheduleSnapshot(false)
        }
        function onDisplayScaleProfileChanged() {
            homeMenuRelayoutTimer.restart()
            if (root.popupBackdropVisible)
                modalBackdrop.scheduleSnapshot(false)
        }
    }

    Component.onCompleted: {
        root.stateMap = root.parseStateCompact(blanky.stateCompact)
        root.commStateMap = root.parseCommCompact(blanky.commStatusCompact)
    }

    color: bgColor

    Item {
        id: dashboardLayer
        width: root.logicalWidth
        height: root.logicalHeight
        scale: root.interfaceScale
        transformOrigin: Item.TopLeft
        visible: !root.homeMenuVisible

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
            GradientStop { position: 0.0; color: theme.backgroundTop }
            GradientStop { position: 1.0; color: root.bgColor }
        }
    }

    ColumnLayout {
        id: mainColumn
        anchors.fill: parent
        anchors.margins: 18
        spacing: Math.round(12 * root.spacingScale)

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 50

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                MenuActionButton {
                    iconText: root.appearanceIcon()
                    iconKind: blanky.appearanceMode === "colorblind" ? "ring" : ""
                    width: 50
                    height: 44
                    textPixelSize: 22
                    accentColor: root.accentColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipAppearance")
                    onClicked: appearancePanel.open()
                }

                MenuActionButton {
                    text: blanky.appearanceMode === "monochrome" ? "PT" : "\uD83C\uDDF5\uD83C\uDDF9"
                    width: 54
                    height: 44
                    textPixelSize: 20
                    accentColor: blanky.language === "pt" ? root.successColor : root.inactiveColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: blanky.language === "pt" ? "Portugu\u00eas" : "Portuguese"
                    onClicked: blanky.setLanguage("pt")
                }

                MenuActionButton {
                    text: blanky.appearanceMode === "monochrome" ? "EN" : "\uD83C\uDDEC\uD83C\uDDE7"
                    width: 54
                    height: 44
                    textPixelSize: 20
                    accentColor: blanky.language === "en" ? root.successColor : root.inactiveColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: blanky.language === "pt" ? "Ingl\u00eas" : "English"
                    onClicked: blanky.setLanguage("en")
                }

                MenuActionButton {
                    text: "?"
                    width: 54
                    height: 44
                    textPixelSize: 22
                    accentColor: root.accentColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: blanky.language === "pt" ? "Ajuda / Tutorial" : "Help / Tutorial"
                    onClicked: {
                        helpPanel.showHome()
                        helpPanel.open()
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: 230
                height: 52
                color: root.panelColor
                border.color: blanky.controlMode === "test" ? root.warningColor : root.borderColor
                border.width: 1
                radius: 10

                Column {
                    anchors.centerIn: parent
                    spacing: 1
                    Label { text: blanky.dateTimeText; color: root.textColor; font.pixelSize: 13; font.bold: true; anchors.horizontalCenter: parent.horizontalCenter }
                    Label {
                        text: blanky.controlMode === "test"
                            ? (blanky.language === "pt" ? "TESTE LOCAL · SEM CONFIRMAÇÃO" : "LOCAL TEST · UNCONFIRMED")
                            : (blanky.language === "pt" ? "SINCRONIZADO COM PLC" : "SYNCHRONIZED WITH PLC")
                        color: blanky.controlMode === "test" ? root.warningColor : root.mutedText
                        font.pixelSize: 10
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: communicationsSettingsPanel.open() }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                MenuActionButton {
                    iconKind: "volume"
                    iconMuted: !blanky.soundEnabled || blanky.soundVolume <= 0.01
                    width: 50
                    height: 44
                    textPixelSize: 22
                    accentColor: blanky.soundEnabled ? root.accentColor : root.inactiveColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipVolume")
                    onClicked: root.toggleVolumePopover()
                }

                MenuActionButton {
                    iconText: "\u2699"
                    width: 50
                    height: 44
                    textPixelSize: 21
                    accentColor: root.accentColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipSettings")
                    onClicked: settingsPanel.open()
                }

                MenuActionButton {
                    iconText: "\u21BB"
                    width: 50
                    height: 44
                    textPixelSize: 22
                    accentColor: root.warningColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipReset")
                    onClicked: root.beginSystemTransition("reset")
                }

                MenuActionButton {
                    iconKind: "home"
                    width: 50
                    height: 44
                    textPixelSize: 21
                    accentColor: root.accentColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: blanky.language === "pt" ? "Voltar ao Menu Inicial" : "Return to Main Menu"
                    onClicked: root.returnToHomeMenu()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Item { Layout.fillWidth: true }

            Image {
                source: root.logoSource()
                Layout.preferredWidth: 58
                Layout.preferredHeight: 58
                fillMode: Image.PreserveAspectFit
                smooth: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.returnToHomeMenu()
                }
            }

            Label {
                text: "Blanky"
                color: root.accentColor
                font.pixelSize: 36
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
            }

            Item { Layout.fillWidth: true }
        }

        Rectangle {
            id: statusPanel
            objectName: "recognitionStatusPanel"
            Layout.fillWidth: true
            Layout.rightMargin: root.rightPanelWidth + 12
            // Text, phone and operation views reserve enough vertical space for Communications.
            Layout.preferredHeight: (root.activeView === "text" || root.activeView === "phone" || root.activeView === "operation") ? 270 : 174
            color: root.panelColor
            border.color: root.borderColor
            border.width: 2
            radius: 16

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: Math.round(10 * root.spacingScale)

                Label {
                    text: blanky.statusText
                    color: root.accentColor
                    font.pixelSize: 22
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                    Layout.leftMargin: recognitionAudioLogs.visible ? 44 : 0
                    Layout.rightMargin: Layout.leftMargin
                    elide: Text.ElideRight
                }

                Label {
                    text: t("response")
                    color: root.mutedText
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1
                    radius: 12

                    Label {
                        anchors.centerIn: parent
                        width: parent.width - 24
                        text: blanky.recognizedText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        color: root.textColor
                        font.pixelSize: 18
                        font.bold: true
                    }
                }
            }

            MenuActionButton {
                id: recognitionAudioLogs
                objectName: "recognitionAudioLogs"
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 12
                width: 40
                height: 40
                visible: root.activeView === "general" || root.activeView === "voice"
                iconText: "\u2261"
                textPixelSize: 19
                accentColor: activeFocus ? root.accentColor : root.borderColor
                textColor: root.mutedText
                panelColor: root.panelAltColor
                toolTip: t("audioLogs")
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: toolTip
                Accessible.onPressAction: clicked()
                Keys.onSpacePressed: clicked()
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                onClicked: root.openCommunicationLogs("microphone")
            }
        }

        Rectangle {
            id: primaryControlsPanel
            Layout.fillWidth: true
            Layout.rightMargin: root.rightPanelWidth + 12
            visible: root.activeView === "general" || root.activeView === "voice"
            color: root.panelColor
            border.color: root.borderColor
            border.width: 1
            radius: 14
            implicitHeight: actionControls.implicitHeight + 24

            RowLayout {
                id: actionControls
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                MenuActionButton {
                    text: blanky.listening
                        ? (blanky.appearanceMode === "monochrome" ? "● " : "\uD83D\uDD34 ") + t("listening")
                        : (blanky.appearanceMode === "monochrome" ? "◉ " : "\uD83C\uDFA4 ") + t("listen")
                    enabled: !blanky.listening
                    Layout.fillWidth: true
                    Layout.preferredWidth: 155
                    Layout.minimumWidth: 135
                    Layout.preferredHeight: Math.round(44 * root.controlScale)
                    prominent: true
                    textPixelSize: 16
                    accentColor: root.successColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipListen")
                    onClicked: blanky.startVoice()
                }

                MenuActionButton {
                    iconKind: "microphone"
                    labelText: t("voiceButton") + ": <b>" + root.voiceLabel() + "</b>"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 170
                    Layout.minimumWidth: 150
                    Layout.preferredHeight: Math.round(44 * root.controlScale)
                    prominent: true
                    accentColor: root.warningColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipVoice")
                    onClicked: voicePanel.open()
                }

                MenuActionButton {
                    id: voiceSpeedButton
                    iconText: root.ttsSpeedGlyph()
                    labelText: t("voiceSpeed") + ": <b>" + root.ttsSpeedLabel() + "</b>"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 205
                    Layout.minimumWidth: 175
                    Layout.preferredHeight: Math.round(44 * root.controlScale)
                    prominent: true
                    accentColor: root.accentColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipVoiceSpeed")
                    onClicked: ttsSpeedPopover.open()
                }

                MenuActionButton {
                    iconKind: "volume"
                    labelText: t("repeatTts")
                    enabled: blanky.canRepeatTts
                    Layout.fillWidth: true
                    Layout.preferredWidth: 135
                    Layout.minimumWidth: 115
                    Layout.preferredHeight: Math.round(44 * root.controlScale)
                    prominent: true
                    accentColor: root.successColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipRepeatTts")
                    onClicked: blanky.repeatLastTts()
                }

                MenuActionButton {
                    text: (blanky.appearanceMode === "monochrome" ? "× " : "\uD83E\uDDF9 ") + t("clearInteraction")
                    Layout.fillWidth: true
                    Layout.preferredWidth: 110
                    Layout.minimumWidth: 95
                    Layout.preferredHeight: Math.round(44 * root.controlScale)
                    prominent: true
                    accentColor: root.borderColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: t("tooltipClearInteraction")
                    onClicked: blanky.clearInteraction()
                }

            }
        }

        Item {
            id: featuredTextBotSlot
            visible: !root.systemTransitionActive && root.activeView === "text"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(132 * root.controlScale + (root.textScale - 1.0) * 42)
            Layout.minimumHeight: Layout.preferredHeight
        }

        Rectangle {
            id: workspacePanel
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "transparent"
            border.width: 0

            RowLayout {
                id: workspaceContent
                anchors.fill: parent
                anchors.leftMargin: 0
                anchors.rightMargin: 0
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                spacing: 12


                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: root.panelColor
                    border.color: root.borderColor
                    border.width: 1
                    radius: 10

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }
                                Label {
                                    text: t("events").toUpperCase()
                                    color: root.accentColor
                                    font.pixelSize: 14
                                    font.bold: true
                                }
                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }
                                MenuActionButton {
                                    objectName: "cycleEventView"
                                    iconKind: "history-cycle"
                                    iconOnly: true
                                    textPixelSize: 15
                                    Layout.preferredWidth: Math.round(30 * root.controlScale)
                                    Layout.preferredHeight: Math.round(24 * root.controlScale)
                                    accentColor: activeFocus ? root.accentColor : root.borderColor
                                    textColor: root.textColor
                                    mutedText: root.mutedText
                                    borderColor: root.borderColor
                                    panelColor: root.panelAltColor
                                    toolTip: t("eventView") + ": " + root.eventViewNames[root.eventViewModes.indexOf(root.eventViewMode)]
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.Button
                                    Accessible.name: t("cycleEventView") + ". " + toolTip
                                    Accessible.onPressAction: root.cycleEventView()
                                    Keys.onReturnPressed: root.cycleEventView()
                                    Keys.onSpacePressed: root.cycleEventView()
                                    onClicked: root.cycleEventView()
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Item {
                                    objectName: "eventColumnHeader"
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    Layout.preferredHeight: root.tabularEvents ? eventColumnTitles.implicitHeight : 0
                                    clip: true

                                    Text {
                                        id: eventColumnTitles
                                        visible: root.tabularEvents && !root.systemTransitionActive
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: -eventsScroll.contentX
                                        text: blanky.monitorEventsHeader
                                        textFormat: Text.PlainText
                                        font.family: "DejaVu Sans Mono"
                                        font.pixelSize: Math.round(12 * root.textScale)
                                        font.bold: true
                                        color: root.mutedText
                                    }
                                }

                                MenuActionButton {
                                    objectName: "exportEventsCsv"
                                    text: t("exportData")
                                    toolTip: t("tooltipExportData")
                                    Layout.preferredWidth: 130
                                    Layout.preferredHeight: Math.round(38 * root.controlScale)
                                    accentColor: root.successColor
                                    textColor: root.textColor
                                    mutedText: root.mutedText
                                    borderColor: root.borderColor
                                    panelColor: root.panelAltColor
                                    onClicked: root.chooseExportDestination("events", "csv")
                                }

                                MenuActionButton {
                                    objectName: "exportEventsPdf"
                                    text: t("exportReport")
                                    toolTip: t("tooltipExportReport")
                                    Layout.preferredWidth: Math.round(160 * root.controlScale)
                                    Layout.preferredHeight: Math.round(38 * root.controlScale)
                                    accentColor: root.accentColor
                                    textColor: root.textColor
                                    mutedText: root.mutedText
                                    borderColor: root.borderColor
                                    panelColor: root.panelAltColor
                                    onClicked: root.chooseExportDestination("events", "pdf")
                                }
                            }
                        }

                        Flickable {
                            id: eventsScroll
                            objectName: "eventsViewport"
                            property bool followTail: true
                            visible: !root.systemTransitionActive
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentWidth: Math.max(width, eventsHistoryLoader.width + 12)
                            contentHeight: Math.max(height, eventsHistoryLoader.item ? eventsHistoryLoader.item.contentHeight + 8 : 0)
                            flickableDirection: root.tabularEvents ? Flickable.AutoFlickIfNeeded : Flickable.VerticalFlick
                            boundsBehavior: Flickable.StopAtBounds
                            onVisibleChanged: if (visible) eventsAutoscrollTimer.restart()
                            onHeightChanged: if (visible) eventsAutoscrollTimer.restart()
                            onWidthChanged: if (visible) eventsAutoscrollTimer.restart()
                            onContentHeightChanged: if (visible) eventsAutoscrollTimer.restart()
                            onMovementEnded: updateFollowTail()

                            function updateFollowTail() {
                                followTail = contentY >= Math.max(0, contentHeight - height) - 12
                            }

                            ScrollBar.horizontal: ScrollBar {
                                policy: root.tabularEvents ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                            }
                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AlwaysOn
                                onPressedChanged: if (!pressed) eventsScroll.updateFollowTail()
                            }

                            Loader {
                                id: eventsHistoryLoader
                                sourceComponent: root.tabularEvents ? tabularEventHistory : simpleEventHistory
                                onLoaded: eventsAutoscrollTimer.restart()
                            }

                            Component {
                                id: simpleEventHistory
                                TextEdit {
                                    objectName: "eventsHistory"
                                    width: Math.max(0, eventsScroll.width - 16)
                                    height: Math.max(eventsScroll.height, contentHeight + 8)
                                    text: blanky.monitorEventsSummary
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.Wrap
                                    color: root.textColor
                                    font.pixelSize: Math.round(16 * root.textScale)
                                    textFormat: TextEdit.RichText
                                }
                            }

                            Component {
                                id: tabularEventHistory
                                TextEdit {
                                    objectName: "eventsHistory"
                                    width: Math.max(eventsScroll.width - 12, contentWidth + 4)
                                    height: Math.max(eventsScroll.height, contentHeight + 8)
                                    text: root.eventViewMode === "technical" ? blanky.monitorEventsRichText : blanky.monitorEventsCompact
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.NoWrap
                                    color: root.textColor
                                    font.family: "DejaVu Sans Mono"
                                    font.pixelSize: Math.round(12 * root.textScale)
                                    textFormat: TextEdit.RichText
                                }
                            }
                        }

                        Item {
                            id: generalTextBotSlot
                            visible: !root.systemTransitionActive && root.activeView === "general"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(88 * root.controlScale + (root.textScale - 1.0) * 34)
                            Layout.minimumHeight: Layout.preferredHeight
                        }

                        Rectangle {
                            id: textBotPanel
                            parent: root.activeView === "text" ? featuredTextBotSlot : generalTextBotSlot
                            anchors.fill: parent
                            visible: !root.systemTransitionActive && (root.activeView === "general" || root.activeView === "text")
                            color: root.panelAltColor
                            border.color: root.activeView === "text" ? root.accentColor : root.borderColor
                            border.width: root.activeView === "text" ? 2 : 1
                            radius: root.activeView === "text" ? 14 : 10

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: root.activeView === "text" ? 14 : 8
                                spacing: root.activeView === "text" ? 10 : 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle { Layout.preferredWidth: 18; Layout.preferredHeight: 1; color: root.borderColor }
                                    Label {
                                        text: t("textBot").toUpperCase()
                                        color: root.accentColor
                                        font.bold: true
                                        font.pixelSize: Math.round((root.activeView === "text" ? 17 : 14) * root.textScale)
                                    }
                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }
                                    MenuActionButton {
                                        text: t("textBotOffline")
                                        Layout.preferredWidth: root.activeView === "text" ? 100 : 82; Layout.preferredHeight: Math.round((root.activeView === "text" ? 34 : 28) * root.controlScale)
                                        accentColor: root.textBotMode === "offline" ? root.successColor : root.inactiveColor
                                        textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor
                                        onClicked: blanky.setTextBotMode("offline")
                                    }
                                    MenuActionButton {
                                        text: t("textBotOnline")
                                        Layout.preferredWidth: root.activeView === "text" ? 100 : 82; Layout.preferredHeight: Math.round((root.activeView === "text" ? 34 : 28) * root.controlScale)
                                        accentColor: root.textBotMode === "online" ? root.accentColor : root.inactiveColor
                                        textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor
                                        onClicked: blanky.setTextBotMode("online")
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 7
                                    ScrollView {
                                        id: eventsTextBotScroll
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                        ScrollBar.vertical.policy: ScrollBar.AsNeeded

                                        TextArea {
                                            id: eventsTextBotEditor
                                            width: eventsTextBotScroll.availableWidth
                                            height: Math.max(eventsTextBotScroll.availableHeight, contentHeight + topPadding + bottomPadding)
                                            wrapMode: TextEdit.WordWrap
                                            placeholderText: t("textBotPlaceholder")
                                            placeholderTextColor: root.mutedText
                                            color: root.textColor
                                            activeFocusOnPress: true
                                            selectByMouse: true
                                            font.pixelSize: Math.round((root.activeView === "text" ? 15 : 12) * root.textScale)
                                            cursorDelegate: Rectangle {
                                                width: Math.max(2, Math.round(root.textScale * 2))
                                                color: root.accentColor

                                                SequentialAnimation on opacity {
                                                    running: eventsTextBotEditor.activeFocus
                                                    loops: Animation.Infinite
                                                    NumberAnimation { to: 0; duration: 520 }
                                                    NumberAnimation { to: 1; duration: 520 }
                                                }
                                            }
                                            background: Rectangle {
                                                color: root.panelColor
                                                border.color: eventsTextBotEditor.activeFocus ? root.accentColor : root.borderColor
                                                border.width: eventsTextBotEditor.activeFocus ? 2 : 1
                                                radius: 7
                                            }
                                            Keys.onPressed: function(event) {
                                                var isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                                if (isEnter && (event.modifiers & Qt.ShiftModifier) === 0) {
                                                    root.sendTextBot()
                                                    event.accepted = true
                                                }
                                            }
                                        }
                                    }
                                    MenuActionButton {
                                        text: "\u2139"; iconOnly: true; textPixelSize: 17
                                        Layout.preferredWidth: 40; Layout.fillHeight: true
                                        accentColor: root.accentColor; textColor: root.textColor; mutedText: root.mutedText
                                        borderColor: root.borderColor; panelColor: root.panelColor
                                        toolTip: t("tooltipTextBotInfo")
                                        onClicked: commandsPanel.open()
                                    }
                                    MenuActionButton {
                                        text: "\u27A4 " + t("send")
                                        Layout.preferredWidth: 92; Layout.fillHeight: true
                                        accentColor: root.successColor; textColor: root.textColor; mutedText: root.mutedText
                                        borderColor: root.borderColor; panelColor: root.panelColor
                                        toolTip: t("tooltipTextBotSend")
                                        onClicked: root.sendTextBot()
                                    }
                                }
                            }
                        }
                    }
                }

                DirectControlPanel {
                    id: directControlPanel
                    visible: root.activeView === "general" || root.activeView === "operation"
                    Layout.alignment: Qt.AlignTop
                    Layout.fillHeight: true
                    Layout.topMargin: 0
                    Layout.minimumWidth: root.rightPanelWidth
                    Layout.preferredWidth: root.rightPanelWidth
                    Layout.maximumWidth: root.rightPanelWidth
                    Layout.minimumHeight: 0
                    controller: blanky
                    expandedView: root.activeView === "operation"
                    language: blanky.language
                    dark: root.dark
                    monochrome: blanky.appearanceMode === "monochrome"
                    panelColor: root.panelColor
                    panelAltColor: root.panelAltColor
                    borderColor: root.borderColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    accentColor: root.accentColor
                    successColor: root.successColor
                    warningColor: root.warningColor
                    errorColor: root.errorColor
                    inactiveColor: root.inactiveColor
                    stateMap: root.stateMap
                }
            }
        }
    }

    CommunicationsPanel {
        id: rightCommunicationsPanel
        parent: dashboardLayer
        x: dashboardLayer.width - width - 18
        y: mainColumn.y + statusPanel.y
        width: root.rightPanelWidth
        height: (root.activeView === "general" || root.activeView === "voice")
            ? mainColumn.y + primaryControlsPanel.y + primaryControlsPanel.height - y
            : statusPanel.height
        z: 3
        controller: blanky
        language: blanky.language
        dark: root.dark
        panelColor: root.panelColor
        panelAltColor: root.panelAltColor
        borderColor: root.borderColor
        textColor: root.textColor
        mutedText: root.mutedText
        accentColor: root.accentColor
        successColor: root.successColor
        warningColor: root.warningColor
        errorColor: root.errorColor
        inactiveColor: root.inactiveColor
        colorIndependent: theme.colorIndependent
        successSurface: theme.successSurface
        infoSurface: theme.infoSurface
        warningSurface: theme.warningSurface
        errorSurface: theme.errorSurface
        stateMap: root.commStateMap
        onLogsRequested: function(channel) { root.openCommunicationLogs(channel) }
    }

    }

    Rectangle {
        id: homeMenu
        width: root.logicalWidth
        height: root.logicalHeight
        scale: root.interfaceScale
        transformOrigin: Item.TopLeft
        visible: root.homeMenuVisible
        color: root.bgColor
        z: 20

        gradient: Gradient {
            GradientStop { position: 0.0; color: theme.backgroundTop }
            GradientStop { position: 1.0; color: root.bgColor }
        }

        // Low-contrast structural lines add depth without becoming information-bearing.
        Item {
            anchors.fill: parent
            clip: true
            opacity: root.dark ? 0.13 : 0.07

            Rectangle { width: parent.width * 0.44; height: 1; x: 0; y: parent.height * 0.26; color: root.accentColor }
            Rectangle { width: parent.width * 0.25; height: 1; x: -parent.width * 0.03; y: parent.height * 0.62; rotation: 28; color: root.accentColor }
            Rectangle { width: parent.width * 0.25; height: 1; x: parent.width * 0.78; y: parent.height * 0.62; rotation: -28; color: root.accentColor }
            Rectangle { width: parent.width * 0.28; height: 1; x: parent.width * 0.72; y: parent.height * 0.76; color: root.accentColor }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 30
            spacing: 10

            RowLayout {
                Layout.fillWidth: true

                Row {
                    spacing: 7
                    MenuActionButton { id: appearanceMenuButton; iconText: root.appearanceIcon(); iconKind: blanky.appearanceMode === "colorblind" ? "ring" : ""; width: 48; height: 42; textPixelSize: 20; accentColor: root.accentColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; toolTip: t("tooltipAppearance"); KeyNavigation.tab: portugueseMenuButton; onClicked: appearancePanel.open() }
                    MenuActionButton { id: portugueseMenuButton; text: blanky.appearanceMode === "monochrome" ? "PT" : "🇵🇹"; width: 50; height: 42; textPixelSize: 18; accentColor: blanky.language === "pt" ? root.successColor : root.inactiveColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; KeyNavigation.tab: englishMenuButton; onClicked: blanky.setLanguage("pt") }
                    MenuActionButton { id: englishMenuButton; text: blanky.appearanceMode === "monochrome" ? "EN" : "🇬🇧"; width: 50; height: 42; textPixelSize: 18; accentColor: blanky.language === "en" ? root.successColor : root.inactiveColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; KeyNavigation.tab: helpMenuButton; onClicked: blanky.setLanguage("en") }
                }

                Item { Layout.fillWidth: true }

                Row {
                    spacing: 7
                    MenuActionButton { id: helpMenuButton; text: "?"; width: 48; height: 42; textPixelSize: 20; accentColor: root.accentColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; toolTip: blanky.language === "pt" ? "Ajuda / Tutorial" : "Help / Tutorial"; KeyNavigation.tab: settingsMenuButton; onClicked: { helpPanel.showHome(); helpPanel.open() } }
                    MenuActionButton { id: settingsMenuButton; iconText: "⚙"; width: 48; height: 42; textPixelSize: 20; accentColor: root.accentColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; toolTip: t("tooltipSettings"); KeyNavigation.tab: shutdownMenuButton; onClicked: settingsPanel.open() }
                    MenuActionButton { id: shutdownMenuButton; iconKind: "power"; width: 48; height: 42; textPixelSize: 20; accentColor: root.errorColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor; toolTip: t("tooltipShutdown"); KeyNavigation.tab: generalCard; onClicked: root.beginSystemTransition("shutdown") }
                }
            }

            Flickable {
                id: homeMenuFlickable
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: menuContent.height + 24
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: menuContent
                    width: Math.min(homeMenuFlickable.width - 20, 1040)
                    height: implicitHeight
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 12
                    spacing: 14

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 16

                        Image {
                            source: root.logoSource()
                            Layout.preferredWidth: Math.round(88 * root.textScale)
                            Layout.preferredHeight: Math.round(88 * root.textScale)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                        ColumnLayout {
                            spacing: 2
                            Label { text: "Blanky"; color: root.accentColor; font.pixelSize: Math.round(48 * root.textScale); font.bold: true }
                            Label { text: blanky.language === "pt" ? "Escolhe a forma de interação" : "Choose how to interact"; color: root.mutedText; font.pixelSize: Math.round(17 * root.textScale) }
                            Label {
                                text: blanky.controlMode === "test"
                                    ? (blanky.language === "pt" ? "TESTE LOCAL · ESTADOS NÃO CONFIRMADOS" : "LOCAL TEST · UNCONFIRMED STATES")
                                    : (blanky.language === "pt" ? "SINCRONIZADO COM PLC" : "SYNCHRONIZED WITH PLC")
                                color: blanky.controlMode === "test" ? root.warningColor : root.mutedText
                                font.pixelSize: Math.round(12 * root.textScale)
                                font.bold: true
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.homeViewPanelHeight
                        radius: 22
                        color: root.panelAltColor
                        border.color: root.accentColor
                        border.width: 2

                        ColumnLayout {
                            id: viewChoices
                            anchors.fill: parent
                            anchors.margins: Math.round(24 * root.spacingScale)
                            spacing: 12

                            Label {
                                Layout.fillWidth: true
                                text: blanky.language === "pt" ? "Como queres interagir?" : "How would you like to interact?"
                                color: root.textColor
                                font.pixelSize: Math.round(28 * root.textScale)
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            Label {
                                Layout.fillWidth: true
                                text: blanky.language === "pt" ? "Todas as opções utilizam o mesmo sistema e mantêm os eventos e as comunicações ativas." : "All options use the same system and keep events and communications active."
                                color: root.mutedText
                                font.pixelSize: Math.round(14 * root.textScale)
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                            }

                            Button {
                                id: generalCard
                                readonly property color cardAccent: root.accentColor
                                readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                readonly property color hoverTextColor: root.hoverForeground(cardAccent)
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.homeGeneralCardHeight
                                hoverEnabled: true
                                focusPolicy: Qt.StrongFocus
                                focus: homeMenu.visible
                                padding: 0
                                scale: strongHover ? 1.015 : 1.0
                                z: hovered ? 1 : 0
                                KeyNavigation.tab: voiceCard
                                onClicked: root.openView("general")
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                background: Rectangle {
                                    radius: 19
                                    color: generalCard.strongHover ? generalCard.cardAccent : (generalCard.hovered ? Qt.lighter(root.panelColor, 1.28) : root.panelColor)
                                    border.color: generalCard.activeFocus ? root.textColor : (generalCard.strongHover ? Qt.lighter(generalCard.cardAccent, 1.12) : generalCard.cardAccent)
                                    border.width: generalCard.activeFocus || generalCard.strongHover ? 3 : 2

                                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: parent.radius - 2; color: generalCard.cardAccent; opacity: generalCard.strongHover ? 0 : 0.07 }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }

                                contentItem: Item {
                                    anchors.fill: parent
                                    readonly property real sideMargin: Math.round(26 * root.spacingScale)
                                    readonly property real contentGap: Math.round(22 * root.spacingScale)

                                    Grid {
                                        id: generalCardIcon
                                        width: Math.round(82 * root.textScale)
                                        height: Math.round(70 * root.textScale)
                                        anchors.left: parent.left
                                        anchors.leftMargin: parent.sideMargin
                                        anchors.verticalCenter: parent.verticalCenter
                                        columns: 2
                                        columnSpacing: Math.round(8 * root.textScale)
                                        rowSpacing: Math.round(8 * root.textScale)
                                        Rectangle { width: Math.round(35 * root.textScale); height: Math.round(29 * root.textScale); radius: 5; color: "transparent"; border.color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent; border.width: 4 }
                                        Rectangle { width: Math.round(35 * root.textScale); height: Math.round(29 * root.textScale); radius: 5; color: "transparent"; border.color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent; border.width: 4 }
                                        Rectangle { width: Math.round(35 * root.textScale); height: Math.round(29 * root.textScale); radius: 5; color: "transparent"; border.color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent; border.width: 4 }
                                        Rectangle { width: Math.round(35 * root.textScale); height: Math.round(29 * root.textScale); radius: 5; color: "transparent"; border.color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent; border.width: 4 }
                                    }

                                    Rectangle {
                                        id: generalCardDivider
                                        width: 2
                                        height: Math.round(70 * root.textScale)
                                        anchors.left: generalCardIcon.right
                                        anchors.leftMargin: parent.contentGap
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent
                                        opacity: 0.85
                                    }

                                    Rectangle {
                                        id: generalCardArrow
                                        width: Math.round(52 * root.textScale)
                                        height: width
                                        anchors.right: parent.right
                                        anchors.rightMargin: parent.sideMargin
                                        anchors.verticalCenter: parent.verticalCenter
                                        radius: width / 2
                                        color: generalCard.strongHover ? generalCard.hoverTextColor : root.panelColor
                                        border.color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent
                                        border.width: 2
                                        SymbolIcon { anchors.centerIn: parent; width: parent.width * 0.48; height: width; kind: "arrow"; iconColor: generalCard.cardAccent }
                                    }

                                    Column {
                                        anchors.left: generalCardDivider.right
                                        anchors.leftMargin: parent.contentGap
                                        anchors.right: generalCardArrow.left
                                        anchors.rightMargin: parent.contentGap
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 3
                                        Label { width: parent.width; text: blanky.language === "pt" ? "Geral" : "General"; color: generalCard.strongHover ? generalCard.hoverTextColor : root.textColor; font.pixelSize: Math.round(34 * root.textScale); font.bold: true }
                                        Label { width: parent.width; text: blanky.language === "pt" ? "Visão completa do sistema" : "Complete system overview"; color: generalCard.strongHover ? generalCard.hoverTextColor : root.textColor; font.pixelSize: Math.round(18 * root.textScale) }
                                        Label { width: parent.width; text: blanky.language === "pt" ? "MONITORIZAÇÃO  •  CONTROLO  •  COMUNICAÇÕES" : "MONITORING  •  CONTROL  •  COMMUNICATIONS"; color: generalCard.strongHover ? generalCard.hoverTextColor : generalCard.cardAccent; font.pixelSize: Math.round(11 * root.textScale); font.bold: true; font.letterSpacing: 1.4; elide: Text.ElideRight }
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 16
                                rowSpacing: 14

                                Button {
                                    id: voiceCard
                                    readonly property color cardAccent: root.successColor
                                    readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                    readonly property color hoverTextColor: root.hoverForeground(cardAccent)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.homeSecondaryCardHeight
                                    hoverEnabled: true; focusPolicy: Qt.StrongFocus; padding: 0
                                    scale: strongHover ? 1.015 : 1.0
                                    z: hovered ? 1 : 0
                                    KeyNavigation.tab: textCard
                                    onClicked: root.openView("voice")
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    background: Rectangle {
                                        radius: 17; color: voiceCard.strongHover ? voiceCard.cardAccent : (voiceCard.hovered ? Qt.lighter(root.panelColor, 1.28) : root.panelColor)
                                        border.color: voiceCard.activeFocus ? root.textColor : (voiceCard.strongHover ? Qt.lighter(voiceCard.cardAccent, 1.12) : voiceCard.cardAccent); border.width: voiceCard.activeFocus || voiceCard.strongHover ? 3 : 2
                                        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: parent.radius - 2; color: voiceCard.cardAccent; opacity: voiceCard.strongHover ? 0 : 0.06 }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                    contentItem: Item {
                                        anchors.fill: parent
                                        readonly property real sideMargin: Math.round(19 * root.spacingScale)
                                        readonly property real contentGap: Math.round(15 * root.spacingScale)

                                        Label {
                                            id: voiceCardIcon
                                            width: Math.round(52 * root.textScale)
                                            anchors.left: parent.left
                                            anchors.leftMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: blanky.appearanceMode === "monochrome" ? "◉" : "🎙"
                                            color: voiceCard.strongHover ? voiceCard.hoverTextColor : voiceCard.cardAccent
                                            font.pixelSize: Math.round(42 * root.textScale)
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                        Rectangle {
                                            id: voiceCardArrow
                                            width: Math.round(37 * root.textScale)
                                            height: width
                                            anchors.right: parent.right
                                            anchors.rightMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            radius: width / 2
                                            color: voiceCard.strongHover ? voiceCard.hoverTextColor : root.panelColor
                                            border.color: voiceCard.strongHover ? voiceCard.hoverTextColor : voiceCard.cardAccent
                                            border.width: 1
                                            SymbolIcon { anchors.centerIn: parent; width: parent.width * 0.48; height: width; kind: "arrow"; iconColor: voiceCard.cardAccent }
                                        }
                                        Column {
                                            anchors.left: voiceCardIcon.right
                                            anchors.leftMargin: parent.contentGap
                                            anchors.right: voiceCardArrow.left
                                            anchors.rightMargin: parent.contentGap
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Voz" : "Voice"
                                                color: voiceCard.strongHover ? voiceCard.hoverTextColor : root.textColor
                                                font.bold: true
                                                font.pixelSize: Math.round(23 * root.textScale)
                                            }
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Interação por voz com resposta em áudio" : "Voice interaction with an audio response"
                                                color: voiceCard.strongHover ? voiceCard.hoverTextColor : root.mutedText
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                lineHeight: 0.95
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Button {
                                    id: textCard
                                    readonly property color cardAccent: root.warningColor
                                    readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                    readonly property color hoverTextColor: root.hoverForeground(cardAccent)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.homeSecondaryCardHeight
                                    hoverEnabled: true; focusPolicy: Qt.StrongFocus; padding: 0
                                    scale: strongHover ? 1.015 : 1.0
                                    z: hovered ? 1 : 0
                                    KeyNavigation.tab: operationCard
                                    onClicked: root.openView("text")
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    background: Rectangle {
                                        radius: 17; color: textCard.strongHover ? textCard.cardAccent : (textCard.hovered ? Qt.lighter(root.panelColor, 1.28) : root.panelColor)
                                        border.color: textCard.activeFocus ? root.textColor : (textCard.strongHover ? Qt.lighter(textCard.cardAccent, 1.12) : textCard.cardAccent); border.width: textCard.activeFocus || textCard.strongHover ? 3 : 2
                                        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: parent.radius - 2; color: textCard.cardAccent; opacity: textCard.strongHover ? 0 : 0.06 }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                    contentItem: Item {
                                        anchors.fill: parent
                                        readonly property real sideMargin: Math.round(19 * root.spacingScale)
                                        readonly property real contentGap: Math.round(15 * root.spacingScale)

                                        Item {
                                            id: textCardIcon
                                            width: Math.round(52 * root.textScale)
                                            height: Math.round(52 * root.textScale)
                                            anchors.left: parent.left
                                            anchors.leftMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            Rectangle {
                                                width: Math.round(42 * root.textScale); height: Math.round(32 * root.textScale)
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: Math.round(5 * root.textScale)
                                                radius: Math.round(5 * root.textScale)
                                                color: "transparent"
                                                border.color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent
                                                border.width: 3
                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: Math.round(4 * root.textScale)
                                                    Rectangle { width: Math.round(25 * root.textScale); height: 2; color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent }
                                                    Rectangle { width: Math.round(25 * root.textScale); height: 2; color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent }
                                                    Rectangle { width: Math.round(18 * root.textScale); height: 2; color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent }
                                                }
                                            }
                                            Rectangle { width: Math.round(14 * root.textScale); height: 3; x: Math.round(7 * root.textScale); y: Math.round(38 * root.textScale); rotation: -32; color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent }
                                        }
                                        Rectangle {
                                            id: textCardArrow
                                            width: Math.round(37 * root.textScale)
                                            height: width
                                            anchors.right: parent.right
                                            anchors.rightMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            radius: width / 2
                                            color: textCard.strongHover ? textCard.hoverTextColor : root.panelColor
                                            border.color: textCard.strongHover ? textCard.hoverTextColor : textCard.cardAccent
                                            border.width: 1
                                            SymbolIcon { anchors.centerIn: parent; width: parent.width * 0.48; height: width; kind: "arrow"; iconColor: textCard.cardAccent }
                                        }
                                        Column {
                                            anchors.left: textCardIcon.right
                                            anchors.leftMargin: parent.contentGap
                                            anchors.right: textCardArrow.left
                                            anchors.rightMargin: parent.contentGap
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3
                                            Label {
                                                width: parent.width
                                                text: "Text-Bot"
                                                color: textCard.strongHover ? textCard.hoverTextColor : root.textColor
                                                font.bold: true
                                                font.pixelSize: Math.round(23 * root.textScale)
                                            }
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Interação e interpretação por texto" : "Text interaction and interpretation"
                                                color: textCard.strongHover ? textCard.hoverTextColor : root.mutedText
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                lineHeight: 0.95
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Button {
                                    id: operationCard
                                    readonly property color cardAccent: root.operationCardColor
                                    readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                    readonly property color hoverTextColor: root.hoverForeground(cardAccent)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.homeSecondaryCardHeight
                                    hoverEnabled: true; focusPolicy: Qt.StrongFocus; padding: 0
                                    scale: strongHover ? 1.015 : 1.0
                                    z: hovered ? 1 : 0
                                    KeyNavigation.tab: phoneCard
                                    onClicked: root.openView("operation")
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    background: Rectangle {
                                        radius: 17; color: operationCard.strongHover ? operationCard.cardAccent : (operationCard.hovered ? Qt.lighter(root.panelColor, 1.28) : root.panelColor)
                                        border.color: operationCard.activeFocus ? root.textColor : (operationCard.strongHover ? Qt.lighter(operationCard.cardAccent, 1.12) : operationCard.cardAccent); border.width: operationCard.activeFocus || operationCard.strongHover ? 3 : 2
                                        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: parent.radius - 2; color: operationCard.cardAccent; opacity: operationCard.strongHover ? 0 : 0.06 }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                    contentItem: Item {
                                        anchors.fill: parent
                                        readonly property real sideMargin: Math.round(19 * root.spacingScale)
                                        readonly property real contentGap: Math.round(15 * root.spacingScale)

                                        Item {
                                            id: operationCardIcon
                                            width: Math.round(52 * root.textScale)
                                            height: Math.round(52 * root.textScale)
                                            anchors.left: parent.left
                                            anchors.leftMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            Rectangle { width: 3; height: Math.round(43 * root.textScale); x: Math.round(8 * root.textScale); y: Math.round(4 * root.textScale); radius: 2; color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent }
                                            Rectangle { width: 3; height: Math.round(43 * root.textScale); x: Math.round(25 * root.textScale); y: Math.round(4 * root.textScale); radius: 2; color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent }
                                            Rectangle { width: 3; height: Math.round(43 * root.textScale); x: Math.round(42 * root.textScale); y: Math.round(4 * root.textScale); radius: 2; color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent }
                                            Rectangle { width: Math.round(12 * root.textScale); height: Math.round(12 * root.textScale); x: Math.round(3 * root.textScale); y: Math.round(12 * root.textScale); radius: width / 2; color: operationCard.strongHover ? operationCard.cardAccent : root.panelColor; border.color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent; border.width: 3 }
                                            Rectangle { width: Math.round(12 * root.textScale); height: Math.round(12 * root.textScale); x: Math.round(20 * root.textScale); y: Math.round(29 * root.textScale); radius: width / 2; color: operationCard.strongHover ? operationCard.cardAccent : root.panelColor; border.color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent; border.width: 3 }
                                            Rectangle { width: Math.round(12 * root.textScale); height: Math.round(12 * root.textScale); x: Math.round(37 * root.textScale); y: Math.round(18 * root.textScale); radius: width / 2; color: operationCard.strongHover ? operationCard.cardAccent : root.panelColor; border.color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent; border.width: 3 }
                                        }
                                        Rectangle {
                                            id: operationCardArrow
                                            width: Math.round(37 * root.textScale)
                                            height: width
                                            anchors.right: parent.right
                                            anchors.rightMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            radius: width / 2
                                            color: operationCard.strongHover ? operationCard.hoverTextColor : root.panelColor
                                            border.color: operationCard.strongHover ? operationCard.hoverTextColor : operationCard.cardAccent
                                            border.width: 1
                                            SymbolIcon { anchors.centerIn: parent; width: parent.width * 0.48; height: width; kind: "arrow"; iconColor: operationCard.cardAccent }
                                        }
                                        Column {
                                            anchors.left: operationCardIcon.right
                                            anchors.leftMargin: parent.contentGap
                                            anchors.right: operationCardArrow.left
                                            anchors.rightMargin: parent.contentGap
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Operação" : "Operation"
                                                color: operationCard.strongHover ? operationCard.hoverTextColor : root.textColor
                                                font.bold: true
                                                font.pixelSize: Math.round(23 * root.textScale)
                                            }
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Controlo direto do sistema e dos atuadores" : "Direct control of the system and actuators"
                                                color: operationCard.strongHover ? operationCard.hoverTextColor : root.mutedText
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                lineHeight: 0.95
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Button {
                                    id: phoneCard
                                    readonly property color cardAccent: root.phoneCardColor
                                    readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                    readonly property color hoverTextColor: root.hoverForeground(cardAccent)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.homeSecondaryCardHeight
                                    hoverEnabled: true; focusPolicy: Qt.StrongFocus; padding: 0
                                    scale: strongHover ? 1.015 : 1.0
                                    z: hovered ? 1 : 0
                                    KeyNavigation.tab: portugueseMenuButton
                                    onClicked: root.openView("phone")
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    background: Rectangle {
                                        radius: 17; color: phoneCard.strongHover ? phoneCard.cardAccent : (phoneCard.hovered ? Qt.lighter(root.panelColor, 1.28) : root.panelColor)
                                        border.color: phoneCard.activeFocus ? root.textColor : (phoneCard.strongHover ? Qt.lighter(phoneCard.cardAccent, 1.12) : phoneCard.cardAccent); border.width: phoneCard.activeFocus || phoneCard.strongHover ? 3 : 2
                                        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: parent.radius - 2; color: phoneCard.cardAccent; opacity: phoneCard.strongHover ? 0 : 0.06 }
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                    contentItem: Item {
                                        anchors.fill: parent
                                        readonly property real sideMargin: Math.round(19 * root.spacingScale)
                                        readonly property real contentGap: Math.round(15 * root.spacingScale)

                                        Item {
                                            id: phoneCardIcon
                                            width: Math.round(52 * root.textScale)
                                            height: Math.round(52 * root.textScale)
                                            anchors.left: parent.left
                                            anchors.leftMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            Rectangle {
                                                width: Math.round(27 * root.textScale); height: Math.round(47 * root.textScale)
                                                anchors.centerIn: parent
                                                radius: Math.round(5 * root.textScale)
                                                color: "transparent"
                                                border.color: phoneCard.strongHover ? phoneCard.hoverTextColor : phoneCard.cardAccent
                                                border.width: 3
                                                Rectangle { width: Math.round(9 * root.textScale); height: 2; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(5 * root.textScale); color: phoneCard.strongHover ? phoneCard.hoverTextColor : phoneCard.cardAccent }
                                                Rectangle { width: Math.round(4 * root.textScale); height: width; radius: width / 2; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(4 * root.textScale); color: phoneCard.strongHover ? phoneCard.hoverTextColor : phoneCard.cardAccent }
                                            }
                                        }
                                        Rectangle {
                                            id: phoneCardArrow
                                            width: Math.round(37 * root.textScale)
                                            height: width
                                            anchors.right: parent.right
                                            anchors.rightMargin: parent.sideMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            radius: width / 2
                                            color: phoneCard.strongHover ? phoneCard.hoverTextColor : root.panelColor
                                            border.color: phoneCard.strongHover ? phoneCard.hoverTextColor : phoneCard.cardAccent
                                            border.width: 1
                                            SymbolIcon { anchors.centerIn: parent; width: parent.width * 0.48; height: width; kind: "arrow"; iconColor: phoneCard.cardAccent }
                                        }
                                        Column {
                                            anchors.left: phoneCardIcon.right
                                            anchors.leftMargin: parent.contentGap
                                            anchors.right: phoneCardArrow.left
                                            anchors.rightMargin: parent.contentGap
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Telemóvel" : "Phone"
                                                color: phoneCard.strongHover ? phoneCard.hoverTextColor : root.textColor
                                                font.bold: true
                                                font.pixelSize: Math.round(23 * root.textScale)
                                            }
                                            Label {
                                                width: parent.width
                                                text: blanky.language === "pt" ? "Interação remota e comunicação via MQTT" : "Remote interaction and communication via MQTT"
                                                color: phoneCard.strongHover ? phoneCard.hoverTextColor : root.mutedText
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                lineHeight: 0.95
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 13
                        Rectangle { Layout.preferredWidth: 112; Layout.preferredHeight: 1; color: root.accentColor; opacity: 0.55 }
                        Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: root.accentColor }
                        Label { text: blanky.language === "pt" ? "Qualquer opção mantém o sistema ligado e sincronizado." : "Any option keeps the system connected and synchronized."; color: root.mutedText; font.pixelSize: Math.round(13 * root.textScale); horizontalAlignment: Text.AlignHCenter }
                        Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: root.accentColor }
                        Rectangle { Layout.preferredWidth: 112; Layout.preferredHeight: 1; color: root.accentColor; opacity: 0.55 }
                    }
                }
            }

            Label {
                objectName: "homeCreatorCredit"
                Layout.fillWidth: true
                text: t("creatorCredit", { name: "Jorge Freitas" })
                color: root.mutedText
                font.pixelSize: Math.round(14 * root.textScale)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }
    }

    Rectangle {
        id: viewTransitionOverlay
        anchors.fill: parent
        z: 190
        visible: root.viewTransitionActive
        color: Qt.rgba(0, 0, 0, 0.64)

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 390)
            spacing: 14

            Image {
                source: root.logoSource()
                width: 72
                height: 72
                anchors.horizontalCenter: parent.horizontalCenter
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Label {
                width: parent.width
                text: root.viewTransitionText()
                color: root.textColor
                font.pixelSize: 20
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: root.viewTransitionActive
            }
        }

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }

    Rectangle {
        id: systemTransitionOverlay
        anchors.fill: parent
        z: 200
        visible: root.systemTransitionActive || opacity > 0.01
        opacity: root.systemTransitionActive ? 1 : 0
        color: root.bgColor

        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 440)
            spacing: 16

            Label {
                width: parent.width
                text: root.systemTransitionAction === "shutdown" ? t("shuttingDownSystem") : t("restartingSystem")
                color: root.textColor
                font.pixelSize: 24
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
            }

            Label {
                width: parent.width
                text: t("transitionWait")
                color: root.mutedText
                font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter
            }

            Rectangle {
                width: parent.width
                height: 12
                radius: 6
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                Rectangle {
                    width: parent.width * root.systemTransitionProgress / 100
                    height: parent.height
                    radius: parent.radius
                    color: root.systemTransitionAction === "shutdown" ? root.errorColor : root.successColor
                    Behavior on width { NumberAnimation { duration: 60 } }
                }
            }

            Label {
                width: parent.width
                text: root.systemTransitionProgress + "%"
                color: root.textColor
                font.pixelSize: 18
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }
    }

    Item {
        id: modalBackdrop
        anchors.fill: parent
        z: 100
        visible: root.popupBackdropVisible || opacity > 0.01
        opacity: root.popupBackdropVisible ? 1 : 0
        property url snapshotUrl: ""

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        function refreshSnapshot() {
            var sourceItem = root.homeMenuVisible ? homeMenu : dashboardLayer
            sourceItem.grabToImage(function(result) {
                modalBackdrop.snapshotUrl = result.url
            }, Qt.size(Math.max(1, Math.round(width / 5)), Math.max(1, Math.round(height / 5))))
        }

        function scheduleSnapshot(clearExisting) {
            if (clearExisting !== false)
                modalBackdrop.snapshotUrl = ""
            snapshotTimer.restart()
        }

        Timer {
            id: snapshotTimer
            interval: 20
            repeat: false
            onTriggered: modalBackdrop.refreshSnapshot()
        }

        Image {
            anchors.fill: parent
            source: modalBackdrop.snapshotUrl
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            cache: false
            asynchronous: false
        }

        Rectangle {
            anchors.fill: parent
            color: blanky.appearanceMode === "monochrome" ? "#000000" : (root.dark ? "#000308" : "#18384d")
            opacity: root.dark ? 0.45 : 0.28
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }
    }

    PlcAlarmPopup {
        objectName: "plcAlarmPopup"
        themePalette: theme
        language: blanky.language
        alarmState: blanky.plcAlarmState
        noticedAt: blanky.plcAlarmNoticeTime
        visible: noticedAt.length > 0
        onAcknowledged: blanky.dismissPlcAlarmNotice()
    }

    Popup {
        id: ttsSpeedPopover
        parent: Overlay.overlay
        width: 390
        height: 104
        x: {
            var point = voiceSpeedButton.mapToItem(Overlay.overlay, voiceSpeedButton.width / 2, voiceSpeedButton.height)
            return Math.max(12, Math.min(root.width - width - 12, point.x - width / 2))
        }
        y: {
            var point = voiceSpeedButton.mapToItem(Overlay.overlay, voiceSpeedButton.width / 2, voiceSpeedButton.height)
            return Math.min(root.height - height - 12, point.y + 8)
        }
        modal: false
        focus: true
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 14
            color: root.panelColor
            border.color: root.borderColor
            border.width: 1
        }

        contentItem: ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Label {
                text: t("voiceSpeed")
                color: root.textColor
                font.pixelSize: 15
                font.bold: true
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MenuActionButton {
                    text: (blanky.appearanceMode === "monochrome" ? "◁ " : "\uD83D\uDC22 ") + t("slow")
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    accentColor: blanky.ttsSpeed < 0.9 ? root.successColor : root.borderColor
                    textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor
                    onClicked: { blanky.setTtsSpeed(0.8); ttsSpeedPopover.close() }
                }
                MenuActionButton {
                    text: "\u25B6 " + t("normal")
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    accentColor: blanky.ttsSpeed >= 0.9 && blanky.ttsSpeed <= 1.1 ? root.successColor : root.borderColor
                    textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor
                    onClicked: { blanky.setTtsSpeed(1.0); ttsSpeedPopover.close() }
                }
                MenuActionButton {
                    text: "\u26A1 " + t("fast")
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    accentColor: blanky.ttsSpeed > 1.1 ? root.successColor : root.borderColor
                    textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelAltColor
                    onClicked: { blanky.setTtsSpeed(1.2); ttsSpeedPopover.close() }
                }
            }
        }
    }

    Popup {
        id: volumePopover
        parent: Overlay.overlay
        width: 255
        height: 94
        x: Math.max(12, root.width - width - 20)
        y: 68
        modal: false
        focus: true
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 14
            color: root.panelColor
            border.color: root.borderColor
            border.width: 1
        }

        contentItem: ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 10
            anchors.bottomMargin: 9
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: t("volume")
                    color: root.textColor
                    font.pixelSize: 14
                    font.bold: true
                    Layout.fillWidth: true
                }
                Label {
                    text: formatPercent(blanky.soundVolume)
                    color: root.mutedText
                    font.pixelSize: 12
                    font.bold: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                MenuActionButton {
                    iconKind: "volume"
                    iconMuted: !blanky.soundEnabled || blanky.soundVolume <= 0.01
                    textPixelSize: 15
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    accentColor: blanky.soundEnabled ? root.accentColor : root.errorColor
                    textColor: root.textColor
                    mutedText: root.mutedText
                    borderColor: root.borderColor
                    panelColor: root.panelAltColor
                    toolTip: blanky.soundEnabled ? t("tooltipMute") : t("tooltipUnmute")
                    onClicked: blanky.toggleSound()
                }

                Slider {
                    id: volumePopoverSlider
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    Layout.minimumWidth: 150
                    from: 0.0
                    to: 1.0
                    stepSize: 0.05
                    value: blanky.soundVolume
                    onMoved: blanky.setSoundVolume(value)
                    onValueChanged: {
                        if (pressed)
                            blanky.setSoundVolume(value)
                    }

                    background: Rectangle {
                        x: volumePopoverSlider.leftPadding
                        y: volumePopoverSlider.topPadding + volumePopoverSlider.availableHeight / 2 - height / 2
                        width: volumePopoverSlider.availableWidth
                        implicitWidth: 150
                        implicitHeight: 6
                        height: implicitHeight
                        radius: 3
                        color: root.inactiveColor

                        Rectangle {
                            width: parent.width * volumePopoverSlider.visualPosition
                            height: parent.height
                            radius: parent.radius
                            color: root.accentColor
                        }
                    }

                    handle: Rectangle {
                        x: volumePopoverSlider.leftPadding + volumePopoverSlider.visualPosition * (volumePopoverSlider.availableWidth - width)
                        y: volumePopoverSlider.topPadding + volumePopoverSlider.availableHeight / 2 - height / 2
                        width: 15
                        height: 15
                        radius: 7.5
                        color: root.textColor
                        border.color: root.accentColor
                        border.width: 2
                    }
                }
            }
        }
    }

    FloatingPanel {
        id: commandsPanel
        objectName: "commandsPanel"
        width: Math.min(980, Math.max(360, root.width - 24))
        height: Math.min(680, Math.max(360, root.height - 24))
        panelTitle: t("commandListTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = false

        ColumnLayout {
            anchors.fill: parent
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: commandHelpIntro.implicitHeight + 22
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1
                radius: 12

                Label {
                    id: commandHelpIntro
                    anchors.fill: parent
                    anchors.margins: 11
                    wrapMode: Text.WordWrap
                    text: blanky.language === "pt"
                        ? "Pode utilizar frases naturais para controlar o sistema. A IA interpreta o pedido e executa apenas comandos v\u00e1lidos e permitidos pelas regras de seguran\u00e7a."
                        : "You can use natural phrases to control the system. AI interprets the request and executes only valid commands allowed by safety rules."
                    color: root.textColor
                    font.pixelSize: Math.round(15 * root.textScale)
                }
            }

            ScrollView {
                id: commandHelpScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // Keep the overlay scrollbar outside the command cards.
                rightPadding: Math.round(14 * root.textScale)
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AlwaysOn

                Column {
                    width: Math.max(0, commandHelpScroll.availableWidth - 8)
                    spacing: 16

                    Repeater {
                        model: root.commandHelpGroups()

                        Column {
                            required property var modelData
                            width: parent.width
                            spacing: 8

                            RowLayout {
                                width: parent.width
                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }
                                Label {
                                    text: modelData.title
                                    color: root.accentColor
                                    font.pixelSize: Math.round(18 * root.textScale)
                                    font.bold: true
                                }
                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }
                            }

                            GridLayout {
                                id: commandHelpGrid
                                width: parent.width
                                columns: modelData.commands.length === 1 || width < 650 * root.textScale ? 1 : 2
                                columnSpacing: 10
                                rowSpacing: 10

                                Repeater {
                                    model: modelData.commands

                                    Rectangle {
                                        readonly property color commandColor: modelData.color
                                        readonly property bool hovered: commandHelpCardMouse.containsMouse
                                        readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                                        readonly property real commandLuminance: 0.2126 * commandColor.r + 0.7152 * commandColor.g + 0.0722 * commandColor.b
                                        readonly property color hoverTextColor: commandLuminance > 0.62 ? "#101010" : "#ffffff"
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: (commandHelpGrid.width - (commandHelpGrid.columns - 1) * commandHelpGrid.columnSpacing) / commandHelpGrid.columns
                                        implicitHeight: commandHelpCardContent.implicitHeight + 28
                                        radius: 11
                                        color: strongHover ? commandColor : (hovered ? Qt.lighter(root.panelAltColor, 1.16) : root.panelAltColor)
                                        border.color: activeFocus ? root.accentColor : strongHover ? Qt.lighter(commandColor, 1.12) : root.borderColor
                                        border.width: activeFocus || strongHover ? 2 : 1
                                        scale: strongHover ? 1.012 : 1.0
                                        z: strongHover ? 1 : 0
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: modelData.title
                                        Accessible.description: modelData.description + ". " + modelData.examples
                                        Accessible.onPressAction: root.prepareTextBot(modelData.input)
                                        Keys.onReturnPressed: root.prepareTextBot(modelData.input)
                                        Keys.onSpacePressed: root.prepareTextBot(modelData.input)

                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                        ColumnLayout {
                                            id: commandHelpCardContent
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 14
                                            spacing: 7

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 7
                                                Label { text: modelData.icon; color: strongHover ? hoverTextColor : commandColor; font.pixelSize: Math.round(19 * root.textScale); font.bold: true }
                                                Label { text: modelData.title; color: strongHover ? hoverTextColor : root.textColor; font.pixelSize: Math.round(17 * root.textScale); font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: modelData.description
                                                color: strongHover ? hoverTextColor : root.textColor
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                wrapMode: Text.Wrap
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: (blanky.language === "pt" ? "Exemplos: " : "Examples: ") + modelData.examples
                                                color: strongHover ? hoverTextColor : root.textColor
                                                font.bold: true
                                                font.pixelSize: Math.round(14 * root.textScale)
                                                wrapMode: Text.Wrap
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: modelData.code
                                                color: strongHover ? hoverTextColor : root.mutedText
                                                font.pixelSize: Math.round(11 * root.textScale)
                                                wrapMode: Text.Wrap
                                            }
                                        }

                                        MouseArea {
                                            id: commandHelpCardMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.prepareTextBot(modelData.input)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    HelpDialog {
        id: helpPanel
        language: blanky.language
        monochrome: blanky.appearanceMode === "monochrome"
        panelColor: root.panelColor
        panelAltColor: root.panelAltColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        mutedText: root.mutedText
        accentColor: root.accentColor
        successColor: root.successColor
        warningColor: root.warningColor
        errorColor: root.errorColor
        inactiveColor: root.inactiveColor
        textScale: root.textScale
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = false
    }

    FloatingPanel {
        id: appearancePanel
        objectName: "appearancePanel"
        readonly property bool compactLayout: root.height < Math.round(760 + (blanky.appearanceTextScale - 1.0) * 360)
        width: Math.min(compactLayout ? 860 : 775, Math.max(360, root.width - 16))
        height: Math.min(Math.max(360, root.height - 16), appearanceContent.implicitHeight + 104)
        panelTitle: t("appearanceAccessibility")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        rememberPosition: false
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = customAppearancePanel.visible || colorVisionProfilesPanel.visible

        ScrollView {
            id: appearanceScroll
            anchors.fill: parent
            clip: true
            padding: 12
            contentWidth: availableWidth
            contentHeight: appearanceContent.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                id: appearanceContent
                width: appearanceScroll.availableWidth
                spacing: Math.round((appearancePanel.compactLayout ? 8 : 12) * root.spacingScale)

                Label {
                    Layout.fillWidth: true
                    text: blanky.language === "pt"
                        ? "Escolha um modo visual. A alteração é aplicada imediatamente e fica guardada para o próximo arranque."
                        : "Choose a visual mode. It applies immediately and is saved for the next start."
                    color: root.mutedText
                    font.pixelSize: Math.round(12 * root.textScale)
                    wrapMode: Text.WordWrap
                }

                GridLayout {
                    id: appearanceModeGrid
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(3 * (appearancePanel.compactLayout ? 58 : 74) * root.controlScale
                        + 2 * (appearancePanel.compactLayout ? 8 : 10) * root.spacingScale)
                    columns: 2
                    columnSpacing: Math.round(10 * root.spacingScale)
                    rowSpacing: Math.round((appearancePanel.compactLayout ? 8 : 10) * root.spacingScale)

                    Repeater {
                        model: root.appearanceOptions()

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: blanky.appearanceMode === modelData.id
                            readonly property color modeColor: modelData.tone
                            readonly property bool hovered: appearanceModeMouse.containsMouse
                            readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                            readonly property real modeLuminance: 0.2126 * modeColor.r + 0.7152 * modeColor.g + 0.0722 * modeColor.b
                            readonly property color hoverTextColor: modeLuminance > 0.62 ? "#101010" : "#ffffff"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round((appearancePanel.compactLayout ? 58 : 74) * root.controlScale)
                            radius: 10
                            color: strongHover ? modeColor : (hovered ? Qt.lighter(root.panelAltColor, 1.16) : (selected ? Qt.lighter(root.panelAltColor, root.dark ? 1.16 : 1.03) : root.panelAltColor))
                            border.color: selected || strongHover ? modeColor : Qt.darker(modeColor, root.dark ? 1.65 : 1.18)
                            border.width: selected || strongHover ? 2 : 1
                            scale: strongHover ? 1.012 : 1.0
                            z: strongHover ? 1 : 0

                            Behavior on color { ColorAnimation { duration: 140 } }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: appearancePanel.compactLayout ? 8 : 10
                                spacing: appearancePanel.compactLayout ? 8 : 10

                                Rectangle {
                                    Layout.preferredWidth: 4
                                    Layout.fillHeight: true
                                    radius: 2
                                    color: strongHover ? hoverTextColor : modeColor
                                }
                                Label { text: modelData.icon; color: strongHover ? hoverTextColor : modeColor; font.pixelSize: Math.round(23 * root.textScale) }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Label { text: modelData.title; color: strongHover ? hoverTextColor : (selected ? modeColor : root.textColor); font.bold: true; font.pixelSize: Math.round(14 * root.textScale); Layout.fillWidth: true }
                                    Label { text: modelData.description; color: strongHover ? hoverTextColor : root.mutedText; font.pixelSize: Math.round(10 * root.textScale); Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 2 }
                                }
                                Label { text: selected ? "✓" : "○"; color: strongHover ? hoverTextColor : (selected ? modeColor : root.inactiveColor); font.pixelSize: Math.round(18 * root.textScale); font.bold: true }
                            }

                            MouseArea {
                                id: appearanceModeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.id === "colorblind") {
                                        colorVisionProfilesPanel.open()
                                    } else if (modelData.id === "custom") {
                                        blanky.setAppearanceMode(modelData.id)
                                        appearancePanel.close()
                                        customAppearancePanel.open()
                                    } else {
                                        blanky.setAppearanceMode(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round((appearancePanel.compactLayout ? 60 : 72) * root.controlScale)
                    radius: 9
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: "🔎 " + t("readabilitySize"); color: root.textColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale); Layout.fillWidth: true }
                            Label { text: Math.round(blanky.appearanceTextScale * 100) + "%"; color: root.accentColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                            MenuActionButton {
                                text: t("resetSize")
                                Layout.preferredWidth: Math.round(68 * root.controlScale)
                                Layout.preferredHeight: 24
                                accentColor: root.inactiveColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                onClicked: blanky.setAppearanceTextScale(1.0)
                            }
                        }

                        Slider {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            Layout.bottomMargin: 4
                            from: 1.0
                            to: 1.25
                            stepSize: 0.01
                            value: blanky.appearanceTextScale
                            onMoved: blanky.setAppearanceTextScale(value)
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round((appearancePanel.compactLayout ? 110 : 112) * root.controlScale)
                    radius: 9
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Label {
                                text: "▣ " + t("displayAdaptation")
                                color: root.textColor
                                font.bold: true
                                font.pixelSize: Math.round(12 * root.textScale)
                                Layout.fillWidth: true
                            }
                            Label {
                                text: t("displayDetected", {
                                    width: Math.round(root.width),
                                    height: Math.round(root.height),
                                    scale: Math.round(root.interfaceScale * 100)
                                })
                                color: root.mutedText
                                font.pixelSize: Math.round(9 * root.textScale)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: t("displayAdaptationDescription")
                                color: root.mutedText
                                font.pixelSize: Math.round(9 * root.textScale)
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 5
                            columnSpacing: 6

                            Repeater {
                                model: root.displayProfileOptions()

                                MenuActionButton {
                                    required property var modelData
                                    readonly property bool selected: blanky.displayScaleProfile === modelData.id
                                    text: (selected ? "✓ " : "") + modelData.title
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.round(30 * root.controlScale)
                                    textPixelSize: Math.round(10 * root.textScale)
                                    accentColor: selected ? root.successColor : root.inactiveColor
                                    textColor: root.textColor
                                    mutedText: root.mutedText
                                    borderColor: root.borderColor
                                    panelColor: root.panelColor
                                    onClicked: blanky.setDisplayScaleProfile(modelData.id)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: appearancePreferences.implicitHeight + 20
                    radius: 9
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1

                    GridLayout {
                        id: appearancePreferences
                        anchors.fill: parent
                        anchors.margins: 10
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label { text: t("hoverAnimations"); color: root.textColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale); Layout.fillWidth: true }
                            Label { objectName: "hoverAnimationsDescription"; text: t("hoverAnimationsDescription"); color: root.mutedText; font.pixelSize: Math.round(10 * root.textScale); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        }

                        Switch {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            checked: blanky.hoverAnimationsEnabled
                            Accessible.name: t("hoverAnimations")
                            onToggled: blanky.setHoverAnimationsEnabled(checked)
                        }

                        Rectangle { Layout.columnSpan: 2; Layout.fillWidth: true; Layout.preferredHeight: 1; color: root.borderColor }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label { text: t("eventView"); color: root.textColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale); Layout.fillWidth: true }
                            Label { objectName: "eventViewDescription"; text: t("eventViewDescription"); color: root.mutedText; font.pixelSize: Math.round(10 * root.textScale); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        }

                            Basic.ComboBox {
                            id: eventViewPicker
                            objectName: "eventViewPicker"
                            model: root.eventViewNames
                            currentIndex: Math.max(0, root.eventViewModes.indexOf(root.eventViewMode))
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            Layout.preferredWidth: Math.max(130, Math.round(126 * root.textScale))
                            font.pixelSize: Math.round(12 * root.textScale)
                            background: Rectangle {
                                radius: 6
                                color: root.panelColor
                                border.color: eventViewPicker.activeFocus || eventViewPicker.popup.visible ? root.accentColor : root.borderColor
                                border.width: eventViewPicker.activeFocus ? 2 : 1
                            }
                            contentItem: Label {
                                leftPadding: 8
                                rightPadding: 22
                                text: eventViewPicker.displayText
                                color: root.textColor
                                font: eventViewPicker.font
                                verticalAlignment: Text.AlignVCenter
                            }
                            indicator: Label {
                                x: eventViewPicker.width - width - 8
                                y: (eventViewPicker.height - height) / 2
                                text: "\u25BE"
                                color: root.textColor
                            }
                            delegate: Basic.ItemDelegate {
                                id: eventViewOption
                                required property int index
                                required property string modelData
                                width: eventViewPicker.width - 4
                                text: modelData
                                highlighted: eventViewPicker.highlightedIndex === index
                                contentItem: Label {
                                    text: eventViewOption.text
                                    color: root.textColor
                                    font.pixelSize: eventViewPicker.font.pixelSize
                                    font.bold: eventViewPicker.currentIndex === index
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 4
                                    color: highlighted || hovered ? root.panelColor : root.panelAltColor
                                    border.color: highlighted || hovered ? root.accentColor : "transparent"
                                }
                            }
                            popup: Popup {
                                y: eventViewPicker.height + 2
                                width: eventViewPicker.width
                                padding: 2
                                implicitHeight: contentItem.contentHeight + 4
                                background: Rectangle { radius: 6; color: root.panelAltColor; border.color: root.borderColor }
                                contentItem: ListView {
                                    clip: true
                                    model: eventViewPicker.popup.visible ? eventViewPicker.delegateModel : null
                                    currentIndex: eventViewPicker.highlightedIndex
                                }
                            }
                            Accessible.name: t("eventView")
                            onActivated: blanky.setEventViewMode(root.eventViewModes[index])
                        }
                    }
                }

                Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round((appearancePanel.compactLayout ? 60 : 74) * root.controlScale)
                radius: 9
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 4
                    Label { text: t("appearancePreview"); color: root.textColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale); Layout.fillWidth: true }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 14
                        Label { text: "✓ " + t("connected"); color: root.successColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "! " + t("warning"); color: root.warningColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "✕ " + t("error"); color: root.errorColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "○ " + t("inactive"); color: root.inactiveColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "✓ ON"; color: root.successColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "○ OFF"; color: root.inactiveColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                    }
                }
                }
            }
        }
    }

    FloatingPanel {
        id: colorVisionProfilesPanel
        width: Math.min(650, Math.max(360, root.width - 24))
        height: Math.min(490, Math.max(360, root.height - 24))
        panelTitle: t("colorVisionProfilesTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        rememberPosition: false
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = appearancePanel.visible

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: root.colorVisionProfiles()

                    Rectangle {
                        required property var modelData
                        readonly property bool selected: blanky.colorVisionProfile === modelData.id
                        readonly property bool hovered: colorVisionProfileMouse.containsMouse
                        readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                        readonly property real profileLuminance: 0.2126 * modelData.tone.r + 0.7152 * modelData.tone.g + 0.0722 * modelData.tone.b
                        readonly property color hoverTextColor: profileLuminance > 0.62 ? "#101010" : "#ffffff"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 102
                        radius: 10
                        color: strongHover ? modelData.tone : (hovered ? Qt.lighter(root.panelAltColor, 1.16) : (selected ? Qt.lighter(root.panelAltColor, root.dark ? 1.18 : 1.04) : root.panelAltColor))
                        border.color: selected || strongHover ? modelData.tone : Qt.darker(modelData.tone, root.dark ? 1.55 : 1.12)
                        border.width: selected || strongHover ? 2 : 1
                        scale: strongHover ? 1.012 : 1.0
                        z: strongHover ? 1 : 0

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 18
                                color: strongHover ? hoverTextColor : Qt.darker(modelData.tone, root.dark ? 2.8 : 1.18)
                                border.color: strongHover ? hoverTextColor : modelData.tone
                                border.width: 1
                                SymbolIcon { anchors.centerIn: parent; visible: modelData.id === "universal"; width: Math.round(20 * root.textScale); height: width; kind: "ring"; iconColor: modelData.tone }
                                Label { anchors.centerIn: parent; visible: modelData.id !== "universal"; text: modelData.icon; color: modelData.tone; font.bold: true; font.pixelSize: Math.round(17 * root.textScale) }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label { text: modelData.title; color: strongHover ? hoverTextColor : (selected ? modelData.tone : root.textColor); font.bold: true; font.pixelSize: Math.round(14 * root.textScale); Layout.fillWidth: true }
                                    Label { visible: modelData.recommended; text: t("recommended"); color: strongHover ? hoverTextColor : root.warningColor; font.bold: true; font.pixelSize: Math.round(9 * root.textScale) }
                                }
                                Label { text: modelData.description; color: strongHover ? hoverTextColor : root.mutedText; font.pixelSize: Math.round(10 * root.textScale); Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                                Label { text: selected ? "✓ " + t("active") : "○ " + t("inactive"); color: strongHover ? hoverTextColor : (selected ? modelData.tone : root.inactiveColor); font.bold: true; font.pixelSize: Math.round(10 * root.textScale) }
                            }
                        }

                        MouseArea {
                            id: colorVisionProfileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                blanky.setColorVisionProfile(modelData.id)
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(74 * root.controlScale)
                radius: 9
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 4
                    Label {
                        text: t("appearancePreview")
                        color: root.textColor
                        font.bold: true
                        font.pixelSize: Math.round(12 * root.textScale)
                        Layout.fillWidth: true
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 14
                        Label { text: "✓ " + t("connected"); color: root.successColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "! " + t("warning"); color: root.warningColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "✕ " + t("error"); color: root.errorColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "○ " + t("inactive"); color: root.inactiveColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "✓ ON"; color: root.successColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                        Label { text: "○ OFF"; color: root.inactiveColor; font.bold: true; font.pixelSize: Math.round(12 * root.textScale) }
                    }
                }
            }
        }
    }

    FloatingPanel {
        id: customAppearancePanel
        width: Math.min(540, Math.max(360, root.width - 24))
        height: Math.min(390, Math.max(360, root.height - 24))
        panelTitle: t("customAppearanceTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        rememberPosition: false
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = false

        ColumnLayout {
            anchors.fill: parent
            spacing: 14

            Label {
                Layout.fillWidth: true
                text: t("customAppearanceIntro")
                color: root.mutedText
                font.pixelSize: Math.round(12 * root.textScale)
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                radius: 10
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: t("accentHue"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                        Label { text: Math.round(blanky.customHue) + "°"; color: root.accentColor; font.bold: true }
                    }
                    Slider { Layout.fillWidth: true; from: 0; to: 360; stepSize: 1; value: blanky.customHue; onMoved: blanky.setCustomHue(value) }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                radius: 10
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: t("interfaceBrightness"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                        Label { text: Math.round(blanky.customBrightness) + "%"; color: root.accentColor; font.bold: true }
                    }
                    Slider { Layout.fillWidth: true; from: 20; to: 80; stepSize: 1; value: blanky.customBrightness; onMoved: blanky.setCustomBrightness(value) }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                radius: 10
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: t("textContrast"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                        Label { text: Math.round(blanky.customContrast) + "%"; color: root.accentColor; font.bold: true }
                    }
                    Slider { Layout.fillWidth: true; from: 60; to: 100; stepSize: 1; value: blanky.customContrast; onMoved: blanky.setCustomContrast(value) }
                }
            }
        }
    }

    FloatingPanel {
        id: voicePanel
        width: Math.min(980, Math.max(360, root.width - 24))
        height: Math.min(590, Math.max(360, root.height - 24))
        panelTitle: t("voiceTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = false

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: voiceIntro.implicitHeight + 24
                color: root.panelAltColor
                border.color: root.borderColor
                border.width: 1
                radius: 14

                Column {
                    id: voiceIntro
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 6

                    Label {
                        width: parent.width
                        text: t("voiceIntroTitle")
                        color: root.textColor
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: t("voiceIntroText")
                        color: root.mutedText
                        font.pixelSize: 13
                    }
                }
            }

            GridLayout {
                id: voiceGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: root.ttsVoiceModel

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 168
                        radius: 14
                        readonly property bool selectedVoice: modelData === blanky.ttsVoice
                        readonly property bool hovered: voiceCardMouse.containsMouse
                        readonly property bool strongHover: hovered && blanky.hoverAnimationsEnabled
                        readonly property color voiceAccent: root.voiceTone(modelData)
                        readonly property color hoverTextColor: root.hoverForeground(voiceAccent)
                        color: strongHover ? voiceAccent : (hovered ? Qt.lighter(root.panelAltColor, 1.16) : (selectedVoice ? Qt.lighter(root.panelAltColor, 1.35) : root.panelAltColor))
                        border.color: selectedVoice || strongHover ? voiceAccent : root.borderColor
                        border.width: selectedVoice || strongHover ? 2 : 1
                        scale: strongHover ? 1.012 : 1.0
                        z: strongHover ? 1 : 0

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        MouseArea {
                            id: voiceCardMouse
                            anchors.fill: parent
                            z: 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: blanky.setTtsVoice(modelData)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6
                            z: 1

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Label {
                                    text: selectedVoice ? "●" : "○"
                                    color: strongHover ? hoverTextColor : (selectedVoice ? voiceAccent : root.mutedText)
                                    font.pixelSize: 18
                                    font.bold: true
                                }

                                Rectangle {
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 36
                                    radius: 18
                                    color: strongHover ? "transparent" : Qt.rgba(voiceAccent.r, voiceAccent.g, voiceAccent.b, 0.10)
                                    border.color: strongHover ? hoverTextColor : voiceAccent
                                    border.width: 1

                                    Label {
                                        anchors.centerIn: parent
                                        text: root.voiceIcon(modelData)
                                        color: strongHover ? hoverTextColor : voiceAccent
                                        font.pixelSize: 19
                                        font.bold: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.voiceName(modelData)
                                        color: strongHover ? hoverTextColor : root.textColor
                                        font.pixelSize: 17
                                        font.bold: true
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.voiceMood(modelData)
                                        color: strongHover ? hoverTextColor : voiceAccent
                                        font.pixelSize: 11
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                }

                                Label {
                                    visible: selectedVoice
                                    text: t("selected")
                                    color: strongHover ? hoverTextColor : voiceAccent
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            Label {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                wrapMode: Text.WordWrap
                                text: root.voiceDescription(modelData)
                                color: strongHover ? hoverTextColor : root.textColor
                                font.pixelSize: 12
                            }

                            MenuActionButton {
                                Layout.alignment: Qt.AlignRight
                                Layout.preferredWidth: 150
                                Layout.preferredHeight: 34
                                text: "\u25B6 " + t("previewVoice")
                                accentColor: voiceAccent
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                onClicked: blanky.previewTtsVoice(modelData)
                            }
                        }
                    }
                }
            }
        }
    }


    FloatingPanel {
        id: audioSettingsPanel
        width: Math.min(840, Math.max(360, root.width - 24))
        height: Math.min(700, Math.max(360, root.height - 24))
        panelTitle: t("audioTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = settingsPanel.visible

        MenuActionButton {
            anchors.left: parent.left
            anchors.top: parent.top
            z: 2
            text: "\u2190 " + t("backToSettings")
            width: 150
            height: 30
            accentColor: root.accentColor
            textColor: root.textColor
            mutedText: root.mutedText
            borderColor: root.borderColor
            panelColor: root.panelAltColor
            onClicked: { audioSettingsPanel.close(); settingsPanel.open() }
        }

        ScrollView {
            id: redesignedAudioScroll
            anchors.fill: parent
            anchors.topMargin: 38
            clip: true
            rightPadding: Math.round(14 * root.textScale)
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AlwaysOn

            Column {
                width: Math.max(redesignedAudioScroll.availableWidth - Math.round(22 * root.textScale), 740)
                spacing: 12

                Rectangle {
                    width: parent.width
                    implicitHeight: modeColumn.implicitHeight + 24
                    radius: 14
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1

                    Column {
                        id: modeColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            width: parent.width
                            Label {
                                text: t("audioMode")
                                color: root.textColor
                                font.pixelSize: 16
                                font.bold: true
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 8
                            MenuActionButton {
                                text: "\u25CF " + t("automaticMode")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                accentColor: blanky.audioSettingsMode === "auto" ? root.successColor : root.borderColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                toolTip: t("automaticModeHelp")
                                onClicked: root.selectAudioMode("auto")
                            }
                            MenuActionButton {
                                text: "\u270E " + t("manualMode")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                accentColor: blanky.audioSettingsMode === "manual" ? root.warningColor : root.borderColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                toolTip: t("manualModeHelp")
                                onClicked: root.selectAudioMode("manual")
                            }
                        }

                        Label {
                            visible: blanky.audioSettingsMode === "auto"
                            text: t("profiles")
                            color: root.mutedText
                            font.pixelSize: 13
                            font.bold: true
                        }

                        RowLayout {
                            visible: blanky.audioSettingsMode === "auto"
                            width: parent.width
                            spacing: 8
                            MenuActionButton {
                                text: t("simple")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                accentColor: blanky.audioSelectedProfile === "simple" ? root.successColor : root.borderColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                toolTip: t("simpleProfileHelp")
                                onClicked: root.selectAudioProfile("simple")
                            }
                            MenuActionButton {
                                text: t("balanced")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                accentColor: blanky.audioSelectedProfile === "balanced" ? root.accentColor : root.borderColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                toolTip: t("balancedProfileHelp")
                                onClicked: root.selectAudioProfile("balanced")
                            }
                            MenuActionButton {
                                text: t("noisy")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                accentColor: blanky.audioSelectedProfile === "noisy" ? root.warningColor : root.borderColor
                                textColor: root.textColor
                                mutedText: root.mutedText
                                borderColor: root.borderColor
                                panelColor: root.panelColor
                                toolTip: t("noisyProfileHelp")
                                onClicked: root.selectAudioProfile("noisy")
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: adjustmentsColumn.implicitHeight + 24
                    radius: 14
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1

                    Column {
                        id: adjustmentsColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            width: parent.width
                            Label {
                                text: t("audioAdjustments")
                                color: root.textColor
                                font.pixelSize: 16
                                font.bold: true
                                Layout.fillWidth: true
                            }
                            Label {
                                text: blanky.audioSettingsMode === "manual" ? t("manualMode") : t("automaticMode")
                                color: blanky.audioSettingsMode === "manual" ? root.warningColor : root.successColor
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 72; radius: 10
                            color: root.panelColor; border.color: root.borderColor; border.width: 1
                            opacity: root.audioSettingIsEditable("sensitivity") ? 1 : 0.56
                            HoverHandler { id: sensitivityHintHover; enabled: !sensitivityUnlock.hovered }
                            BlankyToolTip { visible: sensitivityHintHover.hovered && !sensitivityUnlock.hovered; text: t("sensitivityHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Column {
                                anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    width: parent.width
                                    Label { text: t("startSensitivity"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                                    MenuActionButton { id: sensitivityUnlock; visible: !root.audioSettingIsEditable("sensitivity"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("sensitivity") }
                                    Label { text: Math.round(blanky.micSensitivity); color: root.mutedText; font.bold: true }
                                }
                                Slider { width: parent.width; from: 0; to: 100; stepSize: 1; value: blanky.micSensitivity; enabled: root.audioSettingIsEditable("sensitivity"); onMoved: blanky.setMicSensitivity(value) }
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 72; radius: 10
                            color: root.panelColor; border.color: root.borderColor; border.width: 1
                            opacity: root.audioSettingIsEditable("wait") ? 1 : 0.56
                            HoverHandler { id: waitHintHover; enabled: !waitUnlock.hovered }
                            BlankyToolTip { visible: waitHintHover.hovered && !waitUnlock.hovered; text: t("maxWaitHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Column {
                                anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    width: parent.width
                                    Label { text: t("maxWait"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                                    MenuActionButton { id: waitUnlock; visible: !root.audioSettingIsEditable("wait"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("wait") }
                                    Label { text: formatFixed(blanky.micWaitForSpeech, 2) + " s"; color: root.mutedText; font.bold: true }
                                }
                                Slider { width: parent.width; from: 0.35; to: 2.50; stepSize: 0.05; value: blanky.micWaitForSpeech; enabled: root.audioSettingIsEditable("wait"); onMoved: blanky.setMicWaitForSpeech(value) }
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 72; radius: 10
                            color: root.panelColor; border.color: root.borderColor; border.width: 1
                            opacity: root.audioSettingIsEditable("minimum") ? 1 : 0.56
                            HoverHandler { id: minimumHintHover; enabled: !minimumUnlock.hovered }
                            BlankyToolTip { visible: minimumHintHover.hovered && !minimumUnlock.hovered; text: t("minimumCommandHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Column {
                                anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    width: parent.width
                                    Label { text: t("minimumCommand"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                                    MenuActionButton { id: minimumUnlock; visible: !root.audioSettingIsEditable("minimum"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("minimum") }
                                    Label { text: formatFixed(blanky.micMinCommand, 2) + " s"; color: root.mutedText; font.bold: true }
                                }
                                Slider { width: parent.width; from: 0.25; to: 1.80; stepSize: 0.05; value: blanky.micMinCommand; enabled: root.audioSettingIsEditable("minimum"); onMoved: blanky.setMicMinCommand(value) }
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 72; radius: 10
                            color: root.panelColor; border.color: root.borderColor; border.width: 1
                            opacity: root.audioSettingIsEditable("silence") ? 1 : 0.56
                            HoverHandler { id: silenceHintHover; enabled: !silenceUnlock.hovered }
                            BlankyToolTip { visible: silenceHintHover.hovered && !silenceUnlock.hovered; text: t("silenceHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Column {
                                anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    width: parent.width
                                    Label { text: t("silenceHold"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                                    MenuActionButton { id: silenceUnlock; visible: !root.audioSettingIsEditable("silence"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("silence") }
                                    Label { text: formatFixed(blanky.micSilenceHold, 2) + " s"; color: root.mutedText; font.bold: true }
                                }
                                Slider { width: parent.width; from: 0.18; to: 1.00; stepSize: 0.05; value: blanky.micSilenceHold; enabled: root.audioSettingIsEditable("silence"); onMoved: blanky.setMicSilenceHold(value) }
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 72; radius: 10
                            color: root.panelColor; border.color: root.borderColor; border.width: 1
                            opacity: root.audioSettingIsEditable("gain") ? 1 : 0.56
                            HoverHandler { id: gainHintHover; enabled: !gainUnlock.hovered }
                            BlankyToolTip { visible: gainHintHover.hovered && !gainUnlock.hovered; text: t("gainHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Column {
                                anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    width: parent.width
                                    Label { text: t("microphoneGain"); color: root.textColor; font.bold: true; Layout.fillWidth: true }
                                    MenuActionButton { id: gainUnlock; visible: !root.audioSettingIsEditable("gain"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("gain") }
                                    Label { text: formatFixed(blanky.micMaxGain, 2) + "x"; color: root.mutedText; font.bold: true }
                                }
                                Slider { width: parent.width; from: 1.0; to: 6.0; stepSize: 0.1; value: blanky.micMaxGain; enabled: root.audioSettingIsEditable("gain"); onMoved: blanky.setMicMaxGain(value) }
                            }
                        }

                        Label { text: t("optionalFilters"); color: root.textColor; font.pixelSize: 14; font.bold: true; topPadding: 4 }

                        RowLayout {
                            width: parent.width
                            opacity: root.audioSettingIsEditable("highpass") ? 1 : 0.56
                            HoverHandler { id: highPassHintHover; enabled: !highPassUnlock.hovered }
                            BlankyToolTip { visible: highPassHintHover.hovered && !highPassUnlock.hovered; text: t("highPassHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Switch { checked: blanky.micHighpassEnabled; enabled: root.audioSettingIsEditable("highpass"); onClicked: blanky.setMicHighpassEnabled(checked) }
                            Label { text: t("highPass"); color: root.textColor; Layout.fillWidth: true }
                            MenuActionButton { id: highPassUnlock; visible: !root.audioSettingIsEditable("highpass"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("highpass") }
                        }
                        RowLayout {
                            width: parent.width
                            opacity: root.audioSettingIsEditable("gate") ? 1 : 0.56
                            HoverHandler { id: noiseGateHintHover; enabled: !noiseGateUnlock.hovered }
                            BlankyToolTip { visible: noiseGateHintHover.hovered && !noiseGateUnlock.hovered; text: t("noiseGateHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Switch { checked: blanky.micNoiseGateEnabled; enabled: root.audioSettingIsEditable("gate"); onClicked: blanky.setMicNoiseGateEnabled(checked) }
                            Label { text: t("noiseGate"); color: root.textColor; Layout.fillWidth: true }
                            MenuActionButton { id: noiseGateUnlock; visible: !root.audioSettingIsEditable("gate"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("gate") }
                        }
                        RowLayout {
                            width: parent.width
                            opacity: root.audioSettingIsEditable("reduction") ? 1 : 0.56
                            HoverHandler { id: noiseReductionHintHover; enabled: !noiseReductionUnlock.hovered }
                            BlankyToolTip { visible: noiseReductionHintHover.hovered && !noiseReductionUnlock.hovered; text: t("noiseReductionHelp"); surfaceColor: root.panelAltColor; outlineColor: root.borderColor; foregroundColor: root.textColor }
                            Switch { checked: blanky.micNoiseReductionEnabled; enabled: root.audioSettingIsEditable("reduction"); onClicked: blanky.setMicNoiseReductionEnabled(checked) }
                            Label { text: t("noiseReduction"); color: root.textColor; Layout.fillWidth: true }
                            MenuActionButton { id: noiseReductionUnlock; visible: !root.audioSettingIsEditable("reduction"); text: "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 25; Layout.preferredHeight: 24; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockAudioSetting"); onClicked: root.unlockAudioSetting("reduction") }
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: 10
                    MenuActionButton {
                        text: "\u266B " + t("testBeep")
                        Layout.preferredWidth: 150
                        Layout.preferredHeight: 36
                        accentColor: root.accentColor
                        textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor
                        onClicked: blanky.testBeep()
                    }
                    MenuActionButton {
                        text: "\u21BA " + t("resetRecommended")
                        Layout.preferredWidth: 190
                        Layout.preferredHeight: 36
                                        accentColor: root.successColor
                        textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor
                        onClicked: { root.audioManualOverrides = ({}); blanky.resetAudioInputSettings() }
                    }
                    Item { Layout.fillWidth: true }
                    MenuActionButton {
                        text: "\u2261 " + t("viewAudioLogs")
                        Layout.preferredWidth: 135
                        Layout.preferredHeight: 36
                        accentColor: root.warningColor
                        textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor
                        onClicked: root.openCommunicationLogs("microphone")
                    }
                }
            }
        }
    }

    FloatingPanel {
        id: settingsPanel
        width: Math.min(700, Math.max(360, root.width - 24))
        height: Math.min(390, Math.max(360, root.height - 24))
        panelTitle: t("settingsTitle")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = audioSettingsPanel.visible || communicationsSettingsPanel.visible

        ColumnLayout {
            anchors.fill: parent
            spacing: 14

            Label {
                Layout.fillWidth: true
                text: t("settingsIntro")
                color: root.mutedText
                wrapMode: Text.WordWrap
                font.pixelSize: 13
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                Rectangle {
                    id: audioSettingsCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    property bool hovered: audioSettingsCardMouse.containsMouse
                    color: hovered ? Qt.lighter(root.panelAltColor, 1.08) : root.panelAltColor
                    border.color: hovered ? root.textColor : root.accentColor
                    border.width: hovered ? 2 : 1
                    scale: hovered ? 1.015 : 1.0
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 11
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                Layout.preferredWidth: 58
                                Layout.preferredHeight: 58
                                radius: 29
                                color: Qt.darker(root.accentColor, 1.65)
                                border.color: root.accentColor
                                border.width: 1
                                Label { anchors.centerIn: parent; text: blanky.appearanceMode === "monochrome" ? "◉" : "\uD83C\uDFA4"; color: root.textColor; font.pixelSize: 28 }
                            }
                            Item { Layout.fillWidth: true }
                            Label { text: "\u203A"; color: root.accentColor; font.pixelSize: 34; font.bold: true }
                        }
                        Label { text: t("audioTitle"); color: root.textColor; font.bold: true; font.pixelSize: 19; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        Label { text: t("audioSettingsCardInfo"); color: root.mutedText; Layout.fillWidth: true; wrapMode: Text.WordWrap; font.pixelSize: 13 }
                        Item { Layout.fillWidth: true; Layout.fillHeight: true }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            color: audioSettingsCard.hovered ? root.accentColor : Qt.darker(root.panelColor, 1.05)
                            border.color: root.accentColor
                            border.width: 1
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                Label { text: t("openSettingsCard"); color: audioSettingsCard.hovered ? root.panelColor : root.textColor; font.bold: true; font.pixelSize: 12; Layout.fillWidth: true }
                                Label { text: "\u2192"; color: audioSettingsCard.hovered ? root.panelColor : root.accentColor; font.bold: true; font.pixelSize: 15 }
                            }
                        }
                    }
                    MouseArea { id: audioSettingsCardMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { settingsPanel.close(); audioSettingsPanel.open() } }
                }

                Rectangle {
                    id: communicationsSettingsCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    property bool hovered: communicationsSettingsCardMouse.containsMouse
                    color: hovered ? Qt.lighter(root.panelAltColor, 1.08) : root.panelAltColor
                    border.color: hovered ? root.textColor : root.successColor
                    border.width: hovered ? 2 : 1
                    scale: hovered ? 1.015 : 1.0
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 11
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                Layout.preferredWidth: 58
                                Layout.preferredHeight: 58
                                radius: 29
                                color: Qt.darker(root.successColor, 1.65)
                                border.color: root.successColor
                                border.width: 1
                                Label { anchors.centerIn: parent; text: blanky.appearanceMode === "monochrome" ? "↔" : "\uD83D\uDD17"; color: root.textColor; font.pixelSize: 28 }
                            }
                            Item { Layout.fillWidth: true }
                            Label { text: "\u203A"; color: root.successColor; font.pixelSize: 34; font.bold: true }
                        }
                        Label { text: t("communicationsSettings"); color: root.textColor; font.bold: true; font.pixelSize: 19; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        Label { text: t("communicationsSettingsCardInfo"); color: root.mutedText; Layout.fillWidth: true; wrapMode: Text.WordWrap; font.pixelSize: 13 }
                        Item { Layout.fillWidth: true; Layout.fillHeight: true }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            color: communicationsSettingsCard.hovered ? root.successColor : Qt.darker(root.panelColor, 1.05)
                            border.color: root.successColor
                            border.width: 1
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                Label { text: t("openSettingsCard"); color: communicationsSettingsCard.hovered ? root.panelColor : root.textColor; font.bold: true; font.pixelSize: 12; Layout.fillWidth: true }
                                Label { text: "\u2192"; color: communicationsSettingsCard.hovered ? root.panelColor : root.successColor; font.bold: true; font.pixelSize: 15 }
                            }
                        }
                    }
                    MouseArea { id: communicationsSettingsCardMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { settingsPanel.close(); communicationsSettingsPanel.open() } }
                }
            }
        }
    }

    FloatingPanel {
        id: communicationsSettingsPanel
        width: Math.min(760, Math.max(360, root.width - 24))
        height: Math.min(650, Math.max(360, root.height - 24))
        panelTitle: t("communicationsSettings")
        panelColor: root.panelColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        property bool mqttEditable: false
        property bool opcuaEditable: false
        property bool aiEditable: false
        onOpening: {
            mqttEditable = false
            opcuaEditable = false
            aiEditable = false
            mqttHostField.text = blanky.mqttBrokerHost
            mqttPortField.text = String(blanky.mqttBrokerPort)
            mqttPrefixField.text = blanky.mqttTopicPrefix
            opcuaUrlField.text = blanky.opcuaUrl
            openAiKeyField.text = ""
            testModeSwitch.checked = blanky.controlMode === "test"
            root.popupBackdropVisible = true
            modalBackdrop.scheduleSnapshot()
        }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = settingsPanel.visible

        MenuActionButton {
            anchors.left: parent.left
            anchors.top: parent.top
            z: 2
            text: "\u2190 " + t("backToSettings")
            width: 150
            height: 30
            accentColor: root.accentColor
            textColor: root.textColor
            mutedText: root.mutedText
            borderColor: root.borderColor
            panelColor: root.panelAltColor
            onClicked: { communicationsSettingsPanel.close(); settingsPanel.open() }
        }

        ScrollView {
            id: communicationsSettingsScroll
            anchors.fill: parent
            anchors.topMargin: 38
            clip: true
            rightPadding: Math.round(14 * root.textScale)
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            Column {
                width: Math.max(communicationsSettingsScroll.availableWidth - Math.round(22 * root.textScale), 650)
                spacing: 12

                Rectangle {
                    width: parent.width
                    implicitHeight: communicationsModeColumn.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    border.color: blanky.controlMode === "test" ? root.warningColor : root.borderColor
                    border.width: 2
                    ColumnLayout {
                        id: communicationsModeColumn
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 11
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: blanky.language === "pt" ? "Modo de controlo" : "Control mode"
                                color: root.textColor; font.pixelSize: Math.round(17 * root.textScale); font.bold: true
                                Layout.fillWidth: true
                            }
                            Label {
                                text: blanky.controlMode === "test" ? (blanky.language === "pt" ? "TESTE LOCAL" : "LOCAL TEST") : (blanky.language === "pt" ? "PLC SINCRONIZADO" : "SYNCHRONIZED PLC")
                                color: blanky.controlMode === "test" ? root.warningColor : root.successColor
                                font.pixelSize: Math.round(13 * root.textScale); font.bold: true
                            }
                            Switch {
                                id: testModeSwitch
                                checked: false
                                Accessible.name: blanky.language === "pt" ? "Ativar teste local sem confirmação do PLC" : "Enable local test without PLC confirmation"
                                onClicked: {
                                    if (!blanky.setTestMode(checked)) {
                                        checked = blanky.controlMode === "test"
                                        modeSwitchError.visible = true
                                    } else {
                                        modeSwitchError.visible = false
                                    }
                                }
                                Connections {
                                    target: blanky
                                    function onControlModeChanged() { testModeSwitch.checked = blanky.controlMode === "test" }
                                }
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: blanky.controlMode === "test"
                                ? (blanky.language === "pt" ? "Teste: resposta imediata; estados locais sem confirmação." : "Test: immediate response; unconfirmed local states.")
                                : (blanky.language === "pt" ? "PLC: os estados são atualizados pelo retorno da maquete." : "PLC: states are updated from machine feedback.")
                            color: root.mutedText; wrapMode: Text.WordWrap
                            font.pixelSize: Math.round(13 * root.textScale)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7
                            Rectangle {
                                Layout.preferredWidth: 20; Layout.preferredHeight: 20
                                radius: 10; color: root.warningColor
                                Label { anchors.centerIn: parent; text: "!"; color: root.panelColor; font.bold: true; font.pixelSize: 14 }
                            }
                            Label {
                                Layout.fillWidth: true
                                text: blanky.language === "pt"
                                    ? "Mesmo em teste, OPC UA e MQTT podem acionar a maquete."
                                    : "Even in test mode, OPC UA and MQTT may actuate the machine."
                                color: root.warningColor; wrapMode: Text.WordWrap
                                font.pixelSize: Math.round(12 * root.textScale); font.bold: true
                            }
                        }
                        Label {
                            id: modeSwitchError
                            visible: false
                            Layout.fillWidth: true
                            text: blanky.language === "pt" ? "Aguarda a conclusão do pedido pendente antes de mudar de modo." : "Wait for the pending request to finish before switching modes."
                            color: root.warningColor; wrapMode: Text.WordWrap
                            font.pixelSize: Math.round(13 * root.textScale)
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: communicationsIntro.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1
                    Label {
                        id: communicationsIntro
                        anchors.fill: parent
                        anchors.margins: 11
                        text: t("communicationsSettingsIntro")
                        color: root.textColor
                        wrapMode: Text.WordWrap
                        font.pixelSize: 13
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Label { text: t("automaticConnections"); color: root.textColor; font.pixelSize: 16; font.bold: true }

                RowLayout {
                    width: parent.width
                    spacing: 10
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 88; radius: 12
                        color: root.panelAltColor; border.color: root.borderColor; border.width: 1
                        Column { anchors.fill: parent; anchors.margins: 11; spacing: 5
                            Label { text: (blanky.appearanceMode === "monochrome" ? "◉ " : "\uD83C\uDFA4 ") + t("microphone"); color: root.textColor; font.bold: true; font.pixelSize: 14 }
                            Label { text: t("automaticMicrophoneInfo"); color: root.mutedText; wrapMode: Text.WordWrap; width: parent.width; font.pixelSize: 12 }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 88; radius: 12
                        color: root.panelAltColor; border.color: root.borderColor; border.width: 1
                        Column { anchors.fill: parent; anchors.margins: 11; spacing: 5
                            Label { text: (blanky.appearanceMode === "monochrome" ? "▯ " : "\uD83D\uDCF1 ") + t("mqttPhone"); color: root.textColor; font.bold: true; font.pixelSize: 14 }
                            Label { text: t("automaticPhoneInfo"); color: root.mutedText; wrapMode: Text.WordWrap; width: parent.width; font.pixelSize: 12 }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: automaticDetails.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    border.color: root.borderColor
                    border.width: 1
                    Column {
                        id: automaticDetails
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 11
                        spacing: 5
                        Label { text: t("connectionGuidance"); color: root.textColor; font.bold: true; font.pixelSize: 14 }
                        Label { text: t("connectionGuidanceInfo"); color: root.mutedText; wrapMode: Text.WordWrap; width: parent.width; font.pixelSize: 12 }
                    }
                }

                Label { text: t("manualConnections"); color: root.textColor; font.pixelSize: 16; font.bold: true; topPadding: 4 }

                Rectangle {
                    width: parent.width
                    implicitHeight: mqttSettingsColumn.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    opacity: communicationsSettingsPanel.mqttEditable ? 1 : 0.56
                    border.color: communicationsSettingsPanel.mqttEditable ? root.warningColor : root.borderColor
                    border.width: 1
                    Column {
                        id: mqttSettingsColumn
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 11
                        spacing: 8
                        RowLayout { width: parent.width
                            Label { text: (blanky.appearanceMode === "monochrome" ? "↔ " : "\uD83D\uDCE1 ") + t("mqttBrokerSettings"); color: root.textColor; font.bold: true; font.pixelSize: 14; Layout.fillWidth: true }
                            MenuActionButton { text: communicationsSettingsPanel.mqttEditable ? "\u2713" : "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 28; Layout.preferredHeight: 26; accentColor: communicationsSettingsPanel.mqttEditable ? root.successColor : root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockCommunicationSetting"); onClicked: communicationsSettingsPanel.mqttEditable = !communicationsSettingsPanel.mqttEditable }
                        }
                        Label { text: t("mqttBrokerHelp"); color: root.mutedText; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12 }
                        RowLayout { width: parent.width; spacing: 8
                            TextField { id: mqttHostField; Layout.fillWidth: true; enabled: communicationsSettingsPanel.mqttEditable; placeholderText: t("mqttHost"); color: root.textColor; placeholderTextColor: root.mutedText; background: Rectangle { radius: 7; color: mqttHostField.enabled ? root.panelColor : root.panelAltColor; border.color: mqttHostField.enabled ? root.warningColor : root.borderColor; border.width: 1 } }
                            TextField { id: mqttPortField; Layout.preferredWidth: 96; enabled: communicationsSettingsPanel.mqttEditable; inputMethodHints: Qt.ImhDigitsOnly; placeholderText: t("mqttPort"); color: root.textColor; placeholderTextColor: root.mutedText; background: Rectangle { radius: 7; color: mqttPortField.enabled ? root.panelColor : root.panelAltColor; border.color: mqttPortField.enabled ? root.warningColor : root.borderColor; border.width: 1 } }
                            TextField { id: mqttPrefixField; Layout.preferredWidth: 130; enabled: communicationsSettingsPanel.mqttEditable; placeholderText: t("mqttPrefix"); color: root.textColor; placeholderTextColor: root.mutedText; background: Rectangle { radius: 7; color: mqttPrefixField.enabled ? root.panelColor : root.panelAltColor; border.color: mqttPrefixField.enabled ? root.warningColor : root.borderColor; border.width: 1 } }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: opcuaSettingsColumn.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    opacity: communicationsSettingsPanel.opcuaEditable ? 1 : 0.56
                    border.color: communicationsSettingsPanel.opcuaEditable ? root.warningColor : root.borderColor
                    border.width: 1
                    Column {
                        id: opcuaSettingsColumn
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 11
                        spacing: 8
                        RowLayout { width: parent.width
                            Label { text: (blanky.appearanceMode === "monochrome" ? "↔ " : "\uD83D\uDD17 ") + t("opcuaSettings"); color: root.textColor; font.bold: true; font.pixelSize: 14; Layout.fillWidth: true }
                            MenuActionButton { text: communicationsSettingsPanel.opcuaEditable ? "\u2713" : "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 28; Layout.preferredHeight: 26; accentColor: communicationsSettingsPanel.opcuaEditable ? root.successColor : root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockCommunicationSetting"); onClicked: communicationsSettingsPanel.opcuaEditable = !communicationsSettingsPanel.opcuaEditable }
                        }
                        Label { text: t("opcuaHelp"); color: root.mutedText; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12 }
                        TextField { id: opcuaUrlField; width: parent.width; enabled: communicationsSettingsPanel.opcuaEditable; placeholderText: t("opcuaEndpoint"); color: root.textColor; placeholderTextColor: root.mutedText; background: Rectangle { radius: 7; color: opcuaUrlField.enabled ? root.panelColor : root.panelAltColor; border.color: opcuaUrlField.enabled ? root.warningColor : root.borderColor; border.width: 1 } }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: openAiSettingsColumn.implicitHeight + 22
                    radius: 12
                    color: root.panelAltColor
                    opacity: communicationsSettingsPanel.aiEditable ? 1 : 0.56
                    border.color: communicationsSettingsPanel.aiEditable ? root.warningColor : root.borderColor
                    border.width: 1
                    Column {
                        id: openAiSettingsColumn
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 11
                        spacing: 8
                        RowLayout { width: parent.width
                            Label { text: (blanky.appearanceMode === "monochrome" ? "✦ " : "\u2728 ") + t("openAiSettings"); color: root.textColor; font.bold: true; font.pixelSize: 14; Layout.fillWidth: true }
                            Label { text: blanky.openAiKeyConfigured ? t("apiKeyConfigured") : t("apiKeyMissing"); color: blanky.openAiKeyConfigured ? root.successColor : root.warningColor; font.bold: true; font.pixelSize: 12 }
                            MenuActionButton { text: communicationsSettingsPanel.aiEditable ? "\u2713" : "\u270E"; iconOnly: true; textPixelSize: 13; Layout.preferredWidth: 28; Layout.preferredHeight: 26; accentColor: communicationsSettingsPanel.aiEditable ? root.successColor : root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; toolTip: t("unlockCommunicationSetting"); onClicked: communicationsSettingsPanel.aiEditable = !communicationsSettingsPanel.aiEditable }
                        }
                        Label { text: t("openAiKeyHelp"); color: root.mutedText; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12 }
                        RowLayout { width: parent.width; spacing: 8
                            TextField { id: openAiKeyField; Layout.fillWidth: true; enabled: communicationsSettingsPanel.aiEditable; echoMode: TextInput.Password; placeholderText: t("openAiKeyPlaceholder"); color: root.textColor; placeholderTextColor: root.mutedText; background: Rectangle { radius: 7; color: openAiKeyField.enabled ? root.panelColor : root.panelAltColor; border.color: openAiKeyField.enabled ? root.warningColor : root.borderColor; border.width: 1 } }
                            MenuActionButton { text: t("applyApiKey"); Layout.preferredWidth: 110; Layout.preferredHeight: 34; enabled: communicationsSettingsPanel.aiEditable && openAiKeyField.text.length > 0; accentColor: root.successColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; onClicked: { blanky.setOpenAiApiKey(openAiKeyField.text); openAiKeyField.text = ""; communicationsSettingsPanel.aiEditable = false } }
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: 10
                    MenuActionButton { text: "\u21BA " + t("restoreCommunicationDefaults"); Layout.preferredWidth: 215; Layout.preferredHeight: 36; accentColor: root.warningColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; onClicked: { blanky.resetCommunicationSettings(); mqttHostField.text = blanky.mqttBrokerHost; mqttPortField.text = String(blanky.mqttBrokerPort); mqttPrefixField.text = blanky.mqttTopicPrefix; opcuaUrlField.text = blanky.opcuaUrl } }
                    Item { Layout.fillWidth: true }
                    MenuActionButton { text: "\u2713 " + t("applyCommunicationSettings"); Layout.preferredWidth: 170; Layout.preferredHeight: 36; accentColor: root.successColor; textColor: root.textColor; mutedText: root.mutedText; borderColor: root.borderColor; panelColor: root.panelColor; onClicked: { blanky.saveCommunicationSettings(mqttHostField.text, Number(mqttPortField.text), mqttPrefixField.text, opcuaUrlField.text); communicationsSettingsPanel.mqttEditable = false; communicationsSettingsPanel.opcuaEditable = false } }
                }
            }
        }
    }

    FileDialog {
        id: exportFileDialog
        property string exportKind: "events"
        property string exportFormat: "csv"
        property string exportEventView: "technical"
        title: t("saveExportFile")
        fileMode: FileDialog.SaveFile
        currentFolder: blanky.defaultExportFolder
        nameFilters: exportFormat === "pdf" ? ["PDF (*.pdf)"] : ["CSV (*.csv)"]
        onAccepted: {
            var file = selectedFile.toString()
            if (exportKind === "events")
                blanky.exportEventsTo(exportFormat, file, exportEventView)
            else
                communicationLogsPanel.showExportResult(blanky.exportCommunicationLogsTo(exportKind, exportFormat, file))
        }
    }

    CommunicationLogsPanel {
        id: communicationLogsPanel
        objectName: "communicationLogsPanel"
        controller: blanky
        width: Math.min(850, root.width - 24)
        height: Math.min(595, root.height - 24)
        panelColor: root.panelColor
        panelAltColor: root.panelAltColor
        borderColor: root.borderColor
        titleColor: root.textColor
        textColor: root.textColor
        mutedText: root.mutedText
        accentColor: root.accentColor
        successColor: root.successColor
        errorColor: root.errorColor
        textScale: root.textScale
        onOpening: { root.popupBackdropVisible = true; modalBackdrop.scheduleSnapshot() }
        onOpenedForBackdrop: modalBackdrop.scheduleSnapshot()
        onClosedForBackdrop: root.popupBackdropVisible = audioSettingsPanel.visible
        onExportRequested: function(channel, format) { root.chooseExportDestination(channel, format) }
    }

    Rectangle {
        id: accentGlow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 3
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.accentColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: 0.7
    }

    Behavior on color {
        ColorAnimation { duration: 180 }
    }
}
