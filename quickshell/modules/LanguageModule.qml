import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Umbriel
import Quickshell.Io
import ".."

Rectangle {
    id: root

    color: "transparent"
    radius: 0
    implicitHeight: Theme.pillHeight
    implicitWidth: 40


    property string layoutCode: "US"

    function parseLayout(layoutName) {
        if (!layoutName) return "US";
        const lower = layoutName.toLowerCase();
        if (lower.includes("ukrain") || lower.includes("ua")) return "UA";
        if (lower.includes("russ") || lower.includes("ru")) return "RU";
        if (lower.includes("english") || lower.includes("us")) return "US";
        return layoutName.substring(0, 2).toUpperCase();
    }

    Connections {
        target: Hyprland
        enabled: !Compositor.isUmbriel
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                const parts = event.data.split(",");
                if (parts.length >= 2) {
                    root.layoutCode = root.parseLayout(parts[1]);
                }
            }
        }
    }

    Connections {
        target: Umbriel
        enabled: Compositor.isUmbriel
        function onKeyboardLayoutChanged() {
            root.layoutCode = root.parseLayout(Umbriel.currentKeyboardLayout);
        }
    }

    Process {
        id: langQuery
        command: ["bash", "-c", "hyprctl devices -j | jq -r '.keyboards[] | select(.main == true) | .active_keymap' 2>/dev/null || echo 'English'"]
        running: !Compositor.isUmbriel
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (data.trim().length > 0) {
                    root.layoutCode = root.parseLayout(data.trim());
                }
            }
        }
    }

    // Rolling text: on change the old code slides down and out, the new one drops in from the top
    clip: true
    property string prevCode: ""

    onLayoutCodeChanged: {
        if (langText.text === layoutCode) return;
        prevCode = langText.text;
        langText.text = layoutCode;
        if (prevCode !== "") rollAnim.restart();
    }

    ParallelAnimation {
        id: rollAnim
        NumberAnimation { target: inMove; property: "y"; from: -root.height; to: 0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { target: langText; property: "opacity"; from: 0; to: 1; duration: 220 }
        NumberAnimation { target: outMove; property: "y"; from: 0; to: root.height; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { target: prevText; property: "opacity"; from: 1; to: 0; duration: 200 }
    }

    Text {
        id: prevText
        anchors.centerIn: parent
        text: root.prevCode
        opacity: 0
        transform: Translate { id: outMove }
        color: Theme.foreground
        font.family: Theme.fontFamily
        font.pixelSize: 15
        font.bold: true
        renderType: Text.NativeRendering
    }

    Text {
        id: langText
        anchors.centerIn: parent
        text: "US"
        transform: Translate { id: inMove }
        color: mouseArea.containsMouse ? Qt.lighter(Theme.foreground, 1.25) : Theme.foreground
        font.family: Theme.fontFamily
        font.pixelSize: 15
        font.bold: true
        renderType: Text.NativeRendering

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
    }

    Process {
        id: langSwitchProc
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (Compositor.isUmbriel) {
                Umbriel.nextKeyboardLayout();
            } else {
                langSwitchProc.exec(["hyprctl", "switchxkblayout", "all", "next"]);
                langQuery.running = true;
            }
        }
    }

    Component.onCompleted: {
        if (Compositor.isUmbriel) {
            root.layoutCode = root.parseLayout(Umbriel.currentKeyboardLayout);
        }
    }
}
