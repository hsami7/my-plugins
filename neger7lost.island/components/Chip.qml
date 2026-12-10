import QtQuick
import qs.Commons

// A small rounded button: a glyph and/or a label, hover and press feedback.
Rectangle {
  id: root
  property string glyph: ""
  property string text: ""
  property color tint: "#ffffff"
  property bool primary: false
  property bool enabledState: true
  property int pad: Style.space(10)
  signal clicked(int button)

  implicitHeight: Style.space(28)
  implicitWidth: row.implicitWidth + pad * 2
  radius: height / 2
  opacity: enabledState ? 1 : 0.4
  color: primary
    ? (mouse.pressed ? Qt.darker(tint, 1.25) : mouse.containsMouse ? Qt.lighter(tint, 1.1) : tint)
    : Qt.rgba(1, 1, 1, mouse.pressed ? 0.18 : mouse.containsMouse ? 0.13 : 0.08)
  Behavior on color { ColorAnimation { duration: Style.duration(120) } }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)
    PlainText {
      visible: root.glyph !== ""
      text: root.glyph
      color: root.primary ? "#111111" : root.tint
      font.pixelSize: Style.font.subtitle
      anchors.verticalCenter: parent.verticalCenter
    }
    PlainText {
      visible: root.text !== ""
      text: root.text
      color: root.primary ? "#111111" : "#f2f2f2"
      font.pixelSize: Style.font.bodySmall
      font.bold: root.primary
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabledState
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: function(e) { root.clicked(e.button) }
  }
}
