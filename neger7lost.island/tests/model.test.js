// node tests/model.test.js  - pure-logic tests for IslandModel.js
const fs = require("fs")
const path = require("path")
const assert = require("assert")

const src = fs.readFileSync(path.join(__dirname, "..", "IslandModel.js"), "utf8").replace(/^\.pragma library\s*/, "")
const M = new Function(src + "\nreturn { localFiles, lyrics, lyricAt, selectPlayer, ordered, enqueue, AGENTS, parsePrivacy, withLaptop, clean, cleanBlock, parseRequest, parseToday, prayerSchedule, weatherInfo, parseCalendar, eventsOn, nextEvent, parseState, parseProcs, parseUsage, buildAgents, settleSessions, applyT3, parseT3, t3Transitions, isError, collapseErrors, sessionTitle, freshEvents, isStrong, parseVps, vpsHealth, vpsProblem, validServers, pushHistory, formatKb, formatRate, formatDuration }")()

let n = 0
function test(name, fn) { fn(); n++; console.log("ok -", name) }

test("shelf keeps local shortcuts across URI, GNOME and plain path drops", () => {
  assert.deepStrictEqual(M.localFiles("copy\n#ignore\r\nfile:///tmp/a%20b\r\nfile://localhost/tmp/a%20b\nfile:/tmp/foo\r12:4\r\n/tmp/100% #.txt"), [
    "file:///tmp/a%20b", "file:///tmp/foo", "file:///tmp/100%25%20%23.txt"
  ])
  assert.deepStrictEqual(M.localFiles("file://remote/tmp/file\nhttps://example.org\nfile:///tmp/%00\nfile:///tmp/%ff\nrelative"), [])
  assert.strictEqual(M.localFiles(Array.from({length:30}, (_,i) => "/tmp/" + i).join("\n")).length, 24)
})

test("clean strips control chars and bounds length", () => {
  assert.strictEqual(M.clean("a\u0000b\nc", 50), "a b c")
  assert.strictEqual(M.clean("x".repeat(300), 10).length, 10)
  assert.strictEqual(M.clean(null), "")
})

test("markup-shaped input survives only as text", () => {
  const st = M.parseState(JSON.stringify({ seq: 2, sessions: { "claude:s": { agent: "claude", state: "waiting", project: "<img src=https://x.invalid/t>", message: "<b>hi</b>", attention: { seq: 2, level: "permission", message: "<a href=x>y</a>" } } }, events: [] }))
  assert.strictEqual(st.sessions[0].project, "<img src=https://x.invalid/t>")
  assert.strictEqual(st.sessions[0].attention.level, "permission")
})

test("parseState rejects junk and unknown agents/levels", () => {
  assert.deepStrictEqual(M.parseState("nope").sessions, [])
  const st = M.parseState(JSON.stringify({ seq: 1, sessions: { a: { agent: "evil" }, b: { agent: "codex", state: "bogus", host: "mars", tmuxPane: "; rm -rf" } }, events: [{ seq: 1, agent: "codex", level: "pwn" }] }))
  assert.strictEqual(st.sessions.length, 1)
  assert.strictEqual(st.sessions[0].state, "idle")
  assert.strictEqual(st.sessions[0].host, "unknown")
  assert.strictEqual(st.sessions[0].tmuxPane, "")
  assert.strictEqual(st.events.length, 0)
})

const PS = [
  "1 0 systemd /sbin/init",
  "100 1 t3code /tmp/.mount_x/t3code",
  "101 100 t3code /tmp/.mount_x/t3code --type=renderer",
  "102 100 claude /usr/lib/claude-code/claude --output-format stream-json",
  "103 1 systemd-inhibit systemd-inhibit --what=sleep --who=T3 Code --why=Agents are working",
  "200 1 foot /usr/bin/foot",
  "201 200 claude /usr/lib/claude-code/claude",
  "202 200 claude claude -p hello",
  "300 200 agy agy -p /usage",
  "301 200 codex codex",
  "302 301 codex codex worker",
  "303 200 codex codex exec do-it",
].join("\n")

