import QtQuick
import Quickshell.Io
import "../IslandModel.js" as Model

// Prayer times, the weather and world clocks (bin/island-today, every 10
// minutes; it caches, so the network is touched about once a day for prayer
// times and every 30 minutes for the weather). Rings when a prayer's time comes.
Item {
  id: root

  property string pluginDir: ""
  property bool prayerOn: true
  property bool weatherOn: true
  property var cities: []          // [{ name, zone }]
  property real now: Date.now()

  property var info: ({ prayer: null, weather: null, weatherCity: "", zones: {} })
  readonly property var prayer: info.prayer
  readonly property var weather: info.weather
  readonly property var schedule: prayer && prayer.ok ? Model.prayerSchedule(prayer.timings, now) : null
  readonly property var nextPrayer: schedule ? schedule.next : null
  readonly property real prayerIn: nextPrayer ? nextPrayer.at - now : -1

  // World clocks: "HH:mm" per city, from the UTC offsets the script computed.
  readonly property var clocks: {
    var out = []
    for (var i = 0; i < cities.length; i++) {
      var off = info.zones[cities[i].zone]
      if (off === undefined) continue
      var d = new Date(now + off * 60000)
      var h = d.getUTCHours(), m = d.getUTCMinutes()
      var diff = off + new Date(now).getTimezoneOffset()   // minutes ahead of you
      out.push({ name: cities[i].name, hours: h, diff: diff, text: (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m })
    }
    return out
  }

  signal prayerTime(var p)
  // Once per prayer, `soonMinutes` before it: a short banner instead of
  // taking over the clock for the whole quarter hour.
  signal prayerSoon(var p)
  property int soonMinutes: 15

  function refresh() { if (!proc.running) proc.running = true }

  Process {
    id: proc
    command: {
      var c = [root.pluginDir + "/bin/island-today"]
      if (root.prayerOn) c.push("--prayer")
      if (root.weatherOn) c.push("--weather")
      var zones = root.cities.map(function(x) { return x.zone }).filter(function(z) { return /^[A-Za-z_]+(\/[A-Za-z0-9_+-]+){0,2}$/.test(z) })
      if (zones.length) { c.push("--zones"); c.push(zones.join(",")) }
      return c
    }
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseToday(this.text)
        if (d.prayer || d.weather || Object.keys(d.zones).length) root.info = d
      }
    }
  }

  Timer {
    interval: 600000
    repeat: true
    running: root.pluginDir !== ""
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
  onCitiesChanged: Qt.callLater(refresh)

  // Prayer time: once per prayer per day.
  property var rang: ({})
  Timer {
    interval: 15000
    repeat: true
    running: root.prayerOn
    onTriggered: {
      root.now = Date.now()
      var s = root.schedule
      if (!s) return
      for (var i = 0; i < s.list.length; i++) {
        var p = s.list[i]
        if (p.sunrise) continue
        var key = new Date(p.at).toDateString() + p.name
        if (root.now >= p.at && root.now - p.at < 120000 && !root.rang[key]) {
          var r = Object.assign({}, root.rang); r[key] = true; root.rang = r
          root.prayerTime(p)
        }
        var left = p.at - root.now
        if (root.soonMinutes > 0 && left > 90000 && left <= root.soonMinutes * 60000 && !root.rang["soon" + key]) {
          var r2 = Object.assign({}, root.rang); r2["soon" + key] = true; root.rang = r2
          root.prayerSoon(p)
        }
      }
    }
  }
}
