import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// Minimalist dark-frosted floating pill toolbar modeled on modern remote desktop UX.
// Keeps only essential controls on the pill; moves quality, shortcuts & diagnostics into RemoteSettingsPopover.
Item {
    id: toolbar
    required property QtObject theme
    property bool isFullScreen: false
    property bool isLandscape: false
    property bool showKeyboardBar: false
    property bool zoomActive: false
    property bool pinned: false
    property bool expanded: true
    property bool settingsOpen: false
    property bool showPerfOverlay: false
    property real xOffset: 0

    readonly property bool compact: platformHelper.isAndroid || width < 560

    signal toggleKeyboardRequested()
    signal toggleFullScreenRequested()
    signal toggleOrientationRequested()
    signal resetZoomRequested()
    signal feedbackMessage(string msg)
    signal focusCanvasRequested()

    anchors.fill: parent
    z: 20

    function reveal() {
        expanded = true
        if (!pinned && !settingsOpen) autoHideTimer.restart()
    }

    function collapse() {
        settingsOpen = false
        expanded = false
    }

    Timer {
        id: autoHideTimer
        interval: 3800
        running: toolbar.expanded && !toolbar.pinned && !toolbar.settingsOpen && remoteDesktop.viewing
        onTriggered: {
            if (!toolbar.pinned && !toolbar.settingsOpen && !barHover.containsMouse) {
                toolbar.expanded = false
            }
        }
    }

    // Dismiss settings popover when clicking anywhere outside
    MouseArea {
        visible: toolbar.settingsOpen
        anchors.fill: parent
        onClicked: {
            toolbar.settingsOpen = false
            toolbar.focusCanvasRequested()
        }
    }

    // Optional compact floating performance HUD (toggled in settings popover)
    Rectangle {
        visible: toolbar.showPerfOverlay && remoteDesktop.viewing
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: (platformHelper.isAndroid && !toolbar.isLandscape) ? 34 : 12
        anchors.leftMargin: 12
        width: perfTxt.implicitWidth + 18
        height: 26
        radius: 8
        color: "#BF1A1C22"
        border.width: 1
        border.color: "#22FFFFFF"
        Text {
            id: perfTxt
            anchors.centerIn: parent
            text: (remoteDesktop.codecName.length > 0 ? remoteDesktop.codecName : "JPEG")
                  + "  " + remoteDesktop.remoteWidth + "×" + remoteDesktop.remoteHeight
                  + "  " + remoteDesktop.fps + " fps  "
                  + (remoteDesktop.kbps / 1000).toFixed(1) + " Mbps"
            color: "#CBD5E1"
            font.pixelSize: 11
            font.family: "Consolas"
        }
    }

    // Top-edge slim pull handle when collapsed
    Item {
        visible: !toolbar.expanded
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: toolbar.compact ? 0 : toolbar.xOffset
        width: 108
        height: platformHelper.isAndroid ? 30 : 18

        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: platformHelper.isAndroid ? 5 : 3
            anchors.horizontalCenter: parent.horizontalCenter
            width: 64
            height: platformHelper.isAndroid ? 14 : 7
            radius: height / 2
            color: handleMa.containsMouse ? "#E62C2E35" : "#AA26282F"
            border.width: 1
            border.color: "#38FFFFFF"
        }

        MouseArea {
            id: handleMa
            anchors.fill: parent
            hoverEnabled: !platformHelper.isAndroid
            onEntered: if (!platformHelper.isAndroid) toolbar.reveal()
            onClicked: toolbar.reveal()
        }
    }

    // Minimalist Floating Pill
    Rectangle {
        id: barPill
        visible: toolbar.expanded
        anchors.top: parent.top
        anchors.topMargin: (platformHelper.isAndroid && !toolbar.isLandscape) ? 26 : 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: toolbar.compact ? 0 : toolbar.xOffset
        width: Math.min(parent.width - 16, barRow.implicitWidth + 20)
        height: 38
        radius: 19
        color: "#E02B2D34"
        border.width: 1
        border.color: "#28FFFFFF"

        MouseArea {
            id: barHover
            anchors.fill: parent
            hoverEnabled: !platformHelper.isAndroid
            property real dragStartX: 0
            property real originOffset: 0
            onEntered: autoHideTimer.stop()
            onExited: if (!toolbar.pinned && !toolbar.settingsOpen) autoHideTimer.restart()
            onPressed: function(mouse) {
                dragStartX = mouse.x
                originOffset = toolbar.xOffset
            }
            onPositionChanged: function(mouse) {
                if (pressed && !toolbar.compact) {
                    var maxOff = Math.max(0, (toolbar.width - barPill.width) / 2 - 8)
                    toolbar.xOffset = Math.max(-maxOff, Math.min(maxOff, originOffset + (mouse.x - dragStartX)))
                }
            }
        }

        RowLayout {
            id: barRow
            anchors.centerIn: parent
            spacing: toolbar.compact ? 8 : 10

            // 1. Pin / Auto-hide icon button
            Item {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26
                Rectangle {
                    anchors.fill: parent; radius: 13
                    color: toolbar.pinned ? "#3360A5FA" : (pinMa.containsMouse ? "#1FFFFFFF" : "transparent")
                }
                Canvas {
                    id: pinCanvas
                    anchors.centerIn: parent; width: 14; height: 14
                    property bool active: toolbar.pinned
                    onActiveChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = active ? "#60A5FA" : "#CBD5E1"
                        ctx.lineWidth = 1.4
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(8.5, 2.2); ctx.lineTo(11.8, 5.5)
                        ctx.lineTo(8.6, 8.7); ctx.lineTo(5.3, 5.4); ctx.closePath()
                        ctx.moveTo(6.8, 7.2); ctx.lineTo(2.5, 11.5)
                        ctx.stroke()
                    }
                }
                MouseArea {
                    id: pinMa
                    anchors.fill: parent
                    hoverEnabled: !platformHelper.isAndroid
                    onClicked: {
                        toolbar.pinned = !toolbar.pinned
                        if (toolbar.pinned) autoHideTimer.stop()
                        else autoHideTimer.restart()
                        toolbar.feedbackMessage(toolbar.pinned ? qsTr("顶栏已固定") : qsTr("顶栏已恢复自动隐藏"))
                        toolbar.focusCanvasRequested()
                    }
                }
            }

            // 2. Peer / Display Label + status dot (desktop / landscape)
            Row {
                visible: !toolbar.compact
                spacing: 6
                Text {
                    text: remoteDesktop.remotePeerName
                    color: "#E2E8F0"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 126)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    width: 6; height: 6; radius: 3
                    color: remoteDesktop.viewing ? "#60A5FA" : "#F59E0B"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // 3. Settings & FPS Capsule Pill (opens popover)
            Rectangle {
                height: 26
                width: fpsRow.implicitWidth + 18
                radius: 13
                color: toolbar.settingsOpen ? "#3B5B8A" : (fpsMa.containsMouse ? "#2BFFFFFF" : "#1DFFFFFF")

                Row {
                    id: fpsRow
                    anchors.centerIn: parent
                    spacing: 6
                    Canvas {
                        width: 13; height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = "#E2E8F0"
                            ctx.lineWidth = 1.3
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.moveTo(1.5, 4); ctx.lineTo(11.5, 4)
                            ctx.moveTo(1.5, 9); ctx.lineTo(11.5, 9)
                            ctx.stroke()
                            ctx.fillStyle = "#E2E8F0"
                            ctx.beginPath(); ctx.arc(4.5, 4, 1.6, 0, Math.PI * 2); ctx.fill()
                            ctx.beginPath(); ctx.arc(8.5, 9, 1.6, 0, Math.PI * 2); ctx.fill()
                        }
                    }
                    Text {
                        text: remoteDesktop.viewing ? (remoteDesktop.fps + " fps") : qsTr("连接中")
                        color: "#F8FAFC"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: fpsMa
                    anchors.fill: parent
                    hoverEnabled: !platformHelper.isAndroid
                    onClicked: {
                        toolbar.settingsOpen = !toolbar.settingsOpen
                        if (!toolbar.settingsOpen) toolbar.focusCanvasRequested()
                    }
                }
            }

            // 4. Keyboard icon button
            Row {
                spacing: 4
                Rectangle {
                    width: kbRow.implicitWidth + 12; height: 26; radius: 13
                    color: toolbar.showKeyboardBar ? "#3B5B8A" : (kbMa.containsMouse ? "#1FFFFFFF" : "transparent")
                    Row {
                        id: kbRow
                        anchors.centerIn: parent
                        spacing: 5
                        Canvas {
                            width: 15; height: 12
                            anchors.verticalCenter: parent.verticalCenter
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = "#E2E8F0"
                                ctx.lineWidth = 1.2
                                ctx.strokeRect(1, 1, 13, 10)
                                ctx.fillStyle = "#E2E8F0"
                                ctx.fillRect(3, 3.5, 1.6, 1.6); ctx.fillRect(6.5, 3.5, 1.6, 1.6); ctx.fillRect(10, 3.5, 1.6, 1.6)
                                ctx.fillRect(4.2, 7.5, 6.6, 1.4)
                            }
                        }
                        Text {
                            visible: !toolbar.compact
                            text: qsTr("键盘")
                            color: "#E2E8F0"
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: kbMa
                        anchors.fill: parent
                        hoverEnabled: !platformHelper.isAndroid
                        onClicked: toolbar.toggleKeyboardRequested()
                    }
                }
            }

            // 5. Fullscreen (Desktop) or Rotate (Android)
            Rectangle {
                height: 26
                width: fsRow.implicitWidth + 12
                radius: 13
                color: (toolbar.isFullScreen && !platformHelper.isAndroid) ? "#3B5B8A" : (fsMa.containsMouse ? "#1FFFFFFF" : "transparent")
                Row {
                    id: fsRow
                    anchors.centerIn: parent
                    spacing: 5
                    Canvas {
                        width: 13; height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = "#E2E8F0"
                            ctx.lineWidth = 1.3
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.moveTo(1.5, 4.5); ctx.lineTo(1.5, 1.5); ctx.lineTo(4.5, 1.5)
                            ctx.moveTo(8.5, 1.5); ctx.lineTo(11.5, 1.5); ctx.lineTo(11.5, 4.5)
                            ctx.moveTo(11.5, 8.5); ctx.lineTo(11.5, 11.5); ctx.lineTo(8.5, 11.5)
                            ctx.moveTo(4.5, 11.5); ctx.lineTo(1.5, 11.5); ctx.lineTo(1.5, 8.5)
                            ctx.stroke()
                        }
                    }
                    Text {
                        visible: !toolbar.compact
                        text: toolbar.isFullScreen ? qsTr("退出") : qsTr("全屏")
                        color: "#E2E8F0"
                        font.pixelSize: 12
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: fsMa
                    anchors.fill: parent
                    hoverEnabled: !platformHelper.isAndroid
                    onClicked: {
                        if (platformHelper.isAndroid) toolbar.toggleOrientationRequested()
                        else toolbar.toggleFullScreenRequested()
                        toolbar.focusCanvasRequested()
                    }
                }
            }

            // Divider
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                color: "#28FFFFFF"
            }

            // 6. Disconnect circular icon button
            Rectangle {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26
                radius: 13
                color: discMa.containsMouse ? "#45EF4444" : "#24EF4444"
                border.width: 1
                border.color: "#55EF4444"
                Canvas {
                    anchors.centerIn: parent; width: 12; height: 12
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = "#FCA5A5"
                        ctx.lineWidth = 1.5
                        ctx.lineCap = "round"
                        ctx.beginPath()
                        ctx.moveTo(2.5, 2.5); ctx.lineTo(9.5, 9.5)
                        ctx.moveTo(9.5, 2.5); ctx.lineTo(2.5, 9.5)
                        ctx.stroke()
                    }
                }
                MouseArea {
                    id: discMa
                    anchors.fill: parent
                    hoverEnabled: !platformHelper.isAndroid
                    onClicked: remoteDesktop.stopControl()
                }
            }
        }
    }

    // Settings & Diagnostics Popover anchored cleanly beneath the pill
    RemoteSettingsPopover {
        visible: toolbar.settingsOpen && toolbar.expanded
        anchors.top: barPill.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: barPill.horizontalCenter
        showPerfOverlay: toolbar.showPerfOverlay
        isLandscape: toolbar.isLandscape
        zoomActive: toolbar.zoomActive
        onTogglePerfOverlay: function(v) { toolbar.showPerfOverlay = v }
        onToggleOrientationRequested: toolbar.toggleOrientationRequested()
        onResetZoomRequested: toolbar.resetZoomRequested()
        onFeedbackMessage: function(m) { toolbar.feedbackMessage(m) }
        onCloseRequested: {
            toolbar.settingsOpen = false
            toolbar.focusCanvasRequested()
        }
    }
}
