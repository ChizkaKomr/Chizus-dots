import QtQuick
import ".."

Item {
    id: gauge

    property real value: 0
    property real displayValue: 0
    property color accentColor: Theme.foreground
    property color trackColor: Theme.surfaceContainerHigh
    property string iconText: ""
    property int strokeWidth: 9

    width: 122
    height: 122

    Behavior on displayValue {
        NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
    }

    onValueChanged: displayValue = Math.max(0, Math.min(100, value))
    onDisplayValueChanged: ringCanvas.requestPaint()
    onAccentColorChanged: ringCanvas.requestPaint()
    onTrackColorChanged: ringCanvas.requestPaint()

    Component.onCompleted: {
        displayValue = Math.max(0, Math.min(100, value));
        ringCanvas.requestPaint();
    }

    Canvas {
        id: ringCanvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const cx = width / 2;
            const cy = height / 2;
            const r = Math.min(cx, cy) - gauge.strokeWidth / 2 - 2;

            // Track
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2, false);
            ctx.lineWidth = gauge.strokeWidth;
            ctx.strokeStyle = gauge.trackColor;
            ctx.stroke();

            // Active arc starting at 12 o'clock
            const frac = Math.max(0, Math.min(1, gauge.displayValue / 100.0));
            if (frac > 0.002) {
                const startAngle = -Math.PI / 2;
                const endAngle = startAngle + frac * Math.PI * 2;
                ctx.beginPath();
                ctx.arc(cx, cy, r, startAngle, endAngle, false);
                ctx.lineWidth = gauge.strokeWidth;
                ctx.lineCap = "round";
                ctx.strokeStyle = gauge.accentColor;
                ctx.stroke();
            }
        }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        spacing: -4

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(gauge.value) + "%"
            color: gauge.accentColor
            font.family: Theme.fontFamily
            font.pixelSize: 22
            font.bold: true
            renderType: Text.NativeRendering
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.iconText
            color: Theme.colorOnSurfaceVariant
            font.family: Theme.iconFamily
            font.pixelSize: 23
            renderType: Text.NativeRendering
        }
    }
}
