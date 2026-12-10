import QtQuick
import QtQuick.Shapes
import qs.Commons

// A circular gauge: track, value arc from 12 o'clock, a label in the middle.
Item {
  id: root
  property real value: 0          // 0..1
  property color color: "#ffffff"
  property color track: Qt.rgba(1, 1, 1, 0.12)
  property real thickness: 3
  property real size: 34
  property string label: ""
  property color labelColor: "#f2f2f2"
  property int labelSize: Math.round(size * 0.3)
  property bool animated: true

  implicitWidth: size
  implicitHeight: size

  property real shown: Math.max(0, Math.min(1, value))
  Behavior on shown {
    enabled: root.animated
    NumberAnimation { duration: Style.duration(280); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.track
      strokeWidth: root.thickness
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: root.size / 2; centerY: root.size / 2
        radiusX: (root.size - root.thickness) / 2; radiusY: radiusX
        startAngle: 0; sweepAngle: 360
      }
    }
    ShapePath {
      strokeColor: root.shown > 0.002 ? root.color : "transparent"
      strokeWidth: root.thickness
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: root.size / 2; centerY: root.size / 2
        radiusX: (root.size - root.thickness) / 2; radiusY: radiusX
        startAngle: -90; sweepAngle: 360 * root.shown
      }
    }
  }

  PlainText {
    anchors.centerIn: parent
    text: root.label
    color: root.labelColor
    font.pixelSize: root.labelSize
    font.bold: true
  }
}