test("parseProcs counts sessions, skips headless, finds T3", () => {
  const p = M.parseProcs(PS)
  assert.strictEqual(p.t3App, true)
  assert.strictEqual(p.t3Busy, true)
  assert.strictEqual(p.agents.claude.running, 2)
  assert.strictEqual(p.agents.claude.t3, 1)
  assert.deepStrictEqual(p.agents.claude.pids, [201])
  assert.strictEqual(p.agents.antigravity.running, 0)
  assert.strictEqual(p.agents.codex.running, 1)
  assert.deepStrictEqual(p.agents.codex.pids, [301])
})

test("buildAgents: attention first, T3 sessions grouped under T3", () => {
  const procs = M.parseProcs(PS)
  const sessions = [
    { key: "claude:a", agent: "claude", host: "t3", state: "working", since: 1, updated: 5, pid: 102, attention: null },
    { key: "claude:b", agent: "claude", host: "terminal", state: "waiting", since: 1, updated: 6, pid: 201, attention: { level: "permission" } },
    { key: "claude:dead", agent: "claude", host: "terminal", state: "working", since: 1, updated: 7, pid: 99999, attention: null },
  ]
  const rows = M.buildAgents({ claude: { installed: true }, codex: { installed: true }, t3code: { installed: true } }, procs, sessions, {}, {}, 10)
  assert.strictEqual(rows[0].id, "claude")
  assert.strictEqual(rows[0].state, "attention")
  assert.strictEqual(rows[0].sessions.length, 1)
  const t3 = rows.find(r => r.id === "t3code")
  assert.strictEqual(t3.state, "working")
  assert.strictEqual(t3.sessions[0].key, "claude:a")
  assert.ok(!rows.find(r => r.id === "opencode"))
})

test("buildAgents: T3 working comes from its inhibitor even without a hook event", () => {
  const procs = M.parseProcs(PS)
  procs.t3BusySince = 1234
  const rows = M.buildAgents({ t3code: { installed: true } }, procs, [], {}, {}, 5000)
  const t3 = rows.find(r => r.id === "t3code")
  assert.strictEqual(t3.state, "working")
  assert.strictEqual(t3.workingSince, 1234)
  // No inhibitor: nothing is working.
  const idle = M.buildAgents({ t3code: { installed: true } }, { ...procs, t3Busy: false }, [], {}, {}, 5000)
  assert.strictEqual(idle.find(r => r.id === "t3code").state, "idle")
})

test("settleSessions: a stale T3 working session ends when T3 drops its inhibitor", () => {
  const sessions = [
    { key: "claude:a", host: "t3", state: "working", updated: 1000 },
    { key: "claude:b", host: "terminal", state: "working", updated: 1000 },
    { key: "claude:c", host: "t3", state: "waiting", updated: 1000 },
  ]
  const out = M.settleSessions(sessions, { t3App: true, t3Busy: false }, 10000)
  assert.strictEqual(out[0].state, "idle")
  assert.strictEqual(out[1].state, "working")
  assert.strictEqual(out[2].state, "waiting")
  assert.strictEqual(sessions[0].state, "working") // the hook's own state is untouched
  assert.strictEqual(M.settleSessions(sessions, { t3App: true, t3Busy: true }, 10000)[0].state, "working")
  // A turn that just started may not have its inhibitor yet: leave it be.
  assert.strictEqual(M.settleSessions(sessions, { t3App: true, t3Busy: false }, 2500)[0].state, "working")
})

test("hidden agents are left out", () => {
  const rows = M.buildAgents({ claude: { installed: true } }, { agents: {}, pids: {} }, [], {}, { claude: false }, 0)
  assert.strictEqual(rows.length, 0)
})

test("freshEvents orders by urgency and skips seen", () => {
  const ev = [{ seq: 1, level: "done" }, { seq: 2, level: "done" }, { seq: 3, level: "permission" }]
  const f = M.freshEvents(ev, 1)
  assert.deepStrictEqual(f.map(e => e.seq), [3, 2])
  assert.ok(M.isStrong("permission") && !M.isStrong("done"))
})

