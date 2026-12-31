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
  property real totalSpeedBps: 0
  property var jobs: []
  property string statusHint: ""
  property bool launchBusy: false

  function close() {
    popupOpen = false
  }

  function refreshStatus() {
    if (!queryProc.running) {
      queryProc.running = true
    }
  }

  function formatBytes(bytes) {
    var b = Number(bytes || 0)
    if (b <= 0) return "0 B"
    if (b < 1024) return Math.round(b) + " B"
    if (b < 1024 * 1024) return Commons.I18n.formatNumber(b / 1024, 0) + " KB"
    if (b < 1024 * 1024 * 1024) return Commons.I18n.formatNumber(b / (1024 * 1024), 1) + " MB"
    return Commons.I18n.formatNumber(b / (1024 * 1024 * 1024), 2) + " GB"
  }

  function formatSpeed(bps) {
    var v = Number(bps || 0)
    if (v <= 0) return ""
    return formatBytes(v) + "/s"
  }

  function platformGlyph(url, category) {
    var u = String(url || "").toLowerCase()
    var c = String(category || "").toLowerCase()
    if (u.indexOf("youtube.com") >= 0 || u.indexOf("youtu.be") >= 0) return "󰗃"
    if (u.indexOf("instagram.com") >= 0) return "󰋾"
    if (u.indexOf("tiktok.com") >= 0) return "󰎆"
    if (u.indexOf("twitter.com") >= 0 || u.indexOf("x.com") >= 0) return "󰕄"
    if (c === "audio") return "󰎈"
    if (c === "images" || c === "image") return "󰋩"
    return "󰇚"
  }

  function isJobActive(st) {
    return st === "queued" || st === "resolving" || st === "downloading" ||
           st === "waiting_network" || st === "merging" || st === "verifying"
  }

  function jobFraction(job) {
    if (!job) return 0
    if (job.status === "completed") return 1
    var dl = Number(job.downloaded_bytes || 0)
    var tot = Number(job.total_bytes || 0)
    if (tot <= 0) return isJobActive(job.status) ? 0.15 : 0
    return Math.max(0, Math.min(1, dl / tot))
  }

  function jobMetric(job) {
    if (!job) return ""
    var st = String(job.status || "")
    var dl = Number(job.downloaded_bytes || 0)
    var tot = Number(job.total_bytes || 0)
    if (st === "completed") return tot > 0 ? formatBytes(tot) : strings.t("status_done")
    if (st === "failed") return strings.t("status_failed")
    if (st === "paused") return strings.t("status_paused")
    if (tot > 0) {
      var pct = Math.round((dl / tot) * 100)
      return Commons.I18n.formatNumber(Math.max(0, Math.min(100, pct))) + "%"
    }
    return st === "queued" ? strings.t("status_queued") : strings.t("status_working")
  }

  function launchFetchly() {
    if (root.launchBusy) return
    root.launchBusy = true
    launchCooldown.restart()
    root.bar.run(
      "sh -c 'if pgrep -x Fetchly >/dev/null 2>&1; then " +
      "SIG=\"${XDG_STATE_HOME:-$HOME/.local/state}/fetchly/show.signal\"; mkdir -p \"$(dirname \"$SIG\")\" && date +%s > \"$SIG\"; " +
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

  function openDownloadsFolder() {
    root.bar.run("sh -c 'xdg-open \"$HOME/Downloads\" >/dev/null 2>&1 &'")
  }

  function openPath(targetPath, fallbackDir) {
    var safe = String(targetPath || "")
    var fb = String(fallbackDir || "")
    if (safe === "" && fb === "") {
      openDownloadsFolder()
      return
    }
    if (!actionProc.running) {
      actionProc.command = [
        "python3", "-c",
        "import os,subprocess,sys; p=sys.argv[1]; fb=sys.argv[2]; " +
        "t=p if (p and os.path.exists(p)) else (fb if (fb and os.path.exists(fb)) else os.path.expanduser('~/Downloads')); " +
        "subprocess.Popen(['xdg-open',t],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)",
        safe, fb
      ]
      actionProc.running = true
    }
  }

  function sendRpc(method, jobId) {
    if (rpcProc.running) return
    rpcProc.command = [
      "python3", "-c",
      "import json,os,socket,sys; rt=os.environ.get('XDG_RUNTIME_DIR',''); " +
      "p=os.path.join(rt,'ytdl.sock') if rt else ''; " +
      "sys.exit(1) if not (p and os.path.exists(p)) else None; " +
      "m,jid=sys.argv[1],sys.argv[2]; " +
      "s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(1.5); s.connect(p); " +
      "s.sendall((json.dumps({'id':1,'method':m,'params':{'job_id':jid}})+'\\n').encode()); " +
      "s.recv(4096); s.close()",
      method, String(jobId || "")
    ]
    rpcProc.running = true
  }

  function pasteAndQueue() {
    if (pasteProc.running) return
    root.statusHint = ""
    pasteProc.running = true
  }

  function startDaemon() {
    root.bar.run(
      "sh -c 'if command -v ytdl >/dev/null 2>&1; then exec ytdl daemon; " +
      "elif [ -x \"$HOME/.local/bin/ytdl\" ]; then exec \"$HOME/.local/bin/ytdl\" daemon; fi'"
    )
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
    interval: 900
    repeat: false
    onTriggered: root.refreshStatus()
  }

  // Only polls while the popup is open and downloads are actively running.
  Timer {
    id: livePollTimer
    interval: 1500
    repeat: true
    running: root.popupOpen && root.daemonOnline && root.activeJobs > 0
    onTriggered: root.refreshStatus()
  }

  Timer {
    id: hintClearTimer
    interval: 2600
    repeat: false
    onTriggered: root.statusHint = ""
  }

  Process {
    id: actionProc
    command: ["true"]
  }

  Process {
    id: rpcProc
    command: ["true"]
    onExited: refreshDelay.restart()
  }

  Process {
    id: pasteProc
    command: [
      "python3", "-c",
      "import json,os,socket,subprocess,sys\n" +
      "clip=''\n" +
      "for cmd in (['wl-paste','-n'],['xclip','-o','-selection','clipboard']):\n" +
      "  try:\n" +
      "    clip=subprocess.check_output(cmd,stderr=subprocess.DEVNULL,timeout=1.0).decode('utf-8','replace').strip()\n" +
      "    if clip: break\n" +
      "  except Exception: pass\n" +
      "if not (clip.startswith('http://') or clip.startswith('https://')):\n" +
      "  print('NO_URL'); sys.exit(0)\n" +
      "rt=os.environ.get('XDG_RUNTIME_DIR','')\n" +
      "p=os.path.join(rt,'ytdl.sock') if rt else ''\n" +
      "if not (p and os.path.exists(p)):\n" +
      "  print('OFFLINE'); sys.exit(0)\n" +
      "s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(2.0); s.connect(p)\n" +
      "payload={'id':1,'method':'add_job','params':{'url':clip,'output_dir':os.path.expanduser('~/Downloads')}}\n" +
      "s.sendall((json.dumps(payload)+'\\n').encode())\n" +
      "resp=s.recv(16384).decode('utf-8','replace').splitlines()[0]\n" +
      "s.close()\n" +
      "print('ERR' if 'error' in json.loads(resp) and json.loads(resp).get('error') else 'OK')"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = String(text || "").trim()
        if (out === "OK") {
          root.statusHint = strings.t("hint_queued")
          root.refreshStatus()
        } else if (out === "NO_URL") {
          root.statusHint = strings.t("hint_no_url")
        } else if (out === "OFFLINE") {
          root.statusHint = strings.t("status_offline")
        } else {
          root.statusHint = strings.t("hint_error")
        }
        hintClearTimer.restart()
      }
    }
  }

  // Queries only the local user-owned UNIX socket ($XDG_RUNTIME_DIR/ytdl.sock).
  Process {
    id: queryProc
    command: [
      "python3", "-c",
      "import json,os,socket,sys\n" +
      "rt=os.environ.get('XDG_RUNTIME_DIR','')\n" +
      "p=os.path.join(rt,'ytdl.sock') if rt else ''\n" +
      "if not (p and os.path.exists(p)): sys.exit(1)\n" +
      "s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(1.0); s.connect(p)\n" +
      "s.sendall(b'{\"id\":1,\"method\":\"list_jobs\",\"params\":{}}\\n')\n" +
      "buf=b''\n" +
      "while len(buf)<262144:\n" +
      "  chunk=s.recv(65536)\n" +
      "  if not chunk: break\n" +
      "  buf+=chunk\n" +
      "  if b'\\n' in chunk: break\n" +
      "s.close()\n" +
      "line=buf.decode('utf-8','replace').splitlines()[0]\n" +
      "raw=json.loads(line).get('result',[])\n" +
      "active_st=('queued','resolving','downloading','waiting_network','merging','verifying')\n" +
      "jobs=[j for j in raw if isinstance(j,dict)]\n" +
      "active=[j for j in jobs if j.get('status') in active_st]\n" +
      "speed=sum(float(j.get('speed_bps') or 0) for j in active)\n" +
      "def rank(j):\n" +
      "  st=j.get('status','')\n" +
      "  return (0 if st in active_st else (1 if st in ('paused','failed') else 2), -(float(j.get('updated_at') or 0)))\n" +
      "top=[]\n" +
      "for j in sorted(jobs,key=rank)[:4]:\n" +
      "  outs=j.get('output_paths') or []\n" +
      "  top.append({\n" +
      "    'job_id':str(j.get('job_id','')),\n" +
      "    'title':str(j.get('title') or j.get('url') or 'Download')[:80],\n" +
      "    'url':str(j.get('url',''))[:160],\n" +
      "    'category':str(j.get('category','')),\n" +
      "    'status':str(j.get('status','')),\n" +
      "    'downloaded_bytes':int(j.get('downloaded_bytes') or 0),\n" +
      "    'total_bytes':int(j.get('total_bytes') or 0),\n" +
      "    'speed_bps':float(j.get('speed_bps') or 0),\n" +
      "    'output':str(outs[0]) if outs else str(j.get('output_dir','')),\n" +
      "    'folder':os.path.dirname(str(outs[0])) if outs else str(j.get('output_dir','')),\n" +
      "    'output_dir':str(j.get('output_dir',''))\n" +
      "  })\n" +
      "print(json.dumps({'online':True,'active':len(active),'total':len(jobs),'speed':speed,'jobs':top}))"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "").trim())
          root.daemonOnline = !!parsed.online
          root.activeJobs = Math.max(0, Number(parsed.active || 0))
          root.totalJobs = Math.max(0, Number(parsed.total || 0))
          root.totalSpeedBps = Math.max(0, Number(parsed.speed || 0))
          root.jobs = Array.isArray(parsed.jobs) ? parsed.jobs : []
        } catch (err) {
          root.daemonOnline = false
          root.activeJobs = 0
          root.totalJobs = 0
          root.totalSpeedBps = 0
          root.jobs = []
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.daemonOnline = false
        root.activeJobs = 0
        root.totalJobs = 0
        root.totalSpeedBps = 0
        root.jobs = []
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
      ? (root.activeJobs > 0
          ? strings.t("tooltip_active").arg(Commons.I18n.formatNumber(root.activeJobs))
          : strings.t("tooltip_online"))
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
    contentWidth: popup.fittedContentWidth(Commons.Style.space(340))
    contentHeight: popup.fittedContentHeight(panelColumn.implicitHeight)

    Column {
      id: panelColumn
      width: parent.width
      spacing: Commons.Style.space(12)

      // Header — matches Omarchy's native Agents / Audio / Monitor hero
      Ui.PanelHero {
        title: strings.t("title")
        foreground: Commons.Color.popups.text
        fontFamily: Commons.Style.font.family
        meta: {
          if (!root.daemonOnline) return strings.t("meta_offline")
          if (root.activeJobs > 0) {
            var sp = root.formatSpeed(root.totalSpeedBps)
            return sp !== ""
              ? strings.t("meta_active_speed").arg(Commons.I18n.formatNumber(root.activeJobs)).arg(sp)
              : strings.t("meta_active").arg(Commons.I18n.formatNumber(root.activeJobs))
          }
          return strings.t("meta_ready").arg(Commons.I18n.formatNumber(root.totalJobs))
        }
        iconComponent: Component {
          Text {
            textFormat: Text.PlainText
            text: "󰇚"
            color: root.activeJobs > 0 ? Commons.Color.accent : Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.display
          }
        }
        trailingControl: Component {
          Row {
            spacing: Commons.Style.space(6)
            Ui.HeroButton {
              glyph: "󰑐"
              tooltip: strings.t("refresh")
              fontFamily: Commons.Style.font.family
              onClicked: root.daemonOnline ? root.refreshStatus() : root.startDaemon()
            }
            Ui.HeroButton {
              glyph: "+"
              tooltip: strings.t("open_app")
              fontFamily: Commons.Style.font.family
              onClicked: {
                root.close()
                root.launchFetchly()
              }
            }
          }
        }
      }

      Ui.PanelSeparator {
        foreground: Commons.Color.popups.text
      }

      // Queue section — Agents-style rows with thin crisp flat progress bars
      Column {
        width: parent.width
        spacing: Commons.Style.space(10)

        Row {
          width: parent.width
          Ui.PanelSectionHeader {
            text: strings.t("section_queue").toUpperCase()
            foreground: Commons.Color.popups.text
            fontFamily: Commons.Style.font.family
            width: Math.max(0, parent.width - queueCountLabel.implicitWidth)
          }
          Text {
            id: queueCountLabel
            textFormat: Text.PlainText
            text: root.daemonOnline
              ? strings.t("queue_counts")
                  .arg(Commons.I18n.formatNumber(root.activeJobs))
                  .arg(Commons.I18n.formatNumber(root.totalJobs))
              : strings.t("status_offline")
            color: Qt.darker(Commons.Color.popups.text, 1.45)
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Text {
          visible: !root.daemonOnline || root.jobs.length === 0
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.WordWrap
          text: !root.daemonOnline ? strings.t("daemon_offline") : strings.t("empty_queue")
          color: Qt.darker(Commons.Color.popups.text, 1.35)
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.body
        }

        Repeater {
          model: root.daemonOnline ? root.jobs : []
          delegate: Column {
            id: jobItem
            required property var modelData
            width: panelColumn.width
            spacing: Commons.Style.space(5)

            readonly property bool jobActive: root.isJobActive(String(modelData.status || ""))
            readonly property bool jobDone: String(modelData.status || "") === "completed"
            readonly property bool jobFailed: String(modelData.status || "") === "failed"
            readonly property bool jobPaused: String(modelData.status || "") === "paused"

            Row {
              width: parent.width
              spacing: Commons.Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: root.platformGlyph(modelData.url, modelData.category)
                color: jobItem.jobActive ? Commons.Color.accent : Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                textFormat: Text.PlainText
                text: String(modelData.title || "")
                color: Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                font.bold: jobItem.jobActive
                elide: Text.ElideRight
                width: Math.max(0, parent.width - Commons.Style.space(8) * 2 - Commons.Style.space(18) - jobActions.implicitWidth)
                anchors.verticalCenter: parent.verticalCenter
              }

              Row {
                id: jobActions
                spacing: Commons.Style.space(2)
                anchors.verticalCenter: parent.verticalCenter

                Ui.PanelActionButton {
                  visible: jobItem.jobActive
                  iconText: "󰏤"
                  tooltipText: strings.t("tip_pause")
                  foreground: Commons.Color.popups.text
                  fontFamily: Commons.Style.font.family
                  fontSize: Commons.Style.font.caption
                  size: Commons.Style.space(22)
                  onClicked: root.sendRpc("pause_job", modelData.job_id)
                }

                Ui.PanelActionButton {
                  visible: jobItem.jobPaused || jobItem.jobFailed
                  iconText: jobItem.jobFailed ? "󰑐" : "󰐊"
                  tooltipText: jobItem.jobFailed ? strings.t("tip_retry") : strings.t("tip_resume")
                  foreground: Commons.Color.popups.text
                  fontFamily: Commons.Style.font.family
                  fontSize: Commons.Style.font.caption
                  size: Commons.Style.space(22)
                  onClicked: root.sendRpc(jobItem.jobFailed ? "retry_job" : "resume_job", modelData.job_id)
                }

                Ui.PanelActionButton {
                  visible: jobItem.jobDone
                  iconText: "󰐊"
                  tooltipText: strings.t("tip_play")
                  foreground: Commons.Color.popups.text
                  fontFamily: Commons.Style.font.family
                  fontSize: Commons.Style.font.caption
                  size: Commons.Style.space(22)
                  onClicked: {
                    root.close()
                    root.openPath(modelData.output, modelData.folder || modelData.output_dir)
                  }
                }

                Ui.PanelActionButton {
                  visible: jobItem.jobDone
                  iconText: "󰉋"
                  tooltipText: strings.t("tip_folder")
                  foreground: Commons.Color.popups.text
                  fontFamily: Commons.Style.font.family
                  fontSize: Commons.Style.font.caption
                  size: Commons.Style.space(22)
                  onClicked: {
                    root.close()
                    root.openPath(modelData.folder || modelData.output_dir, modelData.output_dir)
                  }
                }
              }
            }

            // Thin crisp progress track + right-aligned monospace metric
            Row {
              width: parent.width
              spacing: Commons.Style.space(10)

              Rectangle {
                id: track
                width: Math.max(40, parent.width - Commons.Style.space(10) - metricText.implicitWidth)
                height: 4
                radius: Commons.Style.cornerRadius > 0 ? 2 : 0
                color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.16)
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                  width: Math.round(parent.width * root.jobFraction(jobItem.modelData))
                  height: parent.height
                  radius: parent.radius
                  color: jobItem.jobFailed
                    ? Commons.Color.urgent
                    : Commons.Color.accent
                  opacity: jobItem.jobDone ? 0.55 : 1.0
                  Behavior on width {
                    NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic }
                  }
                }
              }

              Text {
                id: metricText
                textFormat: Text.PlainText
                text: root.jobMetric(jobItem.modelData)
                color: jobItem.jobFailed
                  ? Commons.Color.urgent
                  : Qt.darker(Commons.Color.popups.text, 1.35)
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.caption
                width: Commons.Style.space(56)
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
              }
            }
          }
        }
      }

      Ui.PanelSeparator {
        foreground: Commons.Color.popups.text
      }

      // 2x2 Quick Actions grid — matches Omarchy's Agents "MAKE SOMETHING COOL" tiles
      Column {
        width: parent.width
        spacing: Commons.Style.space(8)

        Row {
          width: parent.width
          Ui.PanelSectionHeader {
            text: strings.t("section_actions").toUpperCase()
            foreground: Commons.Color.popups.text
            fontFamily: Commons.Style.font.family
            width: Math.max(0, parent.width - hintText.implicitWidth)
          }
          Text {
            id: hintText
            visible: root.statusHint !== ""
            textFormat: Text.PlainText
            text: root.statusHint
            color: Commons.Color.accent
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Grid {
          width: parent.width
          columns: 2
          columnSpacing: Commons.Style.space(8)
          rowSpacing: Commons.Style.space(8)

          property real tileWidth: Math.floor((width - columnSpacing) / 2)

          Rectangle {
            width: parent.tileWidth
            height: Commons.Style.space(40)
            radius: Commons.Style.cornerRadius
            color: openTileMouse.containsMouse
              ? Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
              : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
            border.width: openTileMouse.containsMouse ? 1 : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }

            Row {
              anchors.centerIn: parent
              spacing: Commons.Style.space(7)
              Text {
                textFormat: Text.PlainText
                text: "󰀻"
                color: Commons.Color.accent
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                anchors.verticalCenter: parent.verticalCenter
              }
              Text {
                textFormat: Text.PlainText
                text: strings.t("action_open_app")
                color: Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            MouseArea {
              id: openTileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.close()
                root.launchFetchly()
              }
            }
          }

          Rectangle {
            width: parent.tileWidth
            height: Commons.Style.space(40)
            radius: Commons.Style.cornerRadius
            color: dlTileMouse.containsMouse
              ? Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
              : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
            border.width: dlTileMouse.containsMouse ? 1 : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }

            Row {
              anchors.centerIn: parent
              spacing: Commons.Style.space(7)
              Text {
                textFormat: Text.PlainText
                text: "󰉋"
                color: Commons.Color.accent
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                anchors.verticalCenter: parent.verticalCenter
              }
              Text {
                textFormat: Text.PlainText
                text: strings.t("action_downloads")
                color: Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            MouseArea {
              id: dlTileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.close()
                root.openDownloadsFolder()
              }
            }
          }

          Rectangle {
            width: parent.tileWidth
            height: Commons.Style.space(40)
            radius: Commons.Style.cornerRadius
            color: pasteTileMouse.containsMouse
              ? Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
              : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
            border.width: pasteTileMouse.containsMouse ? 1 : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }

            Row {
              anchors.centerIn: parent
              spacing: Commons.Style.space(7)
              Text {
                textFormat: Text.PlainText
                text: "󰆒"
                color: Commons.Color.accent
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                anchors.verticalCenter: parent.verticalCenter
              }
              Text {
                textFormat: Text.PlainText
                text: strings.t("action_paste")
                color: Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            MouseArea {
              id: pasteTileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.pasteAndQueue()
            }
          }

          Rectangle {
            width: parent.tileWidth
            height: Commons.Style.space(40)
            radius: Commons.Style.cornerRadius
            color: daemonTileMouse.containsMouse
              ? Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
              : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
            border.width: daemonTileMouse.containsMouse ? 1 : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Commons.Style.duration(120) } }

            Row {
              anchors.centerIn: parent
              spacing: Commons.Style.space(7)
              Text {
                textFormat: Text.PlainText
                text: root.daemonOnline ? "󰑐" : "󰐊"
                color: Commons.Color.accent
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                anchors.verticalCenter: parent.verticalCenter
              }
              Text {
                textFormat: Text.PlainText
                text: root.daemonOnline ? strings.t("refresh") : strings.t("start_daemon")
                color: Commons.Color.popups.text
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            MouseArea {
              id: daemonTileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.daemonOnline ? root.refreshStatus() : root.startDaemon()
            }
          }
        }
      }
    }
  }
}
