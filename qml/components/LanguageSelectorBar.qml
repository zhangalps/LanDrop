import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

RowLayout {
    id: bar
    required property QtObject theme
    property int comboWidth: 108
    property int controlHeight: 32

    spacing: 6

    function syncCombos() {
        var srcList = [qsTr("自动检测")].concat(aiAssistant.supportedLanguages)
        var sIdx = srcList.indexOf(aiAssistant.sourceLanguage)
        if (sIdx >= 0 && sourceCombo.currentIndex !== sIdx) sourceCombo.currentIndex = sIdx

        var tgtList = aiAssistant.supportedLanguages
        var tIdx = tgtList.indexOf(aiAssistant.targetLanguage)
        if (tIdx >= 0 && targetCombo.currentIndex !== tIdx) targetCombo.currentIndex = tIdx
    }

    Component.onCompleted: syncCombos()

    Connections {
        target: aiAssistant
        function onSettingsChanged() { bar.syncCombos() }
        function onSupportedLanguagesChanged() { bar.syncCombos() }
    }

    ComboBox {
        id: sourceCombo
        Layout.preferredWidth: bar.comboWidth
        Layout.preferredHeight: bar.controlHeight
        model: [qsTr("自动检测")].concat(aiAssistant.supportedLanguages)
        onActivated: function(index) {
            if (index >= 0 && index < model.length) {
                aiAssistant.setSourceLanguage(model[index])
            }
        }
        background: Rectangle {
            radius: 8
            color: sourceCombo.hovered ? bar.theme.divider : bar.theme.inputBg
            border.width: 1
            border.color: sourceCombo.popup.visible ? bar.theme.accent : bar.theme.divider
        }
        contentItem: Text {
            leftPadding: 10
            rightPadding: 22
            text: sourceCombo.displayText
            color: bar.theme.textPrimary
            font.pixelSize: 12
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        indicator: Canvas {
            x: sourceCombo.width - width - 8
            y: (sourceCombo.height - height) / 2
            width: 10; height: 6
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = bar.theme.textMuted
                ctx.lineWidth = 1.5
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(1, 1); ctx.lineTo(5, 5); ctx.lineTo(9, 1)
                ctx.stroke()
            }
        }
        delegate: ItemDelegate {
            width: sourceCombo.width
            height: 32
            highlighted: sourceCombo.highlightedIndex === index
            contentItem: Text {
                text: modelData
                color: highlighted ? bar.theme.accent : bar.theme.textPrimary
                font.pixelSize: 12
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle {
                color: highlighted ? bar.theme.accentSoft : "transparent"
            }
        }
        popup: Popup {
            y: sourceCombo.height + 4
            width: sourceCombo.width
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: Math.min(contentHeight, 220)
                model: sourceCombo.popup.visible ? sourceCombo.delegateModel : null
            }
            background: Rectangle {
                radius: 10
                color: bar.theme.surfaceBg
                border.width: 1
                border.color: bar.theme.divider
            }
        }
    }

    Button {
        id: swapBtn
        Layout.preferredWidth: bar.controlHeight
        Layout.preferredHeight: bar.controlHeight
        hoverEnabled: true
        ToolTip.visible: hovered
        ToolTip.text: qsTr("互换源语言与目标语言")
        onClicked: aiAssistant.swapTranslationLanguages()

        background: Rectangle {
            radius: 8
            color: swapBtn.hovered ? bar.theme.accentSoft : bar.theme.inputBg
            border.width: 1
            border.color: swapBtn.hovered ? bar.theme.accent : bar.theme.divider
        }

        contentItem: Canvas {
            id: swapCanvas
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = swapBtn.hovered ? bar.theme.accent : bar.theme.textPrimary
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                var cx = width / 2, cy = height / 2
                // Top arrow -> right
                ctx.beginPath()
                ctx.moveTo(cx - 5, cy - 3); ctx.lineTo(cx + 5, cy - 3)
                ctx.moveTo(cx + 2, cy - 6); ctx.lineTo(cx + 5, cy - 3); ctx.lineTo(cx + 2, cy)
                // Bottom arrow -> left
                ctx.moveTo(cx + 5, cy + 3); ctx.lineTo(cx - 5, cy + 3)
                ctx.moveTo(cx - 2, cy); ctx.lineTo(cx - 5, cy + 3); ctx.lineTo(cx - 2, cy + 6)
                ctx.stroke()
            }
            Connections {
                target: swapBtn
                function onHoveredChanged() { swapCanvas.requestPaint() }
            }
            Connections {
                target: bar.theme
                function onTextPrimaryChanged() { swapCanvas.requestPaint() }
            }
        }
    }

    ComboBox {
        id: targetCombo
        Layout.preferredWidth: bar.comboWidth
        Layout.preferredHeight: bar.controlHeight
        model: aiAssistant.supportedLanguages
        onActivated: function(index) {
            if (index >= 0 && index < model.length) {
                aiAssistant.setTargetLanguage(model[index])
            }
        }
        background: Rectangle {
            radius: 8
            color: targetCombo.hovered ? bar.theme.divider : bar.theme.inputBg
            border.width: 1
            border.color: targetCombo.popup.visible ? bar.theme.accent : bar.theme.divider
        }
        contentItem: Text {
            leftPadding: 10
            rightPadding: 22
            text: targetCombo.displayText
            color: bar.theme.textPrimary
            font.pixelSize: 12
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        indicator: Canvas {
            x: targetCombo.width - width - 8
            y: (targetCombo.height - height) / 2
            width: 10; height: 6
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = bar.theme.textMuted
                ctx.lineWidth = 1.5
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(1, 1); ctx.lineTo(5, 5); ctx.lineTo(9, 1)
                ctx.stroke()
            }
        }
        delegate: ItemDelegate {
            width: targetCombo.width
            height: 32
            highlighted: targetCombo.highlightedIndex === index
            contentItem: Text {
                text: modelData
                color: highlighted ? bar.theme.accent : bar.theme.textPrimary
                font.pixelSize: 12
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle {
                color: highlighted ? bar.theme.accentSoft : "transparent"
            }
        }
        popup: Popup {
            y: targetCombo.height + 4
            width: targetCombo.width
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: Math.min(contentHeight, 220)
                model: targetCombo.popup.visible ? targetCombo.delegateModel : null
            }
            background: Rectangle {
                radius: 10
                color: bar.theme.surfaceBg
                border.width: 1
                border.color: bar.theme.divider
            }
        }
    }
}
