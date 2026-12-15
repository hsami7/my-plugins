.pragma library

// Pure logic for the island: parsing and validating everything that comes
// from outside (the hook state file, ps, ssh, the agents usage cache) and
// shaping it for the views. No QML APIs here, so tests run it under node.

var AGENTS = [
  { id: "claude", name: "Claude Code", short: "Claude", color: "#D97757", icon: "claude.svg", comms: ["claude"] },
  { id: "codex", name: "Codex", short: "Codex", color: "#E8E8E8", icon: "codex.svg", comms: ["codex"] },
  { id: "antigravity", name: "Antigravity", short: "Antigravity", color: "#6C9EF8", icon: "agy.svg", comms: ["agy"] },
  { id: "opencode", name: "OpenCode", short: "OpenCode", color: "#B79CF2", icon: "opencode.svg", comms: ["opencode", ".opencode"] },
  { id: "t3code", name: "T3 Code", short: "T3", color: "#F2679F", icon: "t3code.png", comms: [] }
]

var HOSTS = { terminal: "Terminal", tmux: "tmux", t3: "T3 Code", "antigravity-ide": "Antigravity IDE", unknown: "" }
var LEVEL_RANK = { permission: 4, error: 3, input: 2, done: 1 }

function agentById(id) {
  for (var i = 0; i < AGENTS.length; i++) if (AGENTS[i].id === id) return AGENTS[i]
  return null
}

// One name for a session everywhere: "project · Claude via T3", plus the
// server it runs on. `fallback` is the row's agent when there's no session.
function sessionTitle(s, fallback) {
  if (!s) return fallback ? fallback.short : ""
  var a = agentById(s.agent) || fallback || { short: s.agent }
  var name = s.host === "t3" && s.agent !== "t3code" ? a.short + " via T3" : a.short
  var parts = []
  // A T3 thread's title says more than its folder.
  if (s.title) parts.push(s.title)
  else if (s.project && s.project !== "~") parts.push(s.project)
  parts.push(name)
  if (s.remote && s.server) parts.push(s.server)
  return parts.join("  ·  ")
}

// ---------------------------------------------------------------- sanitizing

function clean(value, max) {
  if (value === undefined || value === null) return ""
  var s = String(value).replace(/[\u0000-\u0008\u000b-\u001f\u007f\u2028\u2029]/g, " ").replace(/\s+/g, " ").trim()
  var limit = max || 200
  return s.length > limit ? s.slice(0, limit - 1) + "…" : s
}

// Multi-line text (a command, a diff): newlines kept, other controls dropped,
// every line and the line count bounded.
function cleanBlock(value, maxLines, maxChars) {
  if (value === undefined || value === null) return ""
  var lines = String(value).replace(/\r/g, "").split("\n").slice(0, maxLines || 10)
  for (var i = 0; i < lines.length; i++)
    lines[i] = lines[i].replace(/[\u0000-\u0008\u000b-\u001f\u007f\u2028\u2029]/g, " ").slice(0, 160)
  var out = lines.join("\n")
  return out.length > (maxChars || 900) ? out.slice(0, maxChars || 900) : out
}

function parseQuestions(list) {
  var out = []
  var qs = Array.isArray(list) ? list.slice(0, 4) : []
  for (var i = 0; i < qs.length; i++) {
    var q = qs[i]
    if (!q || typeof q !== "object") continue
    var opts = []
    var raw = Array.isArray(q.options) ? q.options.slice(0, 6) : []
    for (var j = 0; j < raw.length; j++)
      if (raw[j] && typeof raw[j] === "object") opts.push({ label: clean(raw[j].label, 500), description: clean(raw[j].description, 140) })
    out.push({ question: clean(q.question, 600), header: clean(q.header, 20), multiSelect: q.multiSelect === true, options: opts })
  }
  return out
}

function parseRequest(r) {
  if (!r || typeof r !== "object") return null
  var id = String(r.id || "")
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) return null
  return {
    id: id,
    tool: clean(r.tool, 60),
    verb: clean(r.verb, 20) || "Use",
    target: clean(r.target, 160),
    detail: cleanBlock(r.detail, 10, 900),
    hookPid: num(r.hookPid, 0, 1e9, 0),
    canAlways: r.canAlways === true,
    always: clean(r.always, 160),
    kind: r.kind === "question" ? "question" : "permission",
    questions: r.kind === "question" ? parseQuestions(r.questions) : []
  }
}

function num(value, min, max, fallback) {
  var n = Number(value)
  if (!isFinite(n)) return fallback
  if (min !== undefined && n < min) return min
  if (max !== undefined && n > max) return max
  return n
}

function parseJson(text) {
  try {
    if (!text || text.length > 4000000) return null
    var v = JSON.parse(text)
    return v && typeof v === "object" ? v : null
  } catch (e) {
    return null
  }
}

// ---------------------------------------------------------------- hook state

var VALID_STATES = { working: true, waiting: true, idle: true }
var VALID_LEVELS = { permission: true, input: true, done: true, error: true }

