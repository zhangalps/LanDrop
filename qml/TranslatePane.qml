import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: trPane
    required property QtObject theme
    property string direction: "auto" // "auto" | "en2zh" | "zh2en"
    property string errorText: ""

    signal toastRequested(string message)

    function openWithText(text) {
        errorText = ""
        sourceArea.text = text
        outputArea.text = ""
        if (text.trim().length > 0) aiAssistant.translateText(text, trPane.direction)
        else sourceArea.forceActiveFocus()
    }

    Connections {
        target: aiAssistant
        function onTranslationFinished(ok, translatedText, err) {
            if (!trPane.visible) return
            if (ok) {
                trPane.errorText = ""
                outputArea.text = translatedText
            } else {
                trPane.errorText = err
            }
        }
        function onModelTestFinished(role, modelName, ok, message) {
            if (role === "translate") trPane.toastRequested(message)
        }
    }

    color: trPane.theme.pageBg

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Bar
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 58
            color: trPane.theme.surfaceBg
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 18; spacing: 10
                Text { text: qsTr("本地中英翻译"); color: trPane.theme.textPrimary; font.pixelSize: 15; font.weight: Font.DemiBold }
                ModelSelectCombo {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 140
                    Layout.maximumWidth: 240
                    theme: trPane.theme
                    selectedModel: aiAssistant.translateModel
                    availableModels: aiAssistant.availableModels
                    onModelChosen: function(m) { aiAssistant.setTranslateModel(m) }
                }
                Button {
                    text: aiAssistant.testingTranslateModel ? qsTr("测试中...") : qsTr("测试")
                    enabled: !aiAssistant.testingTranslateModel
                    Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                    onClicked: aiAssistant.testTranslateModel()
                    background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.accentSoft : trPane.theme.inputBg }
                    contentItem: Text { text: parent.text; color: trPane.theme.accent; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 6
                    Repeater {
                        model: [
                            { key: "auto",  label: qsTr("自动识别") },
                            { key: "en2zh", label: qsTr("英 → 中") },
                            { key: "zh2en", label: qsTr("中 → 英") }
                        ]
                        delegate: Button {
                            id: dirBtn
                            readonly property bool selected: trPane.direction === modelData.key
                            height: 32; leftPadding: 12; rightPadding: 12; text: modelData.label
                            onClicked: trPane.direction = modelData.key
                            background: Rectangle {
                                radius: 10
                                color: dirBtn.selected ? trPane.theme.accentSoft : (dirBtn.hovered ? trPane.theme.divider : trPane.theme.inputBg)
                                border.width: dirBtn.selected ? 1 : 0; border.color: trPane.theme.accent
                            }
                            contentItem: Text {
                                text: dirBtn.text; color: dirBtn.selected ? trPane.theme.accent : trPane.theme.textBody
                                font.pixelSize: 12; font.weight: dirBtn.selected ? Font.Medium : Font.Normal
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
                Button {
                    enabled: !aiAssistant.busyTranslate && sourceArea.text.trim().length > 0
                    text: aiAssistant.busyTranslate ? qsTr("翻译中...") : qsTr("开始翻译")
                    Layout.preferredHeight: 34; leftPadding: 16; rightPadding: 16
                    onClicked: aiAssistant.translateText(sourceArea.text, trPane.direction)
                    background: Rectangle {
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: parent.enabled ? trPane.theme.accent : trPane.theme.divider }
                            GradientStop { position: 1.0; color: parent.enabled ? trPane.theme.accentMid : trPane.theme.divider }
                        }
                    }
                    contentItem: Text { text: parent.text; color: parent.enabled ? "#FFFFFF" : trPane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
            }
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: trPane.theme.divider }
        }

        // Split Source & Translation Areas
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.margins: 14; spacing: 14

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
                radius: 16; color: trPane.theme.surfaceBg; border.width: 1; border.color: trPane.theme.bubbleBorder
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: qsTr("原文输入"); color: trPane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                        Button {
                            visible: sourceArea.text.length > 0
                            text: qsTr("清空"); Layout.preferredHeight: 26; leftPadding: 8; rightPadding: 8
                            onClicked: { sourceArea.clear(); outputArea.clear() }
                            background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.divider : "transparent" }
                            contentItem: Text { text: parent.text; color: trPane.theme.textMuted; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                    Flickable {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                        contentWidth: width; contentHeight: sourceArea.implicitHeight
                        TextArea {
                            id: sourceArea
                            width: parent.width
                            placeholderText: qsTr("输入或粘贴需要翻译的中文 / 英文内容（按 Ctrl+Enter 立即翻译）...")
                            placeholderTextColor: trPane.theme.textMuted
                            color: trPane.theme.textPrimary; font.pixelSize: 14
                            wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 2
                            Keys.onPressed: function(e) {
                                if ((e.modifiers & Qt.ControlModifier) && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) {
                                    e.accepted = true
                                    aiAssistant.translateText(sourceArea.text, trPane.direction)
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
                radius: 16; color: trPane.theme.surfaceBg; border.width: 1; border.color: trPane.theme.bubbleBorder
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: qsTr("译文结果"); color: trPane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                        Button {
                            enabled: outputArea.text.trim().length > 0
                            text: qsTr("复制译文"); Layout.preferredHeight: 26; leftPadding: 10; rightPadding: 10
                            onClicked: { platformHelper.copyToClipboard(outputArea.text); trPane.toastRequested(qsTr("已复制译文")) }
                            background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.accentSoft : trPane.theme.inputBg }
                            contentItem: Text { text: parent.text; color: parent.enabled ? trPane.theme.accent : trPane.theme.textMuted; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Text {
                            anchors.centerIn: parent
                            visible: aiAssistant.busyTranslate || trPane.errorText.length > 0
                            width: parent.width - 24; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                            text: aiAssistant.busyTranslate ? qsTr("正在调用本地模型翻译...") : trPane.errorText
                            color: aiAssistant.busyTranslate ? trPane.theme.accent : trPane.theme.dangerText
                            font.pixelSize: 13
                        }
                        Flickable {
                            anchors.fill: parent; clip: true
                            visible: !aiAssistant.busyTranslate && trPane.errorText.length === 0
                            contentWidth: width; contentHeight: outputArea.implicitHeight
                            TextArea {
                                id: outputArea
                                width: parent.width
                                readOnly: true
                                placeholderText: qsTr("翻译结果将显示在这里...")
                                placeholderTextColor: trPane.theme.textMuted
                                color: trPane.theme.textPrimary; font.pixelSize: 14
                                wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 2
                            }
                        }
                    }
                }
            }
        }
    }
}
