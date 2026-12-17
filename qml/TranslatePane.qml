import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: trPane
    required property QtObject theme
    property string errorText: ""
    property string workMode: "translate" // "translate" | "naming"
    property string namingKind: "branch"  // "branch" | "variable" | "auto"

    signal toastRequested(string message)

    function runAction() {
        if (sourceArea.text.trim().length === 0) return
        if (trPane.workMode === "naming") {
            aiAssistant.suggestNames(sourceArea.text, trPane.namingKind)
        } else {
            aiAssistant.translateText(sourceArea.text, aiAssistant.sourceLanguage, aiAssistant.targetLanguage)
        }
    }

    function openWithText(text) {
        trPane.workMode = "translate"
        errorText = ""
        sourceArea.text = text
        outputArea.text = ""
        if (text.trim().length > 0) aiAssistant.translateText(text, aiAssistant.sourceLanguage, aiAssistant.targetLanguage)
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

        // Unified Top Workspace Bar (clean: title + mode segment + model selector + test)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            color: trPane.theme.surfaceBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 18
                spacing: 12

                Text {
                    text: qsTr("本地翻译")
                    color: trPane.theme.textPrimary
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                // Segmented Mode Switch
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: workModeRow.implicitWidth + 6
                    radius: 9
                    color: trPane.theme.inputBg
                    border.width: 1
                    border.color: trPane.theme.divider

                    Row {
                        id: workModeRow
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater {
                            model: [
                                { key: "translate", label: qsTr("文本翻译") },
                                { key: "naming",    label: qsTr("代码起名") }
                            ]
                            delegate: Rectangle {
                                readonly property bool sel: trPane.workMode === modelData.key
                                width: wmLbl.implicitWidth + 20
                                height: 26
                                radius: 7
                                color: sel ? trPane.theme.surfaceBg : (wmMa.containsMouse ? trPane.theme.accentSoft : "transparent")
                                border.width: sel ? 1 : 0
                                border.color: trPane.theme.divider

                                Text {
                                    id: wmLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: sel ? trPane.theme.accent : trPane.theme.textBody
                                    font.pixelSize: 12
                                    font.weight: sel ? Font.Medium : Font.Normal
                                }
                                MouseArea {
                                    id: wmMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: trPane.workMode = modelData.key
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                ModelSelectCombo {
                    Layout.preferredWidth: 260
                    Layout.maximumWidth: 320
                    theme: trPane.theme
                    selectedModel: aiAssistant.translateModel
                    availableModels: aiAssistant.availableModels
                    onModelChosen: function(m) { aiAssistant.setTranslateModel(m) }
                }

                Button {
                    text: aiAssistant.testingTranslateModel ? qsTr("测试中...") : qsTr("测试")
                    enabled: !aiAssistant.testingTranslateModel
                    Layout.preferredHeight: 32
                    leftPadding: 12; rightPadding: 12
                    onClicked: aiAssistant.testTranslateModel()
                    background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.accentSoft : trPane.theme.inputBg }
                    contentItem: Text {
                        text: parent.text; color: trPane.theme.accent; font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 1; color: trPane.theme.divider
            }
        }

        // Split Source & Translation Areas
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 14
            spacing: 14

            // Left Card: Language / Kind Controls + Source Input
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                radius: 16
                color: trPane.theme.surfaceBg
                border.width: 1
                border.color: trPane.theme.bubbleBorder

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Card Sub-header (48px aligned with right card)
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 8

                            LanguageSelectorBar {
                                visible: trPane.workMode === "translate"
                                theme: trPane.theme
                            }

                            Row {
                                visible: trPane.workMode === "naming"
                                spacing: 4
                                Repeater {
                                    model: [
                                        { key: "branch",   label: qsTr("分支名") },
                                        { key: "variable", label: qsTr("变量名") },
                                        { key: "auto",     label: qsTr("自动") }
                                    ]
                                    delegate: Button {
                                        id: kindBtn
                                        readonly property bool selected: trPane.namingKind === modelData.key
                                        height: 28; leftPadding: 10; rightPadding: 10; text: modelData.label
                                        onClicked: trPane.namingKind = modelData.key
                                        background: Rectangle {
                                            radius: 8
                                            color: kindBtn.selected ? trPane.theme.accentSoft : (kindBtn.hovered ? trPane.theme.divider : trPane.theme.inputBg)
                                            border.width: kindBtn.selected ? 1 : 0; border.color: trPane.theme.accent
                                        }
                                        contentItem: Text {
                                            text: kindBtn.text; color: kindBtn.selected ? trPane.theme.accent : trPane.theme.textBody
                                            font.pixelSize: 12; font.weight: kindBtn.selected ? Font.Medium : Font.Normal
                                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Button {
                                visible: sourceArea.text.length > 0
                                text: qsTr("清空")
                                Layout.preferredHeight: 28; leftPadding: 8; rightPadding: 8
                                onClicked: { sourceArea.clear(); outputArea.clear() }
                                background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.divider : "transparent" }
                                contentItem: Text {
                                    text: parent.text; color: trPane.theme.textMuted; font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                }
                            }

                            Button {
                                id: trStartBtn
                                enabled: !aiAssistant.busyTranslate && sourceArea.text.trim().length > 0
                                text: aiAssistant.busyTranslate
                                      ? (trPane.workMode === "naming" ? qsTr("生成中...") : qsTr("翻译中..."))
                                      : (trPane.workMode === "naming" ? qsTr("生成") : qsTr("翻译"))
                                Layout.preferredHeight: 28; leftPadding: 14; rightPadding: 14
                                onClicked: trPane.runAction()
                                background: Rectangle {
                                    radius: 8
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: trStartBtn.enabled ? trPane.theme.accent : trPane.theme.divider }
                                        GradientStop { position: 1.0; color: trStartBtn.enabled ? trPane.theme.accentMid : trPane.theme.divider }
                                    }
                                }
                                contentItem: Text {
                                    text: trStartBtn.text
                                    color: trStartBtn.enabled ? "#FFFFFF" : trPane.theme.textMuted
                                    font.pixelSize: 12; font.weight: Font.Medium
                                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 1; color: trPane.theme.divider
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 14
                        clip: true
                        contentWidth: width
                        contentHeight: sourceArea.implicitHeight

                        TextArea {
                            id: sourceArea
                            width: parent.width
                            placeholderText: trPane.workMode === "naming"
                                ? qsTr("描述使用场景，例如：修复局域网大文件断点续传崩溃问题（Enter 生成，Shift+Enter 换行）...")
                                : qsTr("输入或粘贴需要翻译的文本（按 Enter 立即翻译，Shift+Enter 换行）...")
                            placeholderTextColor: trPane.theme.textMuted
                            color: trPane.theme.textPrimary; font.pixelSize: 14
                            wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 2
                            Keys.onPressed: function(e) {
                                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) {
                                    e.accepted = true
                                    if (!aiAssistant.busyTranslate) trPane.runAction()
                                }
                            }
                        }
                    }
                }
            }

            // Right Card: Output Result
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                radius: 16
                color: trPane.theme.surfaceBg
                border.width: 1
                border.color: trPane.theme.bubbleBorder

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                text: trPane.workMode === "naming" ? qsTr("推荐英文命名及理由") : qsTr("译文结果")
                                color: trPane.theme.textPrimary
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }

                            Button {
                                enabled: outputArea.text.trim().length > 0
                                text: trPane.workMode === "naming" ? qsTr("复制结果") : qsTr("复制译文")
                                Layout.preferredHeight: 28; leftPadding: 10; rightPadding: 10
                                onClicked: {
                                    platformHelper.copyToClipboard(outputArea.text)
                                    trPane.toastRequested(trPane.workMode === "naming" ? qsTr("已复制推荐命名") : qsTr("已复制译文"))
                                }
                                background: Rectangle { radius: 8; color: parent.hovered ? trPane.theme.accentSoft : trPane.theme.inputBg }
                                contentItem: Text {
                                    text: parent.text
                                    color: parent.enabled ? trPane.theme.accent : trPane.theme.textMuted
                                    font.pixelSize: 12
                                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 1; color: trPane.theme.divider
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 14

                        Text {
                            anchors.centerIn: parent
                            visible: aiAssistant.busyTranslate || trPane.errorText.length > 0
                            width: parent.width - 24; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                            text: aiAssistant.busyTranslate
                                  ? (trPane.workMode === "naming" ? qsTr("正在生成 3 个推荐命名及理由...") : qsTr("正在调用本地模型翻译..."))
                                  : trPane.errorText
                            color: aiAssistant.busyTranslate ? trPane.theme.accent : trPane.theme.dangerText
                            font.pixelSize: 13
                        }

                        Flickable {
                            anchors.fill: parent
                            clip: true
                            visible: !aiAssistant.busyTranslate && trPane.errorText.length === 0
                            contentWidth: width
                            contentHeight: outputArea.implicitHeight

                            TextArea {
                                id: outputArea
                                width: parent.width
                                readOnly: true
                                placeholderText: trPane.workMode === "naming"
                                    ? qsTr("推荐的 3 个英文命名及理由将显示在这里...")
                                    : qsTr("翻译结果将显示在这里...")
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
