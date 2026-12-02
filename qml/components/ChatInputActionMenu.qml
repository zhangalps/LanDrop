import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: actionMenu
    required property QtObject theme
    property bool hasText: false

    signal pasteRequested()
    signal copyRequested()
    signal selectAllRequested()
    signal clearRequested()

    y: -height - 8
    padding: 4
    modal: false
    focus: false
    closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

    background: Rectangle {
        radius: 14
        color: actionMenu.theme.surfaceBg
        border.width: 1
        border.color: actionMenu.theme.divider
    }

    contentItem: Row {
        spacing: 2

        Button {
            text: qsTr("粘贴")
            height: 34
            leftPadding: 14; rightPadding: 14
            focusPolicy: Qt.NoFocus
            onClicked: { actionMenu.pasteRequested(); actionMenu.close() }
            background: Rectangle { radius: 10; color: parent.hovered ? actionMenu.theme.pageBg : "transparent" }
            contentItem: Text {
                text: parent.text; color: actionMenu.theme.accent; font.pixelSize: 13; font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }

        Rectangle { width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter; color: actionMenu.theme.divider }

        Button {
            text: qsTr("复制")
            height: 34
            leftPadding: 14; rightPadding: 14
            focusPolicy: Qt.NoFocus
            enabled: actionMenu.hasText
            onClicked: { actionMenu.copyRequested(); actionMenu.close() }
            background: Rectangle { radius: 10; color: parent.hovered ? actionMenu.theme.pageBg : "transparent" }
            contentItem: Text {
                text: parent.text; color: parent.enabled ? actionMenu.theme.textPrimary : actionMenu.theme.textMuted
                font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }

        Rectangle { width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter; color: actionMenu.theme.divider }

        Button {
            text: qsTr("全选")
            height: 34
            leftPadding: 14; rightPadding: 14
            focusPolicy: Qt.NoFocus
            enabled: actionMenu.hasText
            onClicked: { actionMenu.selectAllRequested(); actionMenu.close() }
            background: Rectangle { radius: 10; color: parent.hovered ? actionMenu.theme.pageBg : "transparent" }
            contentItem: Text {
                text: parent.text; color: parent.enabled ? actionMenu.theme.textPrimary : actionMenu.theme.textMuted
                font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }

        Rectangle { width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter; color: actionMenu.theme.divider }

        Button {
            text: qsTr("清空")
            height: 34
            leftPadding: 14; rightPadding: 14
            focusPolicy: Qt.NoFocus
            enabled: actionMenu.hasText
            onClicked: { actionMenu.clearRequested(); actionMenu.close() }
            background: Rectangle { radius: 10; color: parent.hovered ? actionMenu.theme.pageBg : "transparent" }
            contentItem: Text {
                text: parent.text; color: parent.enabled ? actionMenu.theme.dangerText : actionMenu.theme.textMuted
                font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
