import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: previewStrip
    required property QtObject theme
    property var imageUrls: []

    signal previewRequested(url imageUrl)
    signal removeAtRequested(int index)
    signal clearAllRequested()

    visible: imageUrls.length > 0
    implicitHeight: visible ? 84 : 0

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 8
        anchors.bottomMargin: 4
        spacing: 10

        ListView {
            id: thumbList
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            spacing: 10
            clip: true
            model: previewStrip.imageUrls

            delegate: Item {
                width: 68
                height: 68

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 4
                    anchors.rightMargin: 4
                    radius: 10
                    color: previewStrip.theme.inputBg
                    border.width: thumbMouse.containsMouse ? 1.5 : 1
                    border.color: thumbMouse.containsMouse ? previewStrip.theme.accent : previewStrip.theme.divider
                    clip: true
                    scale: thumbMouse.pressed ? 0.95 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }

                    Image {
                        anchors.fill: parent
                        source: modelData
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 160
                        sourceSize.height: 160
                    }

                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: previewStrip.previewRequested(modelData)
                    }
                }

                Rectangle {
                    id: removeBtn
                    width: 20
                    height: 20
                    radius: 10
                    anchors.top: parent.top
                    anchors.right: parent.right
                    color: removeMouse.containsMouse ? previewStrip.theme.dangerText : "#CC1E293B"

                    Canvas {
                        anchors.fill: parent
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = "#FFFFFF"
                            ctx.lineWidth = 1.6
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.moveTo(6.5, 6.5)
                            ctx.lineTo(13.5, 13.5)
                            ctx.moveTo(13.5, 6.5)
                            ctx.lineTo(6.5, 13.5)
                            ctx.stroke()
                        }
                    }

                    MouseArea {
                        id: removeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: previewStrip.removeAtRequested(index)
                    }
                }
            }
        }

        Button {
            visible: previewStrip.imageUrls.length > 1
            text: qsTr("清空")
            Layout.preferredHeight: 28
            leftPadding: 10; rightPadding: 10
            onClicked: previewStrip.clearAllRequested()
            background: Rectangle {
                radius: 14
                color: parent.hovered ? previewStrip.theme.divider : previewStrip.theme.badgeBg
            }
            contentItem: Text {
                text: parent.text
                color: previewStrip.theme.textMuted
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
