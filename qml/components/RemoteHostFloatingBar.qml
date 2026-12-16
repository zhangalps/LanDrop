import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

// Independent always-on-top, non-activating mini capsule on the controlled Windows host.
// Stays visible & draggable even after the main Lanora window auto-minimizes.
Window {
    id: hostBar
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: platformHelper.isWindows && remoteDesktop.hosting
    width: Math.max(collapsed ? 42 : 220, pill.implicitWidth + 8)
    height: 40

    property bool collapsed: false
    property point dragOrigin: Qt.point(0, 0)
    property bool positionedOnce: false

    onVisibleChanged: {
        if (visible) {
            collapsed = false
            if (!positionedOnce) {
                positionedOnce = true
                x = Math.max(16, Math.round((Screen.desktopAvailableWidth - width) / 2))
                y = Math.max(16, Screen.desktopAvailableHeight - height - 18)
            }
            raise()
        }
    }

    Rectangle {
        id: pill
        anchors.centerIn: parent
        implicitWidth: hostBar.collapsed ? 34 : (row.implicitWidth + 20)
        height: 34
        radius: 17
        color: hostBar.collapsed ? "#B30F172A" : "#E00F172A"
        border.width: 1
        border.color: "#33FFFFFF"

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeAllCursor
            property bool dragged: false
            onPressed: function(mouse) {
                hostBar.dragOrigin = Qt.point(mouse.x, mouse.y)
                dragged = false
            }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    var dx = mouse.x - hostBar.dragOrigin.x
                    var dy = mouse.y - hostBar.dragOrigin.y
                    if (Math.abs(dx) > 3 || Math.abs(dy) > 3) dragged = true
                    hostBar.x += dx
                    hostBar.y += dy
                }
            }
            onClicked: {
                if (!dragged && hostBar.collapsed) {
                    hostBar.collapsed = false
                }
            }
        }

        // Collapsed mini status dot
        Rectangle {
            visible: hostBar.collapsed
            anchors.centerIn: parent
            width: 10; height: 10; radius: 5
            color: "#22C55E"
            SequentialAnimation on opacity {
                running: hostBar.visible && hostBar.collapsed
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 850 }
                NumberAnimation { to: 1.0; duration: 850 }
            }
        }

        RowLayout {
            id: row
            visible: !hostBar.collapsed
            anchors.centerIn: parent
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                color: "#22C55E"
            }

            Text {
                text: qsTr("%1 控制中").arg(remoteDesktop.remotePeerName)
                color: "#F8FAFC"
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
                Layout.maximumWidth: 140
            }

            Button {
                focusPolicy: Qt.NoFocus
                Layout.preferredHeight: 22
                leftPadding: 8; rightPadding: 8
                text: qsTr("收起")
                onClicked: hostBar.collapsed = true
                background: Rectangle { radius: 11; color: parent.hovered ? "#33FFFFFF" : "#1FFFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#CBD5E1"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                focusPolicy: Qt.NoFocus
                Layout.preferredHeight: 22
                leftPadding: 10; rightPadding: 10
                text: qsTr("停止")
                onClicked: remoteDesktop.stopHosting()
                background: Rectangle { radius: 11; color: parent.hovered ? "#DC2626" : "#EF4444" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
