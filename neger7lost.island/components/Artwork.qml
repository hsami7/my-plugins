import QtQuick
import QtQuick.Effects

// Keep the cover visible on Qt's software renderer, which has no shader masks.
Rectangle {
  id: art
  clip: true
  layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software && visible
  layer.effect: MultiEffect {
    maskEnabled: true
    maskSource: mask
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1
  }
  Rectangle {
    id: mask
    anchors.fill: parent
    radius: art.radius
    visible: false
    layer.enabled: art.layer.enabled
  }
}
