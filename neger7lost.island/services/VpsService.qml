import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Polls your servers over SSH (bin/island-vps), one at a time, and keeps the
// last minute or so of CPU / memory / network for the sparklines.
// Slow while the island is closed, fast while its Servers page is open.
Item {
  id: root

  property string pluginDir: ""
  property var servers: []          // validated list from the config
  property int interval: 20         // seconds, closed
  property bool fast: false         // Servers page open
  property var thresholds: ({})

  property var samples: ({})        // host -> parsed sample
  property var history: ({})        // host -> { cpu: [], mem: [], rx: [], tx: [] }
  property var updatedAt: ({})      // host -> ms
  property var health: ({})         // host -> -1..2
  // Agent sessions running on your servers, flattened for AgentService.
  property var remoteSessions: []
  property var remoteByHost: ({})
  property var remoteMisses: ({})    // host -> failed polls in a row
  property var remoteLastAt: ({})    // host -> newest event time already seen
  // An agent on a server finished / failed / needs you: like a local event,
  // but it can only be gone to, never answered from here.
  signal agentEvent(var ev)
  property int cursor: 0

  readonly property int worstHealth: {
    var worst = 0
    for (var i = 0; i < servers.length; i++) {
      var h = health[servers[i].host]
      if (h === undefined) continue
      if (h === -1) return -1
      if (h > worst) worst = h
    }
    return worst
  }
  readonly property bool hasData: Object.keys(samples).length > 0

  // problem: "" when it recovered, else unreachable | disk | memory | cpu
  signal changed(var server, string problem, var sample)

  function pollNow(index) {
    cursor = Number(index) || 0
    tick()
  }

  function tick() {
    if (servers.length === 0 || proc.running) return
    var s = servers[cursor % servers.length]
    cursor = (cursor + 1) % Math.max(1, servers.length)
    proc.server = s
    proc.command = [root.pluginDir + "/bin/island-vps", s.host, String(s.port), s.identity || ""]
    proc.running = true
  }

  function accept(server, text) {
    if (!server) return
    var sample = Model.parseVps(text)
    var host = server.host
    var prevHealth = health[host]
    var nextSamples = Object.assign({}, samples)
    nextSamples[host] = sample
    samples = nextSamples

    var h = Object.assign({}, history)
    var cur = h[host] || { cpu: [], mem: [], rx: [], tx: [] }
    if (sample.ok) {
      h[host] = {
        gpu: sample.gpu >= 0 ? Model.pushHistory(cur.gpu || [], sample.gpu, 60) : [],
        cpu: Model.pushHistory(cur.cpu, sample.cpu, 60),
        mem: Model.pushHistory(cur.mem, sample.memPercent, 60),
        rx: Model.pushHistory(cur.rx, sample.rx, 60),
        tx: Model.pushHistory(cur.tx, sample.tx, 60)
      }
      history = h
    }
    var u = Object.assign({}, updatedAt)
    u[host] = Date.now()
    updatedAt = u

    // The server's agents, tagged so they never use this laptop's processes.
    // A session that stopped reporting two hours ago is dropped.
    if (host !== "local") {
      var misses = Object.assign({}, remoteMisses)
      misses[host] = sample.ok ? 0 : (misses[host] || 0) + 1
      remoteMisses = misses
      var byHost = Object.assign({}, remoteByHost)
      if (sample.ok) {
        var rs = []
        var list = sample.sessions
        for (var k = 0; k < list.length; k++) {
          if (Date.now() - list[k].updated > 2 * 3600 * 1000) continue
          // A request can't be answered from here (the agent's own prompt
          // does that); the session still says it needs you.
          rs.push(Object.assign({}, list[k], { remote: true, server: server.name || host, key: host + "/" + list[k].key, request: null }))
        }
        byHost[host] = rs
        // New events since the last poll (none replayed on the first one).
        var seen = remoteLastAt[host]
        var newest = seen || 0
        var evs = sample.events || []
        for (var j = 0; j < evs.length; j++) {
          var ev = evs[j]
          newest = Math.max(newest, ev.at)
          if (seen === undefined || ev.at <= seen || ev.quiet) continue
          if (Date.now() - ev.at > 5 * 60000) continue
          root.agentEvent(Object.assign({}, ev, { seq: -1, key: host + "/" + ev.key, remote: true, server: server.name || host }))
        }
        var la = Object.assign({}, remoteLastAt)
        la[host] = newest
        remoteLastAt = la
      } else if (misses[host] >= 3) {
        // Unreachable for three polls in a row: its sessions are unknown now.
        byHost[host] = []
      }
      remoteByHost = byHost
      var flat = []
      for (var h in byHost) flat = flat.concat(byHost[h])
      remoteSessions = flat
    }

    // A laptop's CPU spikes all the time (builds, browsers): only its memory
    // and disk can raise an alert.
    var th = host === "local" ? Object.assign({}, thresholds, { cpu: 101 }) : thresholds
    var nh = Model.vpsHealth(sample, th)
    var hh = Object.assign({}, health)
    hh[host] = nh
    health = hh

    var problem = Model.vpsProblem(sample, th)
    var wasBad = prevHealth === -1 || prevHealth === 2
    var isBad = nh === -1 || nh === 2
    if (prevHealth === undefined) {
      if (isBad) root.changed(server, problem, sample)
    } else if (isBad && !wasBad) {
      root.changed(server, problem, sample)
    } else if (!isBad && wasBad) {
      root.changed(server, "", sample)
    }
  }

  onServersChanged: {
    // Forget servers that were removed from the config.
    var keep = {}
    for (var i = 0; i < servers.length; i++) keep[servers[i].host] = true
    function prune(obj) { var o = {}; for (var k in obj) if (keep[k]) o[k] = obj[k]; return o }
    samples = prune(samples); history = prune(history); health = prune(health); updatedAt = prune(updatedAt)
    remoteByHost = prune(remoteByHost)
    var flat = []
    for (var h in remoteByHost) flat = flat.concat(remoteByHost[h])
    remoteSessions = flat
    cursor = 0
    Qt.callLater(root.tick)
  }

  onFastChanged: if (fast) pollNow()

  Process {
    id: proc
    property var server: null
    stdout: StdioCollector {
      onStreamFinished: root.accept(proc.server, this.text)
    }
  }

  Timer {
    // One server per tick, so each server is sampled about every `interval`.
    interval: Math.max(1500, (root.fast ? 2500 : root.interval * 1000) / Math.max(1, root.servers.length))
    repeat: true
    running: root.servers.length > 0 && root.pluginDir !== ""
    onTriggered: root.tick()
  }
}
