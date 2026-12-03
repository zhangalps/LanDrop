import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property bool canSendToChat: false

    property string tempFilePath: ""
    property string targetDir: ""
    property string durationText: ""
    property string fileSizeText: ""
    property string resolutionText: ""

    signal savedAndSendRequested(string savedPath)
    signal toastRequested(string message)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 480) - 48, 440)
    modal: true
    focus: true
    padding: 22
    closePolicy: Popup.NoAutoClose

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.92; to: 1.0; duration: 210; easing.type: Easing.OutBack }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: 130; easing.type: Easing.InCubic }
    }

    function openForRecording(tmpPath, suggestedName, saveDir, durText, sizeText, pw, ph) {
        tempFilePath = tmpPath
        nameField.text = suggestedName
        targetDir = saveDir
        durationText = durText
        fileSizeText = sizeText
        resolutionText = pw + " × " + ph
        open()
        nameField.forceActiveFocus()
        nameField.selectAll()
    }

    FolderDialog {
        id: folderPicker
        title: qsTr("选择录屏保存文件夹")
        onAccepted: {
            var local = screenRecorder.localPathFromUrl(selectedFolder)
            if (local.length > 0) dlg.targetDir = local
        }
    }

    background: Rectangle {
        radius: 20
        color: dlg.theme.surfaceBg
        border.width: 1
        border.color: dlg.theme.divider
    }

    Overlay.modal: Rectangle { color: "#440F172A" }

    contentItem: ColumnLayout {
        spacing: 14

        Text {
            text: qsTr("录屏已完成")
            color: dlg.theme.textPrimary
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }

        // Recording Metadata Summary Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 14
            border.width: 1
            border.color: dlg.theme.bubbleBorder
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: dlg.theme.heroGradStart }
                GradientStop { position: 0.55; color: dlg.theme.heroGradMid }
                GradientStop { position: 1.0; color: dlg.theme.heroGradEnd }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16; anchors.rightMargin: 16
                spacing: 12

                Text { text: qsTr("时长 ") + dlg.durationText; color: dlg.theme.textPrimary; font.pixelSize: 13; font.weight: Font.Medium }
                Text { text: "·"; color: dlg.theme.textMuted; font.pixelSize: 13 }
                Text { text: dlg.resolutionText; color: dlg.theme.textBody; font.pixelSize: 13 }
                Item { Layout.fillWidth: true }
                Text { text: dlg.fileSizeText; color: dlg.theme.accent; font.pixelSize: 13; font.weight: Font.DemiBold }
            }
        }

        // File Name
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { text: qsTr("文件名称"); color: dlg.theme.textMuted; font.pixelSize: 12 }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 12
                color: dlg.theme.inputBg
                border.width: 1
                border.color: nameField.activeFocus ? dlg.theme.accent : dlg.theme.divider

                TextInput {
                    id: nameField
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: dlg.theme.textPrimary
                    font.pixelSize: 13
                    selectByMouse: true
                }
            }
        }

        // Save Location
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { text: qsTr("保存位置"); color: dlg.theme.textMuted; font.pixelSize: 12 }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 12
                    color: dlg.theme.inputBg
                    border.width: 1
                    border.color: dlg.theme.divider

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        text: dlg.targetDir
                        color: dlg.theme.textBody
                        font.pixelSize: 12
                        elide: Text.ElideMiddle
                    }
                }

                Button {
                    text: qsTr("更改...")
                    Layout.preferredHeight: 40
                    leftPadding: 14; rightPadding: 14
                    onClicked: folderPicker.open()
                    background: Rectangle { radius: 12; color: parent.hovered ? dlg.theme.divider : dlg.theme.badgeBg }
                    contentItem: Text {
                        text: parent.text; color: dlg.theme.textPrimary; font.pixelSize: 13
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        // Bottom Actions
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 8

            Button {
                Layout.preferredHeight: 38
                leftPadding: 14; rightPadding: 14
                text: qsTr("放弃")
                onClicked: {
                    screenRecorder.discardTempFile(dlg.tempFilePath)
                    dlg.tempFilePath = ""
                    dlg.close()
                }
                background: Rectangle { radius: 12; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                contentItem: Text {
                    text: parent.text; color: dlg.theme.dangerText; font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                text: qsTr("保存并打开")
                onClicked: {
                    var saved = screenRecorder.saveRecording(dlg.tempFilePath, dlg.targetDir, nameField.text)
                    dlg.tempFilePath = ""
                    dlg.close()
                    if (saved.length > 0) {
                        platformHelper.revealInFolder(saved)
                        dlg.toastRequested(qsTr("录屏已保存"))
                    } else {
                        dlg.toastRequested(qsTr("保存失败"))
                    }
                }
                background: Rectangle { radius: 12; color: parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg }
                contentItem: Text {
                    text: parent.text; color: dlg.theme.accent; font.pixelSize: 13; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                id: primarySaveBtn
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                text: dlg.canSendToChat ? qsTr("保存并发送") : qsTr("保存")
                onClicked: {
                    var saved = screenRecorder.saveRecording(dlg.tempFilePath, dlg.targetDir, nameField.text)
                    dlg.tempFilePath = ""
                    dlg.close()
                    if (saved.length > 0) {
                        if (dlg.canSendToChat) dlg.savedAndSendRequested(saved)
                        else dlg.toastRequested(qsTr("录屏已保存到 ") + dlg.targetDir)
                    } else {
                        dlg.toastRequested(qsTr("保存失败"))
                    }
                }
                background: Rectangle {
                    radius: 12
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: dlg.theme.accent }
                        GradientStop { position: 1.0; color: dlg.theme.accentMid }
                    }
                }
                contentItem: Text {
                    text: primarySaveBtn.text; color: "#FFFFFF"; font.pixelSize: 13; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
