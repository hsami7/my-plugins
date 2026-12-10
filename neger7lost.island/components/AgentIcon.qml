import QtQuick

// An agent's mark, sized as a square, with its initial when the file is missing.
Item {
  id: root
  property string source: ""
  property string fallback: "?"
  property color color: "#ffffff"
  property real size: 18

  implicitWidth: size
  implicitHeight: size

  Image {
    id: img
    anchors.fill: parent
    source: root.source
    sourceSize.width: Math.ceil(root.size * 2)
    sourceSize.height: Math.ceil(root.size * 2)
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: false
  }

  PlainText {
    anchors.centerIn: parent
    visible: img.status === Image.Error || root.source === ""
    text: root.fallback
    color: root.color
    font.bold: true
    font.pixelSize: Math.round(root.size * 0.7)
  }
}
