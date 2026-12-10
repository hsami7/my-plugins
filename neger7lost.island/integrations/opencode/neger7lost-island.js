// OpenCode -> Island bridge (OpenCode V2 plugin).
//
// Linked into ~/.config/opencode/plugins/ by `island-setup connect opencode`.
// Reports session activity to the island's hook (which only writes a small
// state file) and lets you answer permission prompts on the island: the
// answer is sent back through OpenCode's own API while its prompt stays live,
// so answering in either place works. Without the island it does nothing.

import path from "node:path"
import os from "node:os"
import fs from "node:fs"
import { fileURLToPath } from "node:url"

// The hook sits next to this file's real location (it is symlinked into
// OpenCode's plugins dir): <root>/integrations/opencode/ -> <root>/bin/.
// That works wherever the island lives (on a server it isn't under omarchy).
function findHook() {
  if (process.env.ISLAND_HOOK) return process.env.ISLAND_HOOK
  try {
    const here = path.dirname(fs.realpathSync(fileURLToPath(import.meta.url)))
    const hook = path.join(here, "..", "..", "bin", "island-hook")
    if (fs.existsSync(hook)) return hook
  } catch {}
  return path.join(os.homedir(), ".config/omarchy/plugins/neger7lost.island/bin/island-hook")
}
const HOOK = findHook()
const RUNTIME = process.env.XDG_RUNTIME_DIR || `/run/user/${process.getuid?.() ?? 1000}`
const DIR = path.join(RUNTIME, "neger7lost-island")

let queue = Promise.resolve()

function hook(event, payload, extraEnv = {}) {
  queue = queue.then(async () => {
    try {
      if (!fs.existsSync(HOOK)) return
      const child = Bun.spawn([HOOK, "opencode", event], {
        stdin: new Blob([JSON.stringify(payload)]),
        stdout: "ignore",
        stderr: "ignore",
        env: { ...process.env, ISLAND_AGENT_PID: String(process.pid), ...HOST_ENV, ...extraEnv },
      })
      await child.exited
    } catch {}
  })
  return queue
}

function islandRunning() {
  try { return Date.now() - fs.statSync(path.join(DIR, "alive")).mtimeMs < 20000 } catch { return false }
}

// The OpenCode server can be detached from T3 Code (it is a background
// service), so its parents no longer say where it runs. T3 stamps its env on
// everything it starts; pass that on so the island files the session under T3.
const T3_ENV = !!(process.env.T3CODE_DESKTOP_HOST_SCOPE || process.env.T3CODE_CLI_PATH)
const HOST_ENV = T3_ENV ? { ISLAND_HOST: "t3" } : {}

// OpenCode's request ids are safe already; the island only ever sees this form.
function requestID(raw) {
  return `oc-${String(raw || "").replace(/[^A-Za-z0-9_-]/g, "").slice(0, 70)}`
}

// A V2 permission names an action and its resources; the island's card wants
// the same tool_input shape the other agents send.
function toolInput(action, resources, message) {
  const first = Array.isArray(resources) ? String(resources[0] || "") : ""
  const a = String(action || "").toLowerCase()
  if (a.includes("bash") || a.includes("shell") || a.includes("command")) return { command: first, description: message }
  if (a.includes("edit") || a.includes("write") || a.includes("patch")) return { filePath: first }
  if (a.includes("fetch") || a.includes("url") || a.includes("web")) return { url: first }
  return { description: first || message }
}

const pending = new Map() // request id -> cancel()

function waitForAnswer(id) {
  const file = path.join(DIR, "replies", id)
  return new Promise((resolve) => {
    let giveUp = null
    const timer = setInterval(() => {
      if (fs.existsSync(file)) {
        let behavior = null
        try { behavior = JSON.parse(fs.readFileSync(file, "utf8")).behavior } catch {}
        try { fs.unlinkSync(file) } catch {}
        clearInterval(timer)
        clearTimeout(giveUp)
        pending.delete(id)
        resolve(["allow", "always", "deny"].includes(behavior) ? behavior : null)
      } else if (!islandRunning()) {
        clearInterval(timer)
        clearTimeout(giveUp)
        pending.delete(id)
        resolve(null)
      }
    }, 200)
    // Never poll for ever: OpenCode's own prompt stays the answer after an hour.
    giveUp = setTimeout(() => { clearInterval(timer); pending.delete(id); resolve(null) }, 3600000)
    // Answered in OpenCode itself: stop waiting, leave the island's card to close.
    pending.set(id, () => { clearInterval(timer); clearTimeout(giveUp); resolve(null) })
  })
}

