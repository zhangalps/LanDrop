import QtQuick
import QtQuick.Layouts

Rectangle {
    id: rail
    required property QtObject theme
    property string activeTab: "chat" // "chat" | "ocr" | "translate" | "settings"

    signal devicesRequested()
    signal screenshotRequested()
    signal recordScreenRequested()
    signal docOcrRequested()
    signal translateRequested()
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
            active: rail.activeTab === "chat"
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

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            visible: platformHelper.isWindows
            theme: rail.theme
            iconKind: "ocr"
            active: rail.activeTab === "ocr"
            tooltipText: qsTr("文档 / 图片 OCR")
            onClicked: rail.docOcrRequested()
        }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            visible: platformHelper.isWindows
            theme: rail.theme
            iconKind: "translate"
            active: rail.activeTab === "translate"
            tooltipText: qsTr("中英翻译 (Ctrl+Alt+T)")
            onClicked: rail.translateRequested()
        }

        Item { Layout.fillHeight: true }

        HeaderIconButton {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36; implicitHeight: 36
            theme: rail.theme
            iconKind: "settings"
            active: rail.activeTab === "settings"
            tooltipText: qsTr("设置")
            onClicked: rail.settingsRequested()
        }
    }
}