test("parseUsage maps agy and short labels", () => {
  const u = M.parseUsage('claude\t{"limits":[{"label":"Session (5-hour)","percent":0.4},{"label":"Weekly (7-day)","percent":0.1}]}\nagy\t{"limits":[{"title":"Weekly","percent":0.13}]}\nevil\t{}\n')
  assert.strictEqual(u.claude.limits[0].short, "5h")
  assert.strictEqual(u.claude.limits[1].short, "Week")
  assert.strictEqual(u.antigravity.limits[0].percent, 0.13)
  assert.ok(!u.evil)
})

const SAMPLE = { ok: true, host: "vps", os: "Ubuntu 24.04", uptime: 90000, cores: 2, cpu: 12.5, load: [0.1, 0.2, 0.3],
  mem: { total: 4000000, available: 1000000 }, swap: { total: 0, free: 0 },
  disks: [{ mount: "/boot", size: 100, used: 10 }, { mount: "/", size: 1000, used: 950 }],
  net: { rx: 2048, tx: 100 }, top: [{ name: "node", cpu: 5, mem: 3 }], failedUnits: 0, containers: 3, rebootRequired: false, rtt: 42 }

test("parseVps computes percents and picks /", () => {
  const s = M.parseVps(JSON.stringify(SAMPLE))
  assert.strictEqual(s.ok, true)
  assert.strictEqual(s.memPercent, 75)
  assert.strictEqual(s.disk.mount, "/")
  assert.strictEqual(s.diskPercent, 95)
  assert.strictEqual(M.vpsHealth(s, {}), 2)
  assert.strictEqual(M.vpsProblem(s, {}), "disk")
})

test("parseVps handles errors and garbage", () => {
  assert.strictEqual(M.parseVps('{"ok":false,"error":"Permission denied (publickey)"}').error, "Permission denied (publickey)")
  assert.strictEqual(M.parseVps("Welcome to Ubuntu\n<garbage>").ok, false)
  assert.strictEqual(M.vpsHealth(M.parseVps(""), {}), -1)
  const big = M.parseVps(JSON.stringify(Object.assign({}, SAMPLE, { cpu: 1e9, host: "<img src=x>" + "a".repeat(500) })))
  assert.strictEqual(big.cpu, 100)
  assert.ok(big.host.length <= 64)
})

test("validServers refuses option injection", () => {
  const v = M.validServers([{ host: "-oProxyCommand=sh" }, { host: "root@1.2.3.4", port: 99999 }, { host: "a b" }, { host: "me@vps.example.com", name: "Main" }])
  assert.deepStrictEqual(v.map(s => s.host), ["root@1.2.3.4", "me@vps.example.com"])
  assert.strictEqual(v[0].port, 65535)
})

test("formatting", () => {
  assert.strictEqual(M.formatKb(1048576), "1.0 GB")
  assert.strictEqual(M.formatRate(1536), "1.5 KB/s")
  assert.strictEqual(M.formatDuration(90061), "1d 1h")
  assert.deepStrictEqual(M.pushHistory([1, 2, 3], 4, 3), [2, 3, 4])
})

test("requests: valid ids only, multi-line detail kept and bounded", () => {
  const st = M.parseState(JSON.stringify({ seq: 1, sessions: {
    "claude:a": { agent: "claude", state: "waiting", request: { id: "claude-1-2", verb: "Edit", target: "a.ts", detail: "- old\n+ new\u0007", hookPid: 42, canAlways: true } },
    "claude:b": { agent: "claude", state: "waiting", request: { id: "../../etc/passwd", verb: "Run" } },
    "claude:c": { agent: "claude", state: "working", request: { id: "ok-1" } } } }))
  const a = st.sessions.find(s => s.key === "claude:a").request
  assert.strictEqual(a.detail, "- old\n+ new ")
  assert.strictEqual(a.canAlways, true)
  assert.strictEqual(st.sessions.find(s => s.key === "claude:b").request, null)
  assert.strictEqual(st.sessions.find(s => s.key === "claude:c").request, null)
  assert.strictEqual(M.cleanBlock("x\n".repeat(50), 3).split("\n").length, 3)
})