function parseState(text) {
  var data = parseJson(text)
  var out = { seq: 0, sessions: [], events: [] }
  if (!data) return out
  out.daily = data.daily || {}
  out.seq = num(data.seq, 0, 1e12, 0)
  var sessions = data.sessions && typeof data.sessions === "object" ? data.sessions : {}
  var keys = Object.keys(sessions).slice(0, 60)
  for (var i = 0; i < keys.length; i++) {
    var s = sessions[keys[i]]
    if (!s || typeof s !== "object" || !agentById(String(s.agent))) continue
    var att = null
    if (s.attention && typeof s.attention === "object" && VALID_LEVELS[s.attention.level]) {
      att = {
        seq: num(s.attention.seq, 0, 1e12, 0),
        level: String(s.attention.level),
        quiet: s.attention.quiet === true,
        message: clean(s.attention.message, 240),
        at: num(s.attention.at, 0, 1e15, 0)
      }
    }
    out.sessions.push({
      key: clean(keys[i], 120),
      agent: String(s.agent),
      host: HOSTS[s.host] !== undefined ? String(s.host) : "unknown",
      project: clean(s.project, 60) || "~",
      cwd: clean(s.cwd, 300),
      state: VALID_STATES[s.state] ? String(s.state) : "idle",
      timeline: Array.isArray(s.timeline) ? s.timeline.slice(-8).filter(function(x) { return x && x.at && x.label }).map(function(x) {
        return [clean(x.label,60),num(x.at,0,1e15,0)]
      }).reverse() : [],
      started: num(s.started, 0, 1e15, 0),
      tokens: typeof s.tokens === "number" ? num(s.tokens, 0, 1e12, 0) : -1,
      costUsd: typeof s.costUsd === "number" ? num(s.costUsd, 0, 1e7, 0) : -1,
      since: num(s.since, 0, 1e15, 0),
      updated: num(s.updated, 0, 1e15, 0),
      pid: num(s.pid, 0, 1e9, 0),
      hostPid: num(s.hostPid, 0, 1e9, 0),
      tmuxPane: /^%\d{1,6}$/.test(String(s.tmuxPane || "")) ? String(s.tmuxPane) : "",
      // The T3 Code thread it runs in, for opening that exact thread.
      t3Thread: /^[A-Za-z0-9:%._-]{8,300}$/.test(String(s.t3Thread || "")) ? String(s.t3Thread) : "",
      t3Env: /^[A-Za-z0-9-]{8,64}$/.test(String(s.t3Env || "")) ? String(s.t3Env) : "",
      message: clean(s.message, 240),
      attention: att,
      request: s.state === "waiting" ? parseRequest(s.request) : null
    })
  }
  var events = Array.isArray(data.events) ? data.events.slice(-30) : []
  for (var j = 0; j < events.length; j++) {
    var e = events[j]
    if (!e || !VALID_LEVELS[e.level] || !agentById(String(e.agent))) continue
    out.events.push({
      seq: num(e.seq, 0, 1e12, 0),
      key: clean(e.key, 120),
      agent: String(e.agent),
      host: HOSTS[e.host] !== undefined ? String(e.host) : "unknown",
      level: String(e.level),
      quiet: e.quiet === true,
      message: clean(e.message, 240),
      project: clean(e.project, 60),
      at: num(e.at, 0, 1e15, 0)
    })
  }
  return out
}

// ---------------------------------------------------------------- processes

// `ps -eo pid=,ppid=,comm=,args=` -> which agents run, where, and whether
// T3 Code is busy (it holds a sleep inhibitor while its agents work).
function parseProcs(text) {
  var procs = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length && i < 6000; i++) {
    var m = /^\s*(\d+)\s+(\d+)\s+(\S+)\s?(.*)$/.exec(lines[i])
    if (!m) continue
    procs[m[1]] = { pid: Number(m[1]), ppid: Number(m[2]), comm: m[3], args: m[4] || "" }
  }
  function hostOf(p) {
    var seen = 0
    while (p && seen++ < 40) {
      var c = p.comm.toLowerCase()
      if (c.indexOf("t3code") === 0 || c.indexOf("t3-code") === 0) return "t3"
      p = procs[p.ppid]
    }
    return "terminal"
  }
  var out = { agents: {}, t3App: false, t3Busy: false, antigravityIde: false, pids: {} }
  for (var a = 0; a < AGENTS.length; a++) out.agents[AGENTS[a].id] = { running: 0, t3: 0, pids: [] }
  for (var pid in procs) {
    var p = procs[pid]
    out.pids[pid] = true
    var comm = p.comm
    if (comm === "t3code" && p.args.indexOf("--type=") === -1 && p.args.indexOf("--require") === -1
        && p.args.indexOf("--input-type") === -1) {
      out.t3App = true
      out.agents.t3code.pids.push(p.pid)
    }
    if (comm === "systemd-inhibit" && /--who=T3 Code/.test(p.args)) out.t3Busy = true
    if (comm === "antigravity" && p.args.indexOf("--type=") === -1) {
      out.antigravityIde = true
      out.agents.antigravity.pids.push(p.pid)
    }
    for (var k = 0; k < AGENTS.length; k++) {
      var ag = AGENTS[k]
      if (ag.comms.indexOf(comm) === -1) continue
      // Headless runs and helpers are not sessions.
      if (/(^|\s)(-p|--print)(\s|$)/.test(p.args) && (ag.id === "claude" || ag.id === "antigravity")) continue
      if (ag.id === "claude" && /--chrome-native-host/.test(p.args)) continue
      if (ag.id === "codex" && /^\S*codex\s+(exec|e|mcp|login)\b/.test(p.args)) continue
      if (ag.id === "opencode" && /^\S*opencode\s+(run|serve|mcp)\b/.test(p.args)) continue
      // A child with the same name (codex's own workers) is the same session.
      var parent = procs[p.ppid]
      if (parent && parent.comm === comm) continue
      out.agents[ag.id].running++
      if (hostOf(p) === "t3") out.agents[ag.id].t3++
      else out.agents[ag.id].pids.push(p.pid)
    }
  }
  if (out.t3App) out.agents.t3code.running = 1
  if (out.antigravityIde) out.agents.antigravity.running = Math.max(1, out.agents.antigravity.running)
  return out
}

