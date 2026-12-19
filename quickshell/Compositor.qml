pragma Singleton

import Quickshell
import QtQml

QtObject {
    readonly property bool isUmbriel:
        !!Quickshell.env("UMBRIEL_SOCKET") || !Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
}
