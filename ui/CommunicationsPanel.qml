import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Translations.js" as I18n

Rectangle {
    id: panel

    property var controller
    property string language: "pt"
    property bool dark: true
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
    property bool colorIndependent: false
    property color successSurface: "#0c3423"
    property color infoSurface: "#0b3040"
    property color warningSurface: "#382c0d"
    property color errorSurface: "#38161d"
    readonly property real readabilityScale: panel.controller ? panel.controller.appearanceTextScale : 1.0
    property var stateMap: ({})
    property var detailsMap: ({})
    signal logsRequested(string channel)
    readonly property bool compact: panel.height < 300
    readonly property int cardHeight: compact ? 47 : 58
    readonly property int contentSpacing: Math.round((compact ? 5 : 8) * (readabilityScale > 1 ? 1.10 : 1.0))

    function t(key) {
        return I18n.text(panel.language, key)
    }

    function parseStates(raw) {
        var out = {}
        var parts = String(raw || "").split("|")
        for (var i = 0; i < parts.length; i++) {
            var pair = parts[i].split("=")
            if (pair.length === 2)
                out[pair[0]] = pair[1]
        }
        return out
    }

    function stateFor(key) {
        return String(panel.stateMap[key] || "checking").trim()
    }

    function detailFor(key) {
        return String(panel.detailsMap[key] || "").trim()
    }

    function stateText(state) {
        if (state === "connected")
            return t("connected")
        if (state === "completed")
            return t("lastRequestOk")
        if (state === "communicating")
            return t("communicating")
        if (state === "standby")
            return t("standby")
        if (state === "silent")
            return t("noCommunication")
        if (state === "error")
            return t("error")
        if (state === "checking")
            return t("checking")
        return t("offline")
    }

    function stateColor(state) {
        if (state === "connected" || state === "completed")
            return panel.successColor
        if (state === "communicating")
            return panel.accentColor
        if (state === "standby")
            return panel.inactiveColor
        if (state === "silent")
            return panel.warningColor
        if (state === "checking")
            return panel.inactiveColor
        return panel.errorColor
    }

    function stateSurfaceColor(state) {
        if (panel.colorIndependent)
            return panel.panelAltColor
        if (state === "connected" || state === "completed")
            return panel.successSurface
        if (state === "communicating")
            return panel.infoSurface
        if (state === "standby" || state === "checking")
            return panel.panelColor
        if (state === "silent")
            return panel.warningSurface
        return panel.errorSurface
    }

    function stateGlyph(state) {
        if (state === "connected" || state === "completed")
            return "✓"
        if (state === "communicating")
            return "⇄"
        if (state === "standby")
            return "◷"
        if (state === "silent")
            return "!"
        if (state === "error")
            return "✕"
        if (state === "offline")
            return "✕"
        return "○"
    }

    Connections {
        target: panel.controller
        function onCommStatusCompactChanged() {
            panel.stateMap = panel.parseStates(panel.controller.commStatusCompact)
        }
        function onCommDetailsCompactChanged() {
            panel.detailsMap = panel.parseStates(panel.controller.commDetailsCompact)
        }
    }

    Component.onCompleted: {
        if (panel.controller)
            panel.stateMap = panel.parseStates(panel.controller.commStatusCompact)
        if (panel.controller)
            panel.detailsMap = panel.parseStates(panel.controller.commDetailsCompact)
    }

    color: panel.panelColor
    border.color: panel.borderColor
    border.width: 1
    radius: 10

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: panel.compact ? 7 : 10
        spacing: panel.contentSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
            Label {
                text: panel.t("communications").toUpperCase()
                color: panel.accentColor
                font.pixelSize: Math.round(14 * panel.readabilityScale)
                font.bold: true
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.borderColor }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            columnSpacing: panel.compact ? 14 : 18
            rowSpacing: panel.compact ? 12 : 16

            Repeater {
                model: [
                    { key: "microphone", icon: "🎙", label: panel.t("microphone") },
                    { key: "openai", icon: "✦", label: panel.t("openai") },
                    { key: "mqtt_phone", icon: "📱", label: panel.t("mqttPhone") },
                    { key: "opcua", icon: "🔗", label: panel.t("opcua") }
                ]

                Rectangle {
                    id: commCard
                    objectName: "communicationCard_" + modelData.key
                    readonly property string communicationStatus: panel.stateFor(modelData.key)
                    readonly property color stateAccent: panel.stateColor(communicationStatus)
                    readonly property bool strongHover: cardMouse.containsMouse && panel.controller && panel.controller.hoverAnimationsEnabled
                    readonly property real hoverLuminance: 0.2126 * stateAccent.r + 0.7152 * stateAccent.g + 0.0722 * stateAccent.b
                    readonly property color hoverText: hoverLuminance > 0.62 ? "#101010" : "#ffffff"
                    Layout.column: (modelData.key === "openai" || modelData.key === "mqtt_phone") ? 1 : 0
                    Layout.row: (modelData.key === "mqtt_phone" || modelData.key === "opcua") ? 1 : 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: panel.compact ? 62 : 70
                    Layout.minimumHeight: panel.compact ? 58 : 66
                    radius: 9
                    color: strongHover ? stateAccent : (cardMouse.containsMouse ? panel.panelColor : panel.panelAltColor)
                    border.color: activeFocus ? panel.accentColor : strongHover ? Qt.lighter(stateAccent, 1.12) : stateAccent
                    border.width: activeFocus || strongHover ? 2 : 1
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label + " · " + panel.stateText(communicationStatus)
                    Accessible.description: panel.t("openCommunicationLogs")
                    Accessible.onPressAction: panel.logsRequested(modelData.key)
                    Keys.onReturnPressed: panel.logsRequested(modelData.key)
                    Keys.onSpacePressed: panel.logsRequested(modelData.key)
                    Behavior on color { ColorAnimation { duration: 140 } }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: panel.compact ? 9 : 12
                        anchors.rightMargin: panel.compact ? 9 : 12
                        anchors.topMargin: panel.compact ? 6 : 8
                        anchors.bottomMargin: panel.compact ? 6 : 8
                        spacing: panel.compact ? 3 : 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: panel.compact ? 4 : 6

                            Rectangle {
                                Layout.preferredWidth: panel.compact ? 28 : 34
                                Layout.preferredHeight: width
                                radius: width / 2
                                color: panel.stateSurfaceColor(communicationStatus)
                                border.color: panel.stateColor(communicationStatus)
                                border.width: 1

                                SymbolIcon {
                                    anchors.centerIn: parent
                                    visible: modelData.key === "microphone"
                                    width: Math.round((panel.compact ? 18 : 21) * panel.readabilityScale)
                                    height: width
                                    kind: "microphone"
                                    iconColor: panel.stateColor(communicationStatus)
                                }

                                Label {
                                    visible: modelData.key !== "microphone"
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    color: panel.stateColor(communicationStatus)
                                    font.pixelSize: Math.round((panel.compact ? 15 : 18) * panel.readabilityScale)
                                }
                            }

                            Label {
                                text: modelData.label.toUpperCase()
                                color: commCard.strongHover ? commCard.hoverText : panel.textColor
                                font.pixelSize: Math.round((panel.compact ? 11 : 13) * panel.readabilityScale)
                                font.bold: true
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                verticalAlignment: Text.AlignVCenter
                            }

                            Rectangle {
                                objectName: "commBadge_" + modelData.key
                                Layout.preferredHeight: panel.compact ? 24 : 28
                                Layout.preferredWidth: Math.min(commCard.width * 0.60, stateLabel.implicitWidth + (panel.compact ? 18 : 22))
                                radius: 7
                                color: panel.stateSurfaceColor(communicationStatus)
                                border.color: panel.stateColor(communicationStatus)
                                border.width: 1

                                Label {
                                    id: stateLabel
                                    objectName: "commBadgeText_" + modelData.key
                                    anchors.centerIn: parent
                                    text: panel.stateGlyph(communicationStatus) + " " + panel.stateText(communicationStatus).toUpperCase()
                                    color: panel.stateColor(communicationStatus)
                                    font.pixelSize: Math.round((panel.compact ? 9 : 10) * panel.readabilityScale)
                                    font.bold: true
                                    elide: Text.ElideRight
                                    width: parent.width - 10
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: panel.compact ? 4 : 6
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: commCard.strongHover ? commCard.hoverText : commCard.stateAccent
                            opacity: panel.dark ? 0.72 : 0.58
                        }

                        Label {
                            text: panel.detailFor(modelData.key)
                            color: commCard.strongHover ? commCard.hoverText : panel.mutedText
                            font.pixelSize: Math.round((panel.compact ? 11 : 12) * panel.readabilityScale)
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.logsRequested(modelData.key)
                    }
                }
            }

        }
    }
}