test("question requests keep at most 4 questions and 6 options", () => {
  const qs = Array.from({ length: 6 }, (_, i) => ({ question: "Q" + i, header: "H", multiSelect: i === 1, options: Array.from({ length: 9 }, (_, j) => ({ label: "L" + j })) }))
  const st = M.parseState(JSON.stringify({ seq: 1, sessions: { "claude:q": { agent: "claude", state: "waiting", request: { id: "q-1", kind: "question", questions: qs } } } }))
  const r = st.sessions[0].request
  assert.strictEqual(r.kind, "question")
  assert.strictEqual(r.questions.length, 4)
  assert.strictEqual(r.questions[0].options.length, 6)
  assert.strictEqual(r.questions[1].multiSelect, true)
})

test("today: prayer times validated, next prayer, tomorrow's Fajr", () => {
  const t = M.parseToday(JSON.stringify({ prayer: { timings: { Fajr: "05:39", Sunrise: "07:13", Dhuhr: "12:17", Asr: "14:53", Maghrib: "17:16", Isha: "18:35" }, city: "Fès<b>" }, weather: { ok: true, temp: 11, code: 2, day: true }, zones: { "Asia/Dubai": 240, "../etc": 5 } }))
  assert.strictEqual(t.prayer.ok, true)
  assert.strictEqual(t.prayer.city, "Fès<b>")
  assert.deepStrictEqual(Object.keys(t.zones), ["Asia/Dubai"])
  const noon = new Date(2026, 11, 8, 13, 0).getTime()
  assert.strictEqual(M.prayerSchedule(t.prayer.timings, noon).next.name, "Asr")
  assert.strictEqual(M.prayerSchedule(t.prayer.timings, noon).current.name, "Dhuhr")
  const morning = new Date(2026, 11, 8, 6, 0).getTime()
  assert.strictEqual(M.prayerSchedule(t.prayer.timings, morning).next.name, "Dhuhr")
  const late = new Date(2026, 11, 8, 22, 0).getTime()
  const n2 = M.prayerSchedule(t.prayer.timings, late).next
  assert.strictEqual(n2.name, "Fajr"); assert.ok(n2.tomorrow)
  assert.strictEqual(M.parseToday(JSON.stringify({ prayer: { timings: { Fajr: "5am" } } })).prayer.ok, false)
  assert.strictEqual(M.weatherInfo(2, true).text, "Partly cloudy")
})

test("calendar: bad links dropped, day filter, next timed event", () => {
  const day = new Date(2026, 11, 8).getTime()
  const c = M.parseCalendar(JSON.stringify({ ok: true, calendars: [{ name: "Google", color: "javascript:x" }], events: [
    { title: "All day", start: day, end: day + 86400000, allDay: true },
    { title: "Past", start: day + 3600000, end: day + 7200000, link: "javascript:alert(1)" },
    { title: "Meet", start: day + 15 * 3600000, end: day + 16 * 3600000, link: "https://meet.google.com/abc-defg-hij" },
    { title: "Tomorrow", start: day + 86400000 + 3600000, end: day + 86400000 + 7200000 } ] }))
  assert.strictEqual(c.calendars[0].color, "#60a5fa")
  assert.strictEqual(c.events[1].link, "")
  assert.strictEqual(M.eventsOn(c.events, day).length, 3)
  assert.strictEqual(M.nextEvent(c.events, day + 4 * 3600000).title, "Meet")
  assert.strictEqual(M.nextEvent(c.events, day + 4 * 3600000).link, "https://meet.google.com/abc-defg-hij")
})

