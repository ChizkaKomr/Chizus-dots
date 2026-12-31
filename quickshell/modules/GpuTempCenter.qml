import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    property var parentWindow: null
    property var targetItem: null
    screen: parentWindow ? parentWindow.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    visible: false
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-gpu-temp"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    property bool isOpen: false
    property real animProgress: 0.0
    property double lastCloseTime: 0

    // Hardware names (fetched once)
    property string gpuName: "GPU"
    property string cpuName: "CPU"
    property bool namesLoaded: false

    // GPU telemetry
    property int gpuUtil: 0
    property real gpuTemp: -1
    property bool hasGpuData: false

    // GPU hotspot telemetry (2.5s)
    property real hotspotTemp: -1
    property bool hasHotspot: false
    property string hotspotError: ""
    property bool hotspotGotOutput: false

    // CPU telemetry (1.8s usage/freq, 2.0s temp)
    property int cpuUtil: 0
    property int cpuFreqMhz: 0
    property bool hasCpuFreq: false
    property real cpuTemp: -1
    property bool hasCpuTemp: false
    property bool hasCpuData: false

    // RAM telemetry (2.0s)
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property real ramAvailGb: 0
    property int ramPercent: 0
    property bool hasRamData: false

    function shortenGpuName(raw) {
        if (!raw) return "GPU";
        let s = raw.trim();
        s = s.replace(/^NVIDIA\s+/i, "").replace(/^GeForce\s+/i, "");
        return s.length > 0 ? s : "GPU";
    }

    function shortenCpuName(raw) {
        if (!raw) return "CPU";
        let s = raw.trim();
        s = s.replace(/^AMD\s+/i, "").replace(/^Intel\(R\)\s+Core\(TM\)\s+/i, "");
        s = s.replace(/\s+w\/.*$/i, "").replace(/\s+\d+-Core\s+Processor$/i, "");
        return s.length > 0 ? s : "CPU";
    }

    function thermalColor(temp, fallback) {
        if (temp < 0) return Theme.colorOnSurfaceVariant;
        if (temp >= 85) return Theme.alertRed;
        if (temp >= 70) return "#f9c74f";
        return fallback !== undefined ? fallback : Theme.colorOnSurface;
    }

    function pollNames() {
        if (namesLoaded || namesQuery.running) return;
        namesQuery.running = true;
    }

    function pollUsage() {
        if (!root.isOpen) return;
        if (!usageQuery.running) usageQuery.running = true;
    }

    function pollTemp() {
        if (!root.isOpen) return;
        if (!tempQuery.running) tempQuery.running = true;
    }

    function pollHotspot() {
        if (!root.isOpen) return;
        if (hotspotQuery.running) return;
        root.hotspotGotOutput = false;
        hotspotQuery.running = true;
    }

    function pollRam() {
        if (!root.isOpen) return;
        if (!ramQuery.running) ramQuery.running = true;
    }

    // One-time hardware names query
    Process {
        id: namesQuery
        command: [
            "bash", "-c",
            "echo GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n1); " +
            "echo CPU=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2-)"
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (line.startsWith("GPU=")) {
                    root.gpuName = root.shortenGpuName(line.substring(4));
                } else if (line.startsWith("CPU=")) {
                    root.cpuName = root.shortenCpuName(line.substring(4));
                }
            }
        }
        onExited: root.namesLoaded = true
    }

    // Usage poll (1.8s): GPU & CPU utilization + CPU max clock (MHz)
    Process {
        id: usageQuery
        command: [
            "bash", "-c",
            "read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat; " +
            "t1=$((u1+n1+s1+i1+w1+q1+sq1+st1)); id1=$((i1+w1)); " +
            "gu=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1); " +
            "freq=$(awk 'BEGIN{m=0} $1+0>m{m=$1+0} END{print m}' /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null); " +
            "sleep 0.15; " +
            "read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat; " +
            "t2=$((u2+n2+s2+i2+w2+q2+sq2+st2)); id2=$((i2+w2)); " +
            "dt=$((t2-t1)); di=$((id2-id1)); " +
            "if [ \"$dt\" -gt 0 ]; then cu=$(((dt-di)*100/dt)); else cu=0; fi; " +
            "echo \"GPU_UTIL=${gu}\"; " +
            "echo \"CPU_UTIL=${cu}\"; " +
            "echo \"CPU_FREQ=${freq}\""
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (line.startsWith("GPU_UTIL=")) {
                    const util = parseFloat(line.substring(9));
                    if (!isNaN(util)) {
                        root.gpuUtil = Math.max(0, Math.min(100, Math.round(util)));
                        root.hasGpuData = true;
                    }
                } else if (line.startsWith("CPU_UTIL=")) {
                    const val = parseInt(line.substring(9), 10);
                    if (!isNaN(val)) {
                        root.cpuUtil = Math.max(0, Math.min(100, val));
                        root.hasCpuData = true;
                    }
                } else if (line.startsWith("CPU_FREQ=")) {
                    const khz = parseFloat(line.substring(9));
                    if (!isNaN(khz) && khz > 0) {
                        root.cpuFreqMhz = Math.round(khz / 1000.0);
                        root.hasCpuFreq = true;
                    }
                }
            }
        }
    }

    // Temperature poll (2.0s): GPU & CPU temperatures
    Process {
        id: tempQuery
        command: [
            "bash", "-c",
            "gt=$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1); " +
            "ct=''; " +
            "for d in /sys/class/hwmon/hwmon*; do " +
            "  nm=$(cat \"$d/name\" 2>/dev/null); " +
            "  if [ \"$nm\" = 'k10temp' ] || [ \"$nm\" = 'coretemp' ]; then " +
            "    v=$(cat \"$d/temp1_input\" 2>/dev/null); " +
            "    [ -n \"$v\" ] && ct=$v; break; " +
            "  fi; " +
            "done; " +
            "echo \"GPU_TEMP=${gt}\"; " +
            "echo \"CPU_TEMP=${ct}\""
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (line.startsWith("GPU_TEMP=")) {
                    const temp = parseFloat(line.substring(9));
                    if (!isNaN(temp)) {
                        root.gpuTemp = temp;
                        root.hasGpuData = true;
                    }
                } else if (line.startsWith("CPU_TEMP=")) {
                    const raw = parseFloat(line.substring(9));
                    if (!isNaN(raw) && raw > 0) {
                        const c = raw > 1000 ? raw / 1000.0 : raw;
                        root.cpuTemp = c;
                        root.hasCpuTemp = true;
                    }
                }
            }
        }
    }

    // Hotspot poll (3.0s): root-scoped nvidia-gpu-sensors
    Process {
        id: hotspotQuery
        command: ["sudo", "-n", "/usr/local/bin/nvidia-gpu-sensors", "--query", "hot"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                root.hotspotGotOutput = true;
                const val = parseFloat(line);
                if (!isNaN(val)) {
                    root.hotspotTemp = val;
                    root.hasHotspot = true;
                    root.hotspotError = "";
                } else {
                    root.hasHotspot = false;
                    root.hotspotError = line;
                }
            }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                if (line.toLowerCase().includes("password")) {
                    root.hotspotError = "sudoers missing";
                } else {
                    root.hotspotError = "err";
                }
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0 && !root.hotspotGotOutput && root.hotspotError === "") {
                root.hotspotError = "n/a";
            }
        }
    }

    // RAM poll (2.0s): /proc/meminfo
    Process {
        id: ramQuery
        command: [
            "bash", "-c",
            "awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print t, a}' /proc/meminfo"
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const parts = data.trim().split(/\s+/);
                if (parts.length < 2) return;
                const totalKb = parseFloat(parts[0]);
                const availKb = parseFloat(parts[1]);
                if (isNaN(totalKb) || isNaN(availKb) || totalKb <= 0) return;
                const usedKb = totalKb - availKb;
                root.ramTotalGb = totalKb / (1024 * 1024);
                root.ramAvailGb = availKb / (1024 * 1024);
                root.ramUsedGb = usedKb / (1024 * 1024);
                root.ramPercent = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)));
                root.hasRamData = true;
            }
        }
    }

    // Timers — strictly active ONLY while the menu is open
    Timer {
        id: usageTimer
        interval: 1800
        running: root.isOpen
        repeat: true
        onTriggered: root.pollUsage()
    }

    Timer {
        id: tempTimer
        interval: 2000
        running: root.isOpen
        repeat: true
        onTriggered: root.pollTemp()
    }

    Timer {
        id: hotspotTimer
        interval: 3000
        running: root.isOpen
        repeat: true
        onTriggered: root.pollHotspot()
    }

    Timer {
        id: ramTimer
        interval: 2000
        running: root.isOpen
        repeat: true
        onTriggered: root.pollRam()
    }

    onVisibleChanged: {
        if (visible && !isOpen) {
            open();
        } else if (!visible && isOpen) {
            close();
        }
    }

    function open() {
        if (isOpen && visible) return;
        isOpen = true;
        visible = true;
        closeAnim.stop();
        openAnim.restart();
        pollNames();
        pollUsage();
        pollTemp();
        pollHotspot();
        pollRam();
    }

    function close() {
        if (!isOpen && !visible) return;
        isOpen = false;
        lastCloseTime = Date.now();
        openAnim.stop();
        closeAnim.restart();
    }

    function toggle() {
        if (isOpen) {
            close();
        } else {
            if (Date.now() - lastCloseTime < 250) return;
            open();
        }
    }

    NumberAnimation {
        id: openAnim
        target: root
        property: "animProgress"
        from: root.animProgress
        to: 1.0
        duration: 320
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: closeAnim
        target: root
        property: "animProgress"
        from: root.animProgress
        to: 0.0
        duration: 250
        easing.type: Easing.InCubic
        onFinished: {
            if (!root.isOpen) {
                root.visible = false;
            }
        }
    }

    HyprlandFocusGrab {
        windows: (root.parentWindow) ? [ root, root.parentWindow ] : [ root ]
        active: root.isOpen
        onCleared: root.close()
    }

    IpcHandler {
        target: "gpu"
        function toggle() { root.toggle(); }
        function open() { root.open(); }
        function close() { root.close(); }
    }

    // Fullscreen backdrop: closes panel on outside click
    MouseArea {
        id: backdropArea
        anchors.fill: parent
        hoverEnabled: false
        onPressed: mouse => {
            root.close();
            mouse.accepted = true;
        }
    }

    Rectangle {
        id: mainCard
        width: 440
        implicitHeight: contentCol.implicitHeight + 36
        color: Theme.background
        border.color: Theme.outlineVariant
        border.width: 1
        radius: 20
        clip: true

        // Absorb clicks inside card
        MouseArea {
            anchors.fill: parent
            onPressed: mouse => { mouse.accepted = true; }
        }

        // Slide in from the right, matching VolumeCenter and NotificationCenter
        y: 50
        x: (root.width - width - 12) + (1.0 - root.animProgress) * (width + 30)
        opacity: root.animProgress

        Column {
            id: contentCol
            anchors.top: parent.top
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 32
            spacing: 14

            // Header
            Text {
                width: parent.width
                text: "HARDWARE THERMALS"
                color: Theme.colorOnSurface
                font.family: Theme.fontFamily
                font.pixelSize: 19
                font.bold: true
                renderType: Text.NativeRendering
            }

            // Middle 2-column cards: GPU | CPU
            Row {
                width: parent.width
                spacing: 12

                // GPU Card
                Rectangle {
                    width: (parent.width - 12) / 2
                    implicitHeight: gpuCol.implicitHeight + 28
                    radius: 16
                    color: Theme.surfaceContainer
                    border.color: Theme.outlineVariant
                    border.width: 1

                    Column {
                        id: gpuCol
                        anchors.centerIn: parent
                        width: parent.width - 24
                        spacing: 12

                        Text {
                            width: parent.width
                            text: "GPU • " + root.gpuName
                            color: Theme.colorOnSurface
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }

                        RingGauge {
                            anchors.horizontalCenter: parent.horizontalCenter
                            value: root.hasGpuData ? root.gpuUtil : 0
                            accentColor: Theme.foreground
                            trackColor: Theme.surfaceContainerHigh
                            iconText: "󰢮"
                        }

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                radius: 11
                                color: Theme.surfaceContainerHigh
                                implicitWidth: gpuTempLabel.implicitWidth + 22
                                implicitHeight: gpuTempLabel.implicitHeight + 8

                                Text {
                                    id: gpuTempLabel
                                    anchors.centerIn: parent
                                    text: "Temp: " + (root.gpuTemp >= 0 ? Math.round(root.gpuTemp) + "°C" : "--°C")
                                    color: Theme.colorOnSurface
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    renderType: Text.NativeRendering
                                }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                radius: 11
                                color: Theme.surfaceContainerHigh
                                implicitWidth: hotspotLabel.implicitWidth + 22
                                implicitHeight: hotspotLabel.implicitHeight + 8

                                Text {
                                    id: hotspotLabel
                                    anchors.centerIn: parent
                                    text: root.hasHotspot
                                        ? "Hot Spot: " + Math.round(root.hotspotTemp) + "°C"
                                        : ("Hot Spot: " + (root.hotspotError !== "" ? root.hotspotError : "--°C"))
                                    color: root.hasHotspot ? root.thermalColor(root.hotspotTemp, Theme.colorOnSurface) : Theme.colorOnSurfaceVariant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    renderType: Text.NativeRendering
                                }
                            }
                        }
                    }
                }

                // CPU Card
                Rectangle {
                    width: (parent.width - 12) / 2
                    implicitHeight: cpuCol.implicitHeight + 28
                    radius: 16
                    color: Theme.surfaceContainer
                    border.color: Theme.outlineVariant
                    border.width: 1

                    Column {
                        id: cpuCol
                        anchors.centerIn: parent
                        width: parent.width - 24
                        spacing: 12

                        Text {
                            width: parent.width
                            text: "CPU • " + root.cpuName
                            color: Theme.colorOnSurface
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }

                        RingGauge {
                            anchors.horizontalCenter: parent.horizontalCenter
                            value: root.hasCpuData ? root.cpuUtil : 0
                            accentColor: Theme.foreground
                            trackColor: Theme.surfaceContainerHigh
                            iconText: "󰍛"
                        }

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                radius: 11
                                color: Theme.surfaceContainerHigh
                                implicitWidth: cpuTempLabel.implicitWidth + 22
                                implicitHeight: cpuTempLabel.implicitHeight + 8

                                Text {
                                    id: cpuTempLabel
                                    anchors.centerIn: parent
                                    text: "Temp: " + (root.hasCpuTemp ? Math.round(root.cpuTemp) + "°C" : "--°C")
                                    color: Theme.colorOnSurface
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    renderType: Text.NativeRendering
                                }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                radius: 11
                                color: Theme.surfaceContainerHigh
                                implicitWidth: cpuFreqLabel.implicitWidth + 22
                                implicitHeight: cpuFreqLabel.implicitHeight + 8

                                Text {
                                    id: cpuFreqLabel
                                    anchors.centerIn: parent
                                    text: root.hasCpuFreq ? ((root.cpuFreqMhz / 1000.0).toFixed(1) + " GHz") : "-- GHz"
                                    color: Theme.colorOnSurface
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    renderType: Text.NativeRendering
                                }
                            }
                        }
                    }
                }
            }

            // Bottom Card: RAM USAGE (replaces duplicate GPU Hot Spot card)
            Rectangle {
                width: parent.width
                implicitHeight: ramCol.implicitHeight + 28
                radius: 16
                color: Theme.surfaceContainer
                border.color: Theme.outlineVariant
                border.width: 1

                Column {
                    id: ramCol
                    anchors.centerIn: parent
                    width: parent.width - 28
                    spacing: 10

                    Text {
                        text: "RAM USAGE"
                        color: Theme.colorOnSurface
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.bold: true
                        renderType: Text.NativeRendering
                    }

                    Row {
                        width: parent.width
                        spacing: 10

                        Text {
                            id: ramPctText
                            text: root.hasRamData ? root.ramPercent + "%" : "--%"
                            color: root.ramPercent >= 90 ? Theme.alertRed : Theme.colorOnSurface
                            font.family: Theme.fontFamily
                            font.pixelSize: 28
                            font.bold: true
                            renderType: Text.NativeRendering
                        }

                        Text {
                            anchors.baseline: ramPctText.baseline
                            text: root.hasRamData
                                ? (root.ramUsedGb.toFixed(1) + " / " + root.ramTotalGb.toFixed(1) + " GB • Free: " + root.ramAvailGb.toFixed(1) + " GB")
                                : "Reading memory..."
                            color: Theme.colorOnSurfaceVariant
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            width: parent.width - ramPctText.implicitWidth - 10
                            renderType: Text.NativeRendering
                        }
                    }

                    // Horizontal progress bar
                    Rectangle {
                        width: parent.width
                        height: 8
                        radius: 4
                        color: Theme.surfaceContainerHigh

                        Rectangle {
                            height: parent.height
                            radius: 4
                            color: root.ramPercent >= 90 ? Theme.alertRed : Theme.foreground
                            width: root.hasRamData
                                ? parent.width * Math.max(0.0, Math.min(1.0, root.ramPercent / 100.0))
                                : 0

                            Behavior on width {
                                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
                            }
                            Behavior on color {
                                ColorAnimation { duration: 200 }
                            }
                        }
                    }
                }
            }
        }
    }
}
