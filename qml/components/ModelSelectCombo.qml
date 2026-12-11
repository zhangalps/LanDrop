import QtQuick
import QtQuick.Controls.Basic

ComboBox {
    id: box
    required property QtObject theme
    property string selectedModel: ""
    property var availableModels: []
    signal modelChosen(string modelName)

    readonly property var mergedModels: {
        var list = []
        if (availableModels && availableModels.length > 0) {
            for (var i = 0; i < availableModels.length; ++i) list.push(availableModels[i])
        }
        if (selectedModel.length > 0 && list.indexOf(selectedModel) === -1) {
            list.unshift(selectedModel)
        }
        return list
    }

    model: mergedModels
    currentIndex: Math.max(0, mergedModels.indexOf(selectedModel))
    implicitHeight: 34
    onActivated: function(idx) {
        var chosen = textAt(idx)
        if (chosen && chosen.length > 0) box.modelChosen(chosen)
    }

    background: Rectangle {
        radius: 10
        color: box.hovered ? box.theme.surfaceElevated : box.theme.inputBg
        border.width: 1
        border.color: box.popup.visible ? box.theme.accent : box.theme.divider
    }

    indicator: Canvas {
        x: box.width - width - 10
        y: (box.height - height) / 2
        width: 12; height: 12
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = box.theme.textMuted
            ctx.lineWidth = 1.6; ctx.lineCap = "round"; ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(2.5, 4.5); ctx.lineTo(6, 8); ctx.lineTo(9.5, 4.5)
            ctx.stroke()
        }
        Connections { target: box.theme; function onTextMutedChanged() { parent.requestPaint() } }
    }

    contentItem: Text {
        leftPadding: 12; rightPadding: 28
        text: box.displayText
        color: box.theme.textPrimary
        font.pixelSize: 12
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    delegate: ItemDelegate {
        width: box.width
        height: 36
        highlighted: box.highlightedIndex === index
        contentItem: Text {
            text: modelData
            color: (highlighted || modelData === box.selectedModel) ? box.theme.accent : box.theme.textPrimary
            font.pixelSize: 12
            font.weight: modelData === box.selectedModel ? Font.Medium : Font.Normal
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 8
            color: highlighted ? box.theme.accentSoft : "transparent"
        }
    }

    popup: Popup {
        y: box.height + 4
        width: box.width
        implicitHeight: Math.min(contentItem.implicitHeight + 10, 220)
        padding: 5
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: box.popup.visible ? box.delegateModel : null
            currentIndex: box.highlightedIndex
        }
        background: Rectangle {
            radius: 12
            color: box.theme.surfaceBg
            border.width: 1; border.color: box.theme.bubbleBorder
        }
    }
}
