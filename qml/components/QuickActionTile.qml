import QtQuick
import QtQuick.Layouts

Rectangle {
    id: tile
    required property QtObject theme
    property string iconKind: "group" // "group" | "connect"
    property string titleText: ""
    property string subtitleText: ""

    signal clicked()

    implicitHeight: platformHelper.isAndroid ? 62 : 56
    radius: 16
    color: tileMouse.containsMouse ? tile.theme.surfaceElevated : tile.theme.surfaceBg
    border.width: 1
    border.color: tileMouse.containsMouse ? tile.theme.accent : tile.theme.bubbleBorder
    scale: tileMouse.pressed ? 0.97 : 1.0

    Behavior on color { ColorAnimation { duration: 130 } }
    Behavior on border.color { ColorAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            radius: 11
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: tile.iconKind === "record"
                           ? "#EF4444"
                           : (tile.iconKind === "group" ? tile.theme.accent : tile.theme.accentMid)
                }
                GradientStop {
                    position: 1.0
                    color: tile.iconKind === "record"
                           ? "#F97316"
                           : (tile.iconKind === "group" ? tile.theme.accentMid : tile.theme.accentEnd)
                }
            }

            Canvas {
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = "#FFFFFF"
                    ctx.lineWidth = 1.8
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    if (tile.iconKind === "record") {
                        ctx.beginPath()
                        ctx.arc(width * 0.50, height * 0.50, width * 0.24, 0, Math.PI * 2)
                        ctx.stroke()
                        ctx.fillStyle = "#FFFFFF"
                        ctx.beginPath()
                        ctx.arc(width * 0.50, height * 0.50, width * 0.11, 0, Math.PI * 2)
                        ctx.fill()
                    } else if (tile.iconKind === "group") {
                        ctx.beginPath()
                        ctx.moveTo(width * 0.50, height * 0.30)
                        ctx.lineTo(width * 0.50, height * 0.70)
                        ctx.moveTo(width * 0.30, height * 0.50)
                        ctx.lineTo(width * 0.70, height * 0.50)
                        ctx.stroke()
                    } else {
                        // Link / Direct connect icon
                        ctx.beginPath()
                        ctx.arc(width * 0.38, height * 0.50, width * 0.14, Math.PI * 0.35, Math.PI * 1.65)
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.arc(width * 0.62, height * 0.50, width * 0.14, -Math.PI * 0.65, Math.PI * 0.65)
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.moveTo(width * 0.42, height * 0.50)
                        ctx.lineTo(width * 0.58, height * 0.50)
                        ctx.stroke()
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: tile.titleText
                color: tile.theme.textPrimary
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: tile.subtitleText
                color: tile.theme.textMuted
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
