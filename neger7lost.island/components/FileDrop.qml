import QtQuick

DropArea {
  id: root
  required property var addFiles

  // Some Wayland sources advertise only MIME names until the drop.
  function format(event) {
    var types = event.formats
    for (var wanted of ["text/uri-list", "x-special/gnome-copied-files", "x-special/gnome-icon-list", "text/plain"]) {
      for (var type of types)
        if (type.split(";")[0].toLowerCase() === wanted) return type
    }
    return ""
  }
  function negotiate(event) {
    // A shortcut must never authorize the source to delete the original.
    if (event.supportedActions & Qt.CopyAction) event.accept(Qt.CopyAction)
    else if (event.supportedActions & Qt.LinkAction) event.accept(Qt.LinkAction)
    else event.accepted = false
  }
  onEntered: function(event) {
    if (!format(event) && !event.hasUrls) event.accepted = false
    else negotiate(event)
  }
  onPositionChanged: function(event) { negotiate(event) }
  onDropped: function(event) {
    negotiate(event)
    if (!event.accepted) return
    var type = format(event)
    var data = type ? event.getDataAsString(type) : ""
    if (!data && event.hasUrls) data = Array.from(event.urls, String).join("\n")
    if (!root.addFiles(data)) event.accepted = false
  }
}