// ---------------------------------------------------------------- usage cache

// Lines "agent<TAB>json" from the newest ~/.cache/omarchy/agent-usage/<agent>-limits-*.json
function parseUsage(text) {
  var out = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var tab = lines[i].indexOf("\t")
    if (tab < 1) continue
    var id = lines[i].slice(0, tab)
    if (id === "agy") id = "antigravity"
    if (!agentById(id)) continue
    var data = parseJson(lines[i].slice(tab + 1))
    if (!data || !Array.isArray(data.limits)) continue
    var limits = []
    for (var j = 0; j < data.limits.length && limits.length < 2; j++) {
      var l = data.limits[j]
      if (!l) continue
      var label = clean(l.title || l.label, 30)
      var short = /5-hour|session/i.test(label) ? "5h" : /week|7-day/i.test(label) ? "Week" : /(\d+)h window/i.test(label) ? label.replace(/.*?(\d+)h window.*/i, "$1h") : label.slice(0, 5)
      limits.push({ label: label, short: short, percent: num(l.percent, 0, 1, 0), resetsAt: clean(l.resetsAt, 40) })
    }
    out[id] = { limits: limits, tier: clean(data.tierLabel, 20), fetchedAt: num(data.fetchedAtMs, 0, 1e15, 0) }
  }
  return out
}

// ---------------------------------------------------------------- agents view

function sessionRank(s) {
  if (s.attention && s.state === "waiting") return 5
  if (s.state === "working") return 4
  if (isError(s)) return 3
  if (s.attention && s.attention.level === "done") return 2
  return 1
}

// A session whose last turn ended in an error: shown as such, not as "Idle",
// until it works again or for ERROR_MS, so an old failure never sits there all day.
var ERROR_MS = 10 * 60000
function isError(s, nowMs) {
  if (!s || s.state !== "idle" || !s.attention || s.attention.level !== "error") return false
  return !nowMs || nowMs - (s.attention.at || 0) < ERROR_MS
}

// The same failure across several sessions (one provider limit hits them all)
// is one line: the newest stays, with how many it stands for.
function collapseErrors(sessions, nowMs) {
  var out = []
  var seen = {}
  var sorted = sessions.slice().sort(function(a, b) { return ((b.attention && b.attention.at) || 0) - ((a.attention && a.attention.at) || 0) })
  for (var i = 0; i < sorted.length; i++) {
    var s = sorted[i]
    if (!isError(s, nowMs)) { out.push(s); continue }
    var k = s.agent + "|" + ((s.attention && s.attention.message) || "")
    if (seen[k]) { seen[k].repeats += 1; continue }
    var copy = Object.assign({}, s, { repeats: 1 })
    seen[k] = copy
    out.push(copy)
  }
  return out
}

// One row per agent (installed or running), most urgent first.
function buildAgents(installed, procs, sessions, usage, hidden, nowMs) {
  installed = installed || {}
  procs = procs || { agents: {}, pids: {} }
  hidden = hidden || {}
  var rows = []
  for (var i = 0; i < AGENTS.length; i++) {
    var a = AGENTS[i]
    if (hidden[a.id] === false) continue
    var inst = installed[a.id] || {}
    var pr = (procs.agents && procs.agents[a.id]) || { running: 0, t3: 0 }
    var own = []
    for (var j = 0; j < sessions.length; j++) {
      var s = sessions[j]
      var mine = a.id === "t3code" ? s.host === "t3" : (s.agent === a.id && s.host !== "t3")
      if (!mine) continue
      // A session whose agent process has gone is over.
      if (!s.remote && s.pid && procs.pids && Object.keys(procs.pids).length && !procs.pids[String(s.pid)]) continue
      own.push(s)
    }
    own.sort(function (x, y) { return sessionRank(y) - sessionRank(x) || y.updated - x.updated })
    var running = a.id === "t3code" ? pr.running : Math.max(0, pr.running - pr.t3)
    var state = "off"
    var attention = null
    for (var k = 0; k < own.length; k++) {
      if (own[k].state === "waiting" && own[k].attention) { state = "attention"; attention = own[k].attention; break }
    }
    if (state === "off") {
      for (var w = 0; w < own.length; w++) if (own[w].state === "working") { state = "working"; break }
    }
    if (state === "off" && (running > 0 || own.length > 0)) state = "idle"
    // The newest error among its sessions, shown on the row while idle.
    var error = null
    if (state === "idle") for (var e = 0; e < own.length; e++) if (isError(own[e], nowMs)) { error = own[e].attention; break }
    if (!inst.installed && running === 0 && own.length === 0) continue
    var workingSince = 0
    for (var q = 0; q < own.length; q++) if (own[q].state === "working" && (!workingSince || own[q].since < workingSince)) workingSince = own[q].since
    // T3 Code holds a sleep inhibitor for exactly as long as one of its agents
    // runs. That is a real "working" signal even when the T3-hosted OpenCode
    // server has no bridge loaded to send us events, so the icon is never
    // missing while the app says it is working.
    if (a.id === "t3code" && state !== "attention" && procs.t3Busy && (running > 0 || own.length > 0)) {
      state = "working"
      if (!workingSince) workingSince = procs.t3BusySince || 0
    }
    rows.push({
      id: a.id, name: a.name, short: a.short, color: a.color, icon: a.icon,
      installed: !!inst.installed, connected: !!inst.connected,
      running: running, state: state, attention: attention, error: error,
      pid: pr.pids && pr.pids.length ? pr.pids[0] : (own.length ? own[0].pid : 0),
      sessions: own, workingSince: workingSince,
      usage: (usage && usage[a.id === "t3code" ? "none" : a.id]) || null
    })
  }
  var order = { attention: 4, working: 3, idle: 2, off: 1 }
  rows.sort(function (x, y) { return order[y.state] - order[x.state] })
  return rows
}