test("privacy: bounded, plain names", () => {
  const p = M.parsePrivacy(JSON.stringify({ mic: [{ app: "Discord", pid: 4 }, { app: "" }], camera: "x", screen: [{ app: "<img src=x>" }] }))
  assert.deepStrictEqual(p.mic.map(e => e.app), ["Discord"])
  assert.deepStrictEqual(p.camera, [])
  assert.strictEqual(p.screen[0].app, "<img src=x>")
  assert.strictEqual(M.parsePrivacy("nope"), null)
})

test("laptop is added once, first", () => {
  const s = [{ name: "vps", host: "a@b" }]
  assert.strictEqual(M.withLaptop(s, true, "Laptop")[0].host, "local")
  assert.strictEqual(M.withLaptop(s, false, "Laptop").length, 1)
  assert.strictEqual(M.withLaptop([{ host: "local" }], true, "L").length, 1)
})

test("parseVps keeps a server's agent sessions, cleaned", () => {
  const v = M.parseVps(JSON.stringify({ ok: true, host: "vps", sessions: { "claude:x": { agent: "claude", state: "working", since: 5, updated: 9, pid: 42, project: "SportOS", cwd: "/home/ubuntu/Work/SportOS" }, "bad:y": { agent: "mars" } } }))
  assert.strictEqual(v.sessions.length, 1)
  assert.strictEqual(v.sessions[0].agent, "claude")
  assert.strictEqual(v.sessions[0].state, "working")
  assert.strictEqual(M.parseVps(JSON.stringify({ ok: true, host: "vps" })).sessions.length, 0)
})

test("a server's working session is not cleared by the laptop's T3 inhibitor", () => {
  const sessions = [{ key: "t3/x", agent: "opencode", host: "t3", state: "working", updated: 0, remote: true }]
  const out = M.settleSessions(sessions, { t3App: true, t3Busy: false }, 10000)
  assert.strictEqual(out[0].state, "working")
})

test("a server's session is listed even though its process is not on this laptop", () => {
  const sessions = [{ key: "claude/x", agent: "claude", host: "terminal", state: "working", since: 1, updated: 5, pid: 99999, remote: true, project: "SportOS" }]
  const rows = M.buildAgents({ claude: { installed: true, connected: true } }, { agents: {}, pids: { "1": true } }, sessions, {}, {}, 10)
  const claude = rows.find(r => r.id === "claude")
  assert.ok(claude, "claude row")
  assert.strictEqual(claude.state, "working")
  assert.strictEqual(claude.sessions.length, 1)
})

test("T3 runs: an ended run never shows working, a failed one shows an error", () => {
  const t3 = M.parseT3(JSON.stringify({ ok: true, env: "abb0520e-30df-47d1-8793-8b1e3bee62ac", runs: [
    { thread: "11111111-aaaa", provider: "claudeAgent", status: "failed", requestedAt: 1000, completedAt: 5000 },
    { thread: "22222222-bbbb", provider: "opencode", status: "running", requestedAt: 2000, completedAt: 0, title: "Fix it", project: "p" },
    { thread: "thread:delegated:x", provider: "codex", status: "running", requestedAt: 3000, child: true, parent: "11111111-aaaa" },
  ] }))
  const hooked = [{ key: "claude:a", agent: "claude", host: "t3", state: "working", since: 1000, updated: 1000, t3Thread: "11111111-aaaa" }]
  const out = M.applyT3(hooked, t3, 9000)
  const a = out.find(x => x.key === "claude:a")
  assert.strictEqual(a.state, "idle")
  assert.strictEqual(a.attention.level, "error")
  assert.ok(M.isError(a, 9000))
  const synth = out.find(x => x.key === "t3:22222222-bbbb")
  assert.strictEqual(synth.state, "working")
  assert.strictEqual(synth.agent, "opencode")
  assert.strictEqual(synth.t3Thread, "22222222-bbbb")
  // A delegated sub-thread opens through its parent.
  const child = out.find(x => x.key === "t3:thread:delegated:x")
  assert.strictEqual(child.t3Thread, "11111111-aaaa")
  // The T3 row counts T3 work from runs, not the minute-late inhibitor.
  const rows = M.buildAgents({ t3code: { installed: true } }, { agents: { t3code: { running: 1, t3: 0, pids: [1] } }, pids: {}, t3App: true, t3Busy: true }, out, {}, {}, 9000)
  assert.strictEqual(rows.find(r => r.id === "t3code").state, "working")
})

