// node tests/plugin.test.mjs - the OpenCode V2 bridge, against a throwaway state dir.
//
// OpenCode runs plugins on Bun, so a fake Bun.spawn runs the real island-hook
// with node instead. The plugin itself is imported unchanged: this checks the
// ids, event shapes and permission plumbing OpenCode actually hands it.
import { spawn } from "node:child_process"
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, existsSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import path from "node:path"
import assert from "node:assert"

const runtime = mkdtempSync(path.join(tmpdir(), "island-plugin-"))
process.env.XDG_RUNTIME_DIR = runtime
process.env.ISLAND_TEST_HOST = "unknown" // no window in this test's parent chain
process.env.ISLAND_HOST = "t3" // what T3's env tells the bridge
process.env.ISLAND_NO_RESUBSCRIBE = "1" // the fake streams below end; don't replay them
const dir = path.join(runtime, "neger7lost-island")
mkdirSync(dir, { recursive: true })
mkdirSync(path.join(dir, "replies"), { recursive: true })
writeFileSync(path.join(dir, "alive"), "")

globalThis.Bun = {
  spawn(argv, opts) {
    const child = spawn(argv[0], argv.slice(1), { env: opts.env })
    opts.stdin.text().then((text) => child.stdin.end(text))
    return { exited: new Promise((resolve) => child.on("exit", resolve)) }
  },
}

const stateFile = path.join(dir, "state.json")
function readState() {
  try { return JSON.parse(readFileSync(stateFile, "utf8")) } catch { return { sessions: {}, events: [] } }
}
async function waitFor(fn, ms = 4000) {
  const end = Date.now() + ms
  while (Date.now() < end) {
    const v = fn()
    if (v) return v
    await new Promise((r) => setTimeout(r, 50))
  }
  return fn()
}

let test = 0
function ok(name) { console.log("ok -", name); test++ }

const plugin = (await import("../integrations/opencode/neger7lost-island.js")).default
assert.strictEqual(plugin.id, "neger7lost-island")
assert.strictEqual(typeof plugin.setup, "function")

function ctxFor(events, replies = []) {
  return {
    location: { directory: "/tmp/island-project" },
    permission: { reply: async (input) => { replies.push(input) } },
    event: {
      subscribe() {
        return (async function* () { for (const event of events) yield event }())
      },
    },
  }
}

const loc = { directory: "/tmp/island-project" }

// A turn starts and ends: working, then idle, filed under T3, with real cwd.
plugin.setup(ctxFor([
  { type: "session.execution.started", location: loc, data: { sessionID: "ses_a" } },
  { type: "session.execution.succeeded", location: loc, data: { sessionID: "ses_a" } },
]))
const s = await waitFor(() => {
  const st = readState().sessions["opencode:ses_a"]
  return st && st.state === "idle" ? st : null
})
assert.strictEqual(s.state, "idle")
assert.strictEqual(s.host, "t3")
assert.strictEqual(s.project, "island-project")
ok("execution start/finish land as working then idle, under T3")

// A failed turn is an error with OpenCode's own message.
plugin.setup(ctxFor([
  { type: "session.execution.failed", location: loc, data: { sessionID: "ses_b", error: { type: "quota", message: "Free usage limit reached." } } },
]))
const err = await waitFor(() => readState().events.find((e) => e.key === "opencode:ses_b" && e.level === "error"))
assert.strictEqual(err.message, "Free usage limit reached.")
assert.strictEqual(readState().sessions["opencode:ses_b"].state, "idle")
ok("a failed execution reports the error instead of staying busy")

// Another location's events are not this instance's to report.
plugin.setup(ctxFor([
  { type: "session.execution.started", location: { directory: "/somewhere/else" }, data: { sessionID: "ses_c" } },
]))
await new Promise((r) => setTimeout(r, 600))
assert.strictEqual(readState().sessions["opencode:ses_c"], undefined)
ok("events from another location are ignored")

// A permission ask rings the island, and the island's answer goes back to it.
const replies = []
plugin.setup(ctxFor([
  { type: "permission.asked", location: loc, data: {
    id: "per_1", sessionID: "ses_d", action: "bash", resources: ["rm -rf build"], message: "Needs approval",
  } },
], replies))
const req = await waitFor(() => readState().sessions["opencode:ses_d"]?.request)
assert.strictEqual(req.id, "oc-per_1")
assert.strictEqual(req.tool, "bash")
assert.match(req.detail, /rm -rf build/)
writeFileSync(path.join(dir, "replies", "oc-per_1"), JSON.stringify({ behavior: "always" }))
const sent = await waitFor(() => replies[0])
assert.deepStrictEqual(sent, { sessionID: "ses_d", requestID: "per_1", decision: "always" })
ok("permission asks round-trip through the island")

rmSync(runtime, { recursive: true, force: true })
console.log(`${test} plugin tests passed`)
