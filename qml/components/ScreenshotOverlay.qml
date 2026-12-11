import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: overlay
    required property QtObject theme

    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    modality: Qt.NonModal
    visible: false
    color: "#000000"

    property string snapshotPath: ""
    property url snapshotUrl: ""
    property real dpr: 1.0

    property real startX: 0
    property real startY: 0
    property real selX: 0
    property real selY: 0
    property real selW: 0
    property real selH: 0
    property bool dragging: false
    readonly property bool hasSelection: !dragging && selW >= 8 && selH >= 8

    signal imageCaptured(url croppedUrl)
    signal ocrRequested(url croppedUrl)
    signal translateRequested(url croppedUrl)
    signal copiedToClipboard()
    signal cancelled()

    function beginCapture(snap) {
        if (!snap || !snap.imageUrl) {
            overlay.cancelled()
            return
        }
        snapshotPath = snap.imagePath
        snapshotUrl = snap.imageUrl
        dpr = snap.dpr ? snap.dpr : 1.0
        x = snap.screenX
        y = snap.screenY
        width = snap.logicalWidth
        height = snap.logicalHeight
        selX = 0; selY = 0; selW = 0; selH = 0
        dragging = false
        showFullScreen()
        requestActivate()
        keyScope.forceActiveFocus()
    }

    function cropCurrentSelection() {
        return platformHelper.cropScreenshot(snapshotPath, selX, selY, selW, selH, dpr)
    }

    function dismiss() {
        visible = false
        snapshotPath = ""
        snapshotUrl = ""
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            overlay.dismiss()
            overlay.cancelled()
        }

        Image {
            anchors.fill: parent
            source: overlay.snapshotUrl
            fillMode: Image.Stretch
            cache: false
        }

        // 4-sided dimming mask around selection
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: overlay.selW > 0 ? overlay.selY : parent.height
            color: "#7A0B1120"
        }
        Rectangle {
            visible: overlay.selW > 0
            anchors.left: parent.left; anchors.right: parent.right
            y: overlay.selY + overlay.selH
            height: Math.max(0, parent.height - (overlay.selY + overlay.selH))
            color: "#7A0B1120"
        }
        Rectangle {
            visible: overlay.selW > 0
            x: 0; y: overlay.selY
            width: Math.max(0, overlay.selX)
            height: overlay.selH
            color: "#7A0B1120"
        }
        Rectangle {
            visible: overlay.selW > 0
            x: overlay.selX + overlay.selW; y: overlay.selY
            width: Math.max(0, parent.width - (overlay.selX + overlay.selW))
            height: overlay.selH
            color: "#7A0B1120"
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    overlay.dismiss()
                    overlay.cancelled()
                    return
                }
                overlay.dragging = true
                overlay.startX = mouse.x
                overlay.startY = mouse.y
                overlay.selX = mouse.x
                overlay.selY = mouse.y
                overlay.selW = 0
                overlay.selH = 0
            }
            onPositionChanged: function(mouse) {
                if (!overlay.dragging) return
                var cx = Math.max(0, Math.min(parent.width, mouse.x))
                var cy = Math.max(0, Math.min(parent.height, mouse.y))
                overlay.selX = Math.min(overlay.startX, cx)
                overlay.selY = Math.min(overlay.startY, cy)
                overlay.selW = Math.abs(cx - overlay.startX)
                overlay.selH = Math.abs(cy - overlay.startY)
            }
            onReleased: overlay.dragging = false
        }

        // Selection Border
        Rectangle {
            visible: overlay.selW > 2 && overlay.selH > 2
            x: overlay.selX; y: overlay.selY
            width: overlay.selW; height: overlay.selH
            color: "transparent"
            border.width: 1.8
            border.color: overlay.theme.accent
        }

        // Size Pill
        Rectangle {
            visible: overlay.selW > 8 && overlay.selH > 8
            x: Math.max(8, overlay.selX)
            y: overlay.selY >= 32 ? overlay.selY - 28 : overlay.selY + 6
            width: sizeLabel.implicitWidth + 16
            height: 22
            radius: 6
            color: "#CC0F172A"
            Text {
                id: sizeLabel
                anchors.centerIn: parent
                text: Math.round(overlay.selW * overlay.dpr) + " × " + Math.round(overlay.selH * overlay.dpr)
                color: "#F8FAFC"
                font.pixelSize: 11
            }
        }

        // Floating Action Bar (Confirm / OCR / Cancel)
        Rectangle {
            id: actionBar
            visible: overlay.hasSelection
            x: Math.max(12, Math.min(parent.width - width - 12, overlay.selX + overlay.selW - width))
            y: (overlay.selY + overlay.selH + height + 14 < parent.height)
               ? (overlay.selY + overlay.selH + 10)
               : Math.max(12, overlay.selY - height - 10)
            width: barRow.implicitWidth + 16
            height: 42
            radius: 14
            color: overlay.theme.surfaceBg
            border.width: 1
            border.color: overlay.theme.divider

            RowLayout {
                id: barRow
                anchors.centerIn: parent
                spacing: 6

                Button {
                    text: qsTr("文字识别")
                    Layout.preferredHeight: 30
                    leftPadding: 12; rightPadding: 12
                    onClicked: {
                        var u = overlay.cropCurrentSelection()
                        overlay.dismiss()
                        if (u.toString().length > 0) overlay.ocrRequested(u)
                        else overlay.cancelled()
                    }
                    background: Rectangle {
                        radius: 10
                        color: parent.hovered ? overlay.theme.accentSoft : overlay.theme.inputBg
                    }
                    contentItem: Text {
                        text: parent.text; color: overlay.theme.accent; font.pixelSize: 12; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    text: qsTr("截图翻译")
                    Layout.preferredHeight: 30
                    leftPadding: 12; rightPadding: 12
                    onClicked: {
                        var u = overlay.cropCurrentSelection()
                        overlay.dismiss()
                        if (u.toString().length > 0) overlay.translateRequested(u)
                        else overlay.cancelled()
                    }
                    background: Rectangle {
                        radius: 10
                        color: parent.hovered ? overlay.theme.accentSoft : overlay.theme.inputBg
                    }
                    contentItem: Text {
                        text: parent.text; color: overlay.theme.accent; font.pixelSize: 12; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    text: qsTr("取消")
                    Layout.preferredHeight: 30
                    leftPadding: 12; rightPadding: 12
                    onClicked: {
                        overlay.dismiss()
                        overlay.cancelled()
                    }
                    background: Rectangle { radius: 10; color: parent.hovered ? overlay.theme.pageBg : "transparent" }
                    contentItem: Text {
                        text: parent.text; color: overlay.theme.textMuted; font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    text: qsTr("确定")
                    Layout.preferredHeight: 30
                    leftPadding: 14; rightPadding: 14
                    onClicked: {
                        var u = overlay.cropCurrentSelection()
                        overlay.dismiss()
                        if (u.toString().length > 0) {
                            platformHelper.copyImageToClipboard(u.toString())
                            overlay.imageCaptured(u)
                        } else {
                            overlay.cancelled()
                        }
                    }
                    background: Rectangle {
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: overlay.theme.accent }
                            GradientStop { position: 1.0; color: overlay.theme.accentMid }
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
