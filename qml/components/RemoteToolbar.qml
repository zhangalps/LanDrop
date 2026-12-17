import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// Collapsible, pinnable, horizontally draggable top toolbar for RemoteDesktopView.
// Responsive: compact mobile capsule (never overflows/clips FPS) vs full desktop bar.
Item {
    id: toolbar
    required property QtObject theme
    property bool isFullScreen: false
    property bool isLandscape: false
    property bool showKeyboardBar: false
    property bool zoomActive: false
    property bool pinned: false
    property bool expanded: true
    property real xOffset: 0

    readonly property bool compact: platformHelper.isAndroid || width < 680

    signal toggleKeyboardRequested()
    signal toggleFullScreenRequested()
    signal toggleOrientationRequested()
    signal resetZoomRequested()
    signal feedbackMessage(string msg)
    signal focusCanvasRequested()

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: expanded ? ((platformHelper.isAndroid && !isLandscape) ? 76 : 58) : (platformHelper.isAndroid ? 34 : 22)
    z: 20

    function reveal() {
        expanded = true
        if (!pinned) autoHideTimer.restart()
    }

    function collapse() {
        shortcutMenu.close()
        moreMenu.close()
        expanded = false
    }

    Timer {
        id: autoHideTimer
        interval: 3500
        running: toolbar.expanded && !toolbar.pinned && remoteDesktop.viewing && !shortcutMenu.opened && !moreMenu.opened
        onTriggered: {
            if (!toolbar.pinned && !barHover.containsMouse && !shortcutMenu.opened && !moreMenu.opened) {
                toolbar.expanded = false
            }
        }
    }

    // Top-edge hover / tap strip to reveal toolbar when collapsed
    Item {
        id: handleArea
        visible: !toolbar.expanded
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: toolbar.xOffset
        width: 112
        height: platformHelper.isAndroid ? 32 : 20

        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: platformHelper.isAndroid ? 4 : 2
            anchors.horizontalCenter: parent.horizontalCenter
            width: 72
            height: platformHelper.isAndroid ? 18 : 10
            radius: height / 2
            color: handleMa.containsMouse ? "#E61E293B" : "#AA0F172A"
            border.width: 1
            border.color: "#44FFFFFF"

            Rectangle {
                anchors.centerIn: parent
                width: 26; height: 2; radius: 1
                color: "#CBD5E1"
            }
        }

        MouseArea {
            id: handleMa
            anchors.fill: parent
            hoverEnabled: !platformHelper.isAndroid
            onEntered: if (!platformHelper.isAndroid) toolbar.reveal()
            onClicked: toolbar.reveal()
        }
    }

    // Expanded Floating Capsule
    Rectangle {
        id: barPill
        visible: toolbar.expanded
        anchors.top: parent.top
        anchors.topMargin: (platformHelper.isAndroid && !toolbar.isLandscape) ? 26 : 8
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: toolbar.compact ? 0 : toolbar.xOffset
        width: Math.min(parent.width - 16, barRow.implicitWidth + 20)
        height: 40
        radius: 20
        color: "#DC0F172A"
        border.width: 1
        border.color: "#33FFFFFF"
        clip: true

        MouseArea {
            id: barHover
            anchors.fill: parent
            hoverEnabled: !platformHelper.isAndroid
            property real dragStartX: 0
            property real originOffset: 0
            onEntered: autoHideTimer.stop()
            onExited: if (!toolbar.pinned && !shortcutMenu.opened && !moreMenu.opened) autoHideTimer.restart()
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
            spacing: toolbar.compact ? 6 : 7

            Rectangle {
                Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                color: remoteDesktop.viewing ? "#22C55E" : "#F59E0B"
            }

            // Desktop peer name
            Text {
                visible: !toolbar.compact
                text: remoteDesktop.remotePeerName
                color: "#FFFFFF"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.maximumWidth: 130
            }

            // Desktop full stats
            Text {
                visible: remoteDesktop.viewing && !toolbar.compact
                text: remoteDesktop.remoteWidth + "×" + remoteDesktop.remoteHeight
                      + " · " + remoteDesktop.fps + " FPS · "
                      + (remoteDesktop.kbps / 1000).toFixed(1) + " Mbps"
                      + (remoteDesktop.codecName.length > 0 ? (" · " + remoteDesktop.codecName) : "")
                color: "#94A3B8"
                font.pixelSize: 11
            }

            // Compact/Android stats: always clearly visible, never clipped
            Text {
                visible: toolbar.compact
                text: remoteDesktop.viewing
                      ? (remoteDesktop.fps + " FPS" + (remoteDesktop.codecName.length > 0 ? (" · " + remoteDesktop.codecName) : ""))
                      : qsTr("连接中")
                color: "#E2E8F0"
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            // Desktop quality preset toggle
            Row {
                visible: !toolbar.compact
                spacing: 3
                Repeater {
                    model: [
                        { key: "720p",   label: qsTr("流畅") },
                        { key: "1080p",  label: qsTr("高清") },
                        { key: "native", label: qsTr("原画") }
                    ]
                    delegate: Button {
                        readonly property bool sel: remoteDesktop.qualityPreset === modelData.key
                        focusPolicy: Qt.NoFocus
                        height: 26; leftPadding: 9; rightPadding: 9; text: modelData.label
                        onClicked: {
                            remoteDesktop.qualityPreset = modelData.key
                            toolbar.focusCanvasRequested()
                        }
                        background: Rectangle { radius: 13; color: sel ? toolbar.theme.accent : "#26FFFFFF" }
                        contentItem: Text {
                            text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            // Desktop shortcuts combo menu button
            Button {
                id: comboBtn
                visible: !toolbar.compact
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 9; rightPadding: 9
                text: qsTr("组合键")
                onClicked: shortcutMenu.open()
                background: Rectangle { radius: 13; color: shortcutMenu.opened ? toolbar.theme.accent : "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }

                Menu {
                    id: shortcutMenu
                    y: comboBtn.height + 6
                    onClosed: if (!toolbar.pinned) autoHideTimer.restart()

                    MenuItem { text: "Win"; onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Meta]) }
                    MenuItem { text: "Alt + Tab"; onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Alt, Qt.Key_Tab]) }
                    MenuItem { text: "Ctrl + C"; onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Control, Qt.Key_C]) }
                    MenuItem { text: "Ctrl + V"; onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Control, Qt.Key_V]) }
                    MenuItem { text: "Ctrl + Z"; onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Control, Qt.Key_Z]) }
                    MenuItem { text: qsTr("任务管理器 (Ctrl+Shift+Esc)"); onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Escape]) }
                    MenuItem {
                        text: qsTr("发送本地剪贴板文字")
                        onTriggered: {
                            var ok = remoteDesktop.sendClipboardText()
                            toolbar.feedbackMessage(ok ? qsTr("已将剪贴板文字发送到远程焦点") : qsTr("本地剪贴板无纯文本"))
                        }
                    }
                }
            }

            // Soft keyboard / text bar (always visible)
            Button {
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 9; rightPadding: 9
                text: qsTr("键盘")
                onClicked: toolbar.toggleKeyboardRequested()
                background: Rectangle { radius: 13; color: toolbar.showKeyboardBar ? toolbar.theme.accent : "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Compact/Android "More" overflow menu (packs quality, combos, clipboard, zoom reset, pin)
            Button {
                id: moreBtn
                visible: toolbar.compact
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 9; rightPadding: 9
                text: qsTr("更多")
                onClicked: moreMenu.open()
                background: Rectangle { radius: 13; color: moreMenu.opened ? toolbar.theme.accent : "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }

                Menu {
                    id: moreMenu
                    y: moreBtn.height + 6
                    onClosed: if (!toolbar.pinned) autoHideTimer.restart()

                    MenuItem {
                        text: (remoteDesktop.qualityPreset === "720p" ? "✓ " : "   ") + qsTr("流畅 (720p)")
                        onTriggered: remoteDesktop.qualityPreset = "720p"
                    }
                    MenuItem {
                        text: (remoteDesktop.qualityPreset === "1080p" ? "✓ " : "   ") + qsTr("高清 (1080p)")
                        onTriggered: remoteDesktop.qualityPreset = "1080p"
                    }
                    MenuItem {
                        text: (remoteDesktop.qualityPreset === "native" ? "✓ " : "   ") + qsTr("原画 (2K无缩放)")
                        onTriggered: remoteDesktop.qualityPreset = "native"
                    }
                    MenuSeparator {}
                    MenuItem {
                        visible: platformHelper.isAndroid
                        height: visible ? implicitHeight : 0
                        text: toolbar.isLandscape ? qsTr("切换为竖屏") : qsTr("切换为横屏")
                        onTriggered: toolbar.toggleOrientationRequested()
                    }
                    MenuItem {
                        visible: toolbar.zoomActive
                        height: visible ? implicitHeight : 0
                        text: qsTr("重置画面缩放 (1:1)")
                        onTriggered: toolbar.resetZoomRequested()
                    }
                    MenuItem {
                        text: qsTr("发送本地剪贴板文字")
                        onTriggered: {
                            var ok = remoteDesktop.sendClipboardText()
                            toolbar.feedbackMessage(ok ? qsTr("已将剪贴板文字发送到远程焦点") : qsTr("本地剪贴板无纯文本"))
                        }
                    }
                    MenuItem { text: qsTr("任务管理器 (Ctrl+Shift+Esc)"); onTriggered: remoteDesktop.sendKeyCombo([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Escape]) }
                    MenuItem {
                        text: toolbar.pinned ? qsTr("取消固定工具栏") : qsTr("固定工具栏")
                        onTriggered: {
                            toolbar.pinned = !toolbar.pinned
                            toolbar.feedbackMessage(toolbar.pinned ? qsTr("工具栏已固定") : qsTr("工具栏已恢复自动隐藏"))
                        }
                    }
                }
            }

            // Desktop fullscreen toggle
            Button {
                visible: !platformHelper.isAndroid && !toolbar.compact
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 9; rightPadding: 9
                text: toolbar.isFullScreen ? qsTr("退出全屏") : qsTr("全屏")
                onClicked: {
                    toolbar.toggleFullScreenRequested()
                    toolbar.focusCanvasRequested()
                }
                background: Rectangle { radius: 13; color: toolbar.isFullScreen ? toolbar.theme.accent : "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Desktop dedicated Pin / Auto-hide toggle (single click)
            Button {
                visible: !toolbar.compact
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 9; rightPadding: 9
                text: toolbar.pinned ? qsTr("已固定") : qsTr("固定")
                onClicked: {
                    toolbar.pinned = !toolbar.pinned
                    if (toolbar.pinned) autoHideTimer.stop()
                    else autoHideTimer.restart()
                    toolbar.feedbackMessage(toolbar.pinned ? qsTr("工具栏已固定") : qsTr("工具栏已恢复自动隐藏"))
                    toolbar.focusCanvasRequested()
                }
                background: Rectangle { radius: 13; color: toolbar.pinned ? toolbar.theme.accent : "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Collapse / Hide toolbar
            Button {
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 8; rightPadding: 8
                text: toolbar.compact ? "▴" : qsTr("收起")
                onClicked: {
                    toolbar.pinned = false
                    toolbar.collapse()
                    toolbar.focusCanvasRequested()
                }
                background: Rectangle { radius: 13; color: "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#E2E8F0"; font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            // Disconnect
            Button {
                focusPolicy: Qt.NoFocus
                height: 26; leftPadding: 10; rightPadding: 10
                text: qsTr("断开")
                onClicked: remoteDesktop.stopControl()
                background: Rectangle { radius: 13; color: "#EF4444" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 11; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
