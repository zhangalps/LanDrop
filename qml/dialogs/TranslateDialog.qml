import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: dlg
    required property QtObject theme
    property string errorText: ""
    property int dialogWidth: 430

    signal toastRequested(string message)

    width: dialogWidth
    minimumWidth: 430
    maximumWidth: 1000
    height: Math.min(Math.max(cardCol.implicitHeight + 44, 380), 620)
    visible: false
    color: "transparent"
    transientParent: null
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    modality: Qt.NonModal

    function showCentered() {
        transientParent = null
        if (!visible) {
            x = Math.round((Screen.width - width) / 2)
            y = Math.round((Screen.height - height) / 2)
        }
        show()
        raise()
        requestActivate()
    }

    function openManual() {
        errorText = ""
        showCentered()
        sourceArea.forceActiveFocus()
    }

    function openWithText(text) {
        errorText = ""
        sourceArea.text = text
        outputArea.text = ""
        showCentered()
        if (text.trim().length > 0) aiAssistant.translateText(text, aiAssistant.sourceLanguage, aiAssistant.targetLanguage)
        else sourceArea.forceActiveFocus()
    }

    onClosing: function(close) {
        close.accepted = false
        hide()
    }

    Shortcut {
        sequence: "Escape"
        enabled: dlg.visible
        onActivated: dlg.hide()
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

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: 20
        color: dlg.theme.surfaceBg
        border.width: 1
        border.color: dlg.theme.divider

        // Drag handle across header area
        MouseArea {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.top: parent.top
            height: 64
            property point pressPos: Qt.point(0, 0)
            onPressed: function(mouse) { pressPos = Qt.point(mouse.x, mouse.y) }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    dlg.x += mouse.x - pressPos.x
                    dlg.y += mouse.y - pressPos.y
                }
            }
        }

        // Left edge horizontal resize handle
        MouseArea {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            width: 8
            cursorShape: Qt.SizeHorCursor
            property real startGlobalX: 0
            property int startWidth: 540
            property int startX: 0
            onPressed: function(mouse) {
                startGlobalX = mapToGlobal(mouse.x, mouse.y).x
                startWidth = dlg.width
                startX = dlg.x
            }
            onPositionChanged: function(mouse) {
                if (!pressed) return
                var dx = mapToGlobal(mouse.x, mouse.y).x - startGlobalX
                var nw = Math.max(400, Math.min(1000, Math.round(startWidth - dx)))
                dlg.x = startX + (startWidth - nw)
                dlg.dialogWidth = nw
            }
        }

        // Right edge horizontal resize handle
        MouseArea {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            width: 8
            cursorShape: Qt.SizeHorCursor
            property real startGlobalX: 0
            property int startWidth: 540
            onPressed: function(mouse) {
                startGlobalX = mapToGlobal(mouse.x, mouse.y).x
                startWidth = dlg.width
            }
            onPositionChanged: function(mouse) {
                if (!pressed) return
                var dx = mapToGlobal(mouse.x, mouse.y).x - startGlobalX
                dlg.dialogWidth = Math.max(400, Math.min(1000, Math.round(startWidth + dx)))
            }
        }

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            anchors.margins: 22
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2
                    Text {
                        text: qsTr("本地翻译")
                        color: dlg.theme.textPrimary; font.pixelSize: 16; font.weight: Font.DemiBold
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    Text {
                        text: qsTr("模型: %1 · 快捷键 %2").arg(aiAssistant.translateModel).arg(aiAssistant.translateHotkey)
                        color: dlg.theme.textMuted; font.pixelSize: 11
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
                LanguageSelectorBar {
                    theme: dlg.theme
                    comboWidth: dlg.width < 460 ? 78 : 92
                    controlHeight: 30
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
                        placeholderText: qsTr("输入或粘贴需要翻译的文本（Enter 立即翻译，Shift+Enter 换行）...")
                        placeholderTextColor: dlg.theme.textMuted
                        color: dlg.theme.textPrimary; font.pixelSize: 13
                        wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 4
                        Keys.onPressed: function(e) {
                            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) {
                                e.accepted = true
                                if (!aiAssistant.busyTranslate && sourceArea.text.trim().length > 0) {
                                    aiAssistant.translateText(sourceArea.text, aiAssistant.sourceLanguage, aiAssistant.targetLanguage)
                                }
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
                    onClicked: dlg.hide()
                    background: Rectangle { radius: 10; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                    contentItem: Text { text: parent.text; color: dlg.theme.textBody; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
                Button {
                    Layout.fillWidth: true; Layout.preferredHeight: 36
                    enabled: outputArea.text.trim().length > 0
                    text: qsTr("复制译文")
                    onClicked: {
                        platformHelper.copyToClipboard(outputArea.text)
                        localToast.show(qsTr("已复制译文"))
                    }
                    background: Rectangle { radius: 10; color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg) }
                    contentItem: Text { text: parent.text; color: parent.enabled ? dlg.theme.accent : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
                Button {
                    id: translateBtn
                    Layout.fillWidth: true; Layout.preferredHeight: 36
                    enabled: !aiAssistant.busyTranslate && sourceArea.text.trim().length > 0
                    text: aiAssistant.busyTranslate ? qsTr("翻译中...") : qsTr("开始翻译")
                    onClicked: aiAssistant.translateText(sourceArea.text, aiAssistant.sourceLanguage, aiAssistant.targetLanguage)
                    background: Rectangle {
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: translateBtn.enabled ? dlg.theme.accent : dlg.theme.divider }
                            GradientStop { position: 1.0; color: translateBtn.enabled ? dlg.theme.accentMid : dlg.theme.divider }
                        }
                    }
                    contentItem: Text { text: translateBtn.text; color: translateBtn.enabled ? "#FFFFFF" : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
            }
        }

        Rectangle {
            id: localToast
            property string message: ""
            function show(msg) { message = msg; toastTimer.restart(); opacity = 1 }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: toastTxt.implicitWidth + 28
            height: 32
            radius: 16
            color: "#D90F172A"
            opacity: 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Text { id: toastTxt; anchors.centerIn: parent; text: localToast.message; color: "#FFFFFF"; font.pixelSize: 12 }
            Timer { id: toastTimer; interval: 1800; onTriggered: localToast.opacity = 0 }
        }
    }
}