// T3 Code holds a sleep inhibitor for exactly as long as one of its agents
// runs. A session still marked "working" after that inhibitor is gone has
// ended (T3's own agent erroring does not always reach a hook), so show it
// as idle instead of spinning until something else wakes it.
function settleSessions(sessions, procs, nowMs) {
  if (!procs) return sessions
  var out = sessions
  for (var i = 0; i < sessions.length; i++) {
    var s = sessions[i]
    if (s.remote || s.synthetic) continue
    if (s.state === "waiting" && !s.request && s.host !== "t3" && s.pid && procs.pids &&
        Object.keys(procs.pids).length && !procs.pids[String(s.pid)] && nowMs - s.updated > 10000) {
      if (out === sessions) out = sessions.slice()
      out[i] = Object.assign({},s,{state:"idle",attention:null})
    }
    if (s.state !== "working") continue
    var settle = false
    if (s.host === "t3") {
      // T3 closed (its runs are over), or T3 open with nothing running: a
      // "working" T3 session not heard from in 4 s has ended.
      settle = (!procs.t3App || !procs.t3Busy) && nowMs - s.updated >= 4000
    } else if (!s.pid) {
      // No process to watch: after 10 silent minutes it isn't working.
      settle = nowMs - s.updated > 10 * 60000
    }
    if (!settle) continue
    if (out === sessions) out = sessions.slice()
    out[i] = Object.assign({}, s, { state: "idle" })
  }
  return out
}

// ---------------------------------------------------------------- T3 Code runs
// T3's own record of each thread's latest run (bin/island-t3). Exact where the
// sleep inhibitor is a minute late and can't tell a failure from a finish.

var T3_PROVIDER = { claudeAgent: "claude", claude: "claude", codex: "codex", opencode: "opencode", antigravity: "antigravity" }
var T3_STATUS = { running: 1, completed: 1, failed: 1, interrupted: 1, cancelled: 1 }
var T3_ID = /^[A-Za-z0-9-]{8,64}$/

function parseT3(text) {
  var d = parseJson(String(text || "").trim().split("\n").pop())
  if (!d || d.ok !== true || !Array.isArray(d.runs)) return null
  var env = T3_ID.test(String(d.env || "")) ? String(d.env) : ""
  var runs = []
  for (var i = 0; i < d.runs.length && runs.length < 60; i++) {
    var r = d.runs[i]
    if (!r || typeof r !== "object" || !r.thread) continue
    var thread = clean(r.thread, 300)
    var parent = T3_ID.test(String(r.parent || "")) ? String(r.parent) : ""
    runs.push({
      thread: thread, child: r.child === true,
      // The thread a click opens: its own, or a sub-thread's parent.
      link: T3_ID.test(thread) ? thread : parent,
      title: clean(r.title, 120), project: clean(r.project, 80),
      agent: T3_PROVIDER[String(r.provider)] || "t3code",
      status: T3_STATUS[r.status] ? String(r.status) : "completed",
      requestedAt: num(r.requestedAt, 0, 1e15, 0), completedAt: num(r.completedAt, 0, 1e15, 0),
      requestId: clean(r.requestId, 160),
      questions: parseQuestions(r.questions),
      requestLevel: r.requestLevel === "permission" ? "permission" : "input",
      waiting: r.waiting === true
    })
  }
  return { env: env, runs: runs }
}

