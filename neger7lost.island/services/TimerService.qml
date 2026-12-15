import QtQuick

// A countdown and a stopwatch. Time is kept as wall-clock end/start points,
// so a busy shell never makes it drift; the ticker only runs while one runs.
Item {
  id: root

  property string phase: ""
  property int rounds: 0
  function pomodoro() {
    rounds = 0
    startTimer(1500, "focus")
  }
  property string kind: ""        // "" | "timer" | "stopwatch"
  property bool running: false
  property real endAt: 0          // timer: wall clock it ends at
  property real startedAt: 0      // stopwatch: wall clock it started at (adjusted on resume)
  property real heldMs: 0         // remaining (timer) or elapsed (stopwatch) while paused
  property real total: 0          // timer length, for the ring
  property real now: Date.now()

  readonly property bool active: kind !== ""
  readonly property real remainingMs: kind === "timer" ? (running ? Math.max(0, endAt - now) : heldMs) : 0
  readonly property real elapsedMs: kind === "stopwatch" ? (running ? now - startedAt : heldMs) : 0
  readonly property real progress: kind === "timer" && total > 0 ? remainingMs / total : 0
  readonly property string label: format(kind === "timer" ? Math.ceil(remainingMs / 1000) : Math.floor(elapsedMs / 1000))

  signal finished()
  signal sleepFinished()

  function format(sec) {
    var s = Math.max(0, Math.floor(sec))
    var h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
    s = s % 60
    function two(n) { return (n < 10 ? "0" : "") + n }
    return h > 0 ? h + ":" + two(m) + ":" + two(s) : m + ":" + two(s)
  }

  function startTimer(seconds, stage) {
    phase = stage || ""
    var ms = Math.max(1, Math.min(24 * 3600, Number(seconds) || 0)) * 1000
    kind = "timer"
    total = ms
    endAt = Date.now() + ms
    now = Date.now()
    running = true
  }

  function addMinute() {
    if (kind !== "timer") { startTimer(60); return }
    total += 60000
    if (running) endAt += 60000
    else heldMs += 60000
  }

  function startStopwatch() {
    phase = ""
    kind = "stopwatch"
    startedAt = Date.now()
    now = Date.now()
    heldMs = 0
    running = true
  }

  function toggle() {
    if (!active) return
    now = Date.now()
    if (running) {
      heldMs = kind === "timer" ? Math.max(0, endAt - now) : now - startedAt
      running = false
    } else {
      if (kind === "timer") endAt = now + heldMs
      else startedAt = now - heldMs
      running = true
    }
  }

  function stop() {
    phase = ""
    kind = ""
    running = false
    heldMs = 0
    total = 0
  }

  Timer {
    interval: 250
    repeat: true
    running: root.running
    onTriggered: {
      root.now = Date.now()
      if (root.kind === "timer" && root.now >= root.endAt) {
        if (root.phase === "sleep") {
          root.stop()
          root.sleepFinished()
          return
        }
        if (root.phase === "focus") {
          root.rounds++
          root.startTimer(root.rounds % 4 ? 300 : 900, "break")
        } else if (root.phase === "break") root.startTimer(1500, "focus")
        else root.stop()
        root.finished()
      }
    }
  }
}
