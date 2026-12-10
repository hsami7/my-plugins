import QtQuick
import QtQuick.Shapes

// A thin arc that turns while an agent works (constant motion, so linear).
Item {
  id: root
  property color color: "#ffffff"
  property real size: 22
  property real thickness: 2
  property bool running: visible

  implicitWidth: size
  implicitHeight: size

  Shape {
    id: arc
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.color
      strokeWidth: root.thickness
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: root.size / 2; centerY: root.size / 2
        radiusX: (root.size - root.thickness) / 2; radiusY: radiusX
        startAngle: 0; sweepAngle: 100
      }
    }
    RotationAnimator on rotation {
      from: 0; to: 360; duration: 1100
      loops: Animation.Infinite
      running: root.running
    }
  }
}
