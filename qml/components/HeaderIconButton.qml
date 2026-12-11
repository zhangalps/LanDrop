import QtQuick
import QtQuick.Controls.Basic

Button {
    id: btn
    required property QtObject theme
    property string iconKind: "plus" // "devices" | "screenshot" | "record" | "plus" | "settings"
    property string tooltipText: ""
    property bool active: false

    implicitWidth: 32
    implicitHeight: 32
    hoverEnabled: true
    scale: pressed ? 0.90 : 1.0
    Behavior on scale { NumberAnimation { duration: 100 } }

    ToolTip.visible: !platformHelper.isAndroid && hovered && tooltipText.length > 0
    ToolTip.delay: 420
    ToolTip.text: tooltipText

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.PointingHandCursor
    }

    background: Rectangle {
        radius: 10
        color: btn.active ? btn.theme.accentSoft
             : (btn.hovered ? btn.theme.surfaceBg : "transparent")
        border.width: (btn.hovered || btn.active) ? 1 : 0
        border.color: btn.active ? btn.theme.accent : btn.theme.divider
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    contentItem: Canvas {
        id: iconCanvas
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var cx = width * 0.5
            var cy = height * 0.5
            ctx.strokeStyle = (btn.hovered || btn.active) ? btn.theme.accent : btn.theme.textBody
            ctx.fillStyle = ctx.strokeStyle
            ctx.lineWidth = 1.65
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            if (btn.iconKind === "devices") {
                ctx.beginPath()
                ctx.roundedRect(cx - 6.8, cy - 5.2, 13.6, 9.2, 2.0, 2.0)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(cx - 3.5, cy + 6.2); ctx.lineTo(cx + 3.5, cy + 6.2)
                ctx.moveTo(cx, cy + 4.0); ctx.lineTo(cx, cy + 6.2)
                ctx.stroke()
            } else if (btn.iconKind === "plus") {
                ctx.beginPath()
                ctx.moveTo(cx - 5.5, cy); ctx.lineTo(cx + 5.5, cy)
                ctx.moveTo(cx, cy - 5.5); ctx.lineTo(cx, cy + 5.5)
                ctx.stroke()
            } else if (btn.iconKind === "screenshot") {
                var o = 6.5, L = 3.6
                ctx.beginPath()
                ctx.moveTo(cx - o, cy - o + L); ctx.lineTo(cx - o, cy - o); ctx.lineTo(cx - o + L, cy - o)
                ctx.moveTo(cx + o - L, cy - o); ctx.lineTo(cx + o, cy - o); ctx.lineTo(cx + o, cy - o + L)
                ctx.moveTo(cx + o, cy + o - L); ctx.lineTo(cx + o, cy + o); ctx.lineTo(cx + o - L, cy + o)
                ctx.moveTo(cx - o + L, cy + o); ctx.lineTo(cx - o, cy + o); ctx.lineTo(cx - o, cy + o - L)
                ctx.stroke()
                ctx.beginPath(); ctx.arc(cx, cy, 1.8, 0, Math.PI * 2); ctx.fill()
            } else if (btn.iconKind === "record") {
                ctx.beginPath()
                ctx.arc(cx, cy, 6.8, 0, Math.PI * 2)
                ctx.stroke()
                ctx.fillStyle = btn.hovered ? "#EF4444" : ctx.strokeStyle
                ctx.beginPath()
                ctx.arc(cx, cy, 3.0, 0, Math.PI * 2)
                ctx.fill()
            } else if (btn.iconKind === "ocr") {
                ctx.beginPath()
                ctx.roundedRect(cx - 5.6, cy - 6.8, 11.2, 13.6, 2.0, 2.0)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(cx - 3.0, cy - 2.6); ctx.lineTo(cx + 3.0, cy - 2.6)
                ctx.moveTo(cx - 3.0, cy + 0.4); ctx.lineTo(cx + 3.0, cy + 0.4)
                ctx.moveTo(cx - 3.0, cy + 3.4); ctx.lineTo(cx + 1.2, cy + 3.4)
                ctx.stroke()
            } else if (btn.iconKind === "translate") {
                ctx.font = "bold 11px sans-serif"
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.fillText("译", cx - 0.2, cy + 0.6)
                ctx.beginPath()
                ctx.roundedRect(cx - 6.8, cy - 6.8, 13.6, 13.6, 3.2, 3.2)
                ctx.stroke()
            } else {
                for (var i = 0; i < 8; ++i) {
                    var a = i * Math.PI / 4.0
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(a) * 5.4, cy + Math.sin(a) * 5.4)
                    ctx.lineTo(cx + Math.cos(a) * 7.4, cy + Math.sin(a) * 7.4)
                    ctx.stroke()
                }
                ctx.beginPath(); ctx.arc(cx, cy, 4.4, 0, Math.PI * 2); ctx.stroke()
                ctx.beginPath(); ctx.arc(cx, cy, 1.7, 0, Math.PI * 2); ctx.stroke()
            }
        }
        Connections { target: btn.theme; function onTextBodyChanged() { iconCanvas.requestPaint() } }
        Connections { target: btn; function onHoveredChanged() { iconCanvas.requestPaint() } }
        Connections { target: btn; function onActiveChanged() { iconCanvas.requestPaint() } }
    }
}
