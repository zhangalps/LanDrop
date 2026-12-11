import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: settingsPane
    required property QtObject theme

    signal backRequested()
    signal toastRequested(string message)

    gradient: Gradient {
        GradientStop { position: 0.0; color: settingsPane.theme.pageBg }
        GradientStop { position: 1.0; color: settingsPane.theme.pageBgEnd }
    }

    RenameDialog {
        id: renameDialog
        theme: settingsPane.theme
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Bar
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: platformHelper.isAndroid ? 66 : 58

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 16
                anchors.topMargin: platformHelper.isAndroid ? 8 : 0
                spacing: 8

                Button {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    onClicked: settingsPane.backRequested()
                    background: Rectangle {
                        radius: 20
                        color: parent.hovered ? settingsPane.theme.badgeBg : "transparent"
                    }
                    contentItem: Canvas {
                        id: backArrowCanvas
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = settingsPane.theme.textPrimary
                            ctx.lineWidth = 2.0
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            ctx.beginPath()
                            ctx.moveTo(width * 0.58, height * 0.28)
                            ctx.lineTo(width * 0.36, height * 0.50)
                            ctx.lineTo(width * 0.58, height * 0.72)
                            ctx.stroke()
                        }
                        Connections {
                            target: settingsPane.theme
                            function onTextPrimaryChanged() { backArrowCanvas.requestPaint() }
                        }
                    }
                }

                Text {
                    text: qsTr("设置")
                    color: settingsPane.theme.textPrimary
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 36

            ColumnLayout {
                id: contentColumn
                width: Math.min(parent.width - 32, 540)
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 12
                spacing: 18

                // Gemini-style Gradient Identity Card
                SettingsIdentityCard {
                    Layout.fillWidth: true
                    theme: settingsPane.theme
                    onRenameClicked: renameDialog.open()
                }

                // Section 1: Visibility & Network
                Text {
                    text: qsTr("设备与网络")
                    color: settingsPane.theme.textMuted
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    Layout.leftMargin: 6
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: netGroupCol.implicitHeight
                    radius: 18
                    color: settingsPane.theme.surfaceBg
                    border.width: 1
                    border.color: settingsPane.theme.bubbleBorder

                    ColumnLayout {
                        id: netGroupCol
                        anchors.fill: parent
                        spacing: 0

                        // Online Visibility Toggle
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 68

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Text {
                                        text: qsTr("允许附近设备发现")
                                        color: settingsPane.theme.textPrimary
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        text: qsTr("关闭后立即下线，不再出现在他人设备列表")
                                        color: settingsPane.theme.textMuted
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Switch {
                                    id: discoverSwitch
                                    checked: deviceDiscovery.discoverable
                                    padding: 0
                                    implicitWidth: 44
                                    implicitHeight: 24
                                    hoverEnabled: true
                                    onToggled: deviceDiscovery.setDiscoverable(checked)

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    indicator: Rectangle {
                                        implicitWidth: 44
                                        implicitHeight: 24
                                        radius: 12
                                        color: discoverSwitch.checked
                                               ? settingsPane.theme.onlineDot
                                               : (discoverSwitch.hovered ? settingsPane.theme.textMuted : settingsPane.theme.divider)
                                        Behavior on color { ColorAnimation { duration: 150 } }

                                        Rectangle {
                                            x: discoverSwitch.checked ? parent.width - width - 3 : 3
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

                        NetworkInterfaceSelector {
                            Layout.fillWidth: true
                            theme: settingsPane.theme
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 18
                            Layout.rightMargin: 18
                            height: 1
                            color: settingsPane.theme.divider
                        }

                        // Local IP & Port Info
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 56

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                spacing: 12

                                Text {
                                    text: qsTr("本机局域网地址")
                                    color: settingsPane.theme.textPrimary
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: deviceDiscovery.localIpAddress.length > 0
                                          ? (deviceDiscovery.localIpAddress + ":" + transferManager.serverPort)
                                          : qsTr("未连接局域网")
                                    color: settingsPane.theme.textMuted
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }
                }

                // Section 2: Screen Recording (Windows only)
                SettingsRecordingSection {
                    Layout.fillWidth: true
                    visible: screenRecorder.supported
                    theme: settingsPane.theme
                }

                // Section 3: Appearance
                Text {
                    text: qsTr("外观主题")
                    color: settingsPane.theme.textMuted
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    Layout.leftMargin: 6
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    radius: 18
                    color: settingsPane.theme.surfaceBg
                    border.width: 1
                    border.color: settingsPane.theme.bubbleBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Repeater {
                            model: [
                                { key: "system", label: qsTr("跟随系统") },
                                { key: "light",  label: qsTr(" 浅色 ") },
                                { key: "dark",   label: qsTr(" 深色 ") }
                            ]
                            delegate: Button {
                                id: themeBtn
                                readonly property bool selected: platformHelper.themeMode === modelData.key
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                text: modelData.label
                                onClicked: platformHelper.setThemeMode(modelData.key)

                                background: Rectangle {
                                    radius: 12
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: themeBtn.selected ? settingsPane.theme.accent : (themeBtn.hovered ? settingsPane.theme.inputBg : "transparent")
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: themeBtn.selected ? settingsPane.theme.accentMid : (themeBtn.hovered ? settingsPane.theme.inputBg : "transparent")
                                        }
                                    }
                                }
                                contentItem: Text {
                                    text: themeBtn.text
                                    color: themeBtn.selected ? "#FFFFFF" : settingsPane.theme.textBody
                                    font.pixelSize: 13
                                    font.weight: themeBtn.selected ? Font.Medium : Font.Normal
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }
                }

                // Section 2b: Local AI (Ollama OCR & Translation, Windows)
                SettingsAiSection {
                    visible: platformHelper.isWindows
                    Layout.fillWidth: true
                    theme: settingsPane.theme
                    onToastRequested: function(msg) { settingsPane.toastRequested(msg) }
                }

                // Section 3: About
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: 18
                    color: settingsPane.theme.surfaceBg
                    border.width: 1
                    border.color: settingsPane.theme.bubbleBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18

                        Text {
                            text: "Lanora"
                            color: settingsPane.theme.textPrimary
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                        }
                        Text {
                            text: "v1.0.0 · 局域网直连快传"
                            color: settingsPane.theme.textMuted
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
