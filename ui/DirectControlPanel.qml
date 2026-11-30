import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Translations.js" as I18n

Rectangle {
    id: panel

    property var controller
    property string language: "pt"
    property bool dark: true
    property bool monochrome: false
    property color panelColor: "#091722"
    property color panelAltColor: "#07111a"
    property color borderColor: "#1f6fa8"
    property color textColor: "#def2ff"
    property color mutedText: "#9dd9ff"
    property color accentColor: "#63cbff"
    property color successColor: "#48d66b"
    property color warningColor: "#f8c25d"
    property color errorColor: "#ff6b6b"
    property color inactiveColor: "#8fa8b8"
    property bool expandedView: false
    readonly property real readabilityScale: panel.controller ? panel.controller.appearanceTextScale : 1.0
    property var stateMap: ({})
    readonly property bool systemStarted: stateValue("start") === 1
    readonly property bool manualAvailable: stateValue("mode_manual") === 1
    readonly property bool automaticMode: stateValue("mode_fast") === 1 || stateValue("mode_ideal") === 1
    readonly property bool manualControlsEnabled: systemStarted && manualAvailable && !automaticMode
        && startRequested && workflowValue("mode_manual") === 1
    readonly property bool modeChangeActive: stateValue("mode_change") === 1
    readonly property bool modeRequestPending: pending("mode_fast") || pending("mode_ideal")
        || pending("mode_manual") || pending("mode_change")
    readonly property bool startRequested: workflowValue("start") === 1
    readonly property bool modeSelected: workflowValue("mode_fast") === 1
        || workflowValue("mode_ideal") === 1 || workflowValue("mode_manual") === 1
    readonly property bool modeChangeRequested: workflowValue("mode_change") === 1
    readonly property bool canSelectMode: startRequested && !modeRequestPending && (!modeSelected || modeChangeRequested)
    readonly property bool canRequestModeChange: startRequested && !modeRequestPending && modeSelected && !modeChangeRequested
    readonly property color fastModeColor: warningColor
    readonly property color idealModeColor: accentColor
    readonly property color manualModeColor: successColor
    readonly property color changeModeColor: accentColor
    // Compact the geometry before enlarged text can push the lower controls out.
    readonly property bool compact: panel.height < Math.round(500 * readabilityScale)
    readonly property int sectionSpacing: Math.round((compact ? 4 : 8) * (readabilityScale > 1 ? 1.10 : 1.0))
    readonly property int blockMargin: Math.round((compact ? 7 : 10) * (readabilityScale > 1 ? 1.08 : 1.0))
    readonly property real actionButtonHeight: compact
        ? Math.max(
            readabilityScale > 1 ? 44 : 38,
            Math.min(
                readabilityScale > 1 ? 48 : 42,
                Math.floor((panel.height - Math.round(150 * readabilityScale)) / 5)
            )
        )
        : Math.max(42, Math.min(expandedView ? 66 : (readabilityScale > 1 ? 62 : 58), Math.floor((panel.height - 180) / 5)))

    function t(key, values) {
        return I18n.text(panel.language, key, values)
    }

    function stateValue(key) {
        return panel.stateMap[key] === undefined ? -1 : Number(panel.stateMap[key])
    }

    function pending(key) {
        return panel.stateMap["pending_" + key] === 1
    }

    function workflowValue(key) {
        var value = panel.stateMap["workflow_" + key]
        return value === undefined ? stateValue(key) : Number(value)
    }

    function controllable(key) {
        return panel.manualControlsEnabled && !pending(key)
    }

    component ComponentStatusButton: ManualCommandButton {
        monitorOnly: !panel.manualControlsEnabled
        monitorHint: panel.t(panel.automaticMode ? "automaticMonitorHint" : "manualControlLockedHint")
    }

    function toggleCommand(key, onCommand, offCommand) {
        return stateValue(key) === 1 ? offCommand : onCommand
    }

    function cylinderAdvanceInactive(key) {
        return stateValue(key) === 0 || (stateValue("start") >= 0 && panel.stateMap["inactive_" + key] === 1)
    }

    function toggleStateText(key, onText, offText) {
        if (pending(key))
            return t("awaitingConfirmation")
        if ((key === "cyl_c" || key === "cyl_d") && cylinderAdvanceInactive(key))
            return offText
        if (stateValue(key) < 0)
            return t("unconfirmedShort")
        return stateValue(key) === 1 ? onText : offText
    }

    function activeModeText() {
        if (stateValue("mode_fast") < 0)
            return "? " + t("unconfirmed")
        if (stateValue("mode_fast") === 1)
            return "▶ " + t("fast")
        if (stateValue("mode_ideal") === 1)
            return "▶ " + t("ideal")
        if (stateValue("mode_manual") === 1)
            return "✓ " + t("manual")
        if (stateValue("mode_change") === 1)
            return "! " + t("change")
        return "○ " + t("inactive")
    }

    function activeModeColor() {
        if (stateValue("mode_fast") === 1)
            return fastModeColor
        if (stateValue("mode_ideal") === 1)
            return idealModeColor
        if (stateValue("mode_manual") === 1)
            return manualModeColor
        if (stateValue("mode_change") === 1)
            return changeModeColor
        return panel.mutedText
    }

    function modeInfo() {
        return { text: activeModeText(), color: activeModeColor() }
    }

    function systemInfo() {
        if (stateValue("system_error") === 1)
            return { text: "! " + t("plcError"), color: panel.errorColor }
        if (stateValue("start") < 0)
            return { text: "? " + t("unconfirmed"), color: panel.warningColor }
        if (stateValue("start") !== 1)
            return { text: "○ " + t("stopped"), color: panel.inactiveColor }
        if (stateValue("mode_change") === 1)
            return { text: "! " + t("waitingMode"), color: panel.warningColor }
        if (stateValue("mode_manual") === 1)
            return { text: "✓ " + t("manualActive"), color: activeModeColor() }
        if (stateValue("mode_fast") === 1)
            return { text: "▶ " + t("fastRunning"), color: activeModeColor() }
        if (stateValue("mode_ideal") === 1)
            return { text: "▶ " + t("idealRunning"), color: activeModeColor() }
        return { text: "✓ " + t("running"), color: panel.successColor }
    }

    function processInfo() {
        if (stateValue("start") < 0)
            return { text: t("unconfirmed"), color: panel.warningColor }
        if (stateValue("start") !== 1)
            return { text: t("awaitingStart"), color: panel.mutedText }
        if (stateValue("mode_change") === 1)
            return { text: t("chooseMode"), color: activeModeColor() }
        if (stateValue("mode_manual") === 1)
            return { text: t("awaitingCommand"), color: activeModeColor() }
        if (stateValue("mode_fast") === 1)
            return { text: t("fastCycleActive"), color: activeModeColor() }
        if (stateValue("mode_ideal") === 1)
            return { text: t("idealCycleActive"), color: activeModeColor() }
        return { text: t("selectMode"), color: panel.warningColor }
    }

    color: panel.panelColor
    clip: true
    border.color: panel.borderColor
    border.width: 1
    radius: 10

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: panel.compact ? 7 : 10
        spacing: panel.sectionSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
            Label {
                text: panel.t("operationPanel").toUpperCase()
                    + (panel.controller && panel.controller.controlMode === "test" ? (panel.language === "pt" ? " · TESTE LOCAL" : " · LOCAL TEST") : "")
                color: panel.controller && panel.controller.controlMode === "test" ? panel.warningColor : panel.accentColor
                font.pixelSize: Math.round(14 * panel.readabilityScale)
                font.bold: true
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            spacing: panel.compact ? 7 : 12

            Rectangle {
                id: generalBlock
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: panel.panelAltColor
                border.color: panel.borderColor
                border.width: 1
                radius: 9

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: panel.blockMargin
                    spacing: panel.sectionSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
                        Label {
                            text: panel.t("generalControl")
                            color: panel.accentColor
                            font.pixelSize: Math.round(14 * panel.readabilityScale)
                            font.bold: true
                        }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
                    }

                    Label { text: panel.t("system"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    ManualCommandButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: panel.actionButtonHeight
                        commandEnabled: panel.startRequested || !panel.pending("start")
                        label: panel.startRequested ? panel.t("stopAction") : panel.t("startAction")
                        singleLineTitle: true
                        centeredContent: true
                        iconText: panel.startRequested ? "\u23F9" : "\u25B6"
                        command: panel.startRequested ? "STOP" : "START"
                        active: panel.stateValue("start") === 1
                        stateUnknown: panel.stateValue("start") < 0
                        statePending: panel.pending("start")
                        stateText: panel.toggleStateText("start", "ON", "OFF")
                        iconColor: active ? panel.successColor : panel.inactiveColor
                        textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor
                        onTriggered: function(command) { panel.controller.submitButtonCommand(command) }
                    }

                    Label { text: panel.t("modes"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: panel.compact ? 5 : 8

                        Row {
                            Layout.fillWidth: true
                            Layout.preferredHeight: panel.actionButtonHeight
                            spacing: panel.compact ? 5 : 8

                            ManualCommandButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.canSelectMode; label: panel.t("fast"); iconText: panel.monochrome ? "▶" : "\u26A1"; command: "MODE_FAST"; active: panel.stateValue("mode_fast") === 1; stateUnknown: panel.stateValue("mode_fast") < 0; statePending: panel.pending("mode_fast"); stateText: panel.toggleStateText("mode_fast", "ON", "OFF"); iconColor: panel.fastModeColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                            ManualCommandButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.canSelectMode; label: panel.t("ideal"); iconText: panel.monochrome ? "◎" : "\uD83C\uDFAF"; command: "MODE_IDEAL"; active: panel.stateValue("mode_ideal") === 1; stateUnknown: panel.stateValue("mode_ideal") < 0; statePending: panel.pending("mode_ideal"); stateText: panel.toggleStateText("mode_ideal", "ON", "OFF"); iconColor: panel.idealModeColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                            ManualCommandButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.canSelectMode; label: panel.t("manual"); iconText: panel.monochrome ? "☷" : "\uD83D\uDD79"; command: "MODE_MANUAL"; active: panel.stateValue("mode_manual") === 1; stateUnknown: panel.stateValue("mode_manual") < 0; statePending: panel.pending("mode_manual"); stateText: panel.toggleStateText("mode_manual", "ON", "OFF"); iconColor: panel.manualModeColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        }

                        ManualCommandButton { Layout.fillWidth: true; Layout.preferredHeight: panel.actionButtonHeight; commandEnabled: panel.canRequestModeChange; centeredContent: true; label: panel.t("change"); iconText: "\u21C4"; command: "MODE_UNSPEC"; active: panel.modeChangeActive; stateUnknown: panel.stateValue("mode_change") < 0; statePending: panel.pending("mode_change"); stateText: panel.toggleStateText("mode_change", "ON", "OFF"); iconColor: panel.changeModeColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                    }

                    StatusMonitor {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: Math.round(5 * panel.readabilityScale)
                        Layout.minimumHeight: Math.round((panel.compact ? 136 : 140) * panel.readabilityScale)
                        running: panel.systemStarted
                        textScale: panel.readabilityScale
                        title: panel.t("systemMonitor") + (panel.controller && panel.controller.controlMode === "test" ? " · LOCAL" : "")
                        modeLabel: panel.t("activeMode")
                        systemLabel: panel.t("systemState")
                        processLabel: panel.t("process")
                        modeText: panel.modeInfo().text
                        systemText: panel.systemInfo().text
                        processText: panel.processInfo().text
                        modeTone: panel.modeInfo().color
                        systemTone: panel.systemInfo().color
                        processTone: panel.processInfo().color
                        panelColor: panel.panelColor
                        accentColor: panel.accentColor
                        successColor: panel.successColor
                        inactiveColor: panel.inactiveColor
                        textColor: panel.textColor
                        mutedText: panel.mutedText
                    }
                }
            }

            Rectangle {
                id: manualBlock
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: panel.panelAltColor
                border.color: panel.manualControlsEnabled ? panel.successColor : panel.borderColor
                border.width: panel.manualControlsEnabled ? 2 : 1
                radius: 9

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: panel.blockMargin
                    spacing: panel.sectionSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
                        Label {
                            text: panel.t(panel.automaticMode ? "componentMonitor" : "manualControl")
                            color: panel.manualControlsEnabled ? panel.successColor : panel.mutedText
                            font.pixelSize: Math.round(14 * panel.readabilityScale)
                            font.bold: true
                        }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
                    }

                    Label { text: panel.t("lights"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    Row {
                        Layout.fillWidth: true
                        Layout.preferredHeight: panel.actionButtonHeight
                        spacing: panel.compact ? 5 : 8

                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; height: panel.actionButtonHeight; commandEnabled: panel.controllable("light_green"); label: panel.t("greenLight"); iconText: "\u25CF"; command: panel.toggleCommand("light_green", "GREEN_ON", "GREEN_OFF"); active: panel.stateValue("light_green") === 1; stateUnknown: panel.stateValue("light_green") < 0; statePending: panel.pending("light_green"); stateText: panel.toggleStateText("light_green", "ON", "OFF"); iconColor: active ? panel.successColor : panel.inactiveColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; height: panel.actionButtonHeight; commandEnabled: panel.controllable("light_red"); label: panel.t("redLight"); iconText: "\u25CF"; command: panel.toggleCommand("light_red", "RED_ON", "RED_OFF"); active: panel.stateValue("light_red") === 1; stateUnknown: panel.stateValue("light_red") < 0; statePending: panel.pending("light_red"); stateText: panel.toggleStateText("light_red", "ON", "OFF"); iconColor: active ? panel.errorColor : panel.inactiveColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                    }

                    Label { text: panel.t("cylinders"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    Flow {
                        property real controlButtonHeight: panel.actionButtonHeight
                        Layout.fillWidth: true
                        spacing: panel.compact ? 5 : 8

                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; commandEnabled: panel.controllable("cyl_a"); label: panel.t("cylinder", { letter: "A" }); iconText: "\u25B0"; command: panel.toggleCommand("cyl_a", "CYL_A_EXTEND", "CYL_A_RETRACT"); active: panel.stateValue("cyl_a") === 1; stateUnknown: panel.stateValue("cyl_a") < 0; statePending: panel.pending("cyl_a"); stateText: panel.toggleStateText("cyl_a", panel.t("forward"), panel.t("backward")); iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; commandEnabled: panel.controllable("cyl_b"); label: panel.t("cylinder", { letter: "B" }); iconText: "\u25B0"; command: panel.toggleCommand("cyl_b", "CYL_B_EXTEND", "CYL_B_RETRACT"); active: panel.stateValue("cyl_b") === 1; stateUnknown: panel.stateValue("cyl_b") < 0; statePending: panel.pending("cyl_b"); stateText: panel.toggleStateText("cyl_b", panel.t("forward"), panel.t("backward")); iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; commandEnabled: panel.controllable("cyl_c") && panel.stateValue("cyl_c") !== 1; label: panel.t("cylinder", { letter: "C" }); iconText: "\u25B0"; command: "CYL_C_EXTEND"; active: panel.stateValue("cyl_c") === 1; stateUnknown: panel.stateValue("cyl_c") < 0 && !panel.cylinderAdvanceInactive("cyl_c"); statePending: panel.pending("cyl_c"); stateText: panel.toggleStateText("cyl_c", panel.t("forward"), "OFF"); toolTip: panel.cylinderAdvanceInactive("cyl_c") ? panel.t("inactiveCylinderHint") : ""; iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; commandEnabled: panel.controllable("cyl_d") && panel.stateValue("cyl_d") !== 1; label: panel.t("cylinder", { letter: "D" }); iconText: "\u25B0"; command: "CYL_D_EXTEND"; active: panel.stateValue("cyl_d") === 1; stateUnknown: panel.stateValue("cyl_d") < 0 && !panel.cylinderAdvanceInactive("cyl_d"); statePending: panel.pending("cyl_d"); stateText: panel.toggleStateText("cyl_d", panel.t("forward"), "OFF"); toolTip: panel.cylinderAdvanceInactive("cyl_d") ? panel.t("inactiveCylinderHint") : ""; iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                    }

                    Label { text: panel.t("motors"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    Row {
                        Layout.fillWidth: true
                        Layout.preferredHeight: panel.actionButtonHeight
                        spacing: panel.compact ? 5 : 8

                        ComponentStatusButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.controllable("motor_1"); singleLineTitle: true; label: panel.t("motor", { number: 1 }); iconText: "\u2699"; command: panel.toggleCommand("motor_1", "MOTOR_1_ON", "MOTOR_1_OFF"); active: panel.stateValue("motor_1") === 1; stateUnknown: panel.stateValue("motor_1") < 0; statePending: panel.pending("motor_1"); stateText: panel.toggleStateText("motor_1", "ON", "OFF"); iconColor: active ? panel.accentColor : panel.inactiveColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.controllable("motor_2"); singleLineTitle: true; label: panel.t("motor", { number: 2 }); iconText: "\u2699"; command: panel.toggleCommand("motor_2", "MOTOR_2_ON", "MOTOR_2_OFF"); active: panel.stateValue("motor_2") === 1; stateUnknown: panel.stateValue("motor_2") < 0; statePending: panel.pending("motor_2"); stateText: panel.toggleStateText("motor_2", "ON", "OFF"); iconColor: active ? panel.accentColor : panel.inactiveColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing * 2) / 3; height: panel.actionButtonHeight; commandEnabled: panel.controllable("motor_3"); singleLineTitle: true; label: panel.t("motor", { number: 3 }); iconText: "\u2699"; command: panel.toggleCommand("motor_3", "MOTOR_3_ON", "MOTOR_3_OFF"); active: panel.stateValue("motor_3") === 1; stateUnknown: panel.stateValue("motor_3") < 0; statePending: panel.pending("motor_3"); stateText: panel.toggleStateText("motor_3", "ON", "OFF"); iconColor: active ? panel.accentColor : panel.inactiveColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                    }

                    Label { text: panel.t("robot"); color: panel.mutedText; font.bold: true; font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale); horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                    Row {
                        Layout.fillWidth: true
                        Layout.preferredHeight: panel.actionButtonHeight
                        spacing: panel.compact ? 5 : 8

                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; height: panel.actionButtonHeight; commandEnabled: panel.controllable("robot_metal") && !active; label: panel.t("robotMetal"); iconText: panel.monochrome ? "▣" : "\uD83E\uDD16"; command: "ROBOT_TO_METAL"; active: panel.stateValue("robot_metal") === 1; stateUnknown: panel.stateValue("robot_metal") < 0; statePending: panel.pending("robot_metal"); stateText: panel.toggleStateText("robot_metal", "ON", "OFF"); toolTip: panel.language === "pt" ? "Recolha manual no Tapete 2" : "Manual pickup on Conveyor 2"; iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                        ComponentStatusButton { width: (parent.width - parent.spacing) / 2; height: panel.actionButtonHeight; commandEnabled: panel.controllable("robot_nonmetal") && !active; label: panel.t("robotNonMetal"); iconText: panel.monochrome ? "▣" : "\uD83E\uDD16"; command: "ROBOT_TO_NONMETAL"; active: panel.stateValue("robot_nonmetal") === 1; stateUnknown: panel.stateValue("robot_nonmetal") < 0; statePending: panel.pending("robot_nonmetal"); stateText: panel.toggleStateText("robot_nonmetal", "ON", "OFF"); toolTip: panel.language === "pt" ? "Recolha manual no Tapete 3" : "Manual pickup on Conveyor 3"; iconColor: panel.accentColor; textColor: panel.textColor; mutedText: panel.mutedText; borderColor: panel.borderColor; panelColor: panel.panelAltColor; onTriggered: function(command) { panel.controller.submitButtonCommand(command) } }
                    }
                }
            }
        }
    }
}
