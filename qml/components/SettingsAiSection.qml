import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: section
    required property QtObject theme
    signal toastRequested(string message)
    property bool userRefreshPending: false
    spacing: 10

    FolderDialog {
        id: ocrDirPicker
        title: qsTr("选择 OCR Markdown 保存位置")
        onAccepted: {
            var local = aiAssistant.localPathFromUrl(selectedFolder)
            if (local.length > 0) aiAssistant.setOcrOutputDir(local)
        }
    }

    AdvancedAiDialog {
        id: advancedDialog
        theme: section.theme
        onToastRequested: function(msg) { section.toastRequested(msg) }
    }

    Connections {
        target: aiAssistant
        function onModelRefreshFeedback(ok, count, message) {
            if (section.userRefreshPending) {
                section.userRefreshPending = false
                section.toastRequested(message)
            }
        }
        function onHotkeyConflict(message) {
            section.toastRequested(message)
        }
    }

    Text {
        text: qsTr("本地 AI · OCR 与翻译 (Ollama)")
        color: section.theme.textMuted
        font.pixelSize: 12; font.weight: Font.Medium
        Layout.leftMargin: 6
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight
        radius: 18
        color: section.theme.surfaceBg
        border.width: 1; border.color: section.theme.bubbleBorder

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            spacing: 0

            // 1. Ollama Endpoint
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 64
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 10
                    Text { text: qsTr("Ollama 地址"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                    TextField {
                        id: urlField
                        Layout.fillWidth: true; Layout.preferredHeight: 34
                        text: aiAssistant.ollamaUrl
                        color: section.theme.textPrimary; font.pixelSize: 12
                        verticalAlignment: TextInput.AlignVCenter
                        onEditingFinished: aiAssistant.setOllamaUrl(text)
                        background: Rectangle { radius: 8; color: section.theme.inputBg; border.width: 1; border.color: section.theme.divider }
                    }
                    Button {
                        text: aiAssistant.refreshingModels ? qsTr("刷新中...") : qsTr("刷新模型")
                        enabled: !aiAssistant.refreshingModels
                        Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                        onClicked: {
                            section.userRefreshPending = true
                            aiAssistant.setOllamaUrl(urlField.text)
                            aiAssistant.refreshModels()
                        }
                        background: Rectangle { radius: 8; color: parent.hovered ? section.theme.accentSoft : section.theme.inputBg }
                        contentItem: Text { text: parent.text; color: section.theme.accent; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 2. Screenshot OCR Engine
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("默认 OCR 引擎"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                        Text {
                            text: aiAssistant.ocrEngine === "ollama" ? qsTr("使用 Ollama 模型识别截图与文档") : qsTr("截图默认使用系统内置 OCR（文档可用 Ollama）")
                            color: section.theme.textMuted; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }
                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { key: "system", label: qsTr("系统内置") },
                                { key: "ollama", label: qsTr("Ollama") }
                            ]
                            delegate: Button {
                                id: engBtn
                                readonly property bool selected: aiAssistant.ocrEngine === modelData.key
                                height: 32; leftPadding: 12; rightPadding: 12; text: modelData.label
                                onClicked: aiAssistant.setOcrEngine(modelData.key)
                                background: Rectangle {
                                    radius: 10
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: engBtn.selected ? section.theme.accent : (engBtn.hovered ? section.theme.divider : section.theme.inputBg) }
                                        GradientStop { position: 1.0; color: engBtn.selected ? section.theme.accentMid : (engBtn.hovered ? section.theme.divider : section.theme.inputBg) }
                                    }
                                }
                                contentItem: Text {
                                    text: engBtn.text; color: engBtn.selected ? "#FFFFFF" : section.theme.textBody
                                    font.pixelSize: 12; font.weight: engBtn.selected ? Font.Medium : Font.Normal
                                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 3. Supported Translation Languages
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: langRowCol.implicitHeight + 24
                ColumnLayout {
                    id: langRowCol
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; anchors.topMargin: 12; anchors.bottomMargin: 12
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: qsTr("支持的翻译语言"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true }
                        TextField {
                            id: newLangField
                            Layout.preferredWidth: 130; Layout.preferredHeight: 30
                            placeholderText: qsTr("添加语言，如 日文")
                            placeholderTextColor: section.theme.textMuted
                            color: section.theme.textPrimary; font.pixelSize: 12
                            verticalAlignment: TextInput.AlignVCenter
                            onAccepted: addLangBtn.clicked()
                            background: Rectangle { radius: 8; color: section.theme.inputBg; border.width: 1; border.color: section.theme.divider }
                        }
                        Button {
                            id: addLangBtn
                            text: qsTr("添加")
                            enabled: newLangField.text.trim().length > 0
                            Layout.preferredHeight: 30; leftPadding: 10; rightPadding: 10
                            onClicked: {
                                aiAssistant.addSupportedLanguage(newLangField.text)
                                newLangField.clear()
                            }
                            background: Rectangle { radius: 8; color: parent.enabled ? (parent.hovered ? section.theme.accentSoft : section.theme.inputBg) : section.theme.divider }
                            contentItem: Text { text: parent.text; color: parent.enabled ? section.theme.accent : section.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true; spacing: 6
                        Repeater {
                            model: aiAssistant.supportedLanguages
                            delegate: Rectangle {
                                height: 26
                                width: chipRow.implicitWidth + 16
                                radius: 13
                                color: section.theme.inputBg
                                border.width: 1; border.color: section.theme.divider
                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent; spacing: 6
                                    Text { text: modelData; color: section.theme.textPrimary; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                                    Text {
                                        visible: aiAssistant.supportedLanguages.length > 2
                                        text: "×"; color: section.theme.textMuted; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter
                                        MouseArea {
                                            anchors.fill: parent; anchors.margins: -4
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: aiAssistant.removeSupportedLanguage(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 4. OCR Markdown Output Dir
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 66
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("OCR Markdown 目录"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { text: aiAssistant.ocrOutputDir; color: section.theme.textMuted; font.pixelSize: 12; elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                    Button {
                        text: qsTr("更改...")
                        Layout.preferredHeight: 32; leftPadding: 12; rightPadding: 12
                        onClicked: ocrDirPicker.open()
                        background: Rectangle { radius: 10; color: parent.hovered ? section.theme.divider : section.theme.inputBg }
                        contentItem: Text { text: parent.text; color: section.theme.textPrimary; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 6. Global Selection Translate Hotkey
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("全局划词翻译快捷键"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { text: qsTr("选中文字后按 %1 立即翻译（点击右侧按钮可自定义）").arg(aiAssistant.translateHotkey); color: section.theme.textMuted; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    HotkeyRecorderButton {
                        theme: section.theme
                        shortcut: aiAssistant.translateHotkey
                        onHotkeyRecorded: function(sc) { aiAssistant.setTranslateHotkey(sc) }
                    }
                    Switch {
                        id: hkSwitch
                        checked: aiAssistant.selectionHotkeyEnabled
                        padding: 0; implicitWidth: 44; implicitHeight: 24; hoverEnabled: true
                        onToggled: aiAssistant.setSelectionHotkeyEnabled(checked)
                        indicator: Rectangle {
                            implicitWidth: 44; implicitHeight: 24; radius: 12
                            color: hkSwitch.checked ? section.theme.onlineDot : (hkSwitch.hovered ? section.theme.textMuted : section.theme.divider)
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Rectangle {
                                x: hkSwitch.checked ? parent.width - width - 3 : 3
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: 9; color: "#FFFFFF"
                                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }
                        }
                        contentItem: Item {}
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 6b. Global Screenshot Hotkey
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("全局截图快捷键"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { text: qsTr("在任意窗口按 %1 启动区域截图（支持 OCR 与翻译）").arg(aiAssistant.screenshotHotkey); color: section.theme.textMuted; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    HotkeyRecorderButton {
                        theme: section.theme
                        shortcut: aiAssistant.screenshotHotkey
                        onHotkeyRecorded: function(sc) { aiAssistant.setScreenshotHotkey(sc) }
                    }
                    Switch {
                        id: shotHkSwitch
                        checked: aiAssistant.screenshotHotkeyEnabled
                        padding: 0; implicitWidth: 44; implicitHeight: 24; hoverEnabled: true
                        onToggled: aiAssistant.setScreenshotHotkeyEnabled(checked)
                        indicator: Rectangle {
                            implicitWidth: 44; implicitHeight: 24; radius: 12
                            color: shotHkSwitch.checked ? section.theme.onlineDot : (shotHkSwitch.hovered ? section.theme.textMuted : section.theme.divider)
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Rectangle {
                                x: shotHkSwitch.checked ? parent.width - width - 3 : 3
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: 9; color: "#FFFFFF"
                                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }
                        }
                        contentItem: Item {}
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 7. Advanced AI Parameters (Prompts / Sampling)
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("高级设置"); color: section.theme.textPrimary; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { text: qsTr("自定义 OCR / 翻译提示词与 Temperature 等参数"); color: section.theme.textMuted; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    Button {
                        text: qsTr("配置...")
                        Layout.preferredHeight: 32; leftPadding: 12; rightPadding: 12
                        onClicked: advancedDialog.open()
                        background: Rectangle { radius: 10; color: parent.hovered ? section.theme.divider : section.theme.inputBg }
                        contentItem: Text { text: parent.text; color: section.theme.textPrimary; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                }
            }
        }
    }
}
