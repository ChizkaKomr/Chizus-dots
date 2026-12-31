import QtQuick
import Quickshell
import ".."

Rectangle {
    id: root

    property var barWindow: null

    color: "transparent"
    radius: 0
    implicitHeight: Theme.pillHeight
    implicitWidth: 27

    GpuTempCenter {
        id: gpuCenter
        parentWindow: root.barWindow
        targetItem: root
    }

    Text {
        id: iconText
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -0.75
        text: "󰍛"
        color: (mouseArea.containsMouse || gpuCenter.isOpen) ? Qt.lighter(Theme.foreground, 1.25) : Theme.foreground
        font.family: Theme.iconFamily
        font.pixelSize: 19
        renderType: Text.NativeRendering

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            gpuCenter.toggle();
        }
    }
}
