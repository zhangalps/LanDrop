import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: selector
    required property QtObject theme

    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    modality: Qt.NonModal
    visible: false
    color: "#000000"

    property url snapshotUrl: ""
    property int screenX: 0
    property int screenY: 0
    property real dpr: 1.0

    property string captureMode: "fullscreen" // "fullscreen" | "window" | "region"
    property var desktopWindows: []
    property string selectedWindowTitle: ""
    property bool windowLocked: false

    property real startX: 0
    property real startY: 0
    property real selX: 0
    property real selY: 0
    property real selW: 0
    property real selH: 0
    property bool dragging: false
    readonly property bool hasSelection: !dragging && selW >= 16 && selH >= 16

    signal startRequested(int sx, int sy, real rx, real ry, real rw, real rh, real dpr, bool isFullScreen)
    signal cancelled()

    function selectFullScreen() {
        captureMode = "fullscreen"
        selectedWindowTitle = ""
        windowLocked = false
        selX = 0; selY = 0
        selW = width; selH = height
    }

    function selectWindowMode() {
        captureMode = "window"
        windowLocked = false
        if (desktopWindows.length > 0) {
            applyWindowRect(desktopWindows[0])
        } else {
            selectedWindowTitle = ""
            selX = 0; selY = 0; selW = 0; selH = 0
        }
    }

    function selectRegionMode() {
        captureMode = "region"
        selectedWindowTitle = ""
        windowLocked = false
        selX = 0; selY = 0; selW = 0; selH = 0
    }

    function applyWindowRect(winObj) {
        if (!winObj) return
        selectedWindowTitle = winObj.title
        selX = winObj.x
        selY = winObj.y
        selW = winObj.width
        selH = winObj.height
    }

    function hitTestWindow(mx, my) {
        for (var i = 0; i < desktopWindows.length; ++i) {
            var w = desktopWindows[i]
            if (mx >= w.x && mx <= w.x + w.width && my >= w.y && my <= w.y + w.height) {
                return w
            }
        }
        return null
    }

    function beginSelect(snap) {
        if (!snap || !snap.imageUrl) {
            selector.cancelled()
            return
        }
        snapshotUrl = snap.imageUrl
        screenX = snap.screenX
        screenY = snap.screenY
        dpr = snap.dpr ? snap.dpr : 1.0
        x = snap.screenX
        y = snap.screenY
        width = snap.logicalWidth
        height = snap.logicalHeight
        dragging = false
        desktopWindows = screenRecorder.listVisibleWindows(screenX, screenY, width, height, dpr)
        selectFullScreen()
        showFullScreen()
        requestActivate()
        keyScope.forceActiveFocus()
    }

    function dismiss() {
        visible = false
        snapshotUrl = ""
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            selector.dismiss()
            selector.cancelled()
        }

        Image {
            anchors.fill: parent
            source: selector.snapshotUrl
            fillMode: Image.Stretch
            cache: false
        }

        // 4-sided dimming mask
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: selector.selW > 0 ? selector.selY : parent.height
            color: "#7A0B1120"
        }
        Rectangle {
            visible: selector.selW > 0
            anchors.left: parent.left; anchors.right: parent.right
            y: selector.selY + selector.selH
            height: Math.max(0, parent.height - (selector.selY + selector.selH))
            color: "#7A0B1120"
        }
        Rectangle {
            visible: selector.selW > 0
            x: 0; y: selector.selY
            width: Math.max(0, selector.selX)
            height: selector.selH
            color: "#7A0B1120"
        }
        Rectangle {
            visible: selector.selW > 0
            x: selector.selX + selector.selW; y: selector.selY
            width: Math.max(0, parent.width - (selector.selX + selector.selW))
            height: selector.selH
            color: "#7A0B1120"
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: selector.captureMode === "window" ? Qt.PointingHandCursor : Qt.CrossCursor
            onPressed: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    selector.dismiss()
                    selector.cancelled()
                    return
                }
                if (selector.captureMode === "window") {
                    var hit = selector.hitTestWindow(mouse.x, mouse.y)
                    if (hit) {
                        selector.applyWindowRect(hit)
                        selector.windowLocked = true
                    }
                    return
                }
                // Dragging in fullscreen or region mode switches to custom region
                selector.captureMode = "region"
                selector.selectedWindowTitle = ""
                selector.dragging = true
                selector.startX = mouse.x
                selector.startY = mouse.y
                selector.selX = mouse.x
                selector.selY = mouse.y
                selector.selW = 0
                selector.selH = 0
            }
            onPositionChanged: function(mouse) {
                if (selector.captureMode === "window" && !selector.windowLocked) {
                    var hit = selector.hitTestWindow(mouse.x, mouse.y)
                    if (hit) selector.applyWindowRect(hit)
                    return
                }
                if (!selector.dragging) return
                var cx = Math.max(0, Math.min(parent.width, mouse.x))
                var cy = Math.max(0, Math.min(parent.height, mouse.y))
                selector.selX = Math.min(selector.startX, cx)
                selector.selY = Math.min(selector.startY, cy)
                selector.selW = Math.abs(cx - selector.startX)
                selector.selH = Math.abs(cy - selector.startY)
            }
            onReleased: selector.dragging = false
        }

        // Selection Border
        Rectangle {
            visible: selector.selW > 2 && selector.selH > 2
            x: selector.selX; y: selector.selY
            width: selector.selW; height: selector.selH
            color: "transparent"
            border.width: 2.5
            border.color: selector.captureMode === "window" ? selector.theme.accent : "#EF4444"
        }

        // Window Title / Size Pill
        Rectangle {
            visible: selector.selW > 16 && selector.selH > 16
            x: Math.max(12, selector.selX)
            y: selector.selY >= 36 ? selector.selY - 30 : selector.selY + 12
            width: Math.min(parent.width - 24, sizeText.implicitWidth + 18)
            height: 24
            radius: 7
            color: "#CC0F172A"
            Text {
                id: sizeText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 14)
                elide: Text.ElideRight
                text: {
                    var dim = Math.round(selector.selW * selector.dpr) + " × " + Math.round(selector.selH * selector.dpr)
                    if (selector.captureMode === "window" && selector.selectedWindowTitle.length > 0)
                        return selector.selectedWindowTitle + "  ·  " + dim
                    if (selector.captureMode === "fullscreen")
                        return qsTr("全屏") + "  ·  " + dim
                    return dim
                }
                color: "#F8FAFC"
                font.pixelSize: 11
            }
        }

        // Top Mode Switcher (Fullscreen / Window / Region)
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            width: modeRow.implicitWidth + 12
            height: 40
            radius: 20
            color: "#E80F172A"
            border.width: 1
            border.color: "#33FFFFFF"

            RowLayout {
                id: modeRow
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: [
                        { key: "fullscreen", label: qsTr("全屏") },
                        { key: "window",     label: qsTr("窗口") },
                        { key: "region",     label: qsTr("区域") }
                    ]
                    delegate: Button {
                        id: modeBtn
                        readonly property bool active: selector.captureMode === modelData.key
                        text: modelData.label
                        Layout.preferredHeight: 30
                        leftPadding: 14; rightPadding: 14
                        onClicked: {
                            if (modelData.key === "fullscreen") selector.selectFullScreen()
                            else if (modelData.key === "window") selector.selectWindowMode()
                            else selector.selectRegionMode()
                        }
                        background: Rectangle {
                            radius: 15
                            color: modeBtn.active ? selector.theme.accent : (modeBtn.hovered ? "#22FFFFFF" : "transparent")
                        }
                        contentItem: Text {
                            text: modeBtn.text
                            color: modeBtn.active ? "#FFFFFF" : "#CBD5E1"
                            font.pixelSize: 12; font.weight: modeBtn.active ? Font.DemiBold : Font.Normal
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }

        // Pre-recording Action Bar
        Rectangle {
            id: actionBar
            visible: selector.hasSelection
            x: selector.captureMode === "fullscreen"
               ? Math.round((parent.width - width) / 2)
               : Math.max(12, Math.min(parent.width - width - 12, selector.selX + selector.selW - width))
            y: selector.captureMode === "fullscreen"
               ? (parent.height - height - 28)
               : ((selector.selY + selector.selH + height + 16 < parent.height)
                  ? (selector.selY + selector.selH + 10)
                  : Math.max(68, selector.selY + selector.selH - height - 14))
            width: barRow.implicitWidth + 18
            height: 44
            radius: 14
            color: selector.theme.surfaceBg
            border.width: 1
            border.color: selector.theme.divider

            RowLayout {
                id: barRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: {
                        var res = screenRecorder.resolutionPreset === "native" ? qsTr("原画") : screenRecorder.resolutionPreset
                        return res + " · " + screenRecorder.fps + " FPS"
                    }
                    color: selector.theme.textMuted
                    font.pixelSize: 12
                    leftPadding: 6; rightPadding: 4
                }

                Button {
                    enabled: screenRecorder.hasMicrophone
                    text: screenRecorder.micEnabled ? qsTr("录音: 开") : qsTr("录音: 关")
                    Layout.preferredHeight: 30
                    leftPadding: 10; rightPadding: 10
                    onClicked: screenRecorder.setMicEnabled(!screenRecorder.micEnabled)
                    background: Rectangle {
                        radius: 10
                        color: screenRecorder.micEnabled ? selector.theme.accentSoft : (parent.hovered ? selector.theme.pageBg : selector.theme.inputBg)
                    }
                    contentItem: Text {
                        text: parent.text
                        color: !parent.enabled ? selector.theme.textMuted : (screenRecorder.micEnabled ? selector.theme.accent : selector.theme.textBody)
                        font.pixelSize: 12; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    text: qsTr("取消")
                    Layout.preferredHeight: 30
                    leftPadding: 10; rightPadding: 10
                    onClicked: {
                        selector.dismiss()
                        selector.cancelled()
                    }
                    background: Rectangle { radius: 10; color: parent.hovered ? selector.theme.pageBg : "transparent" }
                    contentItem: Text {
                        text: parent.text; color: selector.theme.textMuted; font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    text: qsTr("开始录制")
                    Layout.preferredHeight: 30
                    leftPadding: 14; rightPadding: 14
                    onClicked: {
                        var isFull = (selector.captureMode === "fullscreen")
                        var sx = selector.screenX, sy = selector.screenY
                        var rx = selector.selX, ry = selector.selY, rw = selector.selW, rh = selector.selH
                        var d = selector.dpr
                        console.log("[ScreenRecord] Start button clicked mode=" + selector.captureMode + " sel=" + rw + "x" + rh)
                        selector.dismiss()
                        Qt.callLater(function() {
                            console.log("[ScreenRecord] Qt.callLater emitting startRequested")
                            selector.startRequested(sx, sy, rx, ry, rw, rh, d, isFull)
                        })
                    }
                    background: Rectangle {
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#EF4444" }
                            GradientStop { position: 1.0; color: "#F97316" }
                        }
                    }
                    contentItem: Text {
                        text: parent.text; color: "#FFFFFF"; font.pixelSize: 12; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
