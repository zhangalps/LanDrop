import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: pane
    required property QtObject theme

    signal settingsRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: theme.pageBg }
        GradientStop { position: 1.0; color: theme.pageBgEnd }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Clean Local Device Header (Rename & Online toggle moved to SettingsPane)
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 78

            Rectangle {
                anchors.fill: parent
                anchors.margins: 10
                radius: 18
                border.width: 1
                border.color: pane.theme.bubbleBorder

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: pane.theme.heroGradStart }
                    GradientStop { position: 0.55; color: pane.theme.heroGradMid }
                    GradientStop { position: 1.0; color: pane.theme.heroGradEnd }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 10
                    spacing: 12

                    AvatarBadge {
                        theme: pane.theme
                        size: 40
                        seed: deviceDiscovery.localDeviceId
                        labelText: deviceDiscovery.localDeviceName
                        showStatusDot: true
                        statusColor: deviceDiscovery.online ? pane.theme.onlineDot : pane.theme.textMuted
                        dotBorderColor: pane.theme.surfaceBg
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: deviceDiscovery.localDeviceName
                            color: pane.theme.textPrimary
                            font.pixelSize: 15; font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!deviceDiscovery.discoverable) return qsTr("已下线 · 不可见")
                                if (deviceDiscovery.localIpAddress.length === 0) return qsTr("未获取局域网 IP")
                                return transferManager.serverPort === 45455
                                       ? deviceDiscovery.localIpAddress
                                       : (deviceDiscovery.localIpAddress + ":" + transferManager.serverPort)
                            }
                            color: pane.theme.textMuted; font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }

                    Button {
                        id: settingsBtn
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        hoverEnabled: true
                        onClicked: pane.settingsRequested()
                        scale: pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.PointingHandCursor
                        }

                        background: Rectangle {
                            radius: 18
                            color: settingsBtn.hovered ? pane.theme.surfaceBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        contentItem: Canvas {
                            id: gearCanvas
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                var cx = width * 0.5
                                var cy = height * 0.5
                                ctx.strokeStyle = settingsBtn.hovered ? pane.theme.accent : pane.theme.textBody
                                ctx.lineWidth = 1.7
                                ctx.lineCap = "round"
                                // Outer gear teeth
                                for (var i = 0; i < 8; ++i) {
                                    var a = i * Math.PI / 4.0
                                    ctx.beginPath()
                                    ctx.moveTo(cx + Math.cos(a) * 6.2, cy + Math.sin(a) * 6.2)
                                    ctx.lineTo(cx + Math.cos(a) * 8.4, cy + Math.sin(a) * 8.4)
                                    ctx.stroke()
                                }
                                // Inner ring
                                ctx.beginPath()
                                ctx.arc(cx, cy, 5.2, 0, Math.PI * 2)
                                ctx.stroke()
                                ctx.beginPath()
                                ctx.arc(cx, cy, 2.0, 0, Math.PI * 2)
                                ctx.stroke()
                            }
                            Connections {
                                target: pane.theme
                                function onTextBodyChanged() { gearCanvas.requestPaint() }
                            }
                            Connections {
                                target: settingsBtn
                                function onHoveredChanged() { gearCanvas.requestPaint() }
                            }
                        }
                    }
                }
            }
        }

        // Scrollable Groups + Nearby Devices
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: listContent.implicitHeight + 24

            ColumnLayout {
                id: listContent
                width: parent.width
                spacing: 0

                // Group Section Header
                Item {
                    Layout.fillWidth: true; Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 14
                        Text { Layout.fillWidth: true; text: qsTr("群聊"); color: pane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium }
                        Button {
                            text: qsTr("+ 新建群聊"); Layout.preferredHeight: 26; leftPadding: 10; rightPadding: 10
                            onClicked: createGroupDialog.open()
                            background: Rectangle { radius: 8; color: parent.hovered ? pane.theme.divider : "transparent" }
                            contentItem: Text {
                                text: parent.text; color: pane.theme.accent; font.pixelSize: 12; font.weight: Font.Medium
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                Repeater {
                    model: deviceDiscovery.groupModel
                    delegate: DeviceListCard {
                        readonly property bool isJoining: groupManager.joiningGroupId === model.groupId
                        Layout.fillWidth: true
                        Layout.leftMargin: 16; Layout.rightMargin: 16
                        Layout.topMargin: 4; Layout.bottomMargin: 6
                        theme: pane.theme
                        isGroup: true
                        isSelected: groupManager.activeGroupId === model.groupId
                        avatarSeed: model.groupId
                        titleText: model.groupName
                        subtitleText: {
                            var base = model.memberCount + qsTr(" 人")
                            if (model.isHost) return qsTr("我创建的") + " · " + base
                            if (model.isJoined) return qsTr("已加入") + " · " + base
                            if (isJoining) return qsTr("等待群主确认...")
                            return (model.hasPin ? qsTr("需口令 · ") : "") + model.hostName
                        }
                        subtitleColor: (model.isJoined || model.isHost)
                                       ? pane.theme.onlineDot
                                       : (isJoining ? pane.theme.pendingDot : pane.theme.textMuted)
                        unreadCount: model.unreadCount
                        trailingActionText: {
                            if (model.isJoined || model.isHost) return ""
                            return isJoining ? qsTr("申请中") : qsTr("加入")
                        }
                        onClicked: {
                            if (isJoining) return
                            if (model.isJoined || model.isHost) groupManager.selectGroup(model.groupId)
                            else if (model.hasPin) joinPinDialog.openForGroup(model.groupId, model.groupName, model.hostId, model.hostName, model.hostIp, model.hostPort)
                            else groupManager.joinGroup(model.groupId, model.groupName, model.hostId, model.hostName, model.hostIp, model.hostPort, "")
                        }
                    }
                }

                // Nearby Devices Section Header
                Item {
                    Layout.fillWidth: true
                    Layout.topMargin: deviceDiscovery.groupModel.count > 0 ? 8 : 0
                    Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 14
                        Text { Layout.fillWidth: true; text: qsTr("附近设备"); color: pane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium }
                        Button {
                            text: qsTr("手动连接"); Layout.preferredHeight: 26; leftPadding: 10; rightPadding: 10
                            onClicked: directConnectDialog.open()
                            background: Rectangle { radius: 8; color: parent.hovered ? pane.theme.divider : "transparent" }
                            contentItem: Text {
                                text: parent.text; color: pane.theme.accent; font.pixelSize: 12; font.weight: Font.Medium
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                Repeater {
                    model: deviceDiscovery
                    delegate: DeviceListCard {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16; Layout.rightMargin: 16
                        Layout.topMargin: 4; Layout.bottomMargin: 6
                        theme: pane.theme
                        isGroup: false
                        isSelected: transferManager.activePeerId === model.deviceId
                        avatarSeed: model.deviceId
                        titleText: model.deviceName
                        subtitleText: {
                            if (model.connectionState === 3) return qsTr("已连接") + " · " + model.ipAddress
                            if (model.connectionState === 1) return qsTr("等待对方确认...")
                            if (model.connectionState === 2) return qsTr("请求连接...")
                            return model.ipAddress
                        }
                        subtitleColor: model.connectionState === 3 ? pane.theme.onlineDot : pane.theme.textMuted
                        unreadCount: model.unreadCount
                        showDot: true
                        dotColor: model.connectionState === 3
                                  ? pane.theme.onlineDot
                                  : ((model.connectionState === 1 || model.connectionState === 2) ? pane.theme.pendingDot : pane.theme.divider)
                        onClicked: transferManager.connectToDevice(model.deviceId, model.deviceName, model.platform, model.ipAddress, model.tcpPort)
                    }
                }
            }
        }
    }

    CreateGroupDialog { id: createGroupDialog; theme: pane.theme }
    JoinPinDialog { id: joinPinDialog; theme: pane.theme }
    DirectConnectDialog { id: directConnectDialog; theme: pane.theme }
}
