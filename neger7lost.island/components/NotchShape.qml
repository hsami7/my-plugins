import QtQuick
import QtQuick.Shapes

// The island's outline: hangs from the top edge of the screen, with two
// concave "ears" that blend it into the edge, and rounded bottom corners.
// One continuous path, so fill, rim and glow line up exactly.
Shape {
  id: root

  property real bodyX: 0
  property real bodyWidth: 100
  property real bodyHeight: 30
  property real radius: 14
  property real ear: 8
  property color fill: "transparent"
  property color stroke: "transparent"
  property real strokeWidth: 0

  preferredRendererType: Shape.CurveRenderer

  readonly property real x0: bodyX
  readonly property real x1: bodyX + bodyWidth
  readonly property real e: Math.max(0, Math.min(ear, bodyHeight / 2))
  readonly property real r: Math.max(0, Math.min(radius, bodyHeight - e, bodyWidth / 2))

  ShapePath {
    fillColor: root.fill
    strokeColor: root.stroke
    strokeWidth: root.strokeWidth
    joinStyle: ShapePath.RoundJoin
    capStyle: ShapePath.RoundCap
    startX: root.x0 - root.e; startY: 0
    PathArc { x: root.x0; y: root.e; radiusX: root.e; radiusY: root.e; direction: PathArc.Clockwise }
    PathLine { x: root.x0; y: root.bodyHeight - root.r }
    PathArc { x: root.x0 + root.r; y: root.bodyHeight; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
    PathLine { x: root.x1 - root.r; y: root.bodyHeight }
    PathArc { x: root.x1; y: root.bodyHeight - root.r; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
    PathLine { x: root.x1; y: root.e }
    PathArc { x: root.x1 + root.e; y: 0; radiusX: root.e; radiusY: root.e; direction: PathArc.Clockwise }
  }
}