test("T3 transitions: failure announced once, finish only without a hook", () => {
  const prev = { env: "", runs: [{ thread: "a", status: "running", child: false }, { thread: "b", status: "running", child: false }] }
  const next = { env: "", runs: [{ thread: "a", status: "failed", completedAt: 10, child: false }, { thread: "b", status: "completed", completedAt: 10, child: false }] }
  const evs = M.t3Transitions(prev, next, [{ key: "claude:b", host: "t3", t3Thread: "b" }])
  assert.deepStrictEqual(evs.map(e => e.level), ["error"])
  const evs2 = M.t3Transitions(prev, next, [])
  assert.deepStrictEqual(evs2.map(e => e.level).sort(), ["done", "error"])
  // An error the hook already reported is not announced twice.
  const evs3 = M.t3Transitions(prev, next, [{ key: "claude:a", host: "t3", t3Thread: "a", attention: { level: "error", at: 20 } }])
  assert.deepStrictEqual(evs3.map(e => e.level), ["done"])
  assert.deepStrictEqual(M.t3Transitions(null, next, []), [])
})

test("settle: no pid and silent for 10 min, or T3 closed: not working", () => {
  const s = [{ key: "x", agent: "claude", host: "terminal", state: "working", pid: 0, updated: 0 }]
  assert.strictEqual(M.settleSessions(s, { t3App: false }, 5 * 60000)[0].state, "working")
  assert.strictEqual(M.settleSessions(s, { t3App: false }, 11 * 60000)[0].state, "idle")
  const t = [{ key: "y", agent: "opencode", host: "t3", state: "working", pid: 5, updated: 0 }]
  assert.strictEqual(M.settleSessions(t, { t3App: false, t3Busy: false }, 5000)[0].state, "idle")
})

test("one name for a session: project · Claude via T3 · server", () => {
  assert.strictEqual(M.sessionTitle({ agent: "claude", host: "t3", project: "app" }), "app  ·  Claude via T3")
  assert.strictEqual(M.sessionTitle({ agent: "codex", host: "terminal", project: "~", remote: true, server: "vps" }), "Codex  ·  vps")
})

test("the Chrome helper is not a Claude session", () => {
  const p = M.parseProcs("10 1 claude claude --chrome-native-host\n11 1 claude claude")
  assert.strictEqual(p.agents.claude.running, 1)
})

test("errors expire after 10 minutes and repeats collapse into one line", () => {
  const err = (key, at, msg) => ({ key, agent: "opencode", host: "t3", state: "idle", updated: at, attention: { level: "error", at, message: msg } })
  const list = [err("a", 1000, "Free usage limit"), err("b", 2000, "Free usage limit"), err("c", 3000, "Other")]
  const now = 3000 + 60000
  const out = M.collapseErrors(list, now)
  assert.strictEqual(out.length, 2)
  const same = out.find(s => s.attention.message === "Free usage limit")
  assert.strictEqual(same.key, "b")
  assert.strictEqual(same.repeats, 2)
  assert.strictEqual(M.isError(list[0], 1000 + 10 * 60000 + 1), false)
  assert.strictEqual(M.isError(list[0], 1000 + 9 * 60000), true)
  assert.strictEqual(M.collapseErrors(list, 2 * 3600000).length, 3)
})

