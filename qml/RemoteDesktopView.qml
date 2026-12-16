import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtMultimedia

Rectangle {
    id: view
    required property QtObject theme
    property bool isFullScreen: false
    property bool isLandscape: platformHelper.isAndroid
    property bool showTextBar: false
    property string feedbackText: ""

    // Viewport zoom/pan (primarily for Android precision touch control)
    property real zoomScale: 1.0
    property real panX: 0.0
    property real panY: 0.0

    signal toggleFullScreenRequested()

    function handleBackKey() {
        if (showTextBar) {
            showTextBar = false
            view.forceActiveFocus()
            return true
        }
        if (zoomScale > 1.01) {
            resetZoom()
            return true
        }
        return false
    }

    function showFeedback(msg) {
        feedbackText = msg
        feedbackTimer.restart()
    }

    function clampPan() {
        if (zoomScale <= 1.01) {
            panX = 0
            panY = 0
            return
        }
        var maxX = (view.width * (zoomScale - 1.0)) / 2.0
        var maxY = (view.height * (zoomScale - 1.0)) / 2.0
        panX = Math.max(-maxX, Math.min(maxX, panX))
        panY = Math.max(-maxY, Math.min(maxY, panY))
    }

    function resetZoom() {
        zoomScale = 1.0
        panX = 0
        panY = 0
    }

    function mapToNorm(mx, my) {
        // Convert viewport coordinates back into unscaled videoSurface coordinates
        var cx = view.width / 2.0
        var cy = view.height / 2.0
        var ux = (mx - cx - panX) / zoomScale + cx
        var uy = (my - cy - panY) / zoomScale + cy
        var cr = videoOut.contentRect
        if (cr.width <= 1 || cr.height <= 1) return Qt.point(0.5, 0.5)
        var nx = Math.max(0.0, Math.min(1.0, (ux - cr.x) / cr.width))
        var ny = Math.max(0.0, Math.min(1.0, (uy - cr.y) / cr.height))
        return Qt.point(nx, ny)
    }

    function buttonNumber(btn) {
        if (btn === Qt.RightButton) return 2
        if (btn === Qt.MiddleButton) return 3
        if (btn === Qt.LeftButton) return 1
        return 0
    }

    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: view.feedbackText = ""
    }

    color: "#090D16"
    focus: true
    Component.onCompleted: {
        forceActiveFocus()
        if (platformHelper.isAndroid) {
            isLandscape = true
            platformHelper.setScreenLandscape(true)
        }
    }
    Component.onDestruction: {
        if (platformHelper.isAndroid) {
            platformHelper.setScreenLandscape(false)
        }
    }

    Connections {
        target: remoteDesktop
        function onStateChanged() {
            if (remoteDesktop.viewing && !view.showTextBar) {
                view.forceActiveFocus()
            }
        }
    }

    Keys.onPressed: function(event) {
        if (!remoteDesktop.viewing || view.showTextBar) return
        if (event.key === Qt.Key_Escape && (event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.AltModifier)) {
            event.accepted = true
            remoteDesktop.stopControl()
            return
        }
        event.accepted = true
        remoteDesktop.sendKey(true, event.key, event.text)
    }

    Keys.onReleased: function(event) {
        if (!remoteDesktop.viewing || view.showTextBar) return
        event.accepted = true
        remoteDesktop.sendKey(false, event.key, event.text)
    }

    // Zoomable Video Surface
    Item {
        id: videoSurface
        anchors.fill: parent
        transform: [
            Scale {
                origin.x: view.width / 2
                origin.y: view.height / 2
                xScale: view.zoomScale
                yScale: view.zoomScale
            },
            Translate {
                x: view.panX
                y: view.panY
            }
        ]

        VideoOutput {
            id: videoOut
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit
            Component.onCompleted: remoteDesktop.videoSink = videoOut.videoSink
            Component.onDestruction: {
                if (remoteDesktop.videoSink === videoOut.videoSink) {
                    remoteDesktop.videoSink = null
                }
            }
        }
    }

    // Desktop & Touch Input Surface
    MouseArea {
        id: inputArea
        anchors.fill: parent
        enabled: remoteDesktop.viewing && !pinchHandler.active
        hoverEnabled: !platformHelper.isAndroid
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property real pressX: 0
        property real pressY: 0
        property double lastMoveMs: 0
        property bool holdRightClicked: false

        onPositionChanged: function(mouse) {
            var now = Date.now()
            if (now - lastMoveMs < 14) return
            lastMoveMs = now
            var pt = view.mapToNorm(mouse.x, mouse.y)
            remoteDesktop.sendMouseMove(pt.x, pt.y)
        }
        onPressed: function(mouse) {
            if (!view.showTextBar) view.forceActiveFocus()
            holdRightClicked = false
            pressX = mouse.x
            pressY = mouse.y
            var btn = view.buttonNumber(mouse.button)
            if (btn <= 0) return
            var pt = view.mapToNorm(mouse.x, mouse.y)
            remoteDesktop.sendMouseButton(true, btn, pt.x, pt.y)
        }
        onReleased: function(mouse) {
            if (holdRightClicked) {
                holdRightClicked = false
                return
            }
            var btn = view.buttonNumber(mouse.button)
            if (btn <= 0) return
            var pt = view.mapToNorm(mouse.x, mouse.y)
            remoteDesktop.sendMouseButton(false, btn, pt.x, pt.y)
        }
        onPressAndHold: function(mouse) {
            if (platformHelper.isAndroid && Math.abs(mouse.x - pressX) < 12 && Math.abs(mouse.y - pressY) < 12) {
                holdRightClicked = true
                var pt = view.mapToNorm(mouse.x, mouse.y)
                remoteDesktop.sendMouseButton(false, 1, pt.x, pt.y)
                remoteDesktop.sendMouseButton(true, 2, pt.x, pt.y)
                remoteDesktop.sendMouseButton(false, 2, pt.x, pt.y)
            }
        }
        onWheel: function(wheel) {
            var pt = view.mapToNorm(wheel.x, wheel.y)
            remoteDesktop.sendMouseWheel(wheel.angleDelta.y, pt.x, pt.y)
        }
    }

    // Two-finger pinch-to-zoom & pan on Android touchscreens
    PinchHandler {
        id: pinchHandler
        enabled: platformHelper.isAndroid && remoteDesktop.viewing
        target: null
        property real startScale: 1.0
        property real startPanX: 0.0
        property real startPanY: 0.0
        onActiveChanged: {
            if (active) {
                startScale = view.zoomScale
                startPanX = view.panX
                startPanY = view.panY
            }
        }
        onActiveScaleChanged: {
            view.zoomScale = Math.max(1.0, Math.min(3.5, startScale * activeScale))
            view.clampPan()
        }
        onActiveTranslationChanged: {
            view.panX = startPanX + activeTranslation.x
            view.panY = startPanY + activeTranslation.y
            view.clampPan()
        }
    }

    // Waiting Overlay
    ColumnLayout {
        anchors.centerIn: parent
        visible: remoteDesktop.requesting
        spacing: 14
        BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            running: remoteDesktop.requesting
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("正在等待 %1 允许远程控制...").arg(remoteDesktop.remotePeerName)
            color: "#F8FAFC"
            font.pixelSize: 15
            font.weight: Font.Medium
        }
        Button {
            focusPolicy: Qt.NoFocus
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 36
            leftPadding: 18; rightPadding: 18
            text: qsTr("取消请求")
            onClicked: remoteDesktop.stopControl()
            background: Rectangle { radius: 18; color: "#334155" }
            contentItem: Text {
                text: parent.text; color: "#FFFFFF"; font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }
    }

    // Collapsible, Draggable Top Toolbar
    RemoteToolbar {
        id: topToolbar
        theme: view.theme
        isFullScreen: view.isFullScreen
        isLandscape: view.isLandscape
        showKeyboardBar: view.showTextBar
        zoomActive: view.zoomScale > 1.01
        onToggleKeyboardRequested: {
            view.showTextBar = !view.showTextBar
            if (view.showTextBar) kbBar.focusInput()
            else view.forceActiveFocus()
        }
        onToggleFullScreenRequested: view.toggleFullScreenRequested()
        onToggleOrientationRequested: {
            view.isLandscape = !view.isLandscape
            platformHelper.setScreenLandscape(view.isLandscape)
            view.resetZoom()
        }
        onResetZoomRequested: view.resetZoom()
        onFeedbackMessage: function(msg) { view.showFeedback(msg) }
        onFocusCanvasRequested: if (!view.showTextBar) view.forceActiveFocus()
    }

    // Transient Feedback Pill
    Rectangle {
        visible: view.feedbackText.length > 0 && remoteDesktop.viewing
        anchors.bottom: kbBar.visible ? kbBar.top : parent.bottom
        anchors.bottomMargin: kbBar.visible ? 10 : 28
        anchors.horizontalCenter: parent.horizontalCenter
        width: feedbackLbl.implicitWidth + 24
        height: 28
        radius: 14
        color: "#CC0F172A"
        border.width: 1
        border.color: "#33FFFFFF"
        z: 25
        Text {
            id: feedbackLbl
            anchors.centerIn: parent
            text: view.feedbackText
            color: "#E2E8F0"
            font.pixelSize: 11
        }
    }

    // Bottom Keyboard & Shortcuts Bar
    RemoteKeyboardBar {
        id: kbBar
        theme: view.theme
        active: view.showTextBar
        onCloseRequested: {
            view.showTextBar = false
            view.forceActiveFocus()
        }
        onFeedbackMessage: function(msg) { view.showFeedback(msg) }
    }
}