export default {
  id: "neger7lost-island",

  setup(ctx) {
    const defaultCwd = ctx.location?.directory || process.cwd()
    const busy = new Set()
    const controller = new AbortController()

    async function onPermission(p, cwd) {
      const sessionID = p.sessionID
      const rawID = p.id
      if (!sessionID || !rawID) return
      const id = requestID(rawID)
      // One card per request: OpenCode can announce the same ask twice.
      if (pending.has(id)) return
      pending.set(id, () => {})

      const payload = {
        session_id: sessionID,
        cwd,
        tool_name: String(p.action || "permission"),
        tool_input: toolInput(p.action, p.resources, p.message),
        message: String(p.message || ""),
      }
      const answerable = islandRunning()
      await hook("permission.asked", payload,
        answerable ? { ISLAND_NO_WAIT: "1", ISLAND_REQUEST_ID: id, ISLAND_WAITER_PID: String(process.pid) } : {})
      if (!answerable) { pending.delete(id); return }

      const behavior = await waitForAnswer(id)
      pending.delete(id)
      if (!behavior) return
      const decision = behavior === "always" ? "always" : behavior === "deny" ? "reject" : "once"
      try { await ctx.permission.reply({ sessionID, requestID: rawID, decision }) } catch {}
    }

    // The event stream can end or break (server restart, network): then the
    // sessions this instance saw working are settled quietly (we can't know how
    // they ended), and it subscribes again, backing off up to 30 s.
    let backoff = 1000
    async function listen() {
      for await (const event of ctx.event.subscribe({ signal: controller.signal })) {
        backoff = 1000
        const p = event?.data || {}
        // One plugin instance runs per location and each sees the whole stream:
        // only the instance for that location speaks for it, or two instances
        // would overwrite each other's project and host.
        const dir = event?.location?.directory
        if (dir && ctx.location?.directory && dir !== ctx.location.directory) continue
        const cwd = dir || defaultCwd
        switch (event?.type) {
          case "session.execution.started":
            if (p.sessionID && !busy.has(p.sessionID)) {
              busy.add(p.sessionID)
              hook("busy", { session_id: p.sessionID, cwd })
            }
            break
          case "session.execution.succeeded":
            if (p.sessionID) {
              busy.delete(p.sessionID)
              hook("idle", { session_id: p.sessionID, cwd })
            }
            break
          case "session.execution.interrupted":
            // Stopped, not finished: by you or a newer prompt (quiet), or by
            // shutdown / inactivity (shown as an error).
            if (p.sessionID) {
              busy.delete(p.sessionID)
              hook("interrupted", { session_id: p.sessionID, cwd, reason: String(p.reason || "user") })
            }
            break
          case "session.retry.scheduled":
            // A provider error OpenCode will retry: still working, but say so.
            if (p.sessionID) {
              const why = String(p.error?.message || p.error?.type || p.message || "provider error")
              hook("retry", { session_id: p.sessionID, cwd, message: p.attempt ? `${why} (attempt ${p.attempt})` : why })
            }
            break
          case "session.execution.failed":
            if (p.sessionID) {
              busy.delete(p.sessionID)
              hook("error", { session_id: p.sessionID, cwd, error: String(p.error?.message || p.error?.type || "error") })
            }
            break
          case "permission.asked":
            void onPermission(p, cwd)
            break
          case "permission.replied": {
            // Answered in OpenCode itself: stop waiting and close the card.
            const id = requestID(p.requestID)
            pending.get(id)?.()
            pending.delete(id)
            hook("permission.replied", { session_id: p.sessionID, cwd })
            break
          }
        }
      }
    }

    function settleBusy() {
      for (const id of busy) hook("interrupted", { session_id: id, cwd: defaultCwd, reason: "stream" })
      busy.clear()
    }

    void (async () => {
      while (!controller.signal.aborted) {
        try { await listen() } catch {}
        if (controller.signal.aborted) break
        settleBusy()
        if (process.env.ISLAND_NO_RESUBSCRIBE === "1") break // tests replay a finite stream
        await new Promise((r) => { const t = setTimeout(r, backoff); t.unref?.() })
        backoff = Math.min(backoff * 2, 30000)
      }
    })()

    return () => controller.abort()
  },
}
