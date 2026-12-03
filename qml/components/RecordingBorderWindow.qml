import QtQuick
import QtQuick.Window

Window {
    id: borderWin
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false

    property bool paused: false

    function showAround(screenX, screenY, rx, ry, rw, rh) {
        x = Math.round(screenX + rx - 3)
        y = Math.round(screenY + ry - 3)
        width = Math.round(rw + 6)
        height = Math.round(rh + 6)
        show()
        raise()
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: borderWin.paused ? "#F59E0B" : "#EF4444"
        radius: 3
    }
}