test("T3 clears pre-review Codex waits and keeps actual pending approvals", () => {
  const s = { key: "codex:a", agent: "codex", host: "t3", t3Thread: "11111111-aaaa",
    state: "waiting", attention: {level: "permission"} }
  const run = {thread: s.t3Thread, provider: "codex", status: "running", requestedAt: 123}
  const apply = r => M.applyT3([s], M.parseT3(JSON.stringify({ok:true, runs:[r]})), 1000)[0]
  assert.strictEqual(apply(run).state, "working")
  assert.strictEqual(apply(run).attention, null)
  const pending = apply({...run, waiting:true, requestId:"req1", requestLevel:"permission"})
  assert.strictEqual(pending.state, "waiting")
  assert.strictEqual(pending.attention.level, "permission")
  assert.strictEqual(apply({...run, status:"completed"}).state, "idle")
})

test("LRC offsets, repeated timestamps and seeking before the opening line", () => {
  const rows = M.lyrics("[offset:200]\n[00:01.20][00:04.2]One\n[00:03.00]Two")
  assert.strictEqual(M.lyricAt(rows,0.9), "")
  assert.strictEqual(M.lyricAt(rows,1.1), "One")
  assert.strictEqual(M.lyricAt(rows,3.5), "Two")
  assert.strictEqual(M.lyricAt(rows,4.5), "One")
  assert.deepStrictEqual(M.lyrics("untimed"), [])
})

test("server detail samples include process and GPU information, missing data stays unknown", () => {
  const sample = M.parseVps(JSON.stringify({ok:true, procs:"2/12", wifi:120, gpu:52, top:[{pid:42, age:90,rss:2048,name:"app"}]}))
  assert.strictEqual(sample.wifi, 100)
  assert.strictEqual(sample.gpu,52)
  assert.strictEqual(sample.procs,"2/12")
  assert.strictEqual(sample.top[0].pid,42)
  assert.strictEqual(sample.top[0].rss,2048)
  assert.strictEqual(M.parseVps('{"ok":true}').gpu,-1)
})

test("unanswered cards settle when their terminal process is gone", () => {
  const s = {state:"waiting",host:"terminal",pid:12,updated:2,attention:{level:"permission"}}
  assert.strictEqual(M.settleSessions([s],{pids:{"13":true}},30000)[0].state,"idle")
  assert.strictEqual(M.settleSessions([s],{pids:{"12":true}},30000)[0].state,"waiting")
})

test("pause preserves the last audible tab, play wins and stop clears it", () => {
  const a = { dbusName: "a", playbackState: 2, trackTitle: "A" }
  const b = { dbusName: "b", playbackState: 2, trackTitle: "B" }
  assert.strictEqual(M.selectPlayer([a,b], "b", 2), b)
  a.isPlaying = true
  assert.strictEqual(M.selectPlayer([a,b], "b", 2), a)
  b.trackTitle = ""
  assert.strictEqual(M.selectPlayer([b], "b", 2), b)
  b.playbackState = 0
  b.trackTitle = "stale"
  assert.strictEqual(M.selectPlayer([b], "b", 2), null)
  assert.strictEqual(M.selectPlayer([], "b", 2), null)
})

test("queue coalesces updates and preserves urgent and oldest entries", () => {
  const item = (group, priority, at) => ({ group, priority, at })
  let queue = [item("a", 1, 1), item("b", 2, 2)]
  queue = M.enqueue(queue, item("c", 2, 3), 2)
  assert.deepStrictEqual(queue.map(x => x.group), ["b","c"])
  queue = M.enqueue(queue, item("b", 2, 4), 2)
  assert.deepStrictEqual(queue.map(x => x.group), ["c","b"])
})

test("preferences preserve new tabs and ignore duplicates or unknown ids", () => {
  assert.deepStrictEqual(M.ordered(["a","b","c"], ["c","bad","c"]), ["c","a","b"])
})

test("usage is optional and reported zero is distinct from missing", () => {
  const sessions = M.parseState(JSON.stringify({sessions: {a:{agent:"claude", tokens: 21, costUsd: 0}, b:{agent:"codex"}}})).sessions
  assert.strictEqual(sessions[0].tokens, 21)
  assert.strictEqual(sessions[0].costUsd, 0)
  assert.strictEqual(sessions[1].tokens, -1)
})

console.log(`\n${n} tests passed`)
