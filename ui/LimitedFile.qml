import QtQuick
import Quickshell
import Quickshell.Io

// A small file, read again whenever it changes, with LimitedRead's limits. FileView only watches
// here: it would load a file of any size into the shell.
Scope {
  id: root

  property string path: ""
  property int limit: 64 * 1024
  signal complete(string text)
  signal missing()

  // start() leaves a running timer alone: a file that keeps changing is read now and then, not never.
  onPathChanged: soon.start()
  Component.onCompleted: soon.start()
  Timer {
    id: soon
    interval: 30
    onTriggered: {
      if (!root.path) return
      if (reader.running) { reader.again = true; return }
      reader.path = root.path
      reader.running = true
    }
  }

  FileView {
    id: watcher
    path: root.path
    watchChanges: true
    preload: false
    printErrors: false
    // Watch the new file first (reload() does not read without preload), then read it.
    onFileChanged: { reload(); soon.start() }
  }

  LimitedRead {
    id: reader
    property string path: ""
    property bool again: false
    read: ["--file", path]
    limit: root.limit
    onComplete: function(text) { if (path === root.path) root.complete(text) }
    onMissing: if (path === root.path) root.missing()
    onRunningChanged: if (!running && again) { again = false; soon.start() }
  }
}
