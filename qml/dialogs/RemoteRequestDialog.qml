import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property string peerName: ""

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 420) - 48, 360)
    modal: true
    focus: true
    closePolicy: Popup.NoAutoClose
    padding: 22

    function openForPeer(name) {
        peerName = name
        open()
    }

    background: Rectangle {
        radius: 18
        color: dlg.theme.surfaceBg
        border.width: 1
        border.color: dlg.theme.divider
    }
    Overlay.modal: Rectangle { color: "#550F172A" }

    contentItem: ColumnLayout {
        spacing: 14

        Text {
            text: qsTr("远程控制请求")
            color: dlg.theme.textPrimary
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: qsTr("设备「%1」请求查看并控制你的电脑屏幕，是否允许？").arg(dlg.peerName)
            color: dlg.theme.textBody
            font.pixelSize: 13
            lineHeight: 1.35
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Button {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                text: qsTr("拒绝")
                onClicked: {
                    remoteDesktop.rejectIncomingControl()
                    dlg.close()
                }
                background: Rectangle {
                    radius: 10
                    color: parent.hovered ? dlg.theme.divider : dlg.theme.inputBg
                }
                contentItem: Text {
                    text: parent.text
                    color: dlg.theme.textBody
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                text: qsTr("允许控制")
                onClicked: {
                    remoteDesktop.acceptIncomingControl()
                    dlg.close()
                }
                background: Rectangle {
                    radius: 10
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: dlg.theme.accent }
                        GradientStop { position: 1.0; color: dlg.theme.accentMid }
                    }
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
}
