import QtQuick
import Quickshell
import ".."

Rectangle {
    id: root

    color: "transparent"
    radius: 0
    implicitHeight: Theme.pillHeight
    implicitWidth: timeText.implicitWidth + 8

    property var barWindow: null

    CalendarCenter {
        id: calendar
        parentWindow: root.barWindow
    }

    property var currentTime: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.currentTime = new Date()
    }

    Text {
        id: timeText
        anchors.centerIn: parent
        text: Qt.formatDateTime(root.currentTime, "hh:mm")
        color: mouseArea.containsMouse ? Qt.lighter(Theme.foreground, 1.25) : Theme.foreground
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
        renderType: Text.NativeRendering

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
    }

    // click: open / close the calendar
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: calendar.toggle()
    }
}
