import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: card
    required property QtObject theme

    signal renameClicked()

    implicitHeight: 96
    radius: 20
    border.width: 1
    border.color: card.theme.bubbleBorder

    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: card.theme.heroGradStart }
        GradientStop { position: 0.52; color: card.theme.heroGradMid }
        GradientStop { position: 1.0; color: card.theme.heroGradEnd }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 14

        AvatarBadge {
            theme: card.theme
            size: 52
            seed: deviceDiscovery.localDeviceId
            labelText: deviceDiscovery.localDeviceName
            showStatusDot: true
            statusColor: deviceDiscovery.online ? card.theme.onlineDot : card.theme.textMuted
            dotBorderColor: card.theme.surfaceBg
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: deviceDiscovery.localDeviceName
                color: card.theme.textPrimary
                font.pixelSize: 17
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: deviceDiscovery.discoverable
                      ? qsTr("当前在线 · 附近设备可发现")
                      : qsTr("已下线 · 对附近设备不可见")
                color: deviceDiscovery.discoverable ? card.theme.onlineDot : card.theme.textMuted
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        Button {
            text: qsTr("重命名")
            Layout.preferredHeight: 34
            leftPadding: 14; rightPadding: 14
            onClicked: card.renameClicked()
            scale: pressed ? 0.96 : 1.0
            Behavior on scale { NumberAnimation { duration: 100 } }

            background: Rectangle {
                radius: 17
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: card.theme.accent }
                    GradientStop { position: 1.0; color: card.theme.accentMid }
                }
                opacity: parent.hovered ? 0.9 : 1.0
            }
            contentItem: Text {
                text: parent.text
                color: "#FFFFFF"
                font.pixelSize: 13
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
