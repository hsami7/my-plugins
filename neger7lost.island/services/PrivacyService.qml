import QtQuick
import Quickshell.Io
import "../IslandModel.js" as Model

// What is using your microphone, camera, screen or location (bin/island-privacy,
// every 5 seconds, all local). Emits `started` once per app and sensor, the
// moment it starts.
Item {
  id: root
  property string pluginDir: ""
  property bool enabled: true

  property var use: ({ mic: [], camera: [], screen: [], location: [] })
  readonly property var kinds: ["camera", "mic", "screen", "location"]
  readonly property bool any: use.mic.length + use.camera.length + use.screen.length + use.location.length > 0
  // Flat list for chips: [{ kind, app }]
  readonly property var active: {
    var out = []
    for (var i = 0; i < kinds.length; i++) {
      var list = use[kinds[i]]
      for (var j = 0; j < list.length; j++) out.push({ kind: kinds[i], app: list[j].app })
    }
    return out
  }

  signal started(string kind, string app, int pid)

  property var seen: ({})
  property bool primed: false

  Process {
    id: proc
    command: [root.pluginDir + "/bin/island-privacy"]
    stdout: StdioCollector {
      onStreamFinished: {
        var next = Model.parsePrivacy(this.text)
        if (!next) return
        var now = {}
        for (var i = 0; i < root.kinds.length; i++) {
          var k = root.kinds[i]
          for (var j = 0; j < next[k].length; j++) {
            var key = k + "|" + next[k][j].app
            now[key] = true
            if (root.primed && !root.seen[key]) root.started(k, next[k][j].app, next[k][j].pid || 0)
          }
        }
        root.seen = now
        root.primed = true
        root.use = next
      }
    }
  }

  Timer {
    interval: 5000
    repeat: true
    running: root.enabled && root.pluginDir !== ""
    triggeredOnStart: true
    onTriggered: if (!proc.running) proc.running = true
  }
}