// Lay T3's run status over the sessions: a T3 thread's session works exactly
// while its run runs, and an ended run never shows as working. Runs no hook
// reported (any agent inside T3, delegated sub-threads, a failed run) still
// appear, so the island never misses T3 work or a T3 failure.
function applyT3(sessions, t3, nowMs) {
  if (!t3) return sessions
  var byThread = {}
  for (var i = 0; i < t3.runs.length; i++) byThread[t3.runs[i].thread] = t3.runs[i]
  var out = []
  var seen = {}
  for (var j = 0; j < sessions.length; j++) {
    var s = sessions[j]
    var r = !s.remote && s.host === "t3" && s.t3Thread ? byThread[s.t3Thread] : null
    if (!r) { out.push(s); continue }
    seen[r.thread] = true
    // Named by its thread, and opened by its thread (a sub-thread's parent).
    s = Object.assign({}, s, { title: r.title || s.title || "", t3Thread: r.link })
    if (r.status === "running") {
      if (s.state === "waiting" && (s.request || s.agent !== "codex")) { out.push(s); continue }
      out.push(Object.assign({}, s, {
        state: r.waiting ? "waiting" : "working",
        since: s.state === "working" && s.since ? s.since : r.requestedAt,
        attention: r.waiting ? { seq: 0, level: r.requestLevel || "input", quiet: true, message: "", at: nowMs }
          : s.state === "waiting" ? null : s.attention
      }))
    } else if (s.state === "working" || (s.state === "waiting" && !s.request)) {
      var failed = r.status === "failed"
      out.push(Object.assign({}, s, {
        state: "idle",
        attention: failed ? (s.attention && s.attention.level === "error" ? s.attention
          : { seq: 0, level: "error", quiet: true, message: "", at: r.completedAt || nowMs }) : null
      }))
    } else {
      out.push(s)
    }
  }
  for (var k = 0; k < t3.runs.length; k++) {
    var run = t3.runs[k]
    if (seen[run.thread]) continue
    var live = run.status === "running"
    if (!live && run.status !== "failed") continue
    if (!live && run.child) continue
    out.push({
      key: "t3:" + run.thread, agent: run.agent, sid: run.thread,
      host: "t3", project: run.project || "~", title: run.title, cwd: "",
      pid: 0, hostPid: 0, tmuxPane: "", synthetic: true, child: run.child,
      state: live ? (run.waiting ? "waiting" : "working") : "idle",
      since: run.requestedAt, updated: live ? nowMs : run.completedAt,
      attention: live ? (run.waiting ? { seq: 0, level: run.requestLevel || "input", quiet: true, message: "", at: nowMs } : null)
        : { seq: 0, level: "error", quiet: true, message: "", at: run.completedAt },
      request: null, message: "",
      t3Thread: run.link, t3Env: t3.env
    })
  }
  return out
}

// Did any T3 run just end? Returns the events to announce: a failure always,
// a finish only for a run no hook reports (hooks announce their own).
function t3Transitions(prev, next, sessions) {
  var out = []
  if (!prev || !next) return out
  var before = {}
  for (var i = 0; i < prev.runs.length; i++) before[prev.runs[i].thread] = prev.runs[i].status
  var hooked = {}
  for (var j = 0; j < sessions.length; j++) {
    var s = sessions[j]
    if (!s.synthetic && s.host === "t3" && s.t3Thread) hooked[s.t3Thread] = s
  }
  for (var k = 0; k < next.runs.length; k++) {
    var r = next.runs[k]
    if (before[r.thread] !== "running" || r.status === "running" || r.child) continue
    var h = hooked[r.thread]
    if (r.status === "failed") {
      if (h && h.attention && h.attention.level === "error" && Math.abs((h.attention.at || 0) - r.completedAt) < 120000) continue
      out.push({ level: "error", run: r, session: h || null })
    } else if (r.status === "completed" && !h) {
      out.push({ level: "done", run: r, session: null })
    }
  }
  return out
}

// Strong, not-yet-seen events (newest first) -> what should ring.
function freshEvents(events, lastSeq) {
  var out = []
  for (var i = events.length - 1; i >= 0; i--) if (events[i].seq > lastSeq) out.push(events[i])
  out.sort(function (a, b) { return (LEVEL_RANK[b.level] || 0) - (LEVEL_RANK[a.level] || 0) || b.seq - a.seq })
  return out
}

function isStrong(level) {
  return level === "permission" || level === "input" || level === "error"
}

// ---------------------------------------------------------------- VPS

