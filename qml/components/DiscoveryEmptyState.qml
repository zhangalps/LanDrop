import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: emptyState
    required property QtObject theme
    property bool discoverable: true

    signal rescanRequested()
    signal openSettingsRequested()

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 280)
        spacing: 14

        // Animated Radar Emblem
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 112
            Layout.preferredHeight: 112

            Rectangle {
                id: outerPulse
                anchors.centerIn: parent
                width: 64
                height: 64
                radius: width / 2
                color: "transparent"
                border.width: 1.5
                border.color: emptyState.discoverable ? emptyState.theme.accent : emptyState.theme.divider
                opacity: 0.0

                ParallelAnimation {
                    running: emptyState.visible && emptyState.discoverable
                    loops: Animation.Infinite
                    NumberAnimation { target: outerPulse; property: "width"; from: 64; to: 112; duration: 2000; easing.type: Easing.OutCubic }
                    NumberAnimation { target: outerPulse; property: "height"; from: 64; to: 112; duration: 2000; easing.type: Easing.OutCubic }
                    NumberAnimation { target: outerPulse; property: "opacity"; from: 0.55; to: 0.0; duration: 2000; easing.type: Easing.OutQuad }
                }
            }

            Rectangle {
                id: innerPulse
                anchors.centerIn: parent
                width: 64
                height: 64
                radius: width / 2
                color: "transparent"
                border.width: 1.5
                border.color: emptyState.discoverable ? emptyState.theme.accentMid : emptyState.theme.divider
                opacity: 0.0

                SequentialAnimation {
                    running: emptyState.visible && emptyState.discoverable
                    loops: Animation.Infinite
                    PauseAnimation { duration: 750 }
                    ParallelAnimation {
                        NumberAnimation { target: innerPulse; property: "width"; from: 64; to: 108; duration: 2000; easing.type: Easing.OutCubic }
                        NumberAnimation { target: innerPulse; property: "height"; from: 64; to: 108; duration: 2000; easing.type: Easing.OutCubic }
                        NumberAnimation { target: innerPulse; property: "opacity"; from: 0.45; to: 0.0; duration: 2000; easing.type: Easing.OutQuad }
                    }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 62
                height: 62
                radius: 31
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: emptyState.discoverable ? emptyState.theme.heroGradStart : emptyState.theme.badgeBg }
                    GradientStop { position: 0.55; color: emptyState.discoverable ? emptyState.theme.heroGradMid : emptyState.theme.badgeBg }
                    GradientStop { position: 1.0; color: emptyState.discoverable ? emptyState.theme.heroGradEnd : emptyState.theme.badgeBg }
                }
                border.width: 1
                border.color: emptyState.discoverable ? emptyState.theme.bubbleBorder : emptyState.theme.divider

                Canvas {
                    id: radarIcon
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var cx = width * 0.5
                        var cy = height * 0.58
                        ctx.strokeStyle = emptyState.discoverable ? emptyState.theme.accent : emptyState.theme.textMuted
                        ctx.lineWidth = 2.0
                        ctx.lineCap = "round"
                        // Signal arcs
                        ctx.beginPath()
                        ctx.arc(cx, cy, 7, -Math.PI * 0.80, -Math.PI * 0.20)
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.arc(cx, cy, 13, -Math.PI * 0.82, -Math.PI * 0.18)
                        ctx.stroke()
                        // Center dot
                        ctx.fillStyle = emptyState.discoverable ? emptyState.theme.accentMid : emptyState.theme.textMuted
                        ctx.beginPath()
                        ctx.arc(cx, cy, 2.8, 0, Math.PI * 2)
                        ctx.fill()
                    }
                    Connections {
                        target: emptyState
                        function onDiscoverableChanged() { radarIcon.requestPaint() }
                    }
                    Connections {
                        target: emptyState.theme
                        function onAccentChanged() { radarIcon.requestPaint() }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: emptyState.discoverable ? qsTr("正在搜索附近设备") : qsTr("当前已下线")
            color: emptyState.theme.textPrimary
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeight: 1.35
            text: emptyState.discoverable
                  ? qsTr("请确保对方已打开 LanDrop 并连接同一局域网 / Wi-Fi")
                  : qsTr("已暂停广播本机，前往设置开启「允许附近设备发现」即可恢复")
            color: emptyState.theme.textMuted
            font.pixelSize: 13
        }

        Button {
            id: actionBtn
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            Layout.preferredHeight: 38
            leftPadding: 20; rightPadding: 20
            hoverEnabled: true
            text: emptyState.discoverable ? qsTr("重新扫描") : qsTr("前往设置")
            scale: pressed ? 0.96 : 1.0
            Behavior on scale { NumberAnimation { duration: 100 } }
            onClicked: {
                if (emptyState.discoverable) emptyState.rescanRequested()
                else emptyState.openSettingsRequested()
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                cursorShape: Qt.PointingHandCursor
            }

            background: Rectangle {
                radius: 19
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0.0
                        color: emptyState.discoverable
                               ? (actionBtn.hovered ? emptyState.theme.accentSoft : emptyState.theme.surfaceBg)
                               : emptyState.theme.accent
                    }
                    GradientStop {
                        position: 1.0
                        color: emptyState.discoverable
                               ? (actionBtn.hovered ? emptyState.theme.accentSoft : emptyState.theme.surfaceBg)
                               : emptyState.theme.accentMid
                    }
                }
                border.width: emptyState.discoverable ? 1 : 0
                border.color: actionBtn.hovered ? emptyState.theme.accent : emptyState.theme.bubbleBorder
            }

            contentItem: Text {
                text: actionBtn.text
                color: emptyState.discoverable ? emptyState.theme.accent : "#FFFFFF"
                font.pixelSize: 13
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
