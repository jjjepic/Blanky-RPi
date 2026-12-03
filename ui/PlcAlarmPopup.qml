import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

import "Translations.js" as I18n

Popup {
    id: alert

    required property ThemePalette themePalette
    required property string language
    required property string alarmState
    required property string noticedAt
    signal acknowledged()

    readonly property real textScale: themePalette.textScale
    readonly property int outerMargin: 16
    readonly property int sectionGap: 14
    readonly property string titleText: t("plcAlarmTitle")
    readonly property string stateText: t(alarmState === "active" ? "plcAlarmActive"
                                       : alarmState === "cleared" ? "plcAlarmCleared" : "plcAlarmUnconfirmed")

    function t(key, values) {
        return I18n.text(language, key, values)
    }

    parent: Overlay.overlay
    z: 300
    width: Math.min(Math.round(530 * textScale), parent.width - 2 * outerMargin)
    height: Math.min(parent.height - 2 * outerMargin,
                     messageBody.implicitHeight + acknowledgeButton.implicitHeight + sectionGap + 2 * padding)
    x: Math.round((parent.width - width) / 2)
    y: Math.min(Math.max(outerMargin, Math.round(parent.height * 0.14)), parent.height - outerMargin - height)
    padding: 18
    modal: false
    focus: true
    closePolicy: Popup.NoAutoClose
    onOpened: acknowledgeButton.forceActiveFocus(Qt.PopupFocusReason)

    background: Rectangle {
        radius: 16
        color: alert.themePalette.surface
        border.color: alert.themePalette.errorBorder
        border.width: 2
    }

    contentItem: ColumnLayout {
        spacing: alert.sectionGap
        Accessible.role: Accessible.AlertMessage
        Accessible.name: alert.titleText
        Accessible.description: alert.stateText + ". " + alert.t("plcAlarmGuidance")

        Flickable {
            id: messageScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: messageBody.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: messageBody
                width: messageScroll.width - 14
                spacing: 10

                RowLayout {
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: Math.round(40 * alert.textScale)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: 10
                        color: alert.themePalette.errorSurface
                        border.color: alert.themePalette.errorBorder
                        Accessible.ignored: true

                        Label {
                            anchors.centerIn: parent
                            text: "!"
                            color: alert.themePalette.errorText
                            font.pixelSize: Math.round(24 * alert.textScale)
                            font.bold: true
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        text: alert.titleText
                        color: alert.themePalette.textPrimary
                        font.pixelSize: Math.round(23 * alert.textScale)
                        font.bold: true
                        wrapMode: Text.Wrap
                    }
                }

                Label {
                    width: parent.width
                    padding: 10
                    text: alert.stateText
                    color: alert.alarmState === "active" ? alert.themePalette.errorText : alert.themePalette.textPrimary
                    font.pixelSize: Math.round(16 * alert.textScale)
                    font.bold: true
                    wrapMode: Text.Wrap
                    background: Rectangle {
                        radius: 8
                        color: alert.alarmState === "active" ? alert.themePalette.errorSurface : alert.themePalette.surfaceSecondary
                    }
                }

                Label {
                    width: parent.width
                    text: alert.t("plcAlarmDetected", { time: alert.noticedAt })
                    color: alert.themePalette.textSecondary
                    font.pixelSize: Math.round(13 * alert.textScale)
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    text: alert.t("plcAlarmGuidance")
                    color: alert.themePalette.textPrimary
                    font.pixelSize: Math.round(16 * alert.textScale)
                    wrapMode: Text.Wrap
                }
            }
        }

        Basic.Button {
            id: acknowledgeButton
            objectName: "acknowledgePlcAlarm"
            Layout.alignment: Qt.AlignRight
            Layout.maximumWidth: parent.width
            text: alert.t("plcAlarmAcknowledge")
            focusPolicy: Qt.StrongFocus
            hoverEnabled: true
            padding: 10
            leftPadding: 16
            rightPadding: 16
            implicitHeight: Math.max(44, implicitContentHeight + topPadding + bottomPadding)
            Accessible.description: alert.t("plcAlarmAcknowledgementHint")
            onClicked: alert.acknowledged()

            contentItem: Label {
                text: acknowledgeButton.text
                color: alert.themePalette.textPrimary
                font.pixelSize: Math.round(15 * alert.textScale)
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
            }

            background: Rectangle {
                radius: 9
                color: acknowledgeButton.hovered ? alert.themePalette.errorSurface : alert.themePalette.surfaceSecondary
                border.color: acknowledgeButton.activeFocus ? alert.themePalette.focus : alert.themePalette.errorBorder
                border.width: acknowledgeButton.activeFocus ? 3 : 1
            }
        }
    }
}