function parseVps(text) {
  var d = parseJson(String(text || "").trim().split("\n").pop())
  if (!d) return { ok: false, error: "No answer from the server" }
  if (d.ok !== true) return { ok: false, error: clean(d.error, 160) || "Unreachable" }
  var memTotal = num(d.mem && d.mem.total, 0, 1e12, 0)
  var memAvail = num(d.mem && d.mem.available, 0, 1e12, 0)
  var swapTotal = num(d.swap && d.swap.total, 0, 1e12, 0)
  var swapFree = num(d.swap && d.swap.free, 0, 1e12, 0)
  var disks = []
  var rawDisks = Array.isArray(d.disks) ? d.disks.slice(0, 6) : []
  for (var i = 0; i < rawDisks.length; i++) {
    var size = num(rawDisks[i].size, 0, 1e15, 0)
    var used = num(rawDisks[i].used, 0, 1e15, 0)
    if (size <= 0) continue
    disks.push({ mount: clean(rawDisks[i].mount, 40), size: size, used: used, percent: Math.min(100, used / size * 100) })
  }
  var top = []
  var rawTop = Array.isArray(d.top) ? d.top.slice(0, 8) : []
  for (var t = 0; t < rawTop.length; t++) {
    if (!rawTop[t]) continue
    top.push({ pid: num(rawTop[t].pid, 0, 1e9, 0), rss: num(rawTop[t].rss, 0, 1e12, 0), age: num(rawTop[t].age, 0, 1e10, 0), name: clean(rawTop[t].name, 24), cpu: num(rawTop[t].cpu, 0, 10000, 0), mem: num(rawTop[t].mem, 0, 100, 0) })
  }
  var load = Array.isArray(d.load) ? d.load : []
  var cores = num(d.cores, 1, 4096, 1)
  var root = disks.length ? disks[0] : null
  for (var r = 0; r < disks.length; r++) if (disks[r].mount === "/") root = disks[r]
  return {
    ok: true,
    procs: clean(d.procs, 24) || "—",
    gpu: num(d.gpu, -1, 100, -1), wifi: num(d.wifi, -1, 100, -1),
    names: clean(d.names, 240), sshCount: num(d.sshCount, 0, 10000, 0),
    host: clean(d.host, 64), os: clean(d.os, 60), kernel: clean(d.kernel, 40),
    uptime: num(d.uptime, 0, 1e10, 0), cores: cores,
    cpu: num(d.cpu, 0, 100, 0),
    load: [num(load[0], 0, 1e5, 0), num(load[1], 0, 1e5, 0), num(load[2], 0, 1e5, 0)],
    memTotal: memTotal, memUsed: Math.max(0, memTotal - memAvail),
    memPercent: memTotal > 0 ? Math.min(100, (memTotal - memAvail) / memTotal * 100) : 0,
    swapTotal: swapTotal, swapUsed: Math.max(0, swapTotal - swapFree),
    swapPercent: swapTotal > 0 ? Math.min(100, (swapTotal - swapFree) / swapTotal * 100) : 0,
    disks: disks, disk: root,
    diskPercent: root ? root.percent : 0,
    rx: num(d.net && d.net.rx, 0, 1e13, 0), tx: num(d.net && d.net.tx, 0, 1e13, 0),
    top: top,
    failedUnits: num(d.failedUnits, -1, 100000, -1),
    failedNames: clean(d.failedNames, 120),
    containers: num(d.containers, -1, 100000, -1),
    rebootRequired: d.rebootRequired === true,
    rtt: num(d.rtt, 0, 600000, 0),
    // The agents running on this server (its own island state file, read-only).
    sessions: parseState(JSON.stringify({ sessions: (d.agents && d.agents.sessions) || d.sessions || {} })).sessions,
    events: parseState(JSON.stringify({ events: (d.agents && d.agents.events) || [] })).events
  }
}

// 0 ok, 1 warning, 2 critical, -1 unreachable
function vpsHealth(sample, thresholds) {
  if (!sample) return -1
  if (!sample.ok) return -1
  var th = thresholds || {}
  var cpuT = num(th.cpu, 1, 1000, 90), memT = num(th.memory, 1, 100, 90), diskT = num(th.disk, 1, 100, 90)
  if (sample.cpu >= cpuT || sample.memPercent >= memT || sample.diskPercent >= diskT) return 2
  if (sample.cpu >= cpuT * 0.8 || sample.memPercent >= memT * 0.85 || sample.diskPercent >= diskT * 0.85
      || sample.failedUnits > 0) return 1
  return 0
}

function vpsProblem(sample, thresholds) {
  if (!sample || !sample.ok) return "unreachable"
  var th = thresholds || {}
  if (sample.diskPercent >= num(th.disk, 1, 100, 90)) return "disk"
  if (sample.memPercent >= num(th.memory, 1, 100, 90)) return "memory"
  if (sample.cpu >= num(th.cpu, 1, 1000, 90)) return "cpu"
  return ""
}

// Your servers from the config, plus this laptop ("local", no SSH) unless
// you turned it off or listed it yourself.
// This laptop is always the first server listed.
function withLaptop(servers, on, name) {
  if (!on) return servers
  for (var i = 0; i < servers.length; i++) if (servers[i].host === "local") return servers
  return [{ name: name, host: "local", port: 22, identity: "" }].concat(servers)
}

function validServers(list) {
  var out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length && out.length < 8; i++) {
    var s = list[i]
    if (!s || typeof s !== "object") continue
    var host = String(s.host || "")
    if (!/^([A-Za-z0-9._-]{1,64}@)?[A-Za-z0-9._:-]{1,253}$/.test(host) || host.charAt(0) === "-") continue
    var port = Math.round(num(s.port, 1, 65535, 22))
    var identity = typeof s.identity === "string" && s.identity.length < 400 ? s.identity : ""
    out.push({ name: clean(s.name, 40) || host.split("@").pop(), host: host, port: port, identity: identity })
  }
  return out
}

function pushHistory(history, value, max) {
  var next = (history || []).slice(-(max || 60) + 1)
  next.push(value)
  return next
}

// ---------------------------------------------------------------- today

var PRAYERS = ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"]

function parseToday(text) {
  var d = parseJson(String(text || "").trim().split("\n").pop())
  var out = { prayer: null, weather: null, weatherCity: "", zones: {} }
  if (!d) return out
  var p = d.prayer
  if (p && typeof p === "object" && p.timings && typeof p.timings === "object") {
    var t = {}
    var ok = true
    for (var i = 0; i < PRAYERS.length; i++) {
      var v = String(p.timings[PRAYERS[i]] || "")
      if (/^\d{2}:\d{2}$/.test(v)) t[PRAYERS[i]] = v; else ok = false
    }
    out.prayer = { ok: ok, timings: t, city: clean(p.city, 40), country: clean(p.country, 40), hijri: clean(p.hijri, 60) }
  }
  var w = d.weather
  if (w && w.ok === true) {
    out.weather = {
      temp: num(w.temp, -90, 70, 0), feels: num(w.feels, -90, 70, 0), code: num(w.code, 0, 99, 0),
      day: w.day !== false, humidity: num(w.humidity, 0, 100, 0), wind: num(w.wind, 0, 500, 0),
      max: num(w.max, -90, 70, 0), min: num(w.min, -90, 70, 0), rain: num(w.rain, 0, 100, 0)
    }
  }
  out.weatherCity = clean(d.weatherCity, 40)
  if (d.zones && typeof d.zones === "object")
    for (var z in d.zones) if (/^[A-Za-z_]+(\/[A-Za-z0-9_+-]+){0,2}$/.test(z)) out.zones[z] = num(d.zones[z], -1000, 1000, 0)
  return out
}

