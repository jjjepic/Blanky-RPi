import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Translations.js" as I18n

FloatingPanel {
    id: panel

    required property var controller
    property color panelAltColor: "#07111a"
    property color mutedText: "#9dd9ff"
    property color accentColor: "#63cbff"
    property color successColor: "#48d66b"
    property color errorColor: "#ff6b6b"
    property real textScale: 1
    property string channel: "microphone"
    property var rows: []
    property string exportMessage: ""
    property bool exportSucceeded: false
    readonly property var labels: ({
        microphone: "microphone", openai: "openai", opcua: "opcua", mqtt_phone: "mqttPhone"
    })
    readonly property var helpLabels: ({
        microphone: "commLogMicHelp", openai: "commLogOpenAiHelp",
        opcua: "commLogOpcUaHelp", mqtt_phone: "commLogMqttHelp"
    })
    signal exportRequested(string channel, string format)

    panelTitle: t("communicationLogs") + " | " + t(labels[channel])
    rememberPosition: false

    function t(key, args) {
        return I18n.text(controller.language, key, args)
    }

    function openChannel(kind) {
        channel = kind
        exportMessage = ""
        rows = controller.communicationLogRows(kind)
        open()
        history.positionViewAtBeginning()
    }

    function refreshRows() {
        var next = controller.communicationLogRows(channel)
        if (JSON.stringify(next) === JSON.stringify(rows))
            return
        var index = history.atYBeginning ? -1 : history.indexAt(0, history.contentY + 1)
        var entry = index < 0 ? null : rows[index]
        rows = next
        if (entry) {
            index = next.findIndex(function(row) { return row.time === entry.time && row.operation === entry.operation })
            if (index >= 0)
                history.positionViewAtIndex(index, ListView.Beginning)
        }
    }

    function showExportResult(ok) {
        exportSucceeded = ok
        exportMessage = t(ok ? "commLogSaved" : "commLogSaveError")
    }

    function metrics(row) {
        var fields = [
            ["capture_ms", "commLogCapture"], ["duration_ms", "commLogDuration"],
            ["queue_ms", "commLogQueue"], ["write_ms", "commLogWrite"], ["return_ms", "commLogReturn"],
            ["mqtt_processing_ms", "commLogMqttProcessing"]
        ]
        return fields.filter(function(pair) { return typeof row[pair[0]] === "number" })
                     .map(function(pair) { return panel.t(pair[1]) + ": " + row[pair[0]] + " ms" })
                     .join("   \u00b7   ")
    }

    Timer {
        interval: 800
        running: panel.visible
        repeat: true
        onTriggered: panel.refreshRows()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        Label {
            Layout.fillWidth: true
            text: panel.t(panel.helpLabels[panel.channel])
            wrapMode: Text.Wrap
            color: panel.mutedText
            font.pixelSize: Math.round(12 * panel.textScale)
        }

        Label {
            Layout.fillWidth: true
            text: panel.rows.length === 1 ? panel.t("communicationLogSingle")
                  : panel.t("communicationLogCount", { count: panel.rows.length })
            color: panel.textColor
            font.pixelSize: Math.round(11 * panel.textScale)
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: panel.panelAltColor
            border.color: panel.borderColor
            border.width: 1

            ListView {
                id: history
                objectName: "communicationLogList"
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                model: panel.rows
                spacing: 6
                activeFocusOnTab: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool hasRequestText: !!modelData.transcript
                    width: history.width - 14
                    height: entryContent.implicitHeight + (hasRequestText ? 24 : 16)
                    radius: 6
                    color: panel.panelColor
                    border.color: panel.borderColor
                    border.width: 1

                    ColumnLayout {
                        id: entryContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: hasRequestText ? 12 : 8
                        spacing: hasRequestText ? 7 : 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Label {
                                text: typeof modelData.mqtt_processing_ms === "number"
                                    ? modelData.time.replace("T", " ")
                                    : modelData.time.replace("T", " ").split(".")[0]
                                color: panel.mutedText
                                font.pixelSize: Math.round(11 * panel.textScale)
                            }
                            Label {
                                Layout.fillWidth: true
                                text: modelData.operation
                                color: panel.textColor
                                font.bold: true
                                font.pixelSize: Math.round(12 * panel.textScale)
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: modelData.status
                            color: panel.accentColor
                            font.bold: true
                            font.pixelSize: Math.round(11 * panel.textScale)
                            wrapMode: Text.Wrap
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: hasRequestText
                            text: hasRequestText ? "\"" + modelData.transcript + "\"" : ""
                            color: panel.textColor
                            font.pixelSize: Math.round(16 * panel.textScale)
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: hasRequestText && text.length > 0
                            text: modelData.action || ""
                            color: panel.textColor
                            font.pixelSize: Math.round(13 * panel.textScale)
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }

                        Label {
                            Layout.fillWidth: true
                            text: panel.metrics(modelData)
                            visible: text.length > 0
                            color: hasRequestText ? panel.mutedText : panel.textColor
                            font.pixelSize: Math.round(11 * panel.textScale)
                            wrapMode: Text.Wrap
                        }

                        Label {
                            Layout.fillWidth: true
                            text: modelData.detail
                            visible: !hasRequestText && text.length > 0
                            color: panel.mutedText
                            font.pixelSize: Math.round(11 * panel.textScale)
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                width: parent.width - 24
                visible: history.count === 0
                text: panel.t("communicationLogsEmpty")
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: panel.mutedText
                font.pixelSize: Math.round(13 * panel.textScale)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: panel.exportMessage
                color: panel.exportSucceeded ? panel.successColor : panel.errorColor
                font.pixelSize: Math.round(12 * panel.textScale)
                wrapMode: Text.Wrap
            }
            Repeater {
                model: ["csv", "pdf"]
                MenuActionButton {
                    required property string modelData
                    text: panel.t(modelData === "csv" ? "exportData" : "exportReport") + " (" + modelData.toUpperCase() + ")"
                    Layout.preferredWidth: Math.round(155 * panel.textScale)
                    Layout.preferredHeight: Math.round(36 * panel.textScale)
                    enabled: panel.rows.length > 0
                    accentColor: modelData === "csv" ? panel.successColor : panel.accentColor
                    textColor: panel.textColor
                    mutedText: panel.mutedText
                    borderColor: panel.borderColor
                    panelColor: panel.panelAltColor
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.onPressAction: clicked()
                    Keys.onReturnPressed: clicked()
                    Keys.onSpacePressed: clicked()
                    onClicked: panel.exportRequested(panel.channel, modelData)
                }
            }
        }
    }
}
