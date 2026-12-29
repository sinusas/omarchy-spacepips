import QtQuick
import Quickshell.Io

// What a command prints, or what is in a file, with a limit on its size and time that holds before
// anything reaches the shell (scripts/limited-read.sh). `complete` comes only with all of it: after
// a read that was too large, cut off or failed, what was read before stays.
Process {
  id: root

  property var read: []             // the command, or ["--file", path]
  property int limit: 1024 * 1024   // bytes
  signal complete(string text)
  signal missing()                  // no such file

  command: ["/bin/bash", decodeURIComponent(String(Qt.resolvedUrl("../scripts/limited-read.sh")).replace(/^file:\/\//, "")), String(root.limit)].concat(root.read)
  stdout: StdioCollector { id: output; waitForEnd: true }
  onExited: function(code, status) {
    if (code === 0 && status === 0) root.complete(output.text)
    else if (code === 3 && status === 0) root.missing()
    else console.warn("Spacepips: not used, too large or incomplete:", root.read.join(" "))
  }
}