// Today's prayers as times (ms) for `now`, with the one coming next. After
// Isha the next is tomorrow's Fajr (today's time + a day: close enough).
function prayerSchedule(timings, nowMs) {
  var now = new Date(nowMs)
  var list = []
  for (var i = 0; i < PRAYERS.length; i++) {
    var v = timings && timings[PRAYERS[i]]
    if (!v) continue
    var parts = v.split(":")
    var at = new Date(now.getFullYear(), now.getMonth(), now.getDate(), Number(parts[0]), Number(parts[1]), 0, 0).getTime()
    list.push({ name: PRAYERS[i], time: v, at: at, sunrise: PRAYERS[i] === "Sunrise" })
  }
  var next = null, current = null
  for (var j = 0; j < list.length; j++) {
    if (list[j].sunrise) continue
    if (list[j].at > nowMs) { next = list[j]; break }
    current = list[j]
  }
  if (!next && list.length) {
    var f = list[0]
    next = { name: f.name, time: f.time, at: f.at + 86400000, sunrise: false, tomorrow: true }
  }
  return { list: list, next: next, current: current }
}

var WMO = {
  0: ["Clear", "\u{F0599}", "\u{F0594}"], 1: ["Mostly clear", "\u{F0599}", "\u{F0594}"], 2: ["Partly cloudy", "\u{F0595}", "\u{F0F31}"],
  3: ["Cloudy", "\u{F0590}", "\u{F0590}"], 45: ["Fog", "\u{F0591}", "\u{F0591}"], 48: ["Fog", "\u{F0591}", "\u{F0591}"],
  51: ["Drizzle", "\u{F0597}", "\u{F0597}"], 53: ["Drizzle", "\u{F0597}", "\u{F0597}"], 55: ["Drizzle", "\u{F0597}", "\u{F0597}"],
  61: ["Rain", "\u{F0597}", "\u{F0597}"], 63: ["Rain", "\u{F0596}", "\u{F0596}"], 65: ["Heavy rain", "\u{F0596}", "\u{F0596}"],
  71: ["Snow", "\u{F0598}", "\u{F0598}"], 73: ["Snow", "\u{F0598}", "\u{F0598}"], 75: ["Heavy snow", "\u{F0F36}", "\u{F0F36}"],
  80: ["Showers", "\u{F0597}", "\u{F0597}"], 81: ["Showers", "\u{F0596}", "\u{F0596}"], 82: ["Heavy showers", "\u{F0596}", "\u{F0596}"],
  95: ["Thunderstorm", "\u{F0593}", "\u{F0593}"], 96: ["Thunderstorm", "\u{F067E}", "\u{F067E}"], 99: ["Thunderstorm", "\u{F067E}", "\u{F067E}"]
}

function weatherInfo(code, day) {
  var w = WMO[code] || WMO[Math.floor(code / 10) * 10] || ["", "\u{F0590}", "\u{F0590}"]
  return { text: w[0], glyph: day === false ? w[2] : w[1] }
}

