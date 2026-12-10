import QtQuick
import qs.Commons

// A small area chart of the last samples (0..max), newest on the right.
Canvas {
  id: root
  property var values: []
  property real max: 100
  property color color: "#ffffff"
  property int capacity: 60

  onValuesChanged: requestPaint()
  onColorChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    var v = root.values || []
    if (v.length < 5 || width <= 0 || height <= 0) return
    // Scale to what's there (3% CPU shouldn't be a flat line at the bottom).
    var peak = Math.max.apply(null, v)
    var top = Math.min(root.max, Math.max(10, Math.ceil(peak * 1.25 / 10) * 10))
    var step = width / Math.max(1, root.capacity - 1)
    var x0 = width - step * (v.length - 1)
    function y(val) { return height - 1 - Math.max(0, Math.min(1, val / top)) * (height - 2) }
    ctx.beginPath()
    ctx.moveTo(x0, height)
    for (var i = 0; i < v.length; i++) ctx.lineTo(x0 + i * step, y(v[i]))
    ctx.lineTo(width, height)
    ctx.closePath()
    var g = ctx.createLinearGradient(0, 0, 0, height)
    g.addColorStop(0, Qt.rgba(root.color.r, root.color.g, root.color.b, 0.35))
    g.addColorStop(1, Qt.rgba(root.color.r, root.color.g, root.color.b, 0.0))
    ctx.fillStyle = g
    ctx.fill()
    ctx.beginPath()
    for (var j = 0; j < v.length; j++) {
      if (j === 0) ctx.moveTo(x0, y(v[0]))
      else ctx.lineTo(x0 + j * step, y(v[j]))
    }
    ctx.lineWidth = 1.5
    ctx.strokeStyle = root.color
    ctx.stroke()
  }
}
