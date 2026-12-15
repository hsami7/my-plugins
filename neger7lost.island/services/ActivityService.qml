import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../IslandModel.js" as Model

Item {
  id: root
  property var island
  property bool primed: false
  Timer { interval: 2200; running: true; onTriggered: root.primed = true }

  function notify(kind, glyph, side, fraction, transient) {
    if (!primed) return
    if (island.opt("dedupe",true) && (kind === "volume" || kind === "brightness")) return
    island.showPeek({ level: kind, group: kind, title: island.tr("activity." + kind), glyph: glyph,
      color: island.accent, side: side, ring: fraction, transient: transient, page: "home" })
  }

  Process {
    command: [root.island.pluginDir + "/bin/island-leds"]
    running: root.island.displayed
    stdout: SplitParser {
      onRead: function(line) {
        var fields = line.split(" "), pct = Number(fields[1])
        if (fields[0] === "caps") root.notify("caps", "\u{F010B}", root.island.tr(pct ? "settings.on" : "settings.off"), undefined, true)
        else root.notify("keyboard", "\u{F030C}", pct+"%", pct/100, true)
      }
    }
  }
  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }
  readonly property int volume: sink && sink.audio ? (sink.audio.muted ? 0 : Math.round(sink.audio.volume * 100)) : -1
  onVolumeChanged: if (volume >= 0) notify("volume", volume ? "\u{F057E}" : "\u{F075F}", volume + "%", volume / 100, true)

  Process {
    command: ["sh", "-c", "for f in /sys/class/backlight/*/brightness; do test -r \"$f\" && exec inotifywait -qm -e modify --format changed \"$f\"; done"]
    running: !root.island.opt("dedupe",true)
    stdout: SplitParser { onRead: brightnessDelay.restart() }
  }
  Timer { id: brightnessDelay; interval: 60; onTriggered: brightness.running = true }
  Process {
    id: brightness
    command: ["brightnessctl", "-m"]
    stdout: StdioCollector {
      onStreamFinished: {
        var n = parseInt(this.text.split(",")[3])
        if (isFinite(n)) root.notify("brightness", "\u{F00E0}", n + "%", n / 100, true)
      }
    }
  }
  // wl-paste sends the selection to the child's stdin. The child never reads it.
  Process {
    command: ["wl-paste", "--watch", "sh", "-c", "test \"$CLIPBOARD_STATE\" = data && echo copied"]
    running: root.island.opt("clipboard", false) === true
    stdout: SplitParser { onRead: root.notify("clipboard", "\u{F0163}", "", undefined, true) }
  }

  Process {
    command: ["nmcli", "monitor"]
    running: true
    stdout: SplitParser { onRead: networkDelay.restart() }
  }
  Timer { id: networkDelay; interval: 600; onTriggered: network.running = true }
  property string connections: ""
  Process {
    id: network
    running: true
    command: ["nmcli", "-t", "-f", "TYPE", "connection", "show", "--active"]
    stdout: StdioCollector {
      onStreamFinished: {
        var next = this.text
        for (var key of ["wifi", "vpn"]) {
          var re = key === "wifi" ? /wifi|wireless/ : /vpn|wireguard|tun/
          if (re.test(next) !== re.test(root.connections))
            root.notify(key, key === "wifi" ? "\u{F05A9}" : "\u{F033E}", root.island.tr(re.test(next) ? "settings.on" : "settings.off"), undefined, false)
        }
        root.connections = next
      }
    }
  }

  // Only rescan partial files after a filesystem event or while bytes are arriving.
  property string download: ""
  Process {
    command: ["sh", "-c", "d=$(xdg-user-dir DOWNLOAD) && test -d \"$d\" && test \"$d\" != \"$HOME\" && exec inotifywait -qm -e create,delete,moved_to,moved_from --format changed \"$d\""]
    running: true
    stdout: SplitParser { onRead: scanDelay.restart() }
  }
  Timer { id: scanDelay; interval: 350; onTriggered: scan.running = true }
  Timer { interval: 2500; repeat: true; running: !!root.download; onTriggered: scan.running = true }
  Process {
    id: scan
    running: true
    command: ["sh", "-c", "d=$(xdg-user-dir DOWNLOAD) && test -d \"$d\" && test \"$d\" != \"$HOME\" && find \"$d\" -maxdepth 1 -type f \\( -name '*.part' -o -name '*.crdownload' \\) -mmin -10 -printf '%s\\n' | awk '{s+=$1} END {if(NR) print s}'"]
    stdout: StdioCollector {
      onStreamFinished: {
        var before = root.download
        root.download = this.text.trim() ? Model.formatKb(Number(this.text) / 1024) : ""
        if (!!root.download !== !!before) root.notify(root.download ? "download" : "downloadEnd", "\u{F01DA}", root.download, undefined, false)
      }
    }
  }

  property var jobs: ({})
  function report(kind, id, percent) {
    if (["transfer","download","build","deploy"].indexOf(kind) < 0 || !/^[\w.-]{1,64}$/.test(id) || !Number.isInteger(percent) || percent < -1 || percent > 100) return "invalid"
    var key = kind + ":" + id, next = Object.assign({}, jobs)
    var done = percent === 100 || percent === -1
    if (!next[key] && Object.keys(next).length >= 16) return "busy"
    if (done) delete next[key]
    else next[key] = { kind: kind, id: id, progress: percent, at: Date.now() }
    jobs = next
    island.showPeek({ level: kind, group: key, title: island.tr("activity." + kind), message: id,
      side: percent < 0 ? "!" : percent + "%", color: percent < 0 ? island.bad : done ? island.good : island.accent,
      glyph: "\u{F01DA}", ring: Math.max(0, percent / 100), transient: !done, page: "home" })
    return "ok"
  }
  Timer {
    interval: 60000; repeat: true; running: Object.keys(root.jobs).length > 0
    onTriggered: {
      var next = Object.assign({}, root.jobs)
      for (var key in next) if (Date.now() - next[key].at > 3600000) delete next[key]
      root.jobs = next
    }
  }
}
