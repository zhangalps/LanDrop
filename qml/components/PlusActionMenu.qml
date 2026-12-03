import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Popup {
    id: menuPopup
    required property QtObject theme

    signal createGroupRequested()
    signal directConnectRequested()

    width: platformHelper.isAndroid ? 238 : 184
    padding: platformHelper.isAndroid ? 8 : 6
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 110; easing.type: Easing.OutQuad }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 90 }
    }

    background: Rectangle {
        radius: platformHelper.isAndroid ? 16 : 14
        color: menuPopup.theme.surfaceBg
        border.width: 1
        border.color: menuPopup.theme.divider
    }

    contentItem: ColumnLayout {
        spacing: platformHelper.isAndroid ? 4 : 2

        Repeater {
            model: [
                { key: "group", label: qsTr("发起群聊"), sub: qsTr("多人传文件/聊天") },
                { key: "connect", label: qsTr("通过 IP 连接"), sub: qsTr("手动直连设备") }
            ]
            delegate: Rectangle {
                id: itemRow
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: platformHelper.isAndroid ? 58 : 44
                radius: platformHelper.isAndroid ? 12 : 10
                color: (itemArea.pressed || itemArea.containsMouse) ? menuPopup.theme.accentSoft : "transparent"
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: platformHelper.isAndroid ? 14 : 10
                    anchors.rightMargin: platformHelper.isAndroid ? 14 : 10
                    spacing: platformHelper.isAndroid ? 12 : 10

                    Canvas {
                        width: platformHelper.isAndroid ? 22 : 18
                        height: platformHelper.isAndroid ? 22 : 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.save()
                            ctx.scale(width / 18.0, height / 18.0)
                            ctx.strokeStyle = menuPopup.theme.accent
                            ctx.lineWidth = 1.65
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            if (itemRow.modelData.key === "group") {
                                ctx.beginPath(); ctx.arc(7, 6.5, 2.6, 0, Math.PI * 2); ctx.stroke()
                                ctx.beginPath(); ctx.arc(7, 14.5, 4.4, Math.PI * 1.12, Math.PI * 1.88); ctx.stroke()
                                ctx.beginPath(); ctx.arc(13, 7.5, 2.0, 0, Math.PI * 2); ctx.stroke()
                                ctx.beginPath(); ctx.arc(13, 14.5, 3.4, Math.PI * 1.2, Math.PI * 1.9); ctx.stroke()
                            } else {
                                ctx.beginPath()
                                ctx.moveTo(7.5, 10.5); ctx.lineTo(10.5, 7.5)
                                ctx.moveTo(6.2, 8.2); ctx.lineTo(4.6, 9.8); ctx.arc(6.3, 11.5, 2.4, Math.PI * 1.25, Math.PI * 0.25, true)
                                ctx.moveTo(11.8, 9.8); ctx.lineTo(13.4, 8.2); ctx.arc(11.7, 6.5, 2.4, Math.PI * 0.25, Math.PI * 1.25, true)
                                ctx.stroke()
                            }
                            ctx.restore()
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: platformHelper.isAndroid ? 3 : 1
                        Text {
                            text: itemRow.modelData.label
                            color: menuPopup.theme.textPrimary
                            font.pixelSize: platformHelper.isAndroid ? 16 : 13
                            font.weight: Font.Medium
                        }
                        Text {
                            text: itemRow.modelData.sub
                            color: menuPopup.theme.textMuted
                            font.pixelSize: platformHelper.isAndroid ? 13 : 11
                        }
                    }
                }

                MouseArea {
                    id: itemArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menuPopup.close()
                        if (itemRow.modelData.key === "group") menuPopup.createGroupRequested()
                        else menuPopup.directConnectRequested()
                    }
                }
            }
        }
    }
}
