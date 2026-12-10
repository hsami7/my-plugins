import QtQuick
import qs.Commons

// Claude Code's own spinner: · ✢ * ✶ ✻ ✽ cycling in place.
PlainText {
  id: root
  property bool running: visible
  property var frames: ["·", "✢", "*", "✶", "✻", "✽", "✻", "✶", "*", "✢"]
  property int frame: 0
  text: frames[frame % frames.length]
  horizontalAlignment: Text.AlignHCenter
  verticalAlignment: Text.AlignVCenter
  elide: Text.ElideNone

  Timer {
    interval: 120
    repeat: true
    running: root.running
    onTriggered: root.frame = (root.frame + 1) % root.frames.length
  }
}
