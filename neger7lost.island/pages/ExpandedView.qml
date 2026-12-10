import QtQuick
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// The open island: a tab strip and the page under it.
Item {
  id: root
  property var island
  property bool shown: false

  readonly property int pad: Style.space(14)
  // In the order you reach for them: the overview, your agents, what's
  // playing, then time (timer, calendar, prayer), the weather, your servers.
  readonly property var tabs: [
    { id: "home", glyph: "\u{F02DC}", label: island.tr("tab.home") },
    { id: "calendar", glyph: "\u{F00ED}", label: island.tr("tab.calendar") },
    { id: "ai", glyph: "\u{F06A9}", label: island.tr("tab.ai") },
    { id: "media", glyph: "\u{F075A}", label: island.tr("tab.media") },
    { id: "servers", glyph: "\u{F048B}", label: island.tr("tab.servers") },
    { id: "prayer", glyph: "\u{F1827}", label: island.tr("tab.prayer") },
    { id: "weather", glyph: "\u{F0595}", label: island.tr("tab.weather") },
    { id: "timer", glyph: "\u{F051F}", label: island.tr("tab.timer") },
    { id: "plugins", glyph: "\u{F0A66}", label: island.tr("tab.plugins") }
  ]
  readonly property Item current: island.page === "ai" ? aiPage
    : island.page === "media" ? mediaPage
    : island.page === "timer" ? timerPage
    : island.page === "calendar" ? calendarPage
    : island.page === "prayer" ? prayerPage
    : island.page === "weather" ? weatherPage
    : island.page === "servers" ? serversPage
    : island.page === "plugins" ? pluginsPage
    : homePage

  // The page is scrolled when it's taller than the screen allows.
  readonly property real maxPages: (island.targetScreen ? island.targetScreen.height : Style.space(900)) - Style.space(170)
  readonly property real pagesHeight: Math.min(current.implicitHeight, maxPages)
  implicitHeight: tabStrip.y + tabStrip.height + Style.space(10) + pagesHeight + pad
  height: implicitHeight

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { NumberAnimation { duration: Style.duration(root.shown ? 200 : 100); easing.type: Easing.OutCubic } }

  // ---------------------------------------------------------- top band
  // The part of the island over the bar: the time and date (and the weather)
  // stay in view whichever page is open. Click it to close the island.
  Item {
    id: topBand
    x: root.pad
    width: root.width - root.pad * 2
    height: island.compactHeight - Style.space(2)
    PlainText {
      anchors.centerIn: parent
      visible: root.island.page !== "home"
      font.bold: true
      font.pixelSize: Style.font.body
      text: {
        var isl = root.island
        var w = isl.todayService.weather
        var s = isl.clock.toLocaleString(isl.locale, isl.clockFormat)
        if (w) s += "   " + Model.weatherInfo(w.code, w.day).glyph + " " + w.temp + "°"
        return s
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.island.collapse()
    }
    // Who is using your camera / mic / screen / location, by name.
    Row {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(8)
      Repeater {
        model: root.island.privacyService.active.slice(0, 2)
        Row {
          spacing: Style.space(4)
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: Model.PRIVACY[modelData.kind].glyph
            color: Model.PRIVACY[modelData.kind].color
            font.pixelSize: Style.font.caption
          }
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.app
            color: Model.PRIVACY[modelData.kind].color
            font.pixelSize: Style.font.caption
            font.bold: true
            width: Math.min(implicitWidth, Style.space(70))
          }
        }
      }
    }
  }

  // ---------------------------------------------------------- tabs

  Rectangle {
    id: tabStrip
    x: root.pad
    y: island.compactHeight - Style.space(2)
    width: root.width - root.pad * 2
    height: Style.space(32)
    radius: height / 2
    color: Qt.rgba(1, 1, 1, 0.06)

    // Inactive tabs are just their icon; the open one also shows its name.
    readonly property real narrow: Style.space(34)
    readonly property real wide: width - Style.space(6) - narrow * (root.tabs.length - 1)
    readonly property int idx: {
      for (var i = 0; i < root.tabs.length; i++) if (root.tabs[i].id === root.island.page) return i
      return 0
    }

    Rectangle {
      id: selection
      x: Style.space(3) + tabStrip.idx * tabStrip.narrow
      y: Style.space(3)
      width: tabStrip.wide
      height: tabStrip.height - Style.space(6)
      radius: height / 2
      color: Qt.rgba(1, 1, 1, 0.13)
      Behavior on x { NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    }

    Row {
      x: Style.space(3)
      anchors.verticalCenter: parent.verticalCenter
      Repeater {
        model: root.tabs
        Item {
          id: tab
          readonly property bool active: root.island.page === modelData.id
          width: active ? tabStrip.wide : tabStrip.narrow
          height: tabStrip.height
          Behavior on width { NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
          readonly property color dot: {
            var isl = root.island
            // Amber: needs you. Red: failed. Faint: working (nothing to do).
            if (modelData.id === "ai" && isl.agentService.attentionAgent) return isl.warn
            if (modelData.id === "ai" && isl.agentService.agents.some(function(a) { return !!a.error })) return isl.bad
            if (modelData.id === "ai" && isl.agentService.workingAgents.length) return isl.subtle
            if (modelData.id === "media" && isl.musicPlaying) return isl.accent
            if (modelData.id === "timer" && isl.timerService.active) return isl.accent
            if (modelData.id === "calendar" && isl.calendarService.next && isl.calendarService.nextIn < 3600000) return isl.calendarService.next.color
            if (modelData.id === "prayer" && isl.todayService.prayerIn >= 0 && isl.todayService.prayerIn < 15 * 60000) return isl.prayerColor
            if (modelData.id === "servers" && isl.servers.length && isl.vpsService.hasData) return isl.healthColor(isl.vpsService.worstHealth)
            return "transparent"
          }

          Row {
            anchors.centerIn: parent
            spacing: tab.active ? Style.space(6) : 0
            // Live: a small badge on the icon's corner, clear of the label.
            Item {
              width: tabIcon.implicitWidth
              height: tabIcon.implicitHeight
              anchors.verticalCenter: parent.verticalCenter
              PlainText {
                id: tabIcon
                text: modelData.glyph
                color: tab.active || tabMouse.containsMouse ? root.island.textColor : root.island.subtle
                font.pixelSize: Style.font.subtitle
                anchors.centerIn: parent
              }
              Rectangle {
                visible: tab.dot !== "transparent"
                width: Style.space(4); height: width; radius: width / 2
                color: tab.dot
                anchors.right: parent.right
                anchors.rightMargin: -Style.space(2)
                anchors.top: parent.top
                anchors.topMargin: -Style.space(1)
              }
            }
            PlainText {
              visible: tab.active
              text: modelData.label
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.island.page = modelData.id
          }
        }
      }
    }
  }

  // ---------------------------------------------------------- pages

  Flickable {
    id: pagesFlick
    x: root.pad
    y: tabStrip.y + tabStrip.height + Style.space(10)
    width: root.width - root.pad * 2
    height: root.pagesHeight
    contentWidth: width
    contentHeight: root.current.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    Item {
    id: pages
    width: pagesFlick.width
    height: root.current.implicitHeight

    HomePage { id: homePage; island: root.island; width: parent.width; visible: root.current === homePage }
    AgentsPage { id: aiPage; island: root.island; width: parent.width; visible: root.current === aiPage }
    MusicPage { id: mediaPage; island: root.island; width: parent.width; visible: root.current === mediaPage }
    TimerPage { id: timerPage; island: root.island; width: parent.width; visible: root.current === timerPage }
    CalendarPage { id: calendarPage; island: root.island; width: parent.width; visible: root.current === calendarPage }
    PrayerPage { id: prayerPage; island: root.island; width: parent.width; visible: root.current === prayerPage }
    WeatherPage { id: weatherPage; island: root.island; width: parent.width; visible: root.current === weatherPage }
    ServersPage { id: serversPage; island: root.island; width: parent.width; visible: root.current === serversPage }
    PluginsPage { id: pluginsPage; island: root.island; width: parent.width; visible: root.current === pluginsPage }
    }

  }

  // Scroll over the tab strip to switch tabs.
  WheelHandler {
    target: null
    acceptedDevices: PointerDevice.Mouse
    onWheel: function(e) {
      if (e.y > tabStrip.y + tabStrip.height + Style.space(6)) return
      var ids = root.tabs.map(function(t) { return t.id })
      var i = ids.indexOf(root.island.page)
      i = (i + (e.angleDelta.y < 0 ? 1 : -1) + ids.length) % ids.length
      root.island.page = ids[i]
    }
  }
}
