import QtQuick
import Quickshell.Services.UPower

// Watches AC plug/unplug, low battery, and power-profile switches so the
// island can show a smooth animated banner and chime. Purely reactive on
// UPower + PowerProfiles (no polling).
Item {
  id: root

  readonly property var dev: UPower.displayDevice
  readonly property bool present: !!(dev && dev.isPresent)
  readonly property bool onBattery: UPower.onBattery
  readonly property int percent: present ? Math.max(0, Math.min(100, Math.round(dev.percentage * 100))) : -1
  readonly property string profile: {
    switch (PowerProfiles.profile) {
      case PowerProfile.PowerSaver: return "power-saver"
      case PowerProfile.Performance: return "performance"
      default: return "balanced"
    }
  }

  signal pluggedChanged(bool plugged, int percent)
  signal lowBattery(int percent, bool critical)
  signal powerProfileChanged(string profile, int percent)

  property bool ready: false
  property bool lastOnBattery: false
  property string lastProfile: ""
  property int lastLowTier: 0   // 0 normal, 1 <=20%, 2 <=10%

  Timer {
    id: startupGuard
    interval: 1500
    running: true
    onTriggered: {
      root.lastOnBattery = root.onBattery
      root.lastProfile = root.profile
      if (root.onBattery && root.percent >= 0)
        root.lastLowTier = root.percent <= 10 ? 2 : root.percent <= 20 ? 1 : 0
      root.ready = true
    }
  }

  Timer {
    id: plugDebounce
    interval: 250
    onTriggered: {
      if (!root.ready || !root.present) return
      if (root.onBattery === root.lastOnBattery) return
      root.lastOnBattery = root.onBattery
      if (!root.onBattery) root.lastLowTier = 0
      root.pluggedChanged(!root.onBattery, root.percent)
    }
  }

  onOnBatteryChanged: if (ready) plugDebounce.restart()

  onProfileChanged: {
    if (!ready || !present) return
    if (profile === lastProfile) return
    lastProfile = profile
    root.powerProfileChanged(profile, percent)
  }

  onPercentChanged: {
    if (!ready || !present || percent < 0) return
    if (!onBattery) {
      if (percent > 25) lastLowTier = 0
      return
    }
    var tier = percent <= 10 ? 2 : percent <= 20 ? 1 : 0
    if (tier > lastLowTier) {
      lastLowTier = tier
      root.lowBattery(percent, tier === 2)
    } else if (percent > 25) {
      lastLowTier = 0
    }
  }
}
