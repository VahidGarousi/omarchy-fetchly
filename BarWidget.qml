import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui as Ui

Ui.BarWidget {
  id: root
  moduleName: "io.github.vahidgarousi.fetchly"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property bool daemonOnline: false
  property int activeJobs: 0
  property int totalJobs: 0
  property bool launchBusy: false

  function close() {
    popupOpen = false
  }

  function refreshStatus() {
    if (!queryProc.running) {
      queryProc.running = true
    }
  }

  function launchFetchly() {
    if (root.launchBusy) {
      return
    }
    root.launchBusy = true
    launchCooldown.restart()
    root.bar.run(
      "sh -c 'if pgrep -x Fetchly >/dev/null 2>&1; then " +
      "if command -v hyprctl >/dev/null 2>&1; then " +
      "hyprctl dispatch '\\''hl.dsp.focus({ window = \"class:dev-ytdl-desktop-MainKt\" })'\\'' >/dev/null 2>&1 " +
      "|| hyprctl dispatch focuswindow class:dev-ytdl-desktop-MainKt >/dev/null 2>&1 " +
      "|| true; fi; exit 0; fi; " +
      "if command -v gtk-launch >/dev/null 2>&1 && [ -f \"$HOME/.local/share/applications/fetchly.desktop\" ]; then exec gtk-launch fetchly.desktop; " +
      "elif [ -x \"$HOME/.local/opt/Fetchly/bin/Fetchly\" ]; then exec \"$HOME/.local/opt/Fetchly/bin/Fetchly\"; " +
      "elif command -v fetchly >/dev/null 2>&1; then exec fetchly; " +
      "else exec ytdl; fi'"
    )
  }

  function startDaemon() {
    root.bar.run("ytdl daemon")
    refreshDelay.restart()
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Timer {
    id: launchCooldown
    interval: 1500
    repeat: false
    onTriggered: root.launchBusy = false
  }

  Timer {
    id: refreshDelay
    interval: 800
    repeat: false
    onTriggered: root.refreshStatus()
  }

  // Queries only the local user-owned UNIX socket ($XDG_RUNTIME_DIR/ytdl.sock).
  // Runs only when the popup opens or the user clicks Refresh — zero idle polling.
  Process {
    id: queryProc
    command: [
      "python3",
      "-c",
      "import json,os,socket,sys; rt=os.environ.get('XDG_RUNTIME_DIR',''); " +
      "p=os.path.join(rt,'ytdl.sock') if rt else ''; " +
      "sys.exit(1) if not (p and os.path.exists(p)) else None; " +
      "s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(1.0); s.connect(p); " +
      "s.sendall(b'{\"id\":1,\"method\":\"list_jobs\",\"params\":{}}\\n'); " +
      "buf=b''; " +
      "\nwhile len(buf)<262144:\n" +
      "  chunk=s.recv(65536)\n" +
      "  if not chunk: break\n" +
      "  buf+=chunk\n" +
      "  if b'\\n' in chunk: break\n" +
      "s.close(); line=buf.decode('utf-8','replace').splitlines()[0]; " +
      "jobs=json.loads(line).get('result',[]); " +
      "active=sum(1 for x in jobs if isinstance(x,dict) and x.get('status') in ('queued','resolving','downloading','waiting_network','merging','verifying')); " +
      "print(json.dumps({'online':True,'active':active,'total':len(jobs)}))"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "").trim())
          root.daemonOnline = !!parsed.online
          root.activeJobs = Math.max(0, Number(parsed.active || 0))
          root.totalJobs = Math.max(0, Number(parsed.total || 0))
        } catch (err) {
          root.daemonOnline = false
          root.activeJobs = 0
          root.totalJobs = 0
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.daemonOnline = false
        root.activeJobs = 0
        root.totalJobs = 0
      }
    }
  }

  Ui.WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.vertical
      ? (root.activeJobs > 0 ? Commons.I18n.formatNumber(root.activeJobs) : "󰇚")
      : (root.activeJobs > 0 ? ("󰇚 " + Commons.I18n.formatNumber(root.activeJobs)) : "󰇚")
    active: root.activeJobs > 0
    tooltipText: root.daemonOnline
      ? strings.t("tooltip_online")
      : strings.t("tooltip_offline")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.launchFetchly()
      } else {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) root.refreshStatus()
      }
    }
  }

  Ui.PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Commons.Style.space(264))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Commons.Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("title")
        color: Commons.Color.popups.text
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.subtitle
        font.bold: true
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.daemonOnline
          ? strings.t("active_summary")
              .arg(Commons.I18n.formatNumber(root.activeJobs))
              .arg(Commons.I18n.formatNumber(root.totalJobs))
          : strings.t("daemon_offline")
        color: Commons.Color.popups.text
        opacity: root.daemonOnline ? 1.0 : 0.8
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.body
      }

      Row {
        spacing: Commons.Style.space(8)

        Rectangle {
          width: Commons.Style.space(120)
          height: Commons.Style.space(30)
          radius: Commons.Style.radius ? Commons.Style.radius : 4
          color: Commons.Color.accent

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("open_app")
            color: Commons.Color.background
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.close()
              root.launchFetchly()
            }
          }
        }

        Rectangle {
          width: Commons.Style.space(120)
          height: Commons.Style.space(30)
          radius: Commons.Style.radius ? Commons.Style.radius : 4
          color: "transparent"
          border.width: 1
          border.color: Commons.Color.popups.text

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.daemonOnline ? strings.t("refresh") : strings.t("start_daemon")
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (root.daemonOnline) {
                root.refreshStatus()
              } else {
                root.startDaemon()
              }
            }
          }
        }
      }
    }
  }
}
