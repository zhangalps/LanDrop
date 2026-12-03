import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: pane
    required property QtObject theme
    property bool showRailControls: false

    signal settingsRequested()
    signal screenshotRequested()
    signal recordScreenRequested()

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
                    anchors.leftMargin: pane.showRailControls ? 16 : 12
                    anchors.rightMargin: 10
                    spacing: 12

                    AvatarBadge {
                        visible: !pane.showRailControls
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

                    RowLayout {
                        spacing: platformHelper.isAndroid ? 6 : 4

                        HeaderIconButton {
                            theme: pane.theme
                            visible: !pane.showRailControls && platformHelper.isWindows
                            iconKind: "screenshot"
                            tooltipText: qsTr("区域截图 / OCR")
                            onClicked: pane.screenshotRequested()
                        }

                        HeaderIconButton {
                            theme: pane.theme
                            visible: !pane.showRailControls && screenRecorder.supported
                            iconKind: "record"
                            tooltipText: qsTr("屏幕录制")
                            onClicked: pane.recordScreenRequested()
                        }

                        HeaderIconButton {
                            id: plusBtn
                            theme: pane.theme
                            implicitWidth: platformHelper.isAndroid ? 38 : 32
                            implicitHeight: platformHelper.isAndroid ? 38 : 32
                            iconKind: "plus"
                            tooltipText: qsTr("")
                            onClicked: {
                                if (plusMenu.opened) {
                                    plusMenu.close()
                                } else {
                                    var pt = plusBtn.mapToItem(pane, plusBtn.width, plusBtn.height)
                                    plusMenu.x = Math.max(8, pt.x - plusMenu.width)
                                    plusMenu.y = pt.y + 8
                                    plusMenu.open()
                                }
                            }
                        }

                        HeaderIconButton {
                            theme: pane.theme
                            visible: !pane.showRailControls
                            implicitWidth: platformHelper.isAndroid ? 38 : 32
                            implicitHeight: platformHelper.isAndroid ? 38 : 32
                            iconKind: "settings"
                            tooltipText: qsTr("设置")
                            onClicked: pane.settingsRequested()
                        }
                    }
                }
            }
        }

        // Empty State (Centered animated radar when no groups or devices are discovered)
        DiscoveryEmptyState {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: deviceDiscovery.groupModel.count === 0 && deviceDiscovery.count === 0
            theme: pane.theme
            discoverable: deviceDiscovery.discoverable
            onRescanRequested: deviceDiscovery.refreshNow()
            onOpenSettingsRequested: pane.settingsRequested()
        }

        // Scrollable Groups + Nearby Devices
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: deviceDiscovery.groupModel.count > 0 || deviceDiscovery.count > 0
            clip: true
            contentWidth: width
            contentHeight: listContent.implicitHeight + 24

            ColumnLayout {
                id: listContent
                width: parent.width
                spacing: 0

                // Group Section Header
                Item {
                    visible: deviceDiscovery.groupModel.count > 0
                    Layout.fillWidth: true; Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18
                        Text { Layout.fillWidth: true; text: qsTr("群聊"); color: pane.theme.textMuted; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                }

                Repeater {
                    model: deviceDiscovery.groupModel
                    delegate: DeviceListCard {
                        readonly property bool isJoining: groupManager.joiningGroupId === model.groupId
                        Layout.fillWidth: true
                        Layout.leftMargin: 14; Layout.rightMargin: 14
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
                    visible: deviceDiscovery.count > 0
                    Layout.fillWidth: true
                    Layout.topMargin: deviceDiscovery.groupModel.count > 0 ? 8 : 0
                    Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18
                        Text { Layout.fillWidth: true; text: qsTr("附近设备"); color: pane.theme.textMuted; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                }

                Repeater {
                    model: deviceDiscovery
                    delegate: DeviceListCard {
                        Layout.fillWidth: true
                        Layout.leftMargin: 14; Layout.rightMargin: 14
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

    PlusActionMenu {
        id: plusMenu
        parent: pane
        theme: pane.theme
        onCreateGroupRequested: createGroupDialog.open()
        onDirectConnectRequested: directConnectDialog.open()
    }
    CreateGroupDialog { id: createGroupDialog; theme: pane.theme }
    JoinPinDialog { id: joinPinDialog; theme: pane.theme }
    DirectConnectDialog { id: directConnectDialog; theme: pane.theme }
}
