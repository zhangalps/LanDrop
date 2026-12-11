import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property bool loading: false
    property bool canInsertToInput: true
    property string recognizedText: ""
    property string errorText: ""

    signal insertTextRequested(string text)
    signal translateRequested(string text)
    signal toastRequested(string message)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 480) - 48, 440)
    modal: true
    focus: true
    padding: 22

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.92; to: 1.0; duration: 210; easing.type: Easing.OutBack }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: 130; easing.type: Easing.InCubic }
    }

    function openLoading() {
        loading = true
        recognizedText = ""
        errorText = ""
        open()
    }

    function showResult(ok, text, err) {
        loading = false
        recognizedText = ok ? text : ""
        errorText = ok ? (text.length === 0 ? qsTr("未识别到文字内容") : "") : err
        resultArea.text = recognizedText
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
            text: qsTr("截图文字识别 (OCR)")
            color: dlg.theme.textPrimary
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 180
            radius: 14
            color: dlg.theme.inputBg
            border.width: 1
            border.color: dlg.theme.divider

            Text {
                anchors.centerIn: parent
                visible: dlg.loading || dlg.errorText.length > 0
                width: parent.width - 32
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                text: dlg.loading ? qsTr("正在调用系统 OCR 识别文字...") : dlg.errorText
                color: dlg.loading ? dlg.theme.accent : dlg.theme.textMuted
                font.pixelSize: 13
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 10
                visible: !dlg.loading && dlg.errorText.length === 0
                contentWidth: width
                contentHeight: resultArea.implicitHeight
                clip: true

                TextArea {
                    id: resultArea
                    width: parent.width
                    color: dlg.theme.textPrimary
                    font.pixelSize: 13
                    wrapMode: TextArea.Wrap
                    selectByMouse: true
                    background: null
                    padding: 4
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Button {
                Layout.preferredHeight: 38
                Layout.preferredWidth: 76
                text: qsTr("关闭")
                onClicked: dlg.close()
                background: Rectangle { radius: 12; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                contentItem: Text {
                    text: parent.text; color: dlg.theme.textBody; font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                enabled: !dlg.loading && resultArea.text.trim().length > 0
                text: qsTr("复制文字")
                onClicked: {
                    platformHelper.copyToClipboard(resultArea.text)
                    dlg.toastRequested(qsTr("已复制识别文字"))
                    dlg.close()
                }
                background: Rectangle {
                    radius: 12
                    color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg)
                }
                contentItem: Text {
                    text: parent.text; color: parent.enabled ? dlg.theme.accent : dlg.theme.textMuted
                    font.pixelSize: 13; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                enabled: !dlg.loading && resultArea.text.trim().length > 0
                text: qsTr("翻译")
                onClicked: {
                    dlg.close()
                    dlg.translateRequested(resultArea.text)
                }
                background: Rectangle {
                    radius: 12
                    color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg)
                }
                contentItem: Text {
                    text: parent.text; color: parent.enabled ? dlg.theme.accent : dlg.theme.textMuted
                    font.pixelSize: 13; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                id: insertBtn
                visible: dlg.canInsertToInput
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                enabled: !dlg.loading && resultArea.text.trim().length > 0
                text: qsTr("填入输入框")
                onClicked: {
                    dlg.insertTextRequested(resultArea.text)
                    dlg.close()
                }
                background: Rectangle {
                    radius: 12
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: insertBtn.enabled ? dlg.theme.accent : dlg.theme.divider }
                        GradientStop { position: 1.0; color: insertBtn.enabled ? dlg.theme.accentMid : dlg.theme.divider }
                    }
                }
                contentItem: Text {
                    text: insertBtn.text; color: insertBtn.enabled ? "#FFFFFF" : dlg.theme.textMuted
                    font.pixelSize: 13; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
