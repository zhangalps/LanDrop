import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property string activeModel: ""
    signal toastRequested(string message)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 600) - 48, 520)
    modal: true
    focus: true
    padding: 22

    enter: Transition { NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 110; easing.type: Easing.InCubic } }

    function allModelChoices() {
        var list = []
        var candidates = [aiAssistant.ocrModel, aiAssistant.translateModel]
        var avail = aiAssistant.availableModels
        if (avail) {
            for (var i = 0; i < avail.length; ++i) candidates.push(avail[i])
        }
        for (var j = 0; j < candidates.length; ++j) {
            var m = candidates[j]
            if (m && m.length > 0 && list.indexOf(m) === -1) list.push(m)
        }
        return list
    }

    function roleForModel(modelName) {
        if (modelName === aiAssistant.ocrModel) return "ocr"
        if (modelName === aiAssistant.translateModel) return "translate"
        return ""
    }

    function loadModelProfile(modelName) {
        if (!modelName || modelName.length === 0) return
        activeModel = modelName
        var p = aiAssistant.getModelProfile(modelName, roleForModel(modelName))
        promptArea.text = p.prompt || ""
        tempField.text = Number(p.temperature).toFixed(2)
        topPField.text = Number(p.topP).toFixed(2)
        repField.text = Number(p.repeatPenalty).toFixed(2)
        maxTokField.text = String(p.numPredict)
    }

    function applyCurrentModelProfile() {
        if (!activeModel || activeModel.length === 0) return
        var payload = {
            prompt: promptArea.text,
            temperature: isNaN(parseFloat(tempField.text)) ? 0.1 : parseFloat(tempField.text),
            topP: isNaN(parseFloat(topPField.text)) ? 0.85 : parseFloat(topPField.text),
            repeatPenalty: isNaN(parseFloat(repField.text)) ? 1.05 : parseFloat(repField.text),
            numPredict: isNaN(parseInt(maxTokField.text)) ? 2048 : parseInt(maxTokField.text)
        }
        aiAssistant.saveModelProfile(activeModel, payload)
    }

    onOpened: {
        var choices = allModelChoices()
        var initial = (activeModel.length > 0 && choices.indexOf(activeModel) !== -1)
                      ? activeModel
                      : (choices.length > 0 ? choices[0] : "")
        loadModelProfile(initial)
    }

    background: Rectangle { radius: 20; color: dlg.theme.surfaceBg; border.width: 1; border.color: dlg.theme.divider }
    Overlay.modal: Rectangle { color: "#440F172A" }

    contentItem: ColumnLayout {
        spacing: 12

        ColumnLayout {
            spacing: 2
            Text { text: qsTr("高级 AI 模型参数"); color: dlg.theme.textPrimary; font.pixelSize: 16; font.weight: Font.DemiBold }
            Text { text: qsTr("按模型独立保存提示词与推理采样参数，切换或新增模型互不影响"); color: dlg.theme.textMuted; font.pixelSize: 11 }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Text { text: qsTr("配置模型"); color: dlg.theme.textBody; font.pixelSize: 13; font.weight: Font.Medium }
            ModelSelectCombo {
                Layout.fillWidth: true
                theme: dlg.theme
                selectedModel: dlg.activeModel
                availableModels: dlg.allModelChoices()
                onModelChosen: function(m) { dlg.loadModelProfile(m) }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            Text { text: qsTr("模型提示词 (System / Task Prompt)"); color: dlg.theme.textBody; font.pixelSize: 12; font.weight: Font.Medium }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 128; radius: 10
                color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider
                Flickable {
                    anchors.fill: parent; anchors.margins: 8; clip: true
                    contentWidth: width; contentHeight: promptArea.implicitHeight
                    TextArea {
                        id: promptArea
                        width: parent.width; color: dlg.theme.textPrimary; font.pixelSize: 12
                        wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 2
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Text { text: qsTr("Temperature"); color: dlg.theme.textBody; font.pixelSize: 11 }
                TextField {
                    id: tempField; Layout.fillWidth: true; Layout.preferredHeight: 34
                    color: dlg.theme.textPrimary; font.pixelSize: 12; verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle { radius: 8; color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Text { text: qsTr("Top-P"); color: dlg.theme.textBody; font.pixelSize: 11 }
                TextField {
                    id: topPField; Layout.fillWidth: true; Layout.preferredHeight: 34
                    color: dlg.theme.textPrimary; font.pixelSize: 12; verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle { radius: 8; color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Text { text: qsTr("Repeat Penalty"); color: dlg.theme.textBody; font.pixelSize: 11 }
                TextField {
                    id: repField; Layout.fillWidth: true; Layout.preferredHeight: 34
                    color: dlg.theme.textPrimary; font.pixelSize: 12; verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle { radius: 8; color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Text { text: qsTr("Max Tokens"); color: dlg.theme.textBody; font.pixelSize: 11 }
                TextField {
                    id: maxTokField; Layout.fillWidth: true; Layout.preferredHeight: 34
                    color: dlg.theme.textPrimary; font.pixelSize: 12; verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle { radius: 8; color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 4; spacing: 10
            Button {
                Layout.preferredHeight: 36; leftPadding: 14; rightPadding: 14
                text: qsTr("恢复该模型默认")
                onClicked: {
                    aiAssistant.resetModelProfile(dlg.activeModel, dlg.roleForModel(dlg.activeModel))
                    dlg.loadModelProfile(dlg.activeModel)
                    dlg.toastRequested(qsTr("已恢复当前模型默认参数"))
                }
                background: Rectangle { radius: 10; color: parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg }
                contentItem: Text { text: parent.text; color: dlg.theme.accent; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Item { Layout.fillWidth: true }
            Button {
                Layout.preferredHeight: 36; Layout.preferredWidth: 76
                text: qsTr("取消")
                onClicked: dlg.close()
                background: Rectangle { radius: 10; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                contentItem: Text { text: parent.text; color: dlg.theme.textBody; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.preferredHeight: 36; Layout.preferredWidth: 96
                text: qsTr("保存")
                onClicked: {
                    dlg.applyCurrentModelProfile()
                    dlg.close()
                    dlg.toastRequested(qsTr("已保存模型参数: ") + dlg.activeModel)
                }
                background: Rectangle {
                    radius: 10
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: dlg.theme.accent }
                        GradientStop { position: 1.0; color: dlg.theme.accentMid }
                    }
                }
                contentItem: Text { text: parent.text; color: "#FFFFFF"; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
    }
}
