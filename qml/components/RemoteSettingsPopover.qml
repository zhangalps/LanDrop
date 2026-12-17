import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// High-craft dark frosted popover card opened from the FPS pill in RemoteToolbar.
Rectangle {
    id: panel
    property bool showPerfOverlay: false
    property bool isLandscape: false
    property bool zoomActive: false
    property bool diagExpanded: true

    signal togglePerfOverlay(bool enabled)
    signal toggleOrientationRequested()
    signal resetZoomRequested()
    signal feedbackMessage(string msg)
    signal closeRequested()

    width: Math.min(328, parent ? parent.width - 24 : 328)
    height: contentCol.implicitHeight + 32
    radius: 16
    color: "#F226282F"
    border.width: 1
    border.color: "#26FFFFFF"

    // Absorb background clicks inside the card
    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 12

        // Row 1: Quality Mode Segmented Control
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: qsTr("模式")
                color: "#F1F5F9"
                font.pixelSize: 13
                font.weight: Font.Medium
                Layout.fillWidth: true
            }

            Rectangle {
                height: 30
                width: modeRow.implicitWidth + 6
                radius: 8
                color: "#14FFFFFF"
                border.width: 1
                border.color: "#1CFFFFFF"

                Row {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [
                            { key: "native", label: qsTr("原画") },
                            { key: "1080p",  label: qsTr("高清") },
                            { key: "720p",   label: qsTr("省流") }
                        ]
                        delegate: Rectangle {
                            readonly property bool sel: remoteDesktop.qualityPreset === modelData.key
                            width: modeLbl.implicitWidth + 18
                            height: 24
                            radius: 6
                            color: sel ? "#3B5B8A" : (modeMa.containsMouse ? "#1AFFFFFF" : "transparent")
                            Text {
                                id: modeLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                color: sel ? "#E2EEFF" : "#94A3B8"
                                font.pixelSize: 12
                                font.weight: sel ? Font.Medium : Font.Normal
                            }
                            MouseArea {
                                id: modeMa
                                anchors.fill: parent
                                hoverEnabled: !platformHelper.isAndroid
                                onClicked: remoteDesktop.qualityPreset = modelData.key
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: qsTr("原画提供原始分辨率与锐利文字；省流模式减少带宽占用。")
            color: "#8E96A4"
            font.pixelSize: 11
            wrapMode: Text.Wrap
            lineHeight: 1.35
        }

        // Row 2: Performance HUD Overlay Switch
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: qsTr("性能浮窗")
                color: "#F1F5F9"
                font.pixelSize: 13
                font.weight: Font.Medium
                Layout.fillWidth: true
            }

            Rectangle {
                height: 30
                width: 82
                radius: 8
                color: "#14FFFFFF"
                border.width: 1
                border.color: "#1CFFFFFF"

                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [
                            { val: false, label: qsTr("关") },
                            { val: true,  label: qsTr("开") }
                        ]
                        delegate: Rectangle {
                            readonly property bool sel: panel.showPerfOverlay === modelData.val
                            width: 37; height: 24; radius: 6
                            color: sel ? "#3B5B8A" : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: sel ? "#E2EEFF" : "#94A3B8"
                                font.pixelSize: 12
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: panel.togglePerfOverlay(modelData.val)
                            }
                        }
                    }
                }
            }
        }

        // Row 3: Quick Action Full-Width Button (Clipboard + Shortcuts)
        Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 8
            color: cbMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF"
            border.width: 1
            border.color: "#22FFFFFF"
            Text {
                anchors.centerIn: parent
                text: qsTr("发送本地剪贴板文字")
                color: "#E2E8F0"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
            MouseArea {
                id: cbMa
                anchors.fill: parent
                hoverEnabled: !platformHelper.isAndroid
                onClicked: {
                    var ok = remoteDesktop.sendClipboardText()
                    panel.feedbackMessage(ok ? qsTr("已将剪贴板文字发送到远程焦点") : qsTr("本地剪贴板无纯文本"))
                    panel.closeRequested()
                }
            }
        }

        // Compact Shortcut Combo Grid
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: [
                    { label: "Win",      keys: [Qt.Key_Meta] },
                    { label: "Alt+Tab",  keys: [Qt.Key_Alt, Qt.Key_Tab] },
                    { label: "任务管理", keys: [Qt.Key_Control, Qt.Key_Shift, Qt.Key_Escape] },
                    { label: "Ctrl+C",   keys: [Qt.Key_Control, Qt.Key_C] },
                    { label: "Ctrl+V",   keys: [Qt.Key_Control, Qt.Key_V] },
                    { label: "Ctrl+Z",   keys: [Qt.Key_Control, Qt.Key_Z] }
                ]
                delegate: Rectangle {
                    Layout.fillWidth: true
                    height: 28
                    radius: 7
                    color: keyMa.pressed ? "#3B5B8A" : (keyMa.containsMouse ? "#1CFFFFFF" : "#10FFFFFF")
                    border.width: 1
                    border.color: "#1AFFFFFF"
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: "#CBD5E1"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: keyMa
                        anchors.fill: parent
                        hoverEnabled: !platformHelper.isAndroid
                        onClicked: {
                            remoteDesktop.sendKeyCombo(modelData.keys)
                            panel.closeRequested()
                        }
                    }
                }
            }
        }

        // Android-specific quick actions (orientation / zoom reset)
        RowLayout {
            visible: platformHelper.isAndroid
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                height: 30; radius: 7
                color: "#12FFFFFF"; border.width: 1; border.color: "#1EFFFFFF"
                Text {
                    anchors.centerIn: parent
                    text: panel.isLandscape ? qsTr("切换为竖屏") : qsTr("切换为横屏")
                    color: "#E2E8F0"; font.pixelSize: 11
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { panel.toggleOrientationRequested(); panel.closeRequested() }
                }
            }

            Rectangle {
                visible: panel.zoomActive
                Layout.fillWidth: true
                height: 30; radius: 7
                color: "#12FFFFFF"; border.width: 1; border.color: "#1EFFFFFF"
                Text {
                    anchors.centerIn: parent
                    text: qsTr("重置缩放 1:1")
                    color: "#E2E8F0"; font.pixelSize: 11
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { panel.resetZoomRequested(); panel.closeRequested() }
                }
            }
        }

        // Divider
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: "#1CFFFFFF"
        }

        // Collapsible Diagnostics Section
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: (panel.diagExpanded ? "▾ " : "▸ ") + qsTr("高级与诊断")
                color: "#94A3B8"
                font.pixelSize: 11
                font.weight: Font.Medium
            }
            Item { Layout.fillWidth: true }
            MouseArea {
                anchors.fill: parent
                onClicked: panel.diagExpanded = !panel.diagExpanded
            }
        }

        ColumnLayout {
            visible: panel.diagExpanded
            Layout.fillWidth: true
            spacing: 8

            Column {
                spacing: 2
                Text { text: qsTr("Video Stream"); color: "#E2E8F0"; font.pixelSize: 11; font.weight: Font.DemiBold }
                Text {
                    text: (remoteDesktop.codecName.length > 0 ? remoteDesktop.codecName : "JPEG")
                          + " · " + remoteDesktop.remoteWidth + " × " + remoteDesktop.remoteHeight
                          + " · " + remoteDesktop.fps + " fps"
                    color: "#94A3B8"; font.pixelSize: 11
                }
            }

            Column {
                spacing: 2
                Text { text: qsTr("Connection"); color: "#E2E8F0"; font.pixelSize: 11; font.weight: Font.DemiBold }
                Text {
                    text: remoteDesktop.remotePeerName + " · " + (remoteDesktop.kbps / 1000).toFixed(1) + " Mbps"
                    color: "#94A3B8"; font.pixelSize: 11
                }
            }
        }
    }
}
