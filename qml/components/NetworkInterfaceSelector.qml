import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property QtObject theme
    spacing: 0

    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 18
        Layout.rightMargin: 18
        height: 1
        color: root.theme.divider
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 62

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 14
            spacing: 10

            Text {
                text: qsTr("连接网卡")
                color: root.theme.textPrimary
                font.pixelSize: 14
                font.weight: Font.Medium
            }

            ComboBox {
                id: nicCombo
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                model: deviceDiscovery.networkInterfaces
                textRole: "label"
                valueRole: "id"

                function syncSelection() {
                    var list = deviceDiscovery.networkInterfaces
                    for (var i = 0; i < list.length; ++i) {
                        if (list[i].id === deviceDiscovery.selectedInterfaceId) {
                            if (currentIndex !== i) currentIndex = i
                            return
                        }
                    }
                    if (list.length > 0) currentIndex = 0
                }

                Component.onCompleted: syncSelection()

                Connections {
                    target: deviceDiscovery
                    function onSelectedInterfaceChanged() { nicCombo.syncSelection() }
                    function onNetworkInterfacesChanged() { nicCombo.syncSelection() }
                }

                onActivated: function(index) {
                    var list = deviceDiscovery.networkInterfaces
                    if (index >= 0 && index < list.length) {
                        deviceDiscovery.setSelectedInterfaceId(list[index].id)
                    }
                }

                background: Rectangle {
                    radius: 8
                    color: nicCombo.hovered ? root.theme.divider : root.theme.inputBg
                    border.width: 1
                    border.color: nicCombo.popup.visible ? root.theme.accent : root.theme.divider
                }

                contentItem: Text {
                    leftPadding: 10
                    rightPadding: 24
                    text: nicCombo.displayText
                    color: root.theme.textPrimary
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideMiddle
                }

                indicator: Canvas {
                    x: nicCombo.width - width - 10
                    y: (nicCombo.height - height) / 2
                    width: 10; height: 6
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.theme.textMuted
                        ctx.lineWidth = 1.5
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(1, 1); ctx.lineTo(5, 5); ctx.lineTo(9, 1)
                        ctx.stroke()
                    }
                }

                delegate: ItemDelegate {
                    width: nicCombo.width
                    height: 36
                    highlighted: nicCombo.highlightedIndex === index
                    contentItem: Text {
                        text: modelData.label
                        color: highlighted ? root.theme.accent : root.theme.textPrimary
                        font.pixelSize: 12
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideMiddle
                    }
                    background: Rectangle {
                        color: highlighted ? root.theme.accentSoft : "transparent"
                    }
                }

                popup: Popup {
                    y: nicCombo.height + 4
                    width: nicCombo.width
                    padding: 4
                    contentItem: ListView {
                        clip: true
                        implicitHeight: Math.min(contentHeight, 240)
                        model: nicCombo.popup.visible ? nicCombo.delegateModel : null
                    }
                    background: Rectangle {
                        radius: 10
                        color: root.theme.surfaceBg
                        border.width: 1
                        border.color: root.theme.divider
                    }
                }
            }

            Button {
                text: qsTr("刷新")
                Layout.preferredHeight: 32
                leftPadding: 10; rightPadding: 10
                onClicked: deviceDiscovery.refreshNetworkInterfaces()
                background: Rectangle {
                    radius: 8
                    color: parent.hovered ? root.theme.accentSoft : root.theme.inputBg
                }
                contentItem: Text {
                    text: parent.text
                    color: root.theme.accent
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