function parseCalendar(text) {
  var d = parseJson(String(text || "").trim().split("\n").pop())
  var out = { calendars: [], events: [] }
  if (!d || d.ok !== true) return out
  var cals = Array.isArray(d.calendars) ? d.calendars.slice(0, 12) : []
  for (var i = 0; i < cals.length; i++) {
    var c = cals[i]
    if (!c) continue
    out.calendars.push({ name: clean(c.name, 40), color: /^#[0-9a-fA-F]{6}$/.test(String(c.color)) ? c.color : "#60a5fa",
      events: num(c.events, 0, 100000, 0), error: clean(c.error, 120) })
  }
  var evs = Array.isArray(d.events) ? d.events.slice(0, 800) : []
  for (var j = 0; j < evs.length; j++) {
    var e = evs[j]
    if (!e) continue
    var start = num(e.start, 0, 1e15, 0), end = num(e.end, 0, 1e15, 0)
    if (!start) continue
    var link = String(e.link || "")
    out.events.push({
      title: clean(e.title, 120) || "(No title)", location: clean(e.location, 120),
      start: start, end: Math.max(start, end), allDay: e.allDay === true,
      calendar: clean(e.calendar, 40), color: /^#[0-9a-fA-F]{6}$/.test(String(e.color)) ? e.color : "#60a5fa",
      link: /^https:\/\/[^\s"'<>]{4,300}$/.test(link) ? link : ""
    })
  }
  return out
}

// Events on a given local day (00:00 .. 24:00), all-day first.
function eventsOn(events, dayStartMs) {
  var end = dayStartMs + 86400000
  return events.filter(function(e) { return e.start < end && e.end > dayStartMs && !(e.allDay && e.end === dayStartMs) })
}

// The next timed event that hasn't ended (or is happening now).
function nextEvent(events, nowMs) {
  for (var i = 0; i < events.length; i++) if (!events[i].allDay && events[i].end > nowMs) return events[i]
  return null
}

// ---------------------------------------------------------------- privacy

var PRIVACY = {
  camera: { glyph: "\u{F0100}", color: "#4ade80" },
  mic: { glyph: "\u{F036C}", color: "#fb923c" },
  screen: { glyph: "\u{F0379}", color: "#f87171" },
  location: { glyph: "\u{F034E}", color: "#60a5fa" }
}

function parsePrivacy(text) {
  var d = parseJson(String(text || "").trim().split("\n").pop())
  if (!d) return null
  var out = {}
  var kinds = ["mic", "camera", "screen", "location"]
  for (var i = 0; i < kinds.length; i++) {
    var list = Array.isArray(d[kinds[i]]) ? d[kinds[i]].slice(0, 6) : []
    out[kinds[i]] = []
    for (var j = 0; j < list.length; j++) {
      var app = clean(list[j] && list[j].app, 40)
      if (app) out[kinds[i]].push({ app: app, pid: num(list[j].pid, 0, 1e9, 0) })
    }
  }
  return out
}

// ---------------------------------------------------------------- formatting

function formatKb(kb) {
  var units = ["KB", "MB", "GB", "TB", "PB"]
  var v = Number(kb) || 0
  var i = 0
  while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
  return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
}

function formatRate(bytesPerSec) {
  var v = Number(bytesPerSec) || 0
  var units = ["B/s", "KB/s", "MB/s", "GB/s"]
  var i = 0
  while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
  return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
}

function formatDuration(seconds) {
  var s = Math.max(0, Math.floor(Number(seconds) || 0))
  var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
  if (d > 0) return d + "d " + h + "h"
  if (h > 0) return h + "h " + m + "m"
  if (m > 0) return m + "m"
  return s + "s"
}

function elapsed(sinceMs, nowMs) {
  if (!sinceMs) return ""
  return formatDuration((nowMs - sinceMs) / 1000)
}

function resetIn(iso, nowMs) {
  var t = Date.parse(iso)
  if (!isFinite(t)) return ""
  return formatDuration(Math.max(0, (t - nowMs) / 1000))
}

function levelColor(percent, warn, crit, ok, warnColor, critColor) {
  if (percent >= crit) return critColor
  if (percent >= warn) return warnColor
  return ok
}

// Keep the last audible player selected across pauses, even with several tabs.
function selectPlayer(players, last, paused) {
  var active = null, fallback = null
  for (var i = 0; i < players.length; i++) {
    var p = players[i]
    if (p.isPlaying) {
      if (p.dbusName === last) return p
      if (!active) active = p
    } else if (p.playbackState === paused && (p.trackTitle || p.trackArtUrl || p.trackArtist || p.dbusName === last)) {
      if (!fallback || p.dbusName === last) fallback = p
    }
  }
  return active || fallback
}

function ordered(ids, preference) {
  if (!Array.isArray(preference)) return ids.slice()
  var first = preference.filter(function(id, i) { return ids.indexOf(id) >= 0 && preference.indexOf(id) === i })
  return first.concat(ids.filter(function(id) { return first.indexOf(id) < 0 }))
}

function enqueue(queue, d, limit) {
  var items = queue.filter(function(item) { return !d.group || item.group !== d.group })
  items.push(d)
  return items.sort(function(a, b) { return b.priority - a.priority || a.at - b.at }).slice(0, limit)
}

// LRC supports multiple timestamps per line and a global millisecond offset.
function lyrics(text) {
  var lines = String(text || "").slice(0, 262144).split(/\r?\n/)
  var result = [], offset = 0
  for (var line of lines) {
    var adjust = /^\[offset:([+-]?\d+)\]/i.exec(line)
    if (adjust) offset = Number(adjust[1]) / 1000
    var stamp = /\[(\d+):(\d{2}(?:\.\d+)?)\]/g, match
    var words = clean(line.replace(stamp,""),180)
    while ((match = stamp.exec(line)) && result.length < 3000)
      result.push({ time: Number(match[1]) * 60 + Number(match[2]), text: words })
  }
  for (var row of result) row.time -= offset
  return result.sort(function(a,b) { return a.time - b.time })
}

function lyricAt(lines, seconds) {
  var lo = 0, hi = lines.length
  while (lo < hi) {
    var mid = (lo + hi) >> 1
    if (lines[mid].time <= seconds) lo = mid + 1
    else hi = mid
  }
  return lo ? lines[lo-1].text : ""
}

// Accept local shortcuts only. Preserve literal percent signs in plain paths.
function localFiles(data) {
  var paths = String(data).split(/[\r\n]+/)
  var result = []
  for (var i = 0; i < paths.length && result.length < 24; i++) {
    var path = paths[i]
    try {
      if (/^file:/i.test(path)) {
        var match = /^file:(?:\/\/(?:localhost)?)?(\/[^?#]*)$/i.exec(path)
        if (!match) continue
        path = decodeURIComponent(match[1])
      }
      if (!/^\/[^/]/.test(path) || /[\x00-\x1f]/.test(path)) continue
      var url = "file://" + path.split("/").map(encodeURIComponent).join("/")
      if (result.indexOf(url) === -1) result.push(url)
    } catch (_) { continue }
  }
  return result
}
