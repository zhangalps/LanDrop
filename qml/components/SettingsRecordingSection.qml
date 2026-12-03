import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: section
    required property QtObject theme
    spacing: 10

    FolderDialog {
        id: saveDirPicker
        title: qsTr("选择默认录屏保存文件夹")
        onAccepted: {
            var local = screenRecorder.localPathFromUrl(selectedFolder)
            if (local.length > 0) screenRecorder.setDefaultSaveDir(local)
        }
    }

    Text {
        text: qsTr("屏幕录制")
        color: section.theme.textMuted
        font.pixelSize: 12
        font.weight: Font.Medium
        Layout.leftMargin: 6
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight
        radius: 18
        color: section.theme.surfaceBg
        border.width: 1
        border.color: section.theme.bubbleBorder

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            spacing: 0

            // 1. Resolution Preset
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: qsTr("录制分辨率")
                        color: section.theme.textPrimary
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { key: "native", label: qsTr("原画") },
                                { key: "1080p",  label: "1080p" },
                                { key: "720p",   label: "720p" }
                            ]
                            delegate: Button {
                                id: resBtn
                                readonly property bool selected: screenRecorder.resolutionPreset === modelData.key
                                height: 32
                                leftPadding: 12; rightPadding: 12
                                text: modelData.label
                                onClicked: screenRecorder.setResolutionPreset(modelData.key)
                                background: Rectangle {
                                    radius: 10
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: resBtn.selected ? section.theme.accent : (resBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: resBtn.selected ? section.theme.accentMid : (resBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                    }
                                }
                                contentItem: Text {
                                    text: resBtn.text
                                    color: resBtn.selected ? "#FFFFFF" : section.theme.textBody
                                    font.pixelSize: 12
                                    font.weight: resBtn.selected ? Font.Medium : Font.Normal
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 2. Frame Rate
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: qsTr("录制帧率")
                        color: section.theme.textPrimary
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: [24, 30, 60]
                            delegate: Button {
                                id: fpsBtn
                                readonly property bool selected: screenRecorder.fps === modelData
                                height: 32
                                leftPadding: 12; rightPadding: 12
                                text: modelData + " FPS"
                                onClicked: screenRecorder.setFps(modelData)
                                background: Rectangle {
                                    radius: 10
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: fpsBtn.selected ? section.theme.accent : (fpsBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: fpsBtn.selected ? section.theme.accentMid : (fpsBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                    }
                                }
                                contentItem: Text {
                                    text: fpsBtn.text
                                    color: fpsBtn.selected ? "#FFFFFF" : section.theme.textBody
                                    font.pixelSize: 12
                                    font.weight: fpsBtn.selected ? Font.Medium : Font.Normal
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 2b. Video Color Format (Compatibility vs PC Text Sharpness)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 14
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: qsTr("视频编码兼容")
                            color: section.theme.textPrimary
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        Text {
                            text: screenRecorder.colorFormat === "yuv444p"
                                  ? qsTr("极清文字 (仅电脑/相册播放)")
                                  : qsTr("标准 yuv420p (支持微信/手机转发)")
                            color: section.theme.textMuted
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { key: "yuv420p", label: qsTr("通用兼容") },
                                { key: "yuv444p", label: qsTr("极清文字") }
                            ]
                            delegate: Button {
                                id: fmtBtn
                                readonly property bool selected: screenRecorder.colorFormat === modelData.key
                                height: 32
                                leftPadding: 10; rightPadding: 10
                                text: modelData.label
                                onClicked: screenRecorder.setColorFormat(modelData.key)
                                background: Rectangle {
                                    radius: 10
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: fmtBtn.selected ? section.theme.accent : (fmtBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: fmtBtn.selected ? section.theme.accentMid : (fmtBtn.hovered ? section.theme.divider : section.theme.inputBg)
                                        }
                                    }
                                }
                                contentItem: Text {
                                    text: fmtBtn.text
                                    color: fmtBtn.selected ? "#FFFFFF" : section.theme.textBody
                                    font.pixelSize: 12
                                    font.weight: fmtBtn.selected ? Font.Medium : Font.Normal
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 3. Default Microphone Toggle
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 66
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 18
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text {
                            text: qsTr("默认开启麦克风录音")
                            color: section.theme.textPrimary
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        Text {
                            text: screenRecorder.hasMicrophone
                                  ? qsTr("开始录屏时自动录制麦克风声音")
                                  : qsTr("未检测到可用麦克风设备")
                            color: section.theme.textMuted
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Switch {
                        id: micSwitch
                        enabled: screenRecorder.hasMicrophone
                        checked: screenRecorder.micEnabled
                        padding: 0
                        implicitWidth: 44
                        implicitHeight: 24
                        hoverEnabled: true
                        onToggled: screenRecorder.setMicEnabled(checked)

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.PointingHandCursor
                        }

                        indicator: Rectangle {
                            implicitWidth: 44
                            implicitHeight: 24
                            radius: 12
                            color: micSwitch.checked
                                   ? section.theme.onlineDot
                                   : (micSwitch.hovered ? section.theme.textMuted : section.theme.divider)
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Rectangle {
                                x: micSwitch.checked ? parent.width - width - 3 : 3
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                radius: 9
                                color: "#FFFFFF"
                                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }
                        }
                        contentItem: Item {}
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 18; height: 1; color: section.theme.divider }

            // 4. Default Save Location
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 14
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text {
                            text: qsTr("默认保存位置")
                            color: section.theme.textPrimary
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        Text {
                            text: screenRecorder.defaultSaveDir
                            color: section.theme.textMuted
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }
                    }

                    Button {
                        text: qsTr("更改...")
                        Layout.preferredHeight: 32
                        leftPadding: 12; rightPadding: 12
                        onClicked: saveDirPicker.open()
                        background: Rectangle {
                            radius: 10
                            color: parent.hovered ? section.theme.divider : section.theme.inputBg
                        }
                        contentItem: Text {
                            text: parent.text
                            color: section.theme.textPrimary
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}
