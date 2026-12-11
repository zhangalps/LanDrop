import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property string direction: "auto" // "auto" | "en2zh" | "zh2en"
    property string errorText: ""

    signal toastRequested(string message)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 620) - 48, 540)
    modal: true
    focus: true
    padding: 22

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 110; easing.type: Easing.InCubic }
    }

    function openManual() {
        errorText = ""
        open()
        sourceArea.forceActiveFocus()
    }

    function openWithText(text) {
        errorText = ""
        sourceArea.text = text
        outputArea.text = ""
        open()
        if (text.trim().length > 0) aiAssistant.translateText(text, dlg.direction)
        else sourceArea.forceActiveFocus()
    }

    Connections {
        target: aiAssistant
        function onTranslationFinished(ok, translatedText, err) {
            if (!dlg.visible) return
            if (ok) {
                dlg.errorText = ""
                outputArea.text = translatedText
            } else {
                dlg.errorText = err
            }
        }
    }

    background: Rectangle {
        radius: 20; color: dlg.theme.surfaceBg; border.width: 1; border.color: dlg.theme.divider
    }
    Overlay.modal: Rectangle { color: "#440F172A" }

    contentItem: ColumnLayout {
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true; spacing: 2
                Text { text: qsTr("本地中英翻译"); color: dlg.theme.textPrimary; font.pixelSize: 16; font.weight: Font.DemiBold }
                Text { text: qsTr("模型: ") + aiAssistant.translateModel + qsTr(" · 划词快捷键 Ctrl+Alt+T"); color: dlg.theme.textMuted; font.pixelSize: 11 }
            }
            Row {
                spacing: 4
                Repeater {
                    model: [
                        { key: "auto",  label: qsTr("自动") },
                        { key: "en2zh", label: qsTr("英→中") },
                        { key: "zh2en", label: qsTr("中→英") }
                    ]
                    delegate: Button {
                        id: dirBtn
                        readonly property bool selected: dlg.direction === modelData.key
                        height: 28; leftPadding: 10; rightPadding: 10; text: modelData.label
                        onClicked: dlg.direction = modelData.key
                        background: Rectangle {
                            radius: 8
                            color: dirBtn.selected ? dlg.theme.accentSoft : (dirBtn.hovered ? dlg.theme.divider : dlg.theme.inputBg)
                            border.width: dirBtn.selected ? 1 : 0; border.color: dlg.theme.accent
                        }
                        contentItem: Text {
                            text: dirBtn.text; color: dirBtn.selected ? dlg.theme.accent : dlg.theme.textBody
                            font.pixelSize: 12; font.weight: dirBtn.selected ? Font.Medium : Font.Normal
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 126; radius: 14
            color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider
            Flickable {
                anchors.fill: parent; anchors.margins: 10; clip: true
                contentWidth: width; contentHeight: sourceArea.implicitHeight
                TextArea {
                    id: sourceArea
                    width: parent.width
                    placeholderText: qsTr("输入或粘贴中文 / 英文文本（Ctrl+Enter 翻译）...")
                    placeholderTextColor: dlg.theme.textMuted
                    color: dlg.theme.textPrimary; font.pixelSize: 13
                    wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 4
                    Keys.onPressed: function(e) {
                        if ((e.modifiers & Qt.ControlModifier) && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) {
                            e.accepted = true
                            aiAssistant.translateText(sourceArea.text, dlg.direction)
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 136; radius: 14
            color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider
            Text {
                anchors.centerIn: parent
                visible: aiAssistant.busyTranslate || dlg.errorText.length > 0
                width: parent.width - 28; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                text: aiAssistant.busyTranslate ? qsTr("正在调用本地模型翻译...") : dlg.errorText
                color: aiAssistant.busyTranslate ? dlg.theme.accent : dlg.theme.dangerText
                font.pixelSize: 13
            }
            Flickable {
                anchors.fill: parent; anchors.margins: 10; clip: true
                visible: !aiAssistant.busyTranslate && dlg.errorText.length === 0
                contentWidth: width; contentHeight: outputArea.implicitHeight
                TextArea {
                    id: outputArea
                    width: parent.width
                    readOnly: true
                    placeholderText: qsTr("译文将显示在这里...")
                    placeholderTextColor: dlg.theme.textMuted
                    color: dlg.theme.textPrimary; font.pixelSize: 13
                    wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 4
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Button {
                Layout.preferredHeight: 36; Layout.preferredWidth: 76; text: qsTr("关闭")
                onClicked: dlg.close()
                background: Rectangle { radius: 10; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                contentItem: Text { text: parent.text; color: dlg.theme.textBody; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: outputArea.text.trim().length > 0
                text: qsTr("复制译文")
                onClicked: { platformHelper.copyToClipboard(outputArea.text); dlg.toastRequested(qsTr("已复制译文")) }
                background: Rectangle { radius: 10; color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg) }
                contentItem: Text { text: parent.text; color: parent.enabled ? dlg.theme.accent : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: !aiAssistant.busyTranslate && sourceArea.text.trim().length > 0
                text: aiAssistant.busyTranslate ? qsTr("翻译中...") : qsTr("开始翻译")
                onClicked: aiAssistant.translateText(sourceArea.text, dlg.direction)
                background: Rectangle {
                    radius: 10
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: parent.enabled ? dlg.theme.accent : dlg.theme.divider }
                        GradientStop { position: 1.0; color: parent.enabled ? dlg.theme.accentMid : dlg.theme.divider }
                    }
                }
                contentItem: Text { text: parent.text; color: parent.enabled ? "#FFFFFF" : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
    }
}
