import QtQuick
import QtQuick.Layouts

Rectangle {
    id: rail
    required property QtObject theme
    property bool settingsOpen: false

    signal devicesRequested()
    signal screenshotRequested()
    signal recordScreenRequested()
    signal settingsRequested()

    color: rail.theme.surfaceElevated

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 10

        AvatarBadge {
            Layout.alignment: Qt.AlignHCenter
            theme: rail.theme
            size: 34
            seed: deviceDiscovery.localDeviceId
            labelText: deviceDiscovery.localDeviceName
            showStatusDot: true
            statusColor: deviceDiscovery.online ? rail.theme.onlineDot : rail.theme.textMuted
            dotBorderColor: rail.theme.surfaceElevated
        }

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            width: 24
            height: 1
            color: rail.theme.divider
        }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            theme: rail.theme
            iconKind: "devices"
            active: !rail.settingsOpen
            tooltipText: qsTr("设备与群聊")
            onClicked: rail.devicesRequested()
        }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            visible: platformHelper.isWindows
            theme: rail.theme
            iconKind: "screenshot"
            tooltipText: qsTr("区域截图 / OCR")
            onClicked: rail.screenshotRequested()
        }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            visible: screenRecorder.supported
            theme: rail.theme
            iconKind: "record"
            tooltipText: qsTr("屏幕录制")
            onClicked: rail.recordScreenRequested()
        }

        Item { Layout.fillHeight: true }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            theme: rail.theme
            iconKind: "settings"
            active: rail.settingsOpen
            tooltipText: qsTr("设置")
            onClicked: rail.settingsRequested()
        }
    }
}
