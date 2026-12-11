import QtQuick
import QtQuick.Controls.Basic

Button {
    id: btn
    required property QtObject theme
    property string shortcut: ""
    property bool recording: false

    signal hotkeyRecorded(string newShortcut)

    implicitHeight: 32
    leftPadding: 12
    rightPadding: 12
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus

    text: recording ? qsTr("请按下组合键...") : (shortcut.length > 0 ? shortcut : qsTr("未设置"))

    onClicked: {
        recording = true
        forceActiveFocus()
    }

    onActiveFocusChanged: {
        if (!activeFocus && recording) {
            recording = false
        }
    }

    function formatKeyName(key) {
        if (key >= Qt.Key_A && key <= Qt.Key_Z) return String.fromCharCode(key)
        if (key >= Qt.Key_0 && key <= Qt.Key_9) return String.fromCharCode(key)
        if (key >= Qt.Key_F1 && key <= Qt.Key_F12) return "F" + (key - Qt.Key_F1 + 1)
        switch (key) {
        case Qt.Key_Space: return "Space"
        case Qt.Key_Tab: return "Tab"
        case Qt.Key_Return:
        case Qt.Key_Enter: return "Enter"
        case Qt.Key_Insert: return "Insert"
        case Qt.Key_Delete: return "Delete"
        case Qt.Key_Home: return "Home"
        case Qt.Key_End: return "End"
        case Qt.Key_PageUp: return "PageUp"
        case Qt.Key_PageDown: return "PageDown"
        case Qt.Key_Up: return "Up"
        case Qt.Key_Down: return "Down"
        case Qt.Key_Left: return "Left"
        case Qt.Key_Right: return "Right"
        case Qt.Key_Print: return "Print"
        case Qt.Key_QuoteLeft: return "`"
        case Qt.Key_Minus: return "-"
        case Qt.Key_Equal: return "="
        case Qt.Key_BracketLeft: return "["
        case Qt.Key_BracketRight: return "]"
        case Qt.Key_Semicolon: return ";"
        case Qt.Key_Apostrophe: return "'"
        case Qt.Key_Comma: return ","
        case Qt.Key_Period: return "."
        case Qt.Key_Slash: return "/"
        case Qt.Key_Backslash: return "\\"
        default: return ""
        }
    }

    Keys.onPressed: function(event) {
        if (!recording) return
        event.accepted = true

        if (event.key === Qt.Key_Escape) {
            recording = false
            focus = false
            return
        }
        if (event.key === Qt.Key_Control || event.key === Qt.Key_Shift
                || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta
                || event.key === Qt.Key_AltGr) {
            return
        }

        var keyName = formatKeyName(event.key)
        if (keyName.length === 0) return

        var parts = []
        if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
        if (event.modifiers & Qt.AltModifier) parts.push("Alt")
        if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
        if (event.modifiers & Qt.MetaModifier) parts.push("Win")

        var isFn = (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F12) || (event.key === Qt.Key_Print)
        if (parts.length === 0 && !isFn) return

        parts.push(keyName)
        recording = false
        focus = false
        btn.hotkeyRecorded(parts.join("+"))
    }

    background: Rectangle {
        radius: 8
        color: btn.recording ? btn.theme.accentSoft : (btn.hovered ? btn.theme.divider : btn.theme.inputBg)
        border.width: 1
        border.color: btn.recording ? btn.theme.accent : btn.theme.divider
    }

    contentItem: Text {
        text: btn.text
        color: btn.recording ? btn.theme.accent : btn.theme.textPrimary
        font.pixelSize: 12
        font.weight: Font.Medium
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
