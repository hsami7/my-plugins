import QtQuick
import Quickshell.Io
import "../IslandModel.js" as Model

// Your Google / Microsoft / other calendars (bin/island-calendar reads their
// private iCal links, every 10 minutes). Reminds you before each event.
Item {
  id: root

  property string pluginDir: ""
  property int remindMinutes: 5
  property real now: Date.now()

  property var info: ({ calendars: [], events: [] })
  readonly property var events: info.events
  readonly property bool connected: info.calendars.length > 0
  readonly property var next: Model.nextEvent(events, now)
  readonly property real nextIn: next ? next.start - now : -1
  property string lastError: ""
  // A calendar is being fetched for "add" (up to 20 s).
  readonly property bool busy: addProc.running
  // Calendars whose link is failing (their saved events may be old).
  readonly property var problems: {
    var out = []
    for (var i = 0; i < info.calendars.length; i++)
      if (info.calendars[i].error) out.push(info.calendars[i])
    return out
  }

  signal reminder(var event)

  function refresh(force) {
    if (proc.running) return
    proc.command = [root.pluginDir + "/bin/island-calendar"].concat(force ? ["--force"] : [])
    proc.running = true
  }

  // The private link goes in on stdin, never on a command line.
  function add(url, name) {
    if (addProc.running || String(url || "").trim() === "") return
    pendingUrl = String(url || "").trim()
    addProc.command = [root.pluginDir + "/bin/island-calendar", "add", "-", name || ""]
    lastError = ""
    addProc.running = true
  }
  property string pendingUrl: ""

  function remove(name) {
    removeProc.command = [root.pluginDir + "/bin/island-calendar", "remove", name]
    removeProc.running = true
  }

  signal added(bool ok)

  Process {
    id: proc
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseCalendar(this.text)
        if (this.text.indexOf('"ok": true') >= 0 || this.text.indexOf('"ok":true') >= 0) root.info = d
      }
    }
  }

  Process {
    id: addProc
    stdinEnabled: true
    onStarted: {
      addProc.write(root.pendingUrl + "\n")
      root.pendingUrl = ""
      addProc.stdinEnabled = false
    }
    onExited: addProc.stdinEnabled = true
    stdout: StdioCollector {
      onStreamFinished: if (this.text.indexOf('"ok"') >= 0) { root.added(true); root.refresh(false) }
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) { root.lastError = Model.clean(this.text.replace(/^island-calendar: /, ""), 140); root.added(false) }
    }
  }

  Process {
    id: removeProc
    onExited: root.refresh(false)
  }

  Timer {
    interval: 600000
    repeat: true
    running: root.pluginDir !== ""
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }

  // Reminder: once per event, `remindMinutes` before it starts.
  property var reminded: ({})
  Timer {
    interval: 20000
    repeat: true
    running: true
    onTriggered: {
      root.now = Date.now()
      var lead = root.remindMinutes * 60000
      for (var i = 0; i < root.events.length; i++) {
        var e = root.events[i]
        if (e.allDay || e.start < root.now - 60000) continue
        if (e.start - root.now > lead) break
        var key = e.start + "|" + e.title
        if (!root.reminded[key]) {
          var r = Object.assign({}, root.reminded); r[key] = true; root.reminded = r
          root.reminder(e)
        }
      }
    }
  }
}
