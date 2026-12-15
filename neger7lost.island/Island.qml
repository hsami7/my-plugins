import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import qs.Commons
import qs.Commons as Commons
import "components"
import "services"
import "pages"
import "IslandModel.js" as Model

// Island: a notch at the top of the screen that floats over the bar's middle
// and never reserves space, so windows stay exactly where they are.
//
//   compact   clock, or what's live: an agent working or waiting, music
//   peek      a short banner: an agent finished, a server recovered
//   alert     an agent needs you (or a server is in trouble): it opens,
//             glows in the agent's color and chimes until you deal with it
//   expanded  Home · Agents · Servers · Music
Item {
  id: root

  // Injected by the shell.
  property var shell: null
  property var manifest: null
  property string omarchyPath: ""

  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/+$/, "")
  readonly property string configPath: Quickshell.env("HOME") + "/.config/omarchy/neger7lost-island.json"

  // ------------------------------------------------------------ settings

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  function tr(key) { return strings.t(key) }
  function trn(key, n) { return strings.tn(key, n).arg(Commons.I18n.formatNumber(n)) }

  WatchedFile { id: configFile; path: root.configPath }
  readonly property var cfg: Model.parseJson(configFile.text) || ({})
  readonly property var disabledKinds: Array.isArray(opt("disabled", [])) ? opt("disabled", []) : []
  function opt(key, fallback) {
    var v = changes && changes[key] !== undefined ? changes[key] : cfg[key]
    return v === undefined || v === null ? fallback : v
  }

  readonly property bool soundOn: opt("sound", true) !== false
  readonly property bool soundOnDone: opt("soundOnDone", true) !== false
  readonly property real volume: Model.num(opt("volume", 0.8), 0, 1.5, 0.8)
  readonly property string displayId: targetScreen ? targetScreen.name : ""
  readonly property var layouts: opt("layouts", {}) || {}
  readonly property var layout: layouts[displayId] || {}
  readonly property bool minimal: layout.minimal === true
  readonly property int compactWidth: minimal && primary.kind === "idle" && !privacy.any ? Style.space(66)
    : minimal && primary.kind === "music" && !privacy.any ? Style.space(94)
    : Style.space(Model.num(layout.compactWidth || opt("compactWidth", 210), 120, 420, 210))
  function layoutOption(key, value) {
    var map = Object.assign({}, layouts)
    var item = Object.assign({}, layout)
    item[key] = value
    map[displayId] = item
    setOption("layouts", map)
  }
  readonly property string clockFormat: Model.clean(opt("clockFormat", "ddd  h:mm AP"), 40)
  readonly property bool hideOnFullscreen: opt("hideOnFullscreen", true) !== false
  readonly property bool autoOpen: opt("autoOpen", true) !== false
  readonly property bool peekOnDone: opt("peekOnDone", true) !== false
  readonly property int collapseDelay: Model.num(opt("collapseDelay", 1200), 100, 5000, 1200)
  readonly property var servers: Model.withLaptop(Model.validServers(opt("vps", [])), opt("watchLaptop", true) !== false, opt("laptopName", tr("vps.laptop")))
  readonly property color islandColor: {
    var c = String(opt("color", "#000000"))
    if (c === "theme") return Commons.Color.background
    return /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(c) ? c : "#000000"
  }

  // ------------------------------------------------------------ palette

  readonly property color textColor: "#f4f4f5"
  readonly property color subtle: "#acacb3"
  readonly property color faint: Qt.rgba(1, 1, 1, 0.08)
  readonly property color accent: Commons.Color.accent
  readonly property color good: "#4ade80"
  readonly property color warn: "#fbbf24"
  readonly property color bad: "#f87171"

  // Why a server isn't green, in a few words ("1 failed unit", "Disk 92%").
  function serverReason(server, s) {
    if (!s || !s.ok) return ""
    var th = opt("thresholds", {}) || {}
    var disk = Model.num(th.disk, 1, 100, 90), mem = Model.num(th.memory, 1, 100, 90), cpu = Model.num(th.cpu, 1, 100, 90)
    if (s.diskPercent >= disk * 0.85) return tr("vps.reasonDisk").arg(Math.round(s.diskPercent))
    if (s.memPercent >= mem * 0.85) return tr("vps.reasonMemory").arg(Math.round(s.memPercent))
    if (server.host !== "local" && s.cpu >= cpu * 0.8) return tr("vps.reasonCpu").arg(Math.round(s.cpu))
    if (s.failedUnits > 0) return trn("vps.reasonFailed", s.failedUnits)
    return ""
  }

  function healthColor(h) { return h === -1 || h === 2 ? bad : h === 1 ? warn : good }
  function iconUrl(file) { return file ? Qt.resolvedUrl("assets/agents/" + file) : "" }
  function agentMeta(id) { return Model.agentById(id) || Model.AGENTS[0] }
  function hostLabel(host) {
    var map = { terminal: tr("host.terminal"), tmux: "tmux", t3: "T3 Code", "antigravity-ide": "Antigravity IDE" }
    return map[host] || ""
  }

  // ------------------------------------------------------------ services

  AgentService {
    id: agents
    pluginDir: root.pluginDir
    // Deferred: the row that clicked collapses the island right after.
    onOpenPage: function(page) { Qt.callLater(function() { root.expand(page) }) }
    hidden: root.opt("agents", {})
    remoteSessions: vps.remoteSessions
  }

  VpsService {
    id: vps
    onAgentEvent: function(ev) { agents.fresh(ev) }
    pluginDir: root.pluginDir
    servers: root.servers
    interval: Model.num(root.opt("vpsInterval", 20), 5, 600, 20)
    thresholds: root.opt("thresholds", {})
    fast: root.mode === "expanded" && root.page === "servers"
  }

  TodayService {
    id: today
    pluginDir: root.pluginDir
    prayerOn: root.opt("prayer", true) !== false
    weatherOn: root.opt("weather", true) !== false
    cities: {
      var list = root.opt("worldClocks", [])
      var out = []
      for (var i = 0; Array.isArray(list) && i < list.length && out.length < 8; i++)
        if (list[i] && typeof list[i].zone === "string") out.push({ name: Model.clean(list[i].name || list[i].zone.split("/").pop().replace(/_/g, " "), 24), zone: list[i].zone })
      return out
    }
    soonMinutes: Model.num(root.opt("prayerSoonMinutes", 15), 0, 60, 15)
    // Both prayer banners look like the charger one: the mosque in a ring,
    // the prayer's time on the right. Neither takes the clock's place.
    onPrayerTime: function(p) {
      if (root.opt("prayerAlert", true) === false) return
      root.showPeek({ level: "prayer", name: p.name, color: root.prayerColor, glyph: "\u{F1827}", ring: 1, side: p.time,
        icon: "", under: "", titleKey: "prayer.now",
        message: today.prayer && today.prayer.city ? today.prayer.city : "", project: "", key: "", host: "", page: "prayer" })
      root.ring("attention")
      root.nudge()
    }
    onPrayerSoon: function(p) {
      if (root.opt("prayerAlert", true) === false) return
      var mins = Math.max(1, Math.round((p.at - Date.now()) / 60000))
      root.showPeek({ level: "prayer-soon", name: p.name, color: root.prayerColor, glyph: "\u{F1827}",
        ring: Math.max(0, Math.min(1, 1 - mins / today.soonMinutes)), side: p.time,
        icon: "", under: "", titleKey: "", title: root.tr("prayer.inMinutes").arg(p.name).arg(mins),
        message: today.prayer && today.prayer.city ? today.prayer.city : "", project: "", key: "", host: "", page: "prayer" })
    }
  }

  CalendarService {
    id: calendar
    pluginDir: root.pluginDir
    remindMinutes: Model.num(root.opt("remindMinutes", 5), 0, 120, 5)
    onReminder: function(e) { root.calendarPeek(e, e.start - Date.now()) }
  }

  // Meeting reminder, styled like the prayer-soon banner: the calendar glyph in a
  // ring that fills as the start nears, the start time on the right, the title
  // bold, and "in N min · place" underneath.
  function calendarPeek(e, msLeft) {
    var mins = Math.max(0, Math.round(msLeft / 60000))
    var span = Math.max(1, calendar.remindMinutes)
    root.showPeek({ level: "event", name: e.title, color: e.color || root.accent, glyph: "\u{F00ED}",
      ring: Math.max(0, Math.min(1, 1 - mins / span)), side: Qt.formatTime(new Date(e.start), "HH:mm"),
      icon: "", under: "", titleKey: "", title: e.title,
      message: root.tr("cal.inMinutes").arg(mins) + (e.location ? "  ·  " + e.location : ""),
      project: "", key: "", host: "", link: e.link, page: "calendar" })
    root.ring("done")
    root.nudge()
  }

  // Mic / camera / screen / location in use: a dot on the island (like
  // Android's), the apps by name when it's open, and a short banner when one starts.
  PrivacyService {
    id: privacy
    pluginDir: root.pluginDir
    enabled: root.opt("privacy", true) !== false
    onStarted: function(kind, app, pid) {
      var info = Model.PRIVACY[kind]
      // Click: that app's window comes forward (else Home lists who uses what).
      root.showPeek({ level: "privacy", name: app, color: info.color, glyph: info.glyph, icon: "", under: "",
        titleKey: "", title: root.tr("privacy.using").arg(app).arg(root.tr("privacy." + kind)),
        message: root.tr("privacy.hint"), project: "", key: "", host: "", appPid: pid, page: pid > 0 ? "" : "home" })
    }
  }
  readonly property var privacyService: privacy

  // Do not disturb, night light, stay awake, reminders, passwordless warnings:
  // what the bar's indicators showed, now on the island.
  StatusService { id: status; browsing: root.expanded }
  readonly property var statusService: status

  ActivityService { id: activity; island: root }
  readonly property var live: activity
  property real recordingSince: 0
  readonly property bool recording: privacy.use.screen.some(function(app) { return app.app === "Screen recording" })
  onRecordingChanged: recordingSince = recording ? Date.now() : 0
  readonly property string recordingTime: {
    if (!recordingSince) return ""
    var s = Math.max(0, Math.floor((clock.getTime() - recordingSince) / 1000))
    return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
  }

  PluginService { id: pluginSvc }
  readonly property var pluginService: pluginSvc

  function showBatteryPeek(kind, percent, title, message, color, glyph) {
    showPeek({
      level: kind, name: "", color: color, glyph: glyph, icon: "", under: "",
      percent: percent, titleKey: "", title: title, message: message, project: "", key: "", host: ""
    })
  }

  BatteryService {
    id: battery
    onPluggedChanged: function(plugged, pct) {
      root.showBatteryPeek(plugged ? "battery-in" : "battery-out", pct,
        plugged ? root.tr("battery.charging") : root.tr("battery.unplugged"),
        plugged && battery.dev && battery.dev.timeToFull > 0 ? root.tr("battery.fullIn").arg(Model.formatDuration(battery.dev.timeToFull))
          : root.tr("battery.profile." + battery.profile),
        plugged ? root.good : root.textColor,
        plugged ? "\u{F0084}" : "\u{F0081}")
      root.ring(plugged ? "done" : "attention")
      root.nudge()
    }
    onLowBattery: function(pct, critical) {
      root.showBatteryPeek("battery-low", pct,
        critical ? root.tr("battery.critical") : root.tr("battery.low"),
        plugged && battery.dev && battery.dev.timeToFull > 0 ? root.tr("battery.fullIn").arg(Model.formatDuration(battery.dev.timeToFull))
          : root.tr("battery.profile." + battery.profile),
        critical ? root.bad : root.warn,
        critical ? "\u{F0083}" : "\u{F007B}")
      root.ring("attention")
      root.nudge()
    }
    onPowerProfileChanged: function(profile, pct) {
      var col = profile === "power-saver" ? root.good : root.accent
      var gl = profile === "power-saver" ? "\u{F032A}" : profile === "performance" ? "\u{F0E7}" : "\u{F24E}"
      root.showBatteryPeek("battery-profile", pct >= 0 ? pct : 100,
        root.tr("battery.profile").arg(root.tr("battery.profile." + profile)),
        pct >= 0 ? (battery.onBattery ? root.tr("battery.unplugged") : root.tr("battery.charging")) : "",
        col, gl)
      root.nudge()
    }
  }
  readonly property var batteryService: battery

  readonly property color prayerColor: "#5eead4"
  readonly property var todayService: today
  readonly property var calendarService: calendar
  readonly property var agentService: agents
  readonly property var vpsService: vps

  property string lastPlayer: ""
  property string chosenPlayer: ""
  readonly property var players: (Mpris.players ? Mpris.players.values : []).filter(function(p) {
    return p.isPlaying || p.playbackState === MprisPlaybackState.Paused && (p.trackTitle || p.trackArtist || p.trackArtUrl || p.dbusName === root.lastPlayer)
  })
  readonly property var player: players.find(function(p) { return p.dbusName === root.chosenPlayer })
    || Model.selectPlayer(players, lastPlayer, MprisPlaybackState.Paused)
  onPlayersChanged: if (chosenPlayer && !players.some(function(p) { return p.dbusName === root.chosenPlayer })) chosenPlayer = ""
  function switchPlayer(direction) {
    if (players.length > 1) chosenPlayer = players[(players.indexOf(player) + direction + players.length) % players.length].dbusName
  }
  function adjustVolume(delta) {
    if (player && player.volumeSupported) player.volume = Math.max(0,Math.min(1,player.volume + delta))
    else if (player) Quickshell.execDetached(["wpctl","set-volume","-l","1","@DEFAULT_AUDIO_SINK@",delta > 0 ? "5%+" : "5%-"])
  }
  readonly property bool musicPlaying: !!player && player.isPlaying
  readonly property string audible: musicPlaying ? player.dbusName : ""
  onAudibleChanged: if (audible) lastPlayer = audible
  ColorQuantizer {
    id: palette
    source: root.player ? root.player.trackArtUrl || "" : ""
    depth: 1
    rescaleSize: 32
  }
  readonly property color artColor: {
    if (!player || !player.trackArtUrl || !palette.colors.length) return accent
    var c = palette.colors[0]
    if (c.hslHue < 0) return accent
    return Qt.hsla(c.hslHue, c.hslSaturation, Math.max(0.65, c.hslLightness), 1)
  }

  TimerService {
    id: timer
    onFinished: {
      root.showPeek({ level: "timer", name: "", color: root.accent, icon: "", under: "",
        titleKey: timer.phase ? "timer." + timer.phase + "Start" : "timer.done", page: "timer", message: "", project: "", key: "", host: "" })
      root.ring("attention")
      root.nudge()
    }
    onSleepFinished: {
      if (root.player && root.player.isPlaying) root.player.pause()
      root.showPeek({ level: "timer", name: "", color: root.accent, icon: "", under: "",
        titleKey: "timer.sleepDone", page: "media", message: "", project: "", key: "", host: "" })
      root.ring("done")
      root.nudge()
    }
  }
  readonly property var timerService: timer

  // A new track: a short peek with its artwork (only while nothing else is up).
  readonly property bool peekOnTrackChange: opt("peekOnTrackChange", true) !== false
  property real lastTrackPeek: 0
  property string lastTrack: ""
  readonly property string trackKey: player ? (player.trackTitle || "") + "\u0001" + (player.trackArtist || "") : ""
  onTrackKeyChanged: {
    var prev = lastTrack
    lastTrack = trackKey
    if (!peekOnTrackChange || !prev || !trackKey || !musicPlaying || mode !== "compact") return
    trackDelay.restart()
  }
  Timer {
    id: trackDelay
    interval: 350
    onTriggered: {
      if (root.opt("dedupe",true)) osdCheck.running = true
      else root.trackBanner()
    }
  }
  Process {
    id: osdCheck
    command: ["omarchy-shell","osd","state"]
    stdout: StdioCollector { onStreamFinished: if (this.text.trim() !== "open") root.trackBanner() }
  }
  function trackBanner() {
    if (!player || !musicPlaying || mode !== "compact") return
    showPeek({ level: "track", group: "track", name: player.trackTitle || "", color: accent, icon: "", under: "",
      art: player.trackArtUrl || "", titleKey: "", title: player.trackTitle || "",
      message: player.trackArtist || "", project: "", key: "", host: "" })
  }

  // ------------------------------------------------------------ bluetooth
  // The connected headset (any audio device, else any device with a battery):
  // a peek when it connects, a warning when its battery runs low, and a
  // bubble with its battery while it stays connected.

  readonly property var btDevices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var headset: {
    var fallback = null
    for (var i = 0; i < btDevices.length; i++) {
      var d = btDevices[i]
      if (!d.connected) continue
      if (/audio|head|ear|phone/i.test(String(d.icon || ""))) return d
      if (!fallback && d.batteryAvailable) fallback = d
    }
    return fallback
  }
  readonly property int headsetBattery: headset && headset.batteryAvailable ? Math.round(headset.battery * 100) : -1
  readonly property string headsetName: headset ? Model.clean(headset.name || headset.deviceName || "", 40) : ""
  readonly property int lowBattery: Model.num(opt("headsetLowBattery", 15), 1, 90, 15)
  readonly property bool showHeadset: opt("headset", true) !== false
  property var lowWarned: ({})
  readonly property string connectedKey: btDevices.filter(function(d) { return d.connected }).map(function(d) { return d.address }).sort().join(",")
  property string lastConnected: ""

  onConnectedKeyChanged: {
    var before = lastConnected ? lastConnected.split(",") : []
    lastConnected = connectedKey
    if (!showHeadset) return
    if (before.some(function(addr) { return root.connectedKey.split(",").indexOf(addr) < 0 }))
      activity.notify("disconnected", "\u{F00B2}", "", undefined, false)
    if (!headset) {
      if (connectedKey.split(",").some(function(addr) { return !!addr && before.indexOf(addr) < 0 }))
        activity.notify("connected", "\u{F00AF}", "", undefined, false)
      return
    }
    if (before.indexOf(headset.address) < 0 && connectedKey.split(",").indexOf(headset.address) >= 0)
      btPeek.restart()   // a moment later, once BlueZ reports its battery
  }
  Timer {
    id: btPeek
    interval: 2500
    onTriggered: {
      if (!root.headset) return
      // Like the charger banner: the headset in a ring of its battery.
      var pct = root.headsetBattery
      var col = pct < 0 ? root.accent : pct <= root.lowBattery ? root.bad : pct <= 35 ? root.warn : root.good
      var d = { level: "bt", name: root.headsetName, color: col, icon: "", under: "", glyph: "\u{F02CB}",
        titleKey: "bt.connected", message: "", project: "", key: "", host: "" }
      if (pct >= 0) { d.ring = pct / 100; d.side = pct + "%" }
      root.showPeek(d)
    }
  }
  onHeadsetBatteryChanged: {
    if (!showHeadset || headsetBattery < 0 || !headset) return
    var addr = headset.address
    if (headsetBattery > lowBattery + 5 && lowWarned[addr]) {
      var w = Object.assign({}, lowWarned); delete w[addr]; lowWarned = w
    } else if (headsetBattery <= lowBattery && !lowWarned[addr]) {
      var n = Object.assign({}, lowWarned); n[addr] = true; lowWarned = n
      showPeek({ level: "btlow", name: headsetName, color: warn, icon: "", under: "",
        titleKey: "bt.low", message: tr("bt.battery").arg(headsetBattery), project: "", key: "", host: "" })
      ring("done")
    }
  }

  // A meeting pill the user has looked at (a click on the island) stays away.
  property string dismissedMeeting: ""
  function meetingKey(ev) { return ev ? ev.start + "|" + ev.title : "" }

  // Everything live, most important first. The first takes the island, the
  // second and third split off as bubbles on its right and left.
  readonly property var activities: {
    var out = []
    if (agents.attentionAgent) out.push({ kind: "attention", id: "a:" + agents.attentionAgent.id, agent: agents.attentionAgent })
    // A meeting about to start (or just started), a prayer coming up.
    var ev = calendar.next
    if (ev && calendar.nextIn < 15 * 60000 && calendar.nextIn > -5 * 60000 && root.meetingKey(ev) !== root.dismissedMeeting)
      out.push({ kind: "event", id: "event", event: ev })
    var w = agents.workingAgents
    for (var i = 0; i < w.length; i++) out.push({ kind: "working", id: "w:" + w[i].id, agent: w[i] })
    if (timer.active) out.push({ kind: "timer", id: "timer" })
    if (player) out.push({ kind: "music", id: "music" })
    if (showHeadset && headset) out.push({ kind: "headset", id: "headset" })
    var order = preferred ? Model.ordered(activityOrder, [preferred]) : activityOrder
    return out.filter(function(a) { return a.kind === "attention" || root.disabledKinds.indexOf(a.kind) < 0 })
      .sort(function(a,b) { return order.indexOf(a.kind) - order.indexOf(b.kind) })
  }
  // Headset and working agents stay outside the main island as bubbles so the
  // compact pill keeps the clock and active indicator icons uncluttered.
  readonly property var primary: {
    for (var i = 0; i < activities.length; i++)
      if (activities[i].kind !== "headset" && activities[i].kind !== "working") return activities[i]
    return { kind: "idle", id: "idle" }
  }
  readonly property var secondary: activities.filter(function(a) { return a.id !== root.primary.id && !(root.primary.kind === "attention" && a.kind === "music") })
  readonly property var leftActivity: {
    for (var i = 0; i < secondary.length; i++) if (secondary[i].kind === "working") return secondary[i]
    return secondary.length > 1 ? secondary[1] : null
  }
  readonly property var rightActivity: {
    for (var i = 0; i < secondary.length; i++) if (secondary[i] !== leftActivity) return secondary[i]
    return null
  }

  // ------------------------------------------------------------ clock

  property date clock: new Date()
  Timer {
    interval: 1000
    repeat: true
    running: true
    onTriggered: root.clock = new Date()
  }
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  // ------------------------------------------------------------ state

  property bool expanded: false
  property bool preview: false
  property var shelf: []
  property string selectedServer: ""
  property string preferred: ""
  property string lastPage: "home"
  readonly property bool sharing: opt("hideShared",true) && privacy.use.screen.length > 0
  onSharingChanged: if (sharing) { preview = false; alertOpen = false; peekData = null; collapse() }
  readonly property bool shelfOpen: expanded && page === "shelf"
  function dropFiles(data) {
    var files = Model.localFiles(data)
    if (!files.length) return false
    var next = shelf.slice()
    for (var i = 0; i < files.length; i++) {
      var old = next.indexOf(files[i])
      if (old >= 0) next.splice(old, 1)
      next.unshift(files[i])
    }
    shelf = next.slice(0, 24)
    if (!shelfOpen) expand("shelf")
    return true
  }
  Timer { id: preferTimer; interval: 30000; onTriggered: root.preferred = "" }
  Timer {
    id: hoverTimer; interval: 420
    onTriggered: if (root.mode === "compact" && bodyHover.hovered && root.primary.kind !== "music" && !root.sharing && !root.fullscreen && root.opt("hover",true)) root.preview = true
  }
  property string page: "home"
  property var alertData: null
  property bool alertOpen: false
  property var peekData: null
  property bool typing: false

  readonly property string mode: (alertData && alertOpen) ? "alert"
    : expanded ? "expanded"
    : peekData ? "peek"
    : preview ? "preview"
    : "compact"

  // Older names still work (IPC, keybindings): agents -> ai, music -> media.
  readonly property var pages: ["more", "history", "settings", "home", "calendar", "ai", "media", "servers", "prayer", "weather", "timer", "plugins", "shelf"]
  readonly property var tabOrder: Model.ordered(pages.slice(3).concat(["history", "settings"]), layout.tabOrder || opt("tabOrder", []))
  readonly property var activityOrder: Model.ordered(["event","working","timer","music","headset"], opt("priority", []))
  property var changes: ({})
  property bool saveFailed: false
  function setOption(key, value) {
    var patch = Object.assign({}, changes)
    patch[key] = value
    changes = patch
    persist.restart()
  }
  function resetOptions() {
    changes = {
      compactWidth: 210, compactHeight: 0, radius: 24,
      motion: 1, bounce: 0.65, volume: 0.8,
      tone: "auto", screen: "", hover: true, remember: true,
      sound: true, quietFullscreen: true, hideShared: true, dedupe: true, focusQuiet: true,
      clipboard: false, priority: [], tabOrder: [], disabled: [], layouts: ({})
    }
    persist.restart()
  }
  Timer {
    id: persist
    interval: 350
    onTriggered: {
      if (writer.running) { restart(); return }
      writer.command = [root.pluginDir + "/bin/island-setup", "preferences", JSON.stringify(root.changes)]
      writer.running = true
    }
  }
  Process {
    id: writer
    onExited: function(code) {
      root.saveFailed = code !== 0
      if (code !== 0) return
      configFile.reread()
      if (!persist.running) root.changes = ({})
    }
  }
  function pageId(name) {
    var n = String(name || "")
    if (n === "agents") return "ai"
    if (n === "music") return "media"
    return pages.indexOf(n) >= 0 ? n : ""
  }

  function expand(which) {
    var destination = pageId(which) || defaultPage()
    if (destination === "media" && mode === "compact" && primary.kind === "music" && player && player.trackArtUrl && motionTime(285) > 0)
      fly.restart()
    preview = false
    page = destination
    expanded = true
    peekData = null
    status.refresh()
    if (page === "plugins") pluginSvc.refresh()
  }

  onPageChanged: {
    if (expanded && page === "plugins") pluginSvc.refresh()
    if (page !== "more" && page !== "settings" && page !== "history") lastPage = page
    preferred = ({media:"music",timer:"timer",calendar:"event"})[page] || ""
    preferTimer.restart()
  }

  function collapse() {
    preview = false
    expanded = false
    typing = false
    if (alertData && alertData.level === "server") alertOpen = false
  }

  function defaultPage() {
    if (agents.attentionAgent) return "ai"
    return opt("remember",true) ? lastPage : "home"
  }

  // Close the card. A question Claude is waiting on goes back to Claude's
  // own picker at once (it would otherwise sit there until the hook gives up);
  // a permission request needs nothing: its terminal prompt is live already.
  function dismissAlert() {
    if (!alertData) return
    releaseQuestion()
    advanceAlert(false)
  }

  function releaseQuestion() {
    var req = alertRequest
    if (req && req.kind === "question" && !req.runtime) agents.answer(req, "answer", [])
  }

  // The permission request behind the current alert, while it can be answered.
  readonly property var alertRequest: {
    if (!alertData || !alertData.key) return null
    if (!alertData.runtimeId) return agents.requestFor(alertData.key)
    var run = agents.t3 && agents.t3.runs.find(function(r) { return r.requestId === root.alertData.runtimeId })
    if (!run || !run.waiting || run.requestLevel !== "input" || !run.questions.length) return null
    return { id: run.requestId, runtime: true, kind: "question", questions: run.questions,
             canAlways: false, verb: "", target: "", detail: "", always: "" }
  }
  property string failedReply: ""
  Process {
    id: t3Reply
    property string requestId
    property string payload
    command: [root.pluginDir + "/bin/island-t3", "answer"]
    stdinEnabled: true
    onStarted: { write(payload); payload = ""; stdinEnabled = false }
    onExited: function(code) {
      if (!root.alertData || root.alertData.runtimeId !== requestId) return
      if (code) root.failedReply = requestId
      else root.advanceAlert(false)
    }
  }
  readonly property bool sendingReply: t3Reply.running
  readonly property bool inT3: !!ToplevelManager.activeToplevel && /t3[ .-]?code/i.test(ToplevelManager.activeToplevel.appId)
  function deferInput(d) { return d && d.host === "t3" && d.level === "input" && inT3 }
  function showPendingQuestion() {
    if (!alertData || alertData.level !== "input" || deferInput(alertData) || !autoOpen || quiet || typing || alertOpen) return
    expanded = false
    peekData = null
    alertOpen = true
  }
  onInT3Changed: if (!inT3) Qt.callLater(root.showPendingQuestion)
  onTypingChanged: if (!typing) Qt.callLater(root.showPendingQuestion)

  // Safety for answering: nothing counts in the first moments after a card
  // (re)appears, so a click or key aimed at something else can't land on it;
  // the keys only work once you've clicked the card; and every answer names
  // the exact request it was shown for.
  property string shownRequestId: ""
  property real shownAt: 0
  property bool cardTouched: false
  onAlertRequestChanged: {
    var id = alertRequest ? alertRequest.id : ""
    if (id !== shownRequestId) { shownRequestId = id; shownAt = Date.now(); cardTouched = false }
  }
  onModeChanged: {
    if (mode !== "preview" && mode !== "compact") preview = false
    if (mode === "alert") { shownAt = Date.now(); cardTouched = false }
    if (mode === "compact") Qt.callLater(root.pump)
  }
  function answerable(id) {
    if (sharing && !alertOpen) return false
    var req = alertRequest
    return !!req && (!id || req.id === id) && Date.now() - shownAt > 600
  }

  function answerAlert(behavior, id) {
    if (!answerable(id)) return false
    var req = alertRequest
    if (req.kind === "question") return false
    if (behavior === "always" && !req.canAlways) behavior = "allow"
    agents.answer(req, behavior)
    advanceAlert(false)
    return true
  }

  // picks: one array of option indexes per question
  function answerQuestion(picks, id) {
    if (!answerable(id)) return false
    var req = alertRequest
    if (req.kind !== "question") return false
    if (req.runtime) {
      if (t3Reply.running) return false
      failedReply = ""
      t3Reply.requestId = req.id
      t3Reply.payload = JSON.stringify({id:req.id, picks:picks})
      t3Reply.stdinEnabled = true
      t3Reply.running = true
      return true
    }
    agents.answer(req, "answer", picks)
    advanceAlert(false)
    return true
  }

  function pickOption(i) {
    var req = alertRequest
    if (!req || req.kind !== "question" || req.questions.length !== 1) return false
    var q = req.questions[0]
    if (q.multiSelect || i < 0 || i >= q.options.length) return false
    return answerQuestion([[i]], req.id)
  }

  // Hand a question or permission back to the agent's own prompt.
  function passAlert() {
    var req = alertRequest
    if (req && req.kind !== "question") agents.answer(req, "answer", [])
    goToAlert()
  }

  function goToAlert() {
    var a = alertData
    if (!a) return
    if (a.level === "server") {
      dismissAlert()
      expand("servers")
      return
    }
    agents.focusSession(agents.findSession(a.key) || { host: a.host, pid: a.pid || 0, hostPid: a.hostPid || 0, tmuxPane: a.tmuxPane || "" })
    dismissAlert()
  }

  function describe(ev) {
    var hostT3 = ev.host === "t3"
    var meta = agentMeta(hostT3 ? "t3code" : ev.agent)
    var under = hostT3 && ev.agent !== "t3code" ? agentMeta(ev.agent).short : ""
    var titleKey = ev.level === "permission" ? "alert.permission"
      : ev.level === "input" ? "alert.input"
      : ev.level === "error" ? "alert.error"
      : "alert.done"
    // Where it runs, kept on the card: the session may be gone by the click.
    var at = agents.findSession(ev.key) || {}
    return {
      key: ev.key, agent: ev.agent, host: ev.host, level: ev.level, runtimeId: ev.runtimeId || "",
      pid: at.pid || 0, hostPid: at.hostPid || 0, tmuxPane: at.tmuxPane || "",
      name: meta.name, color: meta.color, icon: meta.icon,
      under: ev.remote ? (under ? under + "  ·  " : "") + ev.server : under,
      titleKey: titleKey,
      message: ev.message || (ev.level === "error" ? tr("alert.errorGeneric") : ""),
      project: ev.project, at: ev.at || Date.now()
    }
  }

  Connections {
    target: agents
    function onFresh(ev) {
      var d = root.describe(ev)
      if (Model.isStrong(ev.level)) {
        if (ev.quiet) return
        root.queueAlert(d)
        if (!ev.restore) {
          root.ring("attention")
          root.nudge()
        }
      } else if (ev.level === "done" && root.peekOnDone) {
        if (!agents.workingAgents.length && !agents.attentionAgent) {
          d.titleKey = "agent.allDone"
          d.color = root.good
          d.ring = 1
          d.side = "\u{F012C}"
        }
        if (root.alertData && root.alertData.key === ev.key) root.dismissAlert()
        root.showPeek(d)
        if (root.soundOnDone) root.ring("done")
      }
    }
    // An alert goes away by itself once its session moves on.
    function onStateDataChanged() { root.settleAlert() }
    // Also on every process scan / T3 update: an agent that died (or a T3
    // run that ended) takes its card with it, even if its state file doesn't.
    function onSessionsChanged() { root.settleAlert() }
    function onT3Changed() { root.settleAlert() }
  }

  function settleAlert() {
    if (pending.length) pending = pending.filter(validAlert)
    var a = alertData
    if (!a || a.level === "server" || !a.key) return
    if (a.runtimeId) { if (!validAlert(a)) advanceAlert(false); return }
    var s = agents.sessionByKey(a.key) || agents.findSession(a.key)
    if (!s) { dismissAlert(); return }
    if (a.level !== "error" && s.pid && !s.remote) {
      var pids = agents.procs.pids || {}
      if (Object.keys(pids).length && !pids[String(s.pid)]) { dismissAlert(); return }
    }
    // An error ends the turn on purpose: keep its card until you close it or
    // the session starts working again. A request card closes as soon as the
    // session is no longer waiting (answered here or in the agent itself).
    if (a.level === "error") { if (s.state === "working") dismissAlert(); return }
    if (s.state !== "waiting") dismissAlert()
  }

  Connections {
    target: vps
    function onChanged(server, problem, sample) {
      if (problem) {
        // A notification like the others: click it to open the server page.
        root.showPeek({ level: "server", name: server.name, color: root.bad, icon: "", under: "",
          glyph: "\u{F048B}", side: "",
          titleKey: "server." + problem,
          message: problem === "unreachable" ? (sample.error || "")
            : problem === "disk" && sample.disk ? tr("server.diskDetail").arg(Math.round(sample.diskPercent)).arg(Model.formatKb(sample.disk.size - sample.disk.used))
            : problem === "memory" ? tr("server.memDetail").arg(Math.round(sample.memPercent)).arg(Model.formatKb(sample.memTotal - sample.memUsed))
            : problem === "cpu" ? tr("server.cpuDetail").arg(Math.round(sample.cpu)).arg(sample.load[0].toFixed(2)) : "",
          project: server.host, page: "servers", key: "", host: "", at: Date.now() })
        root.ring("server")
        root.nudge()
      } else {
        root.showPeek({ level: "recovered", name: server.name, color: root.good, icon: "", under: "",
          titleKey: "server.recovered", message: "", project: server.host, key: "", host: "" })
      }
    }
  }

  readonly property var history: Array.isArray(opt("history", [])) ? opt("history", []) : []
  property var pending: []
  property var banners: []
  readonly property bool quiet: sharing || (fullscreen && opt("quietFullscreen", true)) || (opt("focusQuiet", true) && timer.phase === "focus" && timer.running)
  function bannerTitle(d) {
    if (!d.titleKey) return d.title || d.name || ""
    var pattern = tr(d.titleKey)
    return pattern.indexOf("%1") >= 0 ? pattern.arg(d.name || "") : pattern
  }
  function remember(d) {
    if (d.transient || sharing) return
    // Keep short summaries only. Never retain command bodies or replies.
    var next = [{ at: d.at, title: bannerTitle(d),
      page: d.page || (d.agent ? "ai" : ["track","bt","btlow"].indexOf(d.level) >= 0 ? "media" : "home"),
      key: d.key || "", color: String(d.color || accent) }].concat(history).slice(0, 40)
    setOption("history", next)
  }
  function clearHistory() {
    setOption("history", [])
  }
  function queueAlert(d) {
    d.group = d.key
    d.priority = d.level === "error" ? 2 : 3
    remember(d)
    if (alertData && (!d.key || alertData.key !== d.key)) {
      pending = Model.enqueue(pending, d, 100)
      return
    }
    alertData = d
    alertOpen = (autoOpen || alertOpen) && !typing && !quiet && !deferInput(d)
    if (alertOpen) { expanded = false; peekData = null }
  }
  function validAlert(d) {
    if (d.runtimeId) return !!agents.t3 && agents.t3.runs.some(function(r) {
      return r.status === "running" && r.waiting && r.requestId === d.runtimeId
    })
    if (!d.key) return true
    var s = agents.sessionByKey(d.key) || agents.findSession(d.key)
    return !!s && (d.level === "error" ? s.state !== "working" : s.state === "waiting")
  }
  function advanceAlert(rotate) {
    var list = pending.filter(validAlert)
    if (rotate && !list.length) { pending = []; return }
    if (rotate && alertData) list.push(alertData)
    alertData = list.shift() || null
    pending = list
    alertOpen = !!alertData && !quiet && !typing && (alertOpen || (autoOpen && !deferInput(alertData)))
    cardTouched = false
    shownAt = Date.now()
  }
  function showPeek(d) {
    var category = ({ track: "music", bt: "headset", btlow: "headset" })[d.level] || d.level
    if (disabledKinds.indexOf(category) >= 0) return
    if (opt("dedupe",true) && d.level === "track" && Date.now() - lastTrackPeek < 1200) return
    if (d.level === "track") lastTrackPeek = Date.now()
    d.at = Date.now()
    d.priority = ["timer","event","server","battery-low","prayer"].indexOf(d.level) >= 0 ? 2 : d.transient ? 0 : 1
    remember(d)
    if (quiet || expanded || (alertOpen && d.transient)) return
    if (peekData && !peekData.transient && d.transient) return
    if (peekData && d.priority > peekData.priority && peekData.transient) peekData = null
    if (peekData && peekData.group && peekData.group === d.group) {
      peekData = d
      peekTimer.restart()
    } else {
      banners = Model.enqueue(banners, d, 12)
      pump()
    }
  }
  function pump() {
    if (expanded || alertOpen || quiet || peekData) return
    var list = banners.filter(function(d) { return Date.now() - d.at < 30000 })
    peekData = list.shift() || null
    banners = list
    if (peekData) peekTimer.restart()
  }
  onQuietChanged: {
    if (quiet) { peekData = null; banners = []; alertOpen = false }
    else if (alertData && autoOpen && !typing && !expanded && !deferInput(alertData)) alertOpen = true
  }
  Timer {
    id: peekTimer
    interval: root.peekData && root.peekData.transient ? 1450 : 5500
    onTriggered: if (!bodyHover.hovered || root.peekData && root.peekData.transient) root.peekData = null; else restart()
  }

  // ------------------------------------------------------------ bar center
  // The middle of the bar belongs to the island: whatever lands there is
  // moved out (bin/island-bar-guard), so nothing ever sits under the island.

  WatchedFile { id: shellConfig; path: Quickshell.env("HOME") + "/.config/omarchy/shell.json" }
  readonly property string centerSignature: {
    var c = Model.parseJson(shellConfig.text)
    var lay = c && c.bar && c.bar.layout ? c.bar.layout : {}
    return JSON.stringify([lay.centerBegin || [], lay.center || [], lay.centerEnd || []].map(function(list) {
      return list.map(function(e) { return typeof e === "string" ? e : (e && e.id) || "" })
    }))
  }
  onCenterSignatureChanged: if (opt("guardCenter", true) !== false) guardTimer.restart()
  Timer {
    id: guardTimer
    interval: 1500
    onTriggered: if (!guardProc.running) guardProc.running = true
  }
  Process {
    id: guardProc
    command: [root.pluginDir + "/bin/island-bar-guard"]
    stdout: StdioCollector {
      onStreamFinished: {
        var moved = Model.parseJson(this.text)
        if (!Array.isArray(moved)) return
        var shown = moved.filter(function(m) { return m && m.id !== "neger7lost.island" && !m.absorbed })
        if (!shown.length) return
        root.showPeek({ level: "bar", name: "", color: root.accent, icon: "", under: "",
          titleKey: "bar.moved", title: "", message: shown.map(function(m) { return Model.clean(m.id, 40) }).join(", "),
          project: "", key: "", host: "" })
      }
    }
  }

  // ------------------------------------------------------------ sound

  property real lastSound: 0
  function ring(kind) {
    if (!soundOn || quiet) return
    var choice = opt("tone", "auto")
    if (["done","attention","server"].indexOf(choice) >= 0) kind = choice
    var t = Date.now()
    if (t - lastSound < 1200) return
    lastSound = t
    Quickshell.execDetached(["pw-play", "--volume", String(volume), pluginDir + "/assets/sounds/" + kind + ".wav"])
  }

  // ------------------------------------------------------------ IPC

  ShellIpc {
    target: "island"
    function toggle(): string {
      if (root.mode === "compact" || root.mode === "peek" || root.preview) root.expand("")
      else { root.collapse(); root.dismissAlert() }
      return "ok"
    }
    function open(which: string): string {
      root.expand(which)
      return "ok"
    }
    function close(): string { root.collapse(); root.alertOpen = false; return "ok" }
    function dismiss(): string { root.dismissAlert(); return "ok" }
    function go(): string { root.goToAlert(); return "ok" }
    // Answer the permission card from a keybinding.
    function allow(): string { return root.answerAlert("allow", "") ? "ok" : "none" }
    function always(): string { return root.answerAlert("always", "") ? "ok" : "none" }
    function deny(): string { return root.answerAlert("deny", "") ? "ok" : "none" }
    function timer(seconds: string): string { timer.startTimer(Number(seconds) || 300); return "ok" }
    function stopwatch(): string { timer.startStopwatch(); return "ok" }
    function stopTimer(): string { timer.stop(); return "ok" }
    function refreshStatus(): string { status.refresh(); return "ok" }
    // Answer a one-question card with option N (1-based).
    function pick(n: string): string { return root.pickOption(Number(n) - 1) ? "ok" : "none" }
    // Preview: island test permission | input | done | error | server
    function test(kind: string): string {
      if (kind === "bt") {
        root.showPeek({ level: "bt", name: root.headsetName || "Headphones", color: root.accent, icon: "", under: "",
          titleKey: "bt.connected", message: root.tr("bt.battery").arg(root.headsetBattery >= 0 ? root.headsetBattery : 80), project: "", key: "", host: "" })
        return "ok"
      }
      if (kind === "question") {
        agents.fresh({ seq: -1, key: "", agent: "claude", host: "terminal", level: "input", quiet: false,
          message: "Which framework should the dashboard use?", project: "my-plugins", at: Date.now() })
        return "ok"
      }
      if (kind === "server") {
        vps.changed({ name: "demo-vps", host: "root@203.0.113.7" }, "disk", { ok: true })
        return "ok"
      }
      if (kind === "prayer" || kind === "prayer-soon") {
        var np = today.nextPrayer || { name: "Asr", time: "15:42", at: Date.now() + 12 * 60000 }
        if (kind === "prayer") today.prayerTime(np)
        else today.prayerSoon(Object.assign({}, np, { at: Date.now() + 12 * 60000 }))
        return "ok"
      }
      if (kind === "event") {
        root.calendarPeek({ title: "Design review", color: "#a78bfa", location: "Room 4", link: "", start: Date.now() + 5 * 60000 }, 5 * 60000)
        return "ok"
      }
      if (kind === "battery") { battery.pluggedChanged(true, 84); return "ok" }
      if (kind === "unplug") { battery.pluggedChanged(false, 84); return "ok" }
      if (kind === "low") { battery.lowBattery(14, false); return "ok" }
      if (kind === "profile") { battery.powerProfileChanged("performance", 84); return "ok" }
      var level = ["permission", "input", "done", "error"].indexOf(kind) >= 0 ? kind : "permission"
      agents.fresh({ seq: -1, key: "", agent: "claude", host: "terminal", level: level, quiet: false,
        message: level === "permission" ? "Bash: rm -rf ./build && npm run build" : "Refactored the parser and all tests pass.",
        project: "my-plugins", at: Date.now() })
      return "ok"
    }
    function state(): string {
      return JSON.stringify({ mode: root.mode, page: root.page, agents: agents.agents.length,
        media: !root.player ? "none" : root.musicPlaying ? "playing" : "paused", primary: root.primary.kind, queued: root.pending.length, history: root.history.length, attention: !!agents.attentionAgent, servers: root.servers.length, health: vps.worstHealth })
    }
    function progress(kind: string, id: string, percent: string): string { return activity.report(kind, id, Number(percent)) }
    function nextAlert(): string { root.advanceAlert(true); return "ok" }
    function ping(): string { return "ok" }
  }

  // ------------------------------------------------------------ geometry

  readonly property var targetScreen: {
    var list = Quickshell.screens.filter(function(s) { return s.name && s.name !== "FALLBACK" })
    if (list.length === 0) return null
    var want = String(opt("screen", ""))
    if (!want && Hyprland.focusedMonitor) want = Hyprland.focusedMonitor.name
    for (var i = 0; i < list.length; i++) if (list[i].name === want) return list[i]
    return list[0]
  }
  readonly property var targetMonitor: {
    var mons = Hyprland.monitors.values
    for (var i = 0; i < mons.length; i++) if (targetScreen && mons[i].name === targetScreen.name) return mons[i]
    return Hyprland.focusedMonitor
  }
  readonly property int barHeight: {
    var forced = Number(opt("compactHeight", 0))
    if (forced > 0) return Math.max(22, Math.min(80, Math.round(forced)))
    var o = targetMonitor && targetMonitor.lastIpcObject
    var top = o && o.reserved ? Number(o.reserved[1]) : 0
    return top > 12 && top < 80 ? top : 26
  }
  readonly property int compactHeight: barHeight + 2
  readonly property bool fullscreen: {
    var m = targetMonitor
    return !!(m && m.activeWorkspace && m.activeWorkspace.hasFullscreen)
  }

  Component.onCompleted: Hyprland.refreshMonitors()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var n = event ? String(event.name) : ""
      if (n === "fullscreen") Hyprland.refreshWorkspaces()
      else if (n === "monitoradded" || n === "configreloaded") Hyprland.refreshMonitors()
    }
  }

  readonly property real targetWidth: mode === "expanded" ? Style.space(468)
    : mode === "alert" ? Style.space(420)
    : mode === "preview" ? Style.space(322)
    : mode === "peek" ? Style.space(360)
    : compactWidth + (hoverGrow ? Style.space(12) : 0)
  property bool hoverGrow: false
  readonly property real targetHeight: mode === "expanded" ? expandedView.implicitHeight
    : mode === "alert" ? alertView.implicitHeight
    : mode === "preview" ? Style.space(78)
    : mode === "peek" ? peekView.implicitHeight
    : compactHeight
  readonly property bool displayed: win.visible
  readonly property bool movingCover: fly.running && page === "media"
  readonly property real bounce: Model.num(opt("bounce", 0.65), 0, 1.6, 0.65)
  function motionTime(ms) { return Style.duration(Math.round(ms * Model.num(opt("motion", 1), 0, 2, 1))) }
  readonly property real targetRadius: Math.min(targetHeight / 2, Style.space(Model.num(opt("radius", 24), 4, 40, 24)))

  // A little push when something arrives, so the eye goes there.
  function nudge() { Qt.callLater(function() { if (root.mode === "compact") nudgeAnim.restart() }) }

  // ------------------------------------------------------------ window

  PanelWindow {
    id: win

    screen: root.targetScreen
    visible: !!root.targetScreen && !(root.hideOnFullscreen && root.fullscreen && root.mode !== "alert")

    anchors { top: true; left: true; right: true }
    implicitHeight: Math.max(Style.space(660), Math.min(root.targetScreen ? root.targetScreen.height - Style.space(24) : Style.space(900),
      root.targetHeight + Style.space(60)))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    WlrLayershell.namespace: "neger7lost-island"
    WlrLayershell.layer: WlrLayer.Overlay
    // Never exclusive: the island never takes your keyboard away from your apps.
    WlrLayershell.keyboardFocus: (root.mode === "expanded" || root.mode === "alert") ? WlrKeyboardFocus.OnDemand
      : WlrKeyboardFocus.None

    // Opened by you: a click anywhere outside closes it (like any popup).
    // An alert that opened by itself doesn't grab, so it never interrupts typing.
    HyprlandFocusGrab {
      id: grab
      windows: [win]
      active: root.mode === "expanded" && !root.shelfOpen && win.visible
      onCleared: if (root.mode === "expanded" && !root.shelfOpen) root.collapse()
    }

    // Only the island takes the pointer; the rest of the strip is click-through.
    mask: Region {
      item: body
      Region { item: rightBubble.visible ? rightBubble : null; intersection: Intersection.Combine }
      Region { item: leftBubble.visible ? leftBubble : null; intersection: Intersection.Combine }
    }

    Shortcut { sequence: "Y"; enabled: !alertView.editing && root.mode === "alert" && root.cardTouched && !!root.alertRequest && root.alertRequest.kind !== "question"; onActivated: root.answerAlert("allow", root.shownRequestId) }
    Shortcut { sequence: "A"; enabled: !alertView.editing && root.mode === "alert" && root.cardTouched && !!root.alertRequest && root.alertRequest.kind !== "question"; onActivated: root.answerAlert("always", root.shownRequestId) }
    Shortcut { sequence: "N"; enabled: !alertView.editing && root.mode === "alert" && root.cardTouched && !!root.alertRequest && root.alertRequest.kind !== "question"; onActivated: root.answerAlert("deny", root.shownRequestId) }
    Shortcut { sequence: "T"; enabled: root.mode === "alert" && !alertView.editing; onActivated: root.goToAlert() }
    Repeater {
      model: 6
      Item {
        Shortcut {
          sequence: String(index + 1)
          enabled: !alertView.editing && root.mode === "alert" && root.cardTouched && !!root.alertRequest && root.alertRequest.kind === "question"
          onActivated: root.pickOption(index)
        }
      }
    }

    Shortcut {
      sequence: "Escape"
      onActivated: {
        if (root.typing) { root.typing = false; return }
        if (root.mode === "alert") root.dismissAlert()
        else root.collapse()
      }
    }

    Item {
      id: stage
      anchors.fill: parent

      property real nudgeScale: 1
      transform: Scale {
        origin.x: stage.width / 2
        origin.y: 0
        xScale: stage.nudgeScale
        yScale: stage.nudgeScale
      }

      SequentialAnimation {
        id: nudgeAnim
        NumberAnimation { target: stage; property: "nudgeScale"; to: 1.03; duration: Style.duration(110); easing.type: Easing.OutCubic }
        NumberAnimation { target: stage; property: "nudgeScale"; to: 1.0; duration: Style.duration(170); easing.type: Easing.OutCubic }
      }

      Bubble {
        id: rightBubble
        island: root
        side: 1
        size: root.compactHeight - 2
        anchorX: body.x + body.width
        activity: root.rightActivity
      }

      Bubble {
        id: leftBubble
        island: root
        side: -1
        size: root.compactHeight - 2
        anchorX: body.x
        activity: root.leftActivity
      }

      // Attention glow: the outline, drawn wider and softer in the agent's
      // color, breathing while it waits for you.
      Item {
        id: glow
        anchors.fill: parent
        readonly property bool music: root.mode === "expanded" && root.page === "media" && !!root.player
        readonly property bool on: music || root.mode === "alert"
          || (root.mode === "compact" && !!agents.attentionAgent)
        // Amber while something waits on you, red for a failure or a server.
        readonly property color tint: music ? root.artColor : root.mode === "alert" && root.alertData
          && (root.alertData.level === "error" || root.alertData.level === "server") ? root.bad : root.warn
        visible: on
        opacity: 0.7

        SequentialAnimation on opacity {
          running: win.visible && glow.on && !glow.music && Style.duration(100) > 0
          loops: Animation.Infinite
          OpacityAnimator { from: 0.25; to: 1; duration: 900; easing.type: Easing.InOutSine }
          OpacityAnimator { from: 1; to: 0.25; duration: 900; easing.type: Easing.InOutSine }
        }

        Repeater {
          model: [{ w: 14, a: 0.10 }, { w: 8, a: 0.18 }, { w: 3, a: 0.9 }]
          NotchShape {
            anchors.fill: parent
            bodyX: body.x; bodyWidth: body.width; bodyHeight: body.height
            radius: body.radius; ear: body.ear
            stroke: Qt.rgba(glow.tint.r, glow.tint.g, glow.tint.b, modelData.a * (glow.music ? 0.42 : 1))
            strokeWidth: modelData.w
          }
        }
      }

      // Shadow so the open island reads over busy windows.
      Repeater {
        model: root.mode === "compact" ? [] : [{ d: 10, a: 0.10 }, { d: 5, a: 0.16 }, { d: 2, a: 0.22 }]
        NotchShape {
          anchors.fill: parent
          bodyX: body.x - modelData.d; bodyWidth: body.width + modelData.d * 2; bodyHeight: body.height + modelData.d
          radius: body.radius + modelData.d; ear: 0
          fill: Qt.rgba(0, 0, 0, modelData.a)
        }
      }

      NotchShape {
        id: fillShape
        anchors.fill: parent
        bodyX: body.x; bodyWidth: body.width; bodyHeight: body.height
        radius: body.radius; ear: body.ear
        fill: root.islandColor
      }

      NotchShape {
        anchors.fill: parent
        bodyX: body.x; bodyWidth: body.width; bodyHeight: body.height
        radius: body.radius; ear: body.ear
        stroke: Qt.rgba(1, 1, 1, root.mode === "compact" ? 0.07 : 0.12)
        strokeWidth: 1
      }

      Item {
        id: body
        readonly property real ear: Style.space(8)
        property real radius: root.targetRadius

        width: root.targetWidth
        height: root.targetHeight
        x: Math.round((stage.width - width) / 2)
        y: 0
        clip: true

        readonly property bool growing: root.mode !== "compact"
        Behavior on width {
          NumberAnimation { duration: root.motionTime(body.growing ? 285 : 205); easing.type: Easing.OutBack; easing.overshoot: root.bounce }
        }
        Behavior on height {
          NumberAnimation { duration: root.motionTime(body.growing ? 285 : 205); easing.type: Easing.OutBack; easing.overshoot: root.bounce }
        }
        Behavior on radius {
          NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic }
        }

        HoverHandler {
          id: bodyHover
          onHoveredChanged: {
            var skipHover = root.primary.kind === "music"
            root.hoverGrow = hovered && root.mode === "compact" && !skipHover
            if (hovered) { collapseTimer.stop(); if (root.mode === "compact" && !skipHover) hoverTimer.restart() }
            else if (root.preview) root.preview = false
            else if (root.mode === "expanded" && !root.typing) collapseTimer.restart()
          }
        }

        Timer {
          id: collapseTimer
          interval: root.collapseDelay
          onTriggered: if (!bodyHover.hovered && !root.typing && !root.shelfOpen && !fileDrop.containsDrag) root.collapse()
        }

        // Clicks on the closed island (views put their own buttons above).
        MouseArea {
          anchors.fill: parent
          enabled: root.mode === "compact" || root.mode === "peek" || root.mode === "preview"
          acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(e) {
            if (e.button === Qt.MiddleButton) {
              if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
              return
            }
            if (e.button === Qt.RightButton) { root.expand("servers"); return }
            if (root.mode === "peek" && root.peekData) {
              var pd = root.peekData
              root.peekData = null
              // Like a notification: the click goes to what the banner is about.
              if (pd.link && /^https:\/\//.test(pd.link)) { Quickshell.execDetached(["xdg-open", pd.link]); return }
              if (pd.level === "track" && root.player && root.player.canRaise) { root.player.raise(); return }
              if (pd.level === "privacy" && pd.appPid > 0) {
                Quickshell.execDetached(["bash", root.pluginDir + "/bin/island-focus", "terminal", "0", String(pd.appPid)])
                return
              }
              if (pd.level === "server" || pd.level === "recovered") root.selectedServer = pd.project || ""
              if (pd.page) { root.expand(pd.page); return }
              if (pd.level === "done" || pd.level === "error") { agents.focusSession(agents.findSession(pd.key) || { host: pd.host }); return }
              var pages = { timer: "timer", bt: "media", btlow: "media", track: "media", recovered: "servers", bar: "plugins" }
              if (pages[pd.level]) { root.expand(pages[pd.level]); return }
              if (String(pd.level).indexOf("battery") === 0) return   // nothing to open; the click just closes it
            }
            if (root.alertData && !root.alertOpen && !root.sharing) { root.alertOpen = true; return }
            // Looking at a meeting pill: take it away and open the calendar on it.
            if (root.primary.kind === "event") { root.dismissedMeeting = root.meetingKey(root.primary.event); root.expand("calendar"); return }
            if (root.primary.kind === "music") { root.expand("media"); return }
            root.expand(agents.attentionAgent ? "ai" : "")
          }
          onWheel: function(w) {
            // Only while something plays: scrolling over the bar shouldn't
            // change the volume by accident.
            if (root.primary.kind === "music") root.adjustVolume(w.angleDelta.y > 0 ? 0.05 : -0.05)
          }
        }

        DragHandler {
          target: null
          enabled: root.mode === "compact" || root.mode === "peek" || root.mode === "preview"
          property point travel
          onActiveTranslationChanged: if (active) travel = activeTranslation
          onActiveChanged: {
            if (active) { travel = Qt.point(0,0); return }
            if (travel.y > Style.space(32)) root.expand(root.primary.kind === "music" ? "media" : "home")
            else if (travel.x > Style.space(44)) root.expand("history")
            else if (travel.x < -Style.space(44) || travel.y < -Style.space(24)) root.peekData = null
          }
        }
        FileDrop {
          id: fileDrop
          anchors.fill: parent
          z: 100
          enabled: !root.alertOpen && (!root.sharing || root.shelfOpen)
          addFiles: function(data) { return root.dropFiles(data) }
          Rectangle {
            anchors.fill: parent
            radius: Math.min(height / 2, Style.space(24))
            visible: fileDrop.containsDrag
            color: "#cc101012"
            border.color: root.accent
            border.width: 2
            PlainText {
              anchors.centerIn: parent
              text: parent.width < Style.space(140) ? "+" : root.tr("shelf.drop")
              font.bold: true
            }
          }
        }
        PreviewView {
          island: root
          width: Style.space(322); height: Style.space(78)
          anchors.horizontalCenter: parent.horizontalCenter
          visible: root.mode === "preview"
        }
        CompactView {
          id: compactView
          island: root
          width: root.compactWidth
          height: root.compactHeight
          anchors.horizontalCenter: parent.horizontalCenter
          shown: root.mode === "compact"
        }

        PeekView {
          id: peekView
          island: root
          info: root.peekData
          width: Style.space(360)
          anchors.horizontalCenter: parent.horizontalCenter
          shown: root.mode === "peek"
        }

        AlertView {
          id: alertView
          island: root
          info: root.alertData
          width: Style.space(420)
          anchors.horizontalCenter: parent.horizontalCenter
          shown: root.mode === "alert"
        }

        ExpandedView {
          id: expandedView
          island: root
          width: Style.space(468)
          anchors.horizontalCenter: parent.horizontalCenter
          shown: root.mode === "expanded"
        }
        // Interpolate in body coordinates so the cover follows the moving notch.
        Artwork {
          id: flyingArt
          color: "transparent"
          radius: Style.space(4 + 10 * progress)
          visible: root.movingCover && root.mode === "expanded"
          property real progress: 0
          readonly property real startSize: compactView.iconSize * (root.musicPlaying ? 1 : 0.86)
          readonly property real endSize: Style.space(96) * (root.musicPlaying ? 1 : 0.88)
          width: startSize + (endSize - startSize) * progress
          height: width
          x: (1 - progress) * (compactView.x + compactView.pad + compactView.iconSize * 0.65)
            + progress * (expandedView.x + expandedView.pad + Style.space(60)) - width / 2
          y: (1 - progress) * root.compactHeight / 2
            + progress * (root.compactHeight + Style.space(100)) - height / 2
          Image {
            anchors.fill: parent
            source: flyingArt.visible && root.player ? root.player.trackArtUrl : ""
            sourceSize.width: 240; sourceSize.height: 240
            fillMode: Image.PreserveAspectCrop
          }
          NumberAnimation on progress {
            id: fly
            running: false
            from: 0; to: 1; duration: root.motionTime(285); easing.type: Easing.OutCubic
          }
        }
      }
    }
  }
}
