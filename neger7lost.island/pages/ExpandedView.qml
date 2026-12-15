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
  readonly property var catalog: [
    { id: "home", glyph: "\u{F02DC}", label: island.tr("tab.home") },
    { id: "calendar", glyph: "\u{F00ED}", label: island.tr("tab.calendar") },
    { id: "ai", glyph: "\u{F06A9}", label: island.tr("tab.ai") },
    { id: "media", glyph: "\u{F075A}", label: island.tr("tab.media") },
    { id: "servers", glyph: "\u{F048B}", label: island.tr("tab.servers") },
    { id: "prayer", glyph: "\u{F1827}", label: island.tr("tab.prayer") },
    { id: "weather", glyph: "\u{F0595}", label: island.tr("tab.weather") },
    { id: "timer", glyph: "\u{F051F}", label: island.tr("tab.timer") },
    { id: "shelf", glyph: "\u{F0256}", label: island.tr("tab.shelf") },
    { id: "plugins", glyph: "\u{F0A66}", label: island.tr("tab.plugins") },
    { id: "history", glyph: "\u{F02DA}", label: island.tr("tab.history") },
    { id: "settings", glyph: "\u{F0493}", label: island.tr("tab.settings") }
  ]
  readonly property var allTabs: island.tabOrder.map(function(id) {
    return root.catalog.find(function(t) { return t.id === id })
  })
  readonly property var tabs: allTabs
  readonly property real pageHeight: loader.item ? loader.item.implicitHeight : 0
  // The page is scrolled when it's taller than the screen allows.
  readonly property real maxPages: (island.targetScreen ? island.targetScreen.height : Style.space(900)) - Style.space(170)
  readonly property real pagesHeight: Math.min(pageHeight, maxPages)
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
            visible: false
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
    color: "transparent"

    // Inactive tabs are just their icon; the open one also shows its name.
    // Long-press and drag any icon to reorder tabs like on Android.
    readonly property real narrow: Style.space(29)
    readonly property real wide: width - Style.space(6) - narrow * (root.catalog.length - 1)
    property string draggingId: ""
    property var draftOrder: []
    property real dragX: 0
    readonly property var liveOrder: draggingId !== "" && draftOrder.length ? draftOrder : root.island.tabOrder
    readonly property int idx: {
      var i = liveOrder.indexOf(root.island.page)
      return i >= 0 ? i : 0
    }
    function slotX(slot) {
      var pad3 = Style.space(3)
      return slot <= idx ? pad3 + slot * narrow : pad3 + (slot - 1) * narrow + wide
    }
    function slotAt(px) {
      var pad3 = Style.space(3)
      var activeX = pad3 + idx * narrow
      var s = px < activeX ? Math.floor((px - pad3) / narrow)
        : px < activeX + wide ? idx
        : idx + 1 + Math.floor((px - (activeX + wide)) / narrow)
      return Math.max(0, Math.min(liveOrder.length - 1, s))
    }

    Rectangle {
      id: selection
      x: tabStrip.slotX(tabStrip.idx)
      y: Style.space(3)
      width: tabStrip.wide
      height: tabStrip.height - Style.space(6)
      radius: height / 2
      color: "#252529"
      Behavior on x { NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    }

    Item {
      anchors.fill: parent
      Repeater {
        model: root.catalog
        Item {
          id: tab
          readonly property bool active: root.island.page === modelData.id
          readonly property bool dragging: tabStrip.draggingId === modelData.id
          readonly property int slot: Math.max(0, tabStrip.liveOrder.indexOf(modelData.id))
          x: dragging ? Math.max(0, Math.min(tabStrip.width - width, tabStrip.dragX - width / 2)) : tabStrip.slotX(slot)
          z: dragging ? 10 : active ? 2 : 1
          width: active ? tabStrip.wide : tabStrip.narrow
          height: tabStrip.height
          scale: dragging ? 1.15 : 1.0
          Behavior on x { enabled: !tab.dragging; NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
          Behavior on width { NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
          Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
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
                color: tab.dragging ? root.island.accent : (tab.active || tabMouse.containsMouse ? root.island.textColor : root.island.subtle)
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
              width: Math.min(implicitWidth, Math.max(0, tabStrip.wide - tabIcon.implicitWidth - Style.space(18)))
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            pressAndHoldInterval: 300
            property bool dragged: false
            cursorShape: tab.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            onPressed: dragged = false
            onPressAndHold: function(e) {
              dragged = true
              tabStrip.draftOrder = root.island.tabOrder.slice()
              tabStrip.dragX = tab.x + e.x
              tabStrip.draggingId = modelData.id
            }
            onPositionChanged: function(e) {
              if (!tab.dragging) return
              var px = tab.x + e.x
              tabStrip.dragX = px
              var from = tabStrip.draftOrder.indexOf(modelData.id)
              var to = tabStrip.slotAt(px)
              if (from >= 0 && to !== from) {
                var next = tabStrip.draftOrder.slice()
                next.splice(to, 0, next.splice(from, 1)[0])
                tabStrip.draftOrder = next
              }
            }
            onReleased: {
              if (tab.dragging) {
                var order = tabStrip.draftOrder.slice()
                tabStrip.draggingId = ""
                tabStrip.draftOrder = []
                root.island.layoutOption("tabOrder", order)
              }
            }
            onCanceled: {
              dragged = false
              tabStrip.draggingId = ""
              tabStrip.draftOrder = []
            }
            onClicked: {
              if (dragged) { dragged = false; return }
              root.island.page = modelData.id
            }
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
    contentHeight: root.pageHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    Loader {
      id: loader
      width: pagesFlick.width
      active: root.shown || root.visible
      readonly property var names: ({ more:"More", shelf:"Shelf", home: "Home", ai: "Agents", media: "Music", timer: "Timer", calendar: "Calendar",
        prayer: "Prayer", weather: "Weather", servers: "Servers", plugins: "Plugins", settings: "Settings", history: "History" })
      function loadPage() {
        pagesFlick.contentY = 0
        root.island.typing = false
        var opts = { island: root.island }
        if (root.island.page === "more") {
          opts.items = root.allTabs.slice(5)
          opts.allItems = root.allTabs
        }
        setSource(Qt.resolvedUrl((names[root.island.page] || "Home") + "Page.qml"), opts)
      }
      Component.onCompleted: loadPage()
      Connections {
        target: root.island
        function onPageChanged() { loader.loadPage() }
      }
      onLoaded: entrance.restart()
      ParallelAnimation {
        id: entrance
        NumberAnimation { target: loader; property: "opacity"; from: 0; to: 1; duration: root.island.motionTime(160) }
        NumberAnimation { target: loader; property: "y"; from: Style.space(7); to: 0; duration: root.island.motionTime(200); easing.type: Easing.OutCubic }
      }
    }
  }

  Shortcut {
    sequence: "Ctrl+K"
    enabled: root.shown
    onActivated: root.island.page = "more"
  }

  // Scroll over the tab strip to switch tabs.
  WheelHandler {
    target: null
    acceptedDevices: PointerDevice.Mouse
    onWheel: function(e) {
      if (e.y > tabStrip.y + tabStrip.height + Style.space(6)) return
      var ids = root.allTabs.map(function(t) { return t.id })
      var i = ids.indexOf(root.island.page)
      i = (i + (e.angleDelta.y < 0 ? 1 : -1) + ids.length) % ids.length
      root.island.page = ids[i]
    }
  }
}
