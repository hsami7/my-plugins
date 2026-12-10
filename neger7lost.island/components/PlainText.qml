import QtQuick
import qs.Commons

// Every string the island shows goes through here: plain text only, so
// markup-shaped input from agents, servers or files is never interpreted.
Text {
  textFormat: Text.PlainText
  color: "#f2f2f2"
  font.family: Style.font.family
  font.pixelSize: Style.font.body
  elide: Text.ElideRight
  // Stated, so right-to-left titles (Arabic) don't flip away from their
  // artwork and buttons; centered texts set their own.
  horizontalAlignment: Text.AlignLeft
  maximumLineCount: 1
  renderType: Text.NativeRendering
}
