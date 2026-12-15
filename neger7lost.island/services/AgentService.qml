import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../IslandModel.js" as Model

// Everything the island knows about your agents:
// - which are installed and connected (island-setup status, every few minutes)
// - which run right now, and where (ps, every 1.8–6 s)
// - what each session is doing (the hook state file, on every change)
// - their 5-hour / weekly limits (the Agents panel's usage cache)
// It emits `fresh` for every new event the hooks recorded, so the island can
// ring. Nothing here talks to the network.
Item {
  id: root

  property string pluginDir: ""
  property var hidden: ({})
  // The session's private runtime dir; never a shared /tmp fallback.
  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR") + "/neger7lost-island" : ""
  readonly property string usageDir: Quickshell.env("HOME") + "/.cache/omarchy/agent-usage"

  property var installed: ({})
  property var procs: ({ agents: {}, pids: {}, t3Busy: false, t3App: false })
  property real t3BusySince: 0   // when T3 Code's work inhibitor appeared
  property var usage: ({})
  property var remoteSessions: []  // agents on your servers, from VpsService
  // T3 Code's own run status (bin/island-t3), while T3 is open; null otherwise.
  property var t3: null
  property real now: Date.now()
  property real procsAt: 0         // when the scan behind `procs` started
  property real scanStartedAt: 0
  property int lastSeq: -1
  property bool ready: false

  readonly property var stateData: Model.parseState(stateFile.text)
  // With T3's run status, "T3 is working" means a run is running right now,
  // not the sleep inhibitor (T3 holds that a full minute after every run).
  readonly property var t3Procs: {
    if (!t3) return procs
    var since = 0, busy = false
    for (var i = 0; i < t3.runs.length; i++) {
      var r = t3.runs[i]
      if (r.status !== "running") continue
      busy = true
      if (!since || r.requestedAt < since) since = r.requestedAt
    }
    return Object.assign({}, procs, { t3Busy: busy, t3BusySince: since })
  }
  // Displayed state: T3's runs decide its threads; a T3 session with no run
  // info whose T3 is idle no longer counts as working; answers still read the
  // raw state, so a pending request is never hidden by this.
  readonly property var sessions: Model.collapseErrors(Model.settleSessions(Model.applyT3(stateData.sessions, t3, now).concat(remoteSessions), t3Procs, now), now)
  readonly property var agents: Model.buildAgents(installed, t3Procs, sessions, usage, hidden, now)
  readonly property var attentionAgent: {
    for (var i = 0; i < agents.length; i++) if (agents[i].state === "attention") return agents[i]
    return null
  }
  readonly property var workingAgents: agents.filter(function(a) { return a.state === "working" })
  readonly property bool anyUnconnected: {
    for (var id in installed) if (id !== "t3code" && installed[id].installed && !installed[id].connected) return true
    return false
  }

  signal fresh(var ev)
  // A click that can't go to a window (a server session with no T3 thread):
  // the island opens this page instead.
  signal openPage(string page)

  function refreshStatus() { if (!statusProc.running) statusProc.running = true }
  function connectAll() { connectProc.running = true }

  // Any session shown, this laptop's or a server's: for going to it.
  function findSession(key) {
    for (var i = 0; i < sessions.length; i++) if (sessions[i].key === key) return sessions[i]
    return null
  }

  function sessionByKey(key) {
    var s = stateData.sessions
    for (var i = 0; i < s.length; i++) if (s[i].key === key) return s[i]
    return null
  }

  // A permission request the island can still answer: its session waits on
  // it and the hook (or OpenCode) that asked is still alive.
  function requestFor(key) {
    var s = sessionByKey(key)
    if (!s || s.state !== "waiting" || !s.request) return null
    // Asked after the last process scan started: its waiter can't be in it yet.
    if (s.updated >= procsAt) return s.request
    var pids = procs.pids || {}
    if (Object.keys(pids).length && s.request.hookPid && !pids[String(s.request.hookPid)]) return null
    return s.request
  }

  // behavior: allow | always | deny, or "answer" with picks (option indexes
  // per question) for a question
  function answer(req, behavior, picks) {
    if (!req || !/^[A-Za-z0-9_-]{1,80}$/.test(req.id)) return false
    if (["allow", "always", "deny", "answer"].indexOf(behavior) < 0) return false
    var body = { behavior: behavior }
    if (behavior === "answer") body.picks = picks
    var p = answerComp.createObject(root, {
      payload: JSON.stringify(body),
      command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1/replies\" && cat > \"$1/replies/$2.tmp\" && mv -f \"$1/replies/$2.tmp\" \"$1/replies/$2\"",
        "sh", root.runtimeDir, req.id]
    })
    p.running = true
    return true
  }

  Component {
    id: answerComp
    Process {
      id: ap
      property string payload
      stdinEnabled: true
      onStarted: { write(payload); stdinEnabled = false }
      onExited: ap.destroy()
    }
  }

  // Go to where the session runs: its T3 thread (this laptop's or a server's,
  // T3 opens both), else the window that owns its process.
  function focusSession(s) {
    if (!s) return
    // Through bash: a lost execute bit can never make every click a no-op.
    var focus = ["bash", root.pluginDir + "/bin/island-focus"]
    if (s.remote) {
      // A server's processes aren't here; only its T3 thread can be opened.
      if (!s.t3Thread || !s.t3Env) { root.openPage("servers"); return }
      Quickshell.execDetached(focus.concat(["t3", "0", "0", "", s.t3Thread, s.t3Env, String(s.project || "")]))
      return
    }
    Quickshell.execDetached(focus.concat([String(s.host || "unknown"),
      String(s.pid || 0), String(s.hostPid || 0), String(s.tmuxPane || ""), String(s.t3Thread || ""), String(s.t3Env || ""),
      String(s.project || "")]))
  }

  function focusAgent(a) {
    if (!a) return
    if (a.sessions && a.sessions.length) { focusSession(a.sessions[0]); return }
    if (a.id === "t3code") { focusSession({ host: "t3", pid: a.pid || 0 }); return }
    if (a.id === "antigravity" && procs.antigravityIde) { focusSession({ host: "antigravity-ide", pid: a.pid || 0 }); return }
    if (a.pid) focusSession({ host: "terminal", pid: a.pid })
  }

  WatchedFile {
    id: stateFile
    path: root.runtimeDir + "/state.json"
  }

  onReadyChanged: if (ready) Qt.callLater(root.start)

  function start() {
    lastSeq = -1
    stateDataChanged()
  }

  onStateDataChanged: {
    if (!ready) return
    var seq = stateData.seq
    if (lastSeq < 0) {
      // Never replay old alerts on start, but bring back a request an agent
      // is still waiting on (the shell restarted while it asked), silently.
      lastSeq = seq
      var ss = stateData.sessions
      for (var i = 0; i < ss.length; i++) {
        var s = ss[i]
        if (s.state !== "waiting" || !s.request || !s.attention) continue
        root.fresh({ seq: s.attention.seq, key: s.key, agent: s.agent, host: s.host, level: s.attention.level,
          quiet: false, restore: true, message: s.attention.message, project: s.project, at: s.attention.at })
      }
      return
    }
    if (seq < lastSeq) { lastSeq = seq; return } // state file was reset
    var evs = Model.freshEvents(stateData.events, lastSeq)
    lastSeq = seq
    var seen = {}
    for (var i = 0; i < evs.length; i++) {
      var e = evs[i], s = sessionByKey(e.key)
      if (e.host === "t3" && e.agent === "codex" && e.level === "permission") continue
      if (seen[e.key] || (s && s.attention && s.attention.seq > e.seq)) continue
      if (Model.isStrong(e.level) && e.level !== "error" && (!s || s.state !== "waiting")) continue
      seen[e.key] = true
      root.fresh(e)
    }
  }

  // ---------------------------------------------------------------- scanning

  Process {
    id: prep
    command: ["sh", "-c", "mkdir -p -m 700 \"$1\" && [ -s \"$1/state.json\" ] || printf '{\"v\":1,\"seq\":0,\"sessions\":{},\"events\":[]}' > \"$1/state.json\"", "sh", root.runtimeDir]
    running: root.runtimeDir !== ""
    onExited: { stateFile.reread(); root.ready = true }
  }

  Process {
    id: psProc
    // Touch the heartbeat on every scan: hooks only wait for an answer while
    // the island is alive.
    command: ["sh", "-c", "touch \"$1/alive\" 2>/dev/null; exec ps -eo pid=,ppid=,comm=,args=", "sh", root.runtimeDir]
    stdout: StdioCollector {
      onStreamFinished: {
        root.procsAt = root.scanStartedAt
        var next = Model.parseProcs(this.text)
        // Remember when T3 Code's "agents are working" inhibitor appeared so
        // the island can show the real elapsed time, even with no hook event.
        root.t3BusySince = next.t3Busy ? (root.t3BusySince || Date.now()) : 0
        next.t3BusySince = root.t3BusySince
        root.procs = next
      }
    }
  }

  Timer {
    // The watch usually delivers at once; this is the fallback that also
    // picks up T3's inhibitor change, so "finished" is never seconds late.
    interval: root.attentionAgent || root.workingAgents.length ? 1800 : 6000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: {
      root.now = Date.now()
      if (!psProc.running) { root.scanStartedAt = Date.now(); psProc.running = true }
      // Belt and braces next to the file watch: the hook replaces the file.
      stateFile.reread()
    }
  }

  // ---------------------------------------------------------------- T3 runs

  Process {
    id: t3Proc
    command: [root.pluginDir + "/bin/island-t3"]
    stdout: StdioCollector {
      onStreamFinished: {
        var next = Model.parseT3(this.text)
        var prev = root.t3
        root.t3 = next
        // T3 owns Codex approvals. Announce each outstanding runtime request
        // once and clear it as soon as the projection says it was answered.
        if (next) for (var run of next.runs) {
          if (!run.waiting || !run.requestId || (run.agent !== "codex" && !run.questions.length)) continue
          if (prev && prev.runs.some(function(old) { return old.thread === run.thread && old.requestId === run.requestId })) continue
          var session = root.sessions.find(function(item) {
            return !item.remote && item.host === "t3" && item.state === "waiting"
              && (item.key === "t3:" + run.thread || (!run.child && item.t3Thread === run.thread))
          })
          if (session && !session.request) root.fresh({ key: session.key, agent: run.agent, host: "t3", level: run.requestLevel,
            project: run.project, message: run.title, at: Date.now(), restore: !prev, runtimeId: run.requestId })
        }
        // A run that failed (or finished with no hook to say so): announce it.
        var evs = Model.t3Transitions(prev, next, root.sessions)
        for (var i = 0; i < evs.length; i++) {
          var e = evs[i], r = e.run, s = e.session
          root.fresh({ seq: -1, key: s ? s.key : "t3:" + r.thread, agent: s ? s.agent : r.agent, host: "t3",
            level: e.level, quiet: false, message: e.level === "error" ? "" : r.title,
            project: s ? s.project : (r.project || r.title), at: Date.now() })
        }
      }
    }
  }

  Timer {
    // Every 2 s during work, 4.5 s while idle; T3 writes its state as runs change.
    interval: root.t3Procs.t3Busy ? 2000 : 4500
    repeat: true
    running: root.pluginDir !== "" && !!root.procs.t3App
    triggeredOnStart: true
    onTriggered: if (!t3Proc.running) t3Proc.running = true
    onRunningChanged: if (!running) root.t3 = null
  }

  Process {
    id: statusProc
    command: [root.pluginDir + "/bin/island-setup", "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseJson(this.text)
        if (!d) return
        var out = {}
        for (var i = 0; i < Model.AGENTS.length; i++) {
          var id = Model.AGENTS[i].id
          var v = d[id] || {}
          out[id] = { installed: v.installed === true, connected: v.connected === true }
        }
        root.installed = out
      }
    }
  }

  Process {
    id: connectProc
    command: [root.pluginDir + "/bin/island-setup", "connect", "all"]
    onExited: root.refreshStatus()
  }

  Timer {
    interval: 300000
    repeat: true
    running: root.pluginDir !== ""
    triggeredOnStart: true
    onTriggered: root.refreshStatus()
  }

  Process {
    id: usageProc
    command: ["sh", "-c", "for a in claude codex agy; do f=$(ls -t \"$1\"/$a-limits-*.json 2>/dev/null | head -n1); [ -n \"$f\" ] && printf '%s\\t%s\\n' \"$a\" \"$(head -c 8000 \"$f\" | tr -d '\\n')\"; done; true", "sh", root.usageDir]
    stdout: StdioCollector {
      onStreamFinished: root.usage = Model.parseUsage(this.text)
    }
  }

  Timer {
    interval: root.attentionAgent || root.workingAgents.length ? 1800 : 600000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!usageProc.running) usageProc.running = true
  }
}
