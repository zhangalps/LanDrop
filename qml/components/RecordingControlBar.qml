import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: ctrlBar
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    visible: false
    width: Math.max(360, barShell.implicitWidth + 12)
    height: 54

    property point dragOrigin: Qt.point(0, 0)

    function showNearRegion(screenX, screenY, screenW, rx, ry, rw, rh) {
        var barW = Math.max(360, width)
        var cx = screenX + rx + (rw - barW) / 2
        x = Math.max(screenX + 12, Math.min(screenX + screenW - barW - 12, Math.round(cx)))
        y = (ry > 68) ? Math.round(screenY + ry - 60) : (screenY + 14)
        show()
        raise()
    }

    Rectangle {
        id: barShell
        anchors.centerIn: parent
        implicitWidth: barRow.implicitWidth + 24
        height: 46
        radius: 23
        color: "#EC0F172A"
        border.width: 1
        border.color: "#33FFFFFF"

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeAllCursor
            onPressed: function(mouse) { ctrlBar.dragOrigin = Qt.point(mouse.x, mouse.y) }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    ctrlBar.x += (mouse.x - ctrlBar.dragOrigin.x)
                    ctrlBar.y += (mouse.y - ctrlBar.dragOrigin.y)
                }
            }
        }

        RowLayout {
            id: barRow
            anchors.centerIn: parent
            spacing: 10

            // Breathing Recording Indicator
            Rectangle {
                id: recDot
                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                radius: 5
                color: screenRecorder.paused ? "#F59E0B" : "#EF4444"

                SequentialAnimation {
                    running: ctrlBar.visible && !screenRecorder.paused
                    loops: Animation.Infinite
                    NumberAnimation { target: recDot; property: "opacity"; from: 1.0; to: 0.25; duration: 650 }
                    NumberAnimation { target: recDot; property: "opacity"; from: 0.25; to: 1.0; duration: 650 }
                }
            }

            Text {
                text: screenRecorder.elapsedText
                color: "#F8FAFC"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                font.family: "Consolas"
            }

            Rectangle { width: 1; height: 18; color: "#28FFFFFF" }

            // Pause / Resume
            Button {
                text: screenRecorder.paused ? qsTr("继续") : qsTr("暂停")
                Layout.preferredHeight: 30
                leftPadding: 11; rightPadding: 11
                onClicked: {
                    if (screenRecorder.paused) screenRecorder.resumeRecording()
                    else screenRecorder.pauseRecording()
                }
                background: Rectangle {
                    radius: 15
                    color: parent.hovered ? "#33FFFFFF" : "#1AFFFFFF"
                }
                contentItem: Text {
                    text: parent.text; color: "#F8FAFC"; font.pixelSize: 12; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Live Mic Toggle (enabled when microphone was turned on for this recording)
            Button {
                enabled: screenRecorder.micAttached
                text: (screenRecorder.micAttached && screenRecorder.micEnabled) ? qsTr("开麦") : qsTr("静音")
                Layout.preferredHeight: 30
                leftPadding: 11; rightPadding: 11
                onClicked: screenRecorder.setMicEnabled(!screenRecorder.micEnabled)
                background: Rectangle {
                    radius: 15
                    color: (screenRecorder.micAttached && screenRecorder.micEnabled)
                           ? (parent.hovered ? "#443B82F6" : "#333B82F6")
                           : (parent.hovered ? "#33FFFFFF" : "#1AFFFFFF")
                }
                contentItem: Text {
                    text: parent.text
                    color: !parent.enabled ? "#64748B" : (screenRecorder.micEnabled ? "#93C5FD" : "#CBD5E1")
                    font.pixelSize: 12; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Stop & Finish
            Button {
                text: qsTr("结束")
                Layout.preferredHeight: 30
                leftPadding: 12; rightPadding: 12
                onClicked: screenRecorder.stopRecording()
                background: Rectangle {
                    radius: 15
                    color: parent.hovered ? "#DC2626" : "#EF4444"
                }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 12; font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Discard
            Button {
                text: "×"
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                ToolTip.visible: hovered
                ToolTip.text: qsTr("放弃本次录制")
                onClicked: screenRecorder.discardRecording()
                background: Rectangle {
                    radius: 14
                    color: parent.hovered ? "#33EF4444" : "transparent"
                }
                contentItem: Text {
                    text: parent.text; color: "#94A3B8"; font.pixelSize: 16
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
