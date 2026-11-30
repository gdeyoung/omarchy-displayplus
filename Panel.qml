import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model
import "Probe.js" as Probe

Panel {
  id: root
  moduleName: "gdeyoung.hyprmoncfg"
  ipcTarget: "gdeyoung.hyprmoncfg"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property bool installed: false
  property string installedVersion: ""
  property bool compatible: false
  property bool checkingInstallation: true
  property bool installationStateKnown: false
  property bool serviceEnabled: false
  property bool serviceActive: false
  property bool serviceStateKnown: false
  property bool serviceActionPending: false
  property bool serviceTargetManaged: false
  property string serviceAction: ""
  property bool connectionGrace: false
  property bool backendConnected: backendSocket.connected
  property var document: ({ profiles: [], monitors: [], daemon: { running: false } })
  property bool documentReady: false
  property string lastError: ""
  property int requestSequence: 0
  property var pendingMethods: ({})
  property var pendingContexts: ({})
  property int cursorIndex: 0
  property bool cursorActive: false
  property bool keyboardHelpOpen: false
  property string keyboardLayoutPane: "canvas"
  property int keyboardInspectorField: 0
  property int workspaceKeyboardIndex: 0
  property bool manualWorkspaceRulesInitialized: false
  property bool execEditing: false
  property string execDraft: ""

  // Compact dropdown tabs: Display / Layout / Windows. Ready-Room-style —
  // a segmented row of Buttons switching visibility, not a scrolling stack.
  property string compactTab: "display"
  readonly property var compactTabs: [
    { value: "display", label: "Display" },
    { value: "layout", label: "Layout" },
    { value: "windows", label: "Windows" }
  ]

  // Window mode (docked ultrawide behaviour) — needs the ultrawide-mode
  // helper; degrades to a hint when absent (other users' machines).
  property bool windowModeKnown: false
  property bool windowModeAvailable: false
  property string windowMode: "off"   // float | tile | off
  property string windowModePending: ""
  property string profileWindowModePending: ""
  readonly property var windowModeChoices: [
    { value: "float", label: "Floating", hint: "Every window floats — free placement" },
    { value: "tile", label: "Tiled + 1:1", hint: "Dwindle tiles, single windows capped square" },
    { value: "off", label: "Default", hint: "Plain dwindle tiling" }
  ]

  property var editorDocument: ({
    profile: { outputs: [], workspaces: {} },
    profiles: [],
    displays: [],
    workspace_plan: [],
    profile_workspace_plans: ({})
  })
  property var draftProfile: ({ outputs: [], workspaces: {} })
  property var profileDefaults: ({ outputs: [], workspaces: {} })
  property var workspacePlan: []
  property bool editorReady: false
  property bool editorLoading: false
  property real editorLoadingSince: 0
  property bool editPending: false
  property bool draftDirty: false
  property string sourceProfile: ""
  property string suggestedProfile: ""
  property string selectedOutputKey: ""
  property string activePage: "layout"
  property bool expanded: false
  property string inspectorPage: "display"
  property string selectedSavedProfileName: ""
  property string profileChoice: ""
  property bool profileModePending: false
  property bool creatingProfile: false
  property string saveName: ""
  property string previewTransaction: ""
  property string previewKind: ""
  property string previewDeadline: ""
  property int previewSeconds: 0
  property bool previewPending: false
  property int brightnessPercent: 1
  property int pendingBrightnessPercent: 1
  property bool brightnessAvailable: false
  property bool brightnessLoading: false
  property bool brightnessReadQueued: false
  property string brightnessReadConnector: ""
  property bool brightnessSetQueued: false
  property string brightnessSetConnector: ""
  property string pendingBrightnessConnector: ""

  // --- probe lifecycle (v2.8.0 probe deadline) -----------------------------
  // Every Process runs under Probe.js's deadline (timeout(1)). Last exit
  // code per process plus counters for a status readback: 0 = clean; a run
  // that hit its deadline exits 124 (TERM took), 137, or 9 with exit status
  // 1 — CrashExit (timeout(1) had to KILL its process group). A deadline
  // shows as the error line; `running` clears on death, so every guard above
  // re-arms.
  property var probeExits: ({})
  property int probeFailures: 0
  property int probeDeadlines: 0
  readonly property var probeLabels: ({
    which: "hyprmoncfg version",
    service: "hyprmoncfg service",
    brightness: "Display brightness",
    brightnessSet: "Display brightness",
    barWidth: "Bar width",
    barWidthSet: "Bar width",
    windowMode: "Window mode",
    windowModeSet: "Window mode",
    serviceAction: "hyprmoncfg service",
    textSize: "Text size"
  })

  function noteProbeExit(which, code, status) {
    root.probeExits[which] = code
    if (code !== 0) root.probeFailures++
    // `status` is the engine's plain-number QProcess::ExitStatus (CrashExit =
    // 1); the enum name is not resolvable from a Panel, and naming it threw a
    // ReferenceError on the KILL shape — right before the busy-flag clearing.
    if (code === 124 || code === 137 || (code === 9 && status === 1)) {
      root.probeDeadlines++
      root.lastError = root.probeLabels[which] + " hit its " + Probe.DEADLINE_MS[which] / 1000 + " s limit"
    }
  }

  readonly property var monitorSummaries: document && document.monitors instanceof Array ? document.monitors : []
  readonly property var layoutDisplays: root.daemonPreview && root.daemonPreview.profile
    ? Model.profileLayoutDisplays(root.daemonPreview.profile, root.editorDocument.displays)
    : (root.editorReady
      ? Model.profileLayoutDisplays(root.draftProfile, root.editorDocument.displays)
      : Model.layoutDisplays(root.backendConnected ? monitorSummaries : [], Quickshell.screens || []))
  readonly property var layoutBounds: Model.layoutBounds(layoutDisplays)
  readonly property string hiddenDisplays: root.daemonPreview && root.daemonPreview.profile
    ? Model.hiddenProfileDisplays(root.daemonPreview.profile)
    : (root.editorReady
      ? Model.hiddenProfileDisplays(root.draftProfile)
      : Model.hiddenDisplays(root.backendConnected ? monitorSummaries : []))
  readonly property int monitorCount: {
    return layoutDisplays.length
  }
  readonly property string activeProfile: root.managedChecked
    ? Model.currentProfileName(root.document) : ""
  readonly property string recommendedProfile: root.managedChecked && document && document.recommended_profile
    ? String(document.recommended_profile.name || "")
    : ""
  readonly property var daemonPreview: root.document && root.document.daemon && root.document.daemon.preview
    ? root.document.daemon.preview : null
  readonly property string pendingProfileName: root.daemonPreview
    ? String(root.daemonPreview.profile_name || "") : ""
  readonly property string profileOverride: root.document && root.document.daemon
    ? String(root.document.daemon.profile_override || "")
    : ""
  readonly property var exactDisplayProfile: Model.exactDisplayProfile(root.document)
  readonly property string exactDisplayProfileName: root.exactDisplayProfile
    ? String(root.exactDisplayProfile.name || "") : ""
  readonly property int connectedDisplayCount: root.document && root.document.monitors instanceof Array
    ? root.document.monitors.length : 0
  readonly property string displayedProfile: pendingProfileName !== ""
    ? pendingProfileName
    : (profileOverride !== "" ? profileOverride
      : (activeProfile !== "" ? activeProfile : recommendedProfile))
  readonly property bool profileAutomatic: root.profileOverride === ""
  readonly property string profileStatusTitle: {
    if (!root.managedChecked) return "Not managed by hyprmoncfg"
    if (!root.documentReady) return root.serviceActionPending ? "Starting hyprmoncfg…" : "Loading profile…"
    if (root.pendingProfileName !== "") return root.pendingProfileName
    if (!root.profileAutomatic && root.displayedProfile !== "") return root.displayedProfile
    if (root.profileAutomatic && root.exactDisplayProfileName !== "") return root.exactDisplayProfileName
    if (root.profileAutomatic && root.connectedDisplayCount > 0) return "New display setup"
    return "Custom layout"
  }
  readonly property string profileStatusSubtitle: {
    if (!root.managedChecked) return "Turn on management for automatic profiles"
    if (!root.documentReady) return "Reading the active display layout"
    var displays = root.connectedDisplayCount === 1 ? "1 display" : root.connectedDisplayCount + " displays"
    if (root.pendingProfileName !== "") return displays + " · Awaiting confirmation"
    if (!root.profileAutomatic) return "Automatic matching is paused"
    if (root.exactDisplayProfileName !== "") return displays + " · Best match for this setup"
    if (root.connectedDisplayCount > 0) return "No saved profile matches these displays"
    return "No connected displays"
  }
  readonly property bool daemonUnmanaged: !!(root.document && root.document.daemon && root.document.daemon.unmanaged)
  readonly property bool managedChecked: serviceActionPending
    ? serviceTargetManaged
    : (root.documentReady && root.backendConnected
      ? !root.daemonUnmanaged
      : (serviceEnabled || serviceActive || backendConnected))
  readonly property string runningVersion: Model.releaseVersion(root.document ? root.document.version : "")
  readonly property string installedRelease: Model.releaseVersion(root.installedVersion)
  readonly property bool daemonOutdated: root.backendConnected
    && root.documentReady
    && Model.daemonNeedsRestart(root.installedVersion, root.document ? root.document.version : "")
  // Every actionable row in one list, so their cursor positions cannot drift
  // apart from what is on screen.
  readonly property var actionRows: {
    var rows = []
    if (root.serviceBroken)
      rows.push({
        id: "restart-service",
        icon: "󰑓",
        title: "Restart hyprmoncfg",
        subtitle: "Try the background service again"
      })
    else if (root.daemonOutdated)
      rows.push({
        id: "restart-service",
        icon: "󰑓",
        title: "Restart daemon",
        subtitle: "Running " + root.runningVersion + ", installed " + root.installedRelease
      })
    rows.push({
      id: "panel-updates",
      icon: "󰚰",
      title: "Panel updates",
      subtitle: "Review marketplace verification"
    })
    return rows
  }
  readonly property int layoutRowIndex: 1 + root.actionRows.length
  readonly property bool serviceBroken: serviceStateKnown
    && serviceEnabled
    && !backendConnected
    && !connectionGrace
    && !serviceActionPending
  readonly property string runtimeDir: String(Quickshell.env("XDG_RUNTIME_DIR") || "")
  readonly property string socketPath: root.runtimeDir + "/hyprmoncfgd.sock"
  readonly property var previewCoordinator: {
    var host = root.bar && root.bar.shell ? root.bar.shell : null
    if (!host) return null
    if (typeof host.serviceFor === "function") {
      var own = null
      try { own = host.serviceFor(root.moduleName) } catch (e) { own = null }
      if (own) return own
    }
    var services = host._services || null
    return services && services[root.moduleName] ? services[root.moduleName] : null
  }
  readonly property bool barIconDimmed: root.installationStateKnown
    && root.compatible
    && root.serviceStateKnown
    && !root.managedChecked
    && !root.serviceActionPending
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property real unmanagedOpacity: 0.45
  // NumberField is backed by a QML int. Keep only that technical boundary;
  // workspace planning itself has no product-level maximum.
  readonly property int workspaceValueMaximum: 2147483647
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var selectedOutput: Model.outputByKey(root.draftProfile, root.selectedOutputKey)
  readonly property string profileDefaultsLabel: root.sourceProfile !== ""
    ? root.sourceProfile : "loaded layout"
  readonly property var selectedOutputMetadata: Model.editorMetadata(root.editorDocument.displays, root.selectedOutputKey)
  readonly property var brightnessTarget: Model.brightnessTarget(root.draftProfile,
    root.selectedOutputKey, root.editorDocument.displays)
  readonly property string brightnessConnector: String(root.brightnessTarget.connector || "")
  readonly property string brightnessDisplayLabel: String(root.brightnessTarget.label || "")
  readonly property var savedProfiles: root.editorDocument && root.editorDocument.profiles instanceof Array
    ? root.editorDocument.profiles : []
  readonly property var selectedSavedProfile: Model.savedProfileByName(root.editorDocument, root.selectedSavedProfileName)
  readonly property var selectedSavedSummary: Model.profileSummaryByName(root.document, root.selectedSavedProfileName)
  readonly property bool selectedSavedProfileCurrent: Model.profileIsCurrent(root.selectedSavedSummary, root.document)
  readonly property var selectedSavedWorkspacePlan: Model.profileWorkspacePlan(root.editorDocument, root.selectedSavedProfileName)
  readonly property var selectedSavedWorkspaceRows: Model.workspacePlanRows(root.selectedSavedWorkspacePlan, root.selectedSavedProfile)
  readonly property var selectedSavedMatchReasons: Model.profileMatchReasonRows(root.selectedSavedSummary)
  readonly property var selectedSavedHiddenRows: Model.profileHiddenDisplayRows(root.selectedSavedProfile)
  readonly property int selectedSavedDetailRowCount: 5
    + root.selectedSavedMatchReasons.length
    + root.selectedSavedHiddenRows.length
    + Math.max(1, root.selectedSavedWorkspaceRows.length)
  readonly property var workspaceRows: Model.workspacePlanRows(root.workspacePlan, root.draftProfile)
  readonly property var manualWorkspaceRows: Model.manualWorkspaceRows(root.draftProfile)
  readonly property int manualWorkspaceTargetCount: Model.manualWorkspaceTargetKeys(root.draftProfile).length
  readonly property string workspaceStrategy: String(((root.draftProfile || {}).workspaces || {}).strategy || "manual")
  readonly property bool workspaceGroupSizeApplicable: root.workspaceStrategy === "sequential"
  readonly property int workspaceListKeyboardStart: root.workspaceGroupSizeApplicable ? 4 : 3
  readonly property string selectedWorkspaceDisplayKey: {
    var index = root.workspaceKeyboardIndex - root.workspaceListKeyboardStart
    if (index < 0) return ""
    var settings = (root.draftProfile || {}).workspaces || {}
    if (String(settings.strategy || "") === "manual") {
      if (index >= root.manualWorkspaceRows.length) return ""
      return String((root.manualWorkspaceRows[index] || {}).output_key || "")
    }
    var order = settings.monitor_order instanceof Array ? settings.monitor_order : []
    return index < order.length ? String(order[index] || "") : ""
  }
  readonly property var pageOptions: [
    { value: "layout", label: "1  Layout" },
    { value: "profiles", label: "2  Profiles" },
    { value: "workspaces", label: "3  Workspaces" }
  ]
  readonly property var inspectorOptions: [
    { value: "display", label: "Display" },
    { value: "color", label: "Color" }
  ]
  readonly property var displayKeyboardFields: [0, 1, 2, 5, 6, 7, 8, 9]
  readonly property var colorKeyboardFields: [3, 4, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]
  readonly property var vrrOptions: [
    { value: "0", label: "Off" },
    { value: "1", label: "On" },
    { value: "2", label: "Fullscreen" }
  ]
  readonly property var bitdepthOptions: [
    { value: "8", label: "8-bit" },
    { value: "10", label: "10-bit" }
  ]
  readonly property var colorManagementOptions: [
    { value: "srgb", label: "sRGB (SDR)" },
    { value: "auto", label: "Automatic" },
    { value: "wide", label: "BT.2020 (SDR)" },
    { value: "hdr", label: "BT.2020 + PQ (HDR)" },
    { value: "hdredid", label: "EDID primaries + PQ" },
    { value: "dcip3", label: "DCI-P3" },
    { value: "dp3", label: "Display P3" },
    { value: "adobe", label: "Adobe RGB" },
    { value: "edid", label: "EDID primaries (SDR)" }
  ]
  readonly property var triStateOptions: [
    { value: "-1", label: "Force off" },
    { value: "0", label: "Auto-detect" },
    { value: "1", label: "Force on" }
  ]
  readonly property var transformOptions: [
    { value: "0", label: "Normal" },
    { value: "1", label: "90°" },
    { value: "2", label: "180°" },
    { value: "3", label: "270°" },
    { value: "4", label: "Flipped" },
    { value: "5", label: "Flipped 90°" },
    { value: "6", label: "Flipped 180°" },
    { value: "7", label: "Flipped 270°" }
  ]

  onBrightnessConnectorChanged: {
    root.brightnessAvailable = false
    root.brightnessLoading = root.brightnessConnector !== ""
    if (root.opened) brightnessSelectionTimer.restart()
  }

  function open() {
    root.controller.show()
    root.cursorActive = false
    root.cursorIndex = 0
    root.checkInstallation()
    if (root.compatible) root.checkServiceState()
    if (root.backendConnected) root.requestEditorState()
  }

  function openFromHotkey() { root.open() }
  function close() {
    if (root.previewTransaction !== "" && !root.previewCoordinator) root.revertPreview()
    root.keyboardHelpOpen = false
    root.execEditing = false
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  // ---- ultrawide bar width (gdeyoung.ultrawide-bar, opt-in) ----

  readonly property string activeBarId: root.bar && root.bar.shell
    && root.bar.shell.activeBarId !== undefined
      ? String(root.bar.shell.activeBarId) : ""
  readonly property bool ultrawideBarActive: root.activeBarId === "gdeyoung.ultrawide-bar"
  property int barWidthPercent: 100
  property bool barWidthPending: false

  function refreshBarWidth() {
    if (!root.opened || barWidthProbe.running) return
    barWidthProbe.command = Probe.wrap(Probe.DEADLINE_MS.barWidth, ["sh", "-c",
      "jq -r '.bar.widthPercent // 100' \"$HOME/.config/omarchy/shell.json\" 2>/dev/null || echo 100"])
    barWidthProbe.running = true
  }

  function resolveHelper(name) {
    // PATH first (the ultrawide-bar installer symlinks here), then the
    // canonical Omarchy plugin dir — no hardcoded homes.
    var fallback = "$HOME/.config/omarchy/plugins/gdeyoung.ultrawide-bar/bin/" + name
    return "if command -v " + name + " >/dev/null 2>&1; then " + name
      + "; elif [[ -x " + fallback + " ]]; then " + fallback
      + "; else echo __MISSING__; fi"
  }

  function setBarWidth(value) {
    if (root.barWidthPending) return
    var pct = Math.round(Number(value))
    if (!isFinite(pct) || pct < 50 || pct > 100) pct = 100
    root.barWidthPending = true
    barWidthSet.command = Probe.wrap(Probe.DEADLINE_MS.barWidthSet,
      ["bash", "-c", resolveHelper("ultrawide-bar-width") + " " + String(pct)])
    barWidthSet.running = true
  }

  // ---- window mode (ultrawide-mode helper) ----

  function refreshWindowMode() {
    if (!root.opened || windowModeProbe.running) return
    windowModeProbe.command = Probe.wrap(Probe.DEADLINE_MS.windowMode, ["bash", "-c",
      "out=$(" + resolveHelper("ultrawide-mode") + " status); rc=$?; if [[ $rc -ne 0 || \"$out\" == *__MISSING__* ]]; then exit 127; fi; printf '%s' \"$out\""])
    windowModeProbe.running = true
  }

  function setWindowMode(value) {
    if (!root.windowModeAvailable || root.windowModePending !== "") return
    var choice = ["float", "tile", "off"].indexOf(value) < 0 ? "off" : value
    root.windowModePending = choice
    windowModeSet.command = Probe.wrap(Probe.DEADLINE_MS.windowModeSet,
      ["bash", "-c", resolveHelper("ultrawide-mode") + " " + choice])
    windowModeSet.running = true
  }

  // Per-profile window mode: first-class field (survives daemon saves),
  // with the exec stamp as the runnable carrier + fallback for profiles
  // written before the field existed.
  function profileWindowMode(profile) {
    var p = profile || {}
    var field = String(p.window_mode || "")
    if (["float", "tile", "off"].indexOf(field) >= 0) return field
    var match = String(p.exec || "").match(/ultrawide-mode\s+(float|tile|off)/)
    return match ? match[1] : ""
  }

  function setProfileWindowMode(profile, value) {
    if (!profile || root.profileWindowModePending !== "") return
    var choice = ["float", "tile", "off"].indexOf(value) < 0 ? "" : value
    if (choice === "") return
    var exec = String(profile.exec || "")
    var stamped = "ultrawide-mode " + choice
    var updated = exec.match(/ultrawide-mode\s+(float|tile|off)/)
      ? exec.replace(/ultrawide-mode\s+(float|tile|off)/, stamped)
      : (exec.trim() === "" ? stamped : "")  // non-empty foreign exec: refuse
    if (updated === "") {
      root.lastError = "Profile has a custom exec command — edit it in Profiles"
      return
    }
    root.profileWindowModePending = String(profile.name || "")
    var clone = Model.clone(profile)
    clone.exec = updated
    clone.window_mode = choice   // readable field; daemon preserves unknown keys
    root.send("save", { profile: clone }, { kind: "exec", name: clone.name })
  }

  function refreshBrightness() {
    var connector = root.brightnessConnector
    if (!root.opened || connector === "") {
      root.brightnessLoading = false
      root.brightnessAvailable = false
      return
    }
    if (brightnessReadProcess.running || brightnessSetProcess.running) {
      root.brightnessReadQueued = true
      return
    }

    root.brightnessReadQueued = false
    root.brightnessReadConnector = connector
    if (!root.brightnessAvailable) root.brightnessLoading = true
    brightnessReadProcess.command = Probe.wrap(Probe.DEADLINE_MS.brightness,
      ["omarchy-brightness-display", "--monitor", connector])
    brightnessReadProcess.running = true
  }

  function previewBrightness(value) {
    if (root.brightnessConnector === "" || !root.brightnessAvailable) return
    root.brightnessPercent = Model.clampBrightness(value)
    brightnessSetDebounce.restart()
  }

  function startBrightnessSet(connector, percent) {
    if (connector === "") return
    root.brightnessSetConnector = connector
    brightnessSetProcess.command = Probe.wrap(Probe.DEADLINE_MS.brightnessSet, [
      "omarchy-brightness-display", "--no-osd", "--monitor", connector, percent + "%"
    ])
    brightnessSetProcess.running = true
  }

  function setBrightness(value) {
    var connector = root.brightnessConnector
    if (connector === "" || !root.brightnessAvailable) return
    var percent = Model.clampBrightness(value)
    root.brightnessPercent = percent
    root.pendingBrightnessPercent = percent
    root.pendingBrightnessConnector = connector

    if (brightnessSetProcess.running) {
      root.brightnessSetQueued = true
      return
    }

    root.brightnessSetQueued = false
    root.startBrightnessSet(connector, percent)
  }

  function checkInstallation() {
    if (whichProcess.running) return
    if (!root.installationStateKnown) root.checkingInstallation = true
    whichProcess.command = Probe.wrap(Probe.DEADLINE_MS.which, [
      "sh",
      "-c",
      "if command -v hyprmoncfg >/dev/null 2>&1; then hyprmoncfg version; else exit 1; fi"
    ])
    whichProcess.running = true
  }

  function checkServiceState() {
    if (!root.compatible || serviceProcess.running || enabledProcess.running || activeProcess.running) return
    enabledProcess.command = Probe.wrap(Probe.DEADLINE_MS.service,
      ["systemctl", "--user", "is-enabled", "--quiet", "hyprmoncfgd.service"])
    enabledProcess.running = true
  }

  function setManaged(enabled) {
    if (!root.compatible || serviceProcess.running || root.serviceActionPending) return
    root.lastError = ""
    root.serviceActionPending = true
    root.serviceTargetManaged = enabled === true
    root.serviceAction = enabled === true ? "enable" : "disable"
    serviceProcess.command = Probe.wrap(Probe.DEADLINE_MS.serviceAction, enabled === true
      ? ["sh", "-c", "systemctl --user enable --now hyprmoncfgd.service && hyprmoncfg manage"]
      : ["hyprmoncfg", "unmanage"])
    serviceProcess.running = true
  }

  function restartService() {
    if (!root.compatible || serviceProcess.running || root.serviceActionPending) return
    root.lastError = ""
    root.serviceActionPending = true
    root.serviceTargetManaged = true
    root.serviceAction = "restart"
    serviceProcess.command = Probe.wrap(Probe.DEADLINE_MS.serviceAction,
      ["systemctl", "--user", "restart", "hyprmoncfgd.service"])
    serviceProcess.running = true
  }

  function launchTui() {
    tuiProcess.command = Probe.wrap(Probe.DEADLINE_MS.tui, ["gtk-launch", "hyprmoncfg-omarchy"])
    root.close()
    Qt.callLater(function() { tuiProcess.startDetached() })
  }

  function connectBackend() {
    if (!root.compatible || backendSocket.connected || root.socketPath === "/hyprmoncfgd.sock") return
    if (!root.serviceEnabled && !root.serviceActive && !(root.serviceActionPending && root.serviceTargetManaged)) return
    backendSocket.connected = true
  }

  function send(method, params, context) {
    if (!backendSocket.connected) {
      root.previewPending = false
      root.editPending = false
      root.editorLoading = false
      root.lastError = "hyprmoncfg is reconnecting. Try again in a moment."
      return ""
    }
    root.requestSequence++
    var id = String(root.requestSequence)
    var request = {
      type: "request",
      protocol_version: 1,
      id: id,
      method: method
    }
    if (params !== undefined && params !== null) request.params = params
    root.pendingMethods[id] = method
    if (context !== undefined && context !== null) root.pendingContexts[id] = context
    backendSocket.write(JSON.stringify(request) + "\n")
    backendSocket.flush()
    return id
  }

  function subscribe() { root.send("subscribe", {}) }

  function requestEditorState() {
    if (!root.backendConnected) return
    // editorLoading guards against concurrent requests, but a response lost
    // to a socket hiccup would strand it true and silently block every
    // future refresh — the "stale profile list" bug. Clear it on each open
    // of the panel instead of trusting it forever.
    if (root.editorLoading) {
      if (!root.editorLoadingSince || Date.now() - root.editorLoadingSince > 3000) {
        root.editorLoading = false
      }
    }
    if (root.editorLoading || root.previewTransaction !== "") return
    root.editorLoadingSince = Date.now()
    root.editorLoading = true
    root.send("editor_state", {})
  }

  function updateEditor(value) {
    if (!Model.validEditorDocument(value)) {
      root.editorLoading = false
      root.lastError = "hyprmoncfg returned an invalid editor state."
      console.log("[display+] invalid editor document rejected")
      return
    }
    var names = []
    for (var i = 0; i < (value.profiles || []).length; i++)
      names.push(String(value.profiles[i].name || ""))
    console.log("[display+] editor_state received, profiles: " + names.join(", "))
    root.editorDocument = value
    root.draftProfile = Model.clone(value.profile)
    root.workspacePlan = value.workspace_plan instanceof Array ? value.workspace_plan : []
    var workspaceSettings = (root.draftProfile || {}).workspaces || {}
    root.manualWorkspaceRulesInitialized = String(workspaceSettings.strategy || "") === "manual"
      && workspaceSettings.rules instanceof Array && workspaceSettings.rules.length > 0
    root.sourceProfile = String(value.source_profile || "")
    root.suggestedProfile = String(value.suggested_profile || "")
    var savedDefaults = root.sourceProfile !== ""
      ? Model.savedProfileByName(value, root.sourceProfile) : null
    root.profileDefaults = Model.clone(savedDefaults || value.profile)
    root.selectedOutputKey = Model.initialOutputKey(root.draftProfile, value.displays)
    root.profileChoice = root.activeProfile !== "" ? root.activeProfile : root.suggestedProfile
    root.selectedSavedProfileName = root.profileChoice !== ""
      ? root.profileChoice
      : (value.profiles instanceof Array && value.profiles.length > 0 ? String(value.profiles[0].name || "") : "")
    root.saveName = root.sourceProfile
    root.editorReady = true
    root.editorLoading = false
    root.editPending = false
    root.draftDirty = false
    root.creatingProfile = false
    Qt.callLater(function() {
      root.normalizeWorkspaceCursor()
      if (root.activePage === "workspaces") root.ensureManualWorkspaceRules()
    })
  }

  function editDraft(edit) {
    if (!root.managedChecked || !root.editorReady || root.editPending || root.previewTransaction !== "") return
    root.lastError = ""
    root.editPending = true
    root.send("edit_profile", { profile: root.draftProfile, edit: edit })
  }

  function editOutput(fields, key) {
    var edit = fields || {}
    edit.output_key = String(key || root.selectedOutputKey)
    var output = Model.outputByKey(root.draftProfile, edit.output_key)
    if (edit.enabled === false && output && output.enabled !== false
        && Model.enabledOutputCount(root.draftProfile) <= 1) {
      root.lastError = "At least one display must stay enabled."
      return
    }
    root.editDraft(edit)
  }

  // ---- Fork: universal scale ------------------------------------------------
  // Sets one scale across every enabled output. Edits are serialized: each
  // edit_profile round-trip returns an updated profile, and the next edit must
  // be built against that result, so pending edits queue and drain one at a
  // time from the edit_profile response handler. After the last edit lands
  // we kick the draft apply, which rides the daemon's confirm-revert overlay.
  property var universalScaleQueue: []
  property bool universalScaleActive: false

  function applyUniversalScale(fieldsByKey) {
    if (!root.managedChecked || !root.editorReady || root.editPending
        || root.previewTransaction !== "" || root.previewPending) return
    var keys = Object.keys(fieldsByKey || {})
    if (keys.length === 0) return
    root.universalScaleQueue = keys.map(function(k) { return fieldsByKey[k] })
    root.universalScaleActive = true
    root.drainUniversalScaleQueue()
  }

  function drainUniversalScaleQueue() {
    if (!root.universalScaleActive) return
    if (root.universalScaleQueue.length === 0) {
      root.universalScaleActive = false
      Qt.callLater(function() { root.applyDraft() })
      return
    }
    if (root.editPending) return  // response handler will call us again
    var fields = root.universalScaleQueue[0]
    root.universalScaleQueue = root.universalScaleQueue.slice(1)
    var key = String(fields.output_key || "")
    delete fields.output_key
    root.editOutput(fields, key)
  }

  function outputFieldChanged(field) {
    return Model.outputFieldChanged(root.draftProfile, root.profileDefaults,
      root.selectedOutputKey, field)
  }

  function outputFieldResetTooltip(label) {
    return "Reset " + label + " to the value saved in " + root.profileDefaultsLabel
  }

  function resetOutputField(field) {
    var edit = Model.outputFieldResetEdit(root.profileDefaults, root.selectedOutputKey, field)
    if (edit) root.editOutput(edit)
  }

  function editWorkspaces(fields) {
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    var changes = fields || {}
    for (var key in changes) settings[key] = changes[key]
    root.editDraft({ workspaces: settings })
  }

  function changeWorkspaceStrategy(value) {
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    var current = String(settings.strategy || "manual")
    var next = String(value || "manual")
    var changes = { strategy: next }
    if (next === "manual" && current !== "manual" && !root.manualWorkspaceRulesInitialized) {
      changes.rules = Model.manualWorkspaceRulesFromPlan(root.workspacePlan, root.draftProfile)
      root.manualWorkspaceRulesInitialized = changes.rules.length > 0
    }
    root.editWorkspaces(changes)
  }

  function setWorkspaceCount(value) {
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    var maximum = Math.floor(root.bounded(Number(value || 1), 1, root.workspaceValueMaximum))
    if (String(settings.strategy || "") === "manual") {
      root.editWorkspaces({
        max_workspaces: maximum,
        rules: Model.resizeManualWorkspaceRules(settings.rules, root.draftProfile, maximum)
      })
      root.manualWorkspaceRulesInitialized = true
      return
    }
    root.editWorkspaces({ max_workspaces: maximum })
  }

  function moveManualWorkspace(row, delta) {
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    root.workspaceKeyboardIndex = root.workspaceListKeyboardStart + Number(row || 0)
    root.editWorkspaces({
      rules: Model.cycleManualWorkspaceRule(settings.rules, root.draftProfile, row, delta)
    })
    root.manualWorkspaceRulesInitialized = true
  }

  function ensureManualWorkspaceRules() {
    if (!root.managedChecked || !root.editorReady || root.editPending
        || root.previewTransaction !== "") return
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    if (String(settings.strategy || "") !== "manual"
        || (settings.rules instanceof Array && settings.rules.length > 0)) return
    var rules = Model.manualWorkspaceRulesFromPlan(root.workspacePlan, root.draftProfile)
    if (rules.length === 0) return
    root.manualWorkspaceRulesInitialized = true
    root.editWorkspaces({ rules: rules })
  }

  function moveWorkspaceMonitor(key, delta) {
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    var order = settings.monitor_order instanceof Array ? settings.monitor_order.slice() : []
    var index = order.indexOf(String(key || ""))
    var target = index + Number(delta || 0)
    if (index < 0 || target < 0 || target >= order.length) return
    var moved = order[index]
    order[index] = order[target]
    order[target] = moved
    root.editWorkspaces({ monitor_order: order })
  }

  function selectOutput(delta) {
    var next = Model.adjacentOutputKey(root.draftProfile, root.selectedOutputKey, delta)
    if (next !== "") root.selectedOutputKey = next
  }

  function nudgeSelectedOutput(dx, dy) {
    var output = root.selectedOutput
    if (!output || !root.managedChecked || root.editPending || root.previewTransaction !== "") return
    if (String(output.mirror_of || "") !== "") {
      root.lastError = String(output.name || "This display") + " mirrors another display and follows it."
      return
    }
    root.editOutput({
      x: Number(output.x || 0) + Number(dx || 0),
      y: Number(output.y || 0) + Number(dy || 0)
    })
  }

  function snapSelectedOutput(direction) {
    if (!root.managedChecked || root.editPending || root.previewTransaction !== "") return
    var position = Model.snapOutputPosition(root.draftProfile, root.selectedOutputKey, direction)
    if (!position) {
      root.lastError = "No other enabled display is available for snapping."
      return
    }
    root.editOutput({ x: position.x, y: position.y })
  }

  function cycleLayoutKeyboardPane(direction) {
    var panes = ["canvas", "display", "color"]
    var current = panes.indexOf(root.keyboardLayoutPane)
    root.keyboardLayoutPane = panes[Model.wrapIndex(current + direction, panes.length)]
    if (root.keyboardLayoutPane !== "canvas") {
      root.inspectorPage = root.keyboardLayoutPane
      var fields = root.keyboardLayoutPane === "display"
        ? root.displayKeyboardFields : root.colorKeyboardFields
      if (fields.indexOf(root.keyboardInspectorField) < 0)
        root.keyboardInspectorField = fields[0]
    }
  }

  function moveInspectorCursor(delta) {
    var fields = root.inspectorPage === "display"
      ? root.displayKeyboardFields : root.colorKeyboardFields
    var current = fields.indexOf(root.keyboardInspectorField)
    root.keyboardInspectorField = fields[Model.wrapIndex(current + delta, fields.length)]
  }

  function inspectorHasCursor(field) {
    return root.expanded && root.activePage === "layout"
      && root.keyboardLayoutPane !== "canvas"
      && root.keyboardInspectorField === field
  }

  function bounded(value, minimum, maximum) {
    return Math.max(minimum, Math.min(maximum, value))
  }

  function adjustInspectorField(delta) {
    var output = root.selectedOutput
    if (!output || !root.managedChecked || root.editPending || root.previewTransaction !== "") return
    var field = root.keyboardInspectorField
    var edit = ({})
    if (field === 0) edit.enabled = output.enabled === false
    else if (field === 1) edit.mode = Model.cycleOptionValue(
      Model.modeOptions(root.editorDocument.displays, root.selectedOutputKey), Model.outputMode(output), delta)
    else if (field === 2) edit.scale = root.bounded(Number(output.scale || 1) + delta * 0.05, 0.25, 4)
    else if (field === 3) edit.bitdepth = Number(Model.cycleOptionValue(root.bitdepthOptions,
      String(output.bitdepth || 8), delta))
    else if (field === 4) edit.cm = Model.cycleOptionValue(root.colorManagementOptions,
      String(output.cm || "srgb"), delta)
    else if (field === 5) edit.vrr = Number(Model.cycleOptionValue(root.vrrOptions,
      String(output.vrr || 0), delta))
    else if (field === 6) edit.transform = Number(Model.cycleOptionValue(root.transformOptions,
      String(output.transform || 0), delta))
    else if (field === 7) edit.x = Number(output.x || 0) + delta * 10
    else if (field === 8) edit.y = Number(output.y || 0) + delta * 10
    else if (field === 9) edit.mirror_of = Model.cycleOptionValue(
      Model.mirrorOptions(root.draftProfile, root.selectedOutputKey), String(output.mirror_of || ""), delta)
    else if (field === 10) edit.sdr_brightness = root.bounded(Number(output.sdr_brightness || 1) + delta * 0.05, 0, 3)
    else if (field === 11) edit.sdr_saturation = root.bounded(Number(output.sdr_saturation || 1) + delta * 0.05, 0, 3)
    else if (field === 12) edit.sdr_min_luminance = root.bounded(Number(output.sdr_min_luminance || 0) + delta * 0.005, 0, 1)
    else if (field === 13) edit.sdr_max_luminance = root.bounded(Number(output.sdr_max_luminance || 0) + delta * 10, 0, 1000)
    else if (field === 14) edit.sdr_eotf = Model.cycleOptionValue(sdrCurveDropdown.options,
      String(output.sdr_eotf || "default"), delta)
    else if (field === 15) edit.min_luminance = root.bounded(Number(output.min_luminance || 0) + delta * 0.001, 0, 1000)
    else if (field === 16) edit.max_luminance = root.bounded(Number(output.max_luminance || 0) + delta * 10, 0, 2000)
    else if (field === 17) edit.max_avg_luminance = root.bounded(Number(output.max_avg_luminance || 0) + delta * 10, 0, 2000)
    else if (field === 18) edit.supports_wide_color = Number(Model.cycleOptionValue(root.triStateOptions,
      String(output.supports_wide_color || 0), delta))
    else if (field === 19) edit.supports_hdr = Number(Model.cycleOptionValue(root.triStateOptions,
      String(output.supports_hdr || 0), delta))
    else return
    root.editOutput(edit)
  }

  function activateInspectorField() {
    if (!root.selectedOutput || !root.managedChecked || root.editPending) return
    var field = root.keyboardInspectorField
    if (field === 0) root.adjustInspectorField(1)
    else if (field === 1) modeDropdown.open()
    else if (field === 2) scaleDropdown.open()
    else if (field === 3) bitdepthDropdown.open()
    else if (field === 4) colorManagementDropdown.open()
    else if (field === 5) vrrDropdown.open()
    else if (field === 6) rotationDropdown.open()
    else if (field === 7) positionXField.field.forceActiveFocus()
    else if (field === 8) positionYField.field.forceActiveFocus()
    else if (field === 9) mirrorDropdown.open()
    else if (field === 10) sdrBrightnessField.input.forceActiveFocus()
    else if (field === 11) sdrSaturationField.input.forceActiveFocus()
    else if (field === 12) sdrMinLuminanceField.input.forceActiveFocus()
    else if (field === 13) sdrMaxLuminanceField.input.forceActiveFocus()
    else if (field === 14) sdrCurveDropdown.open()
    else if (field === 15) minLuminanceField.input.forceActiveFocus()
    else if (field === 16) maxLuminanceField.input.forceActiveFocus()
    else if (field === 17) maxAvgLuminanceField.input.forceActiveFocus()
    else if (field === 18) forceWideDropdown.open()
    else if (field === 19) forceHdrDropdown.open()
    else if (field === 20) iccProfileInput.forceActiveFocus()
  }

  function selectSavedProfile(delta) {
    var profiles = root.editorDocument && root.editorDocument.profiles instanceof Array
      ? root.editorDocument.profiles : []
    var selected = Model.adjacentProfileName(profiles, root.selectedSavedProfileName, delta)
    if (selected !== "") root.selectedSavedProfileName = selected
  }

  function loadSelectedSavedProfile() {
    if (!root.selectedSavedProfile) return
    root.draftProfile = Model.clone(root.selectedSavedProfile)
    root.profileDefaults = Model.clone(root.selectedSavedProfile)
    root.workspacePlan = Model.clone(root.selectedSavedWorkspacePlan) || []
    var workspaceSettings = (root.draftProfile || {}).workspaces || {}
    root.manualWorkspaceRulesInitialized = String(workspaceSettings.strategy || "") === "manual"
      && workspaceSettings.rules instanceof Array && workspaceSettings.rules.length > 0
    root.sourceProfile = root.selectedSavedProfileName
    root.saveName = root.selectedSavedProfileName
    root.selectedOutputKey = Model.initialOutputKey(root.draftProfile, root.editorDocument.displays)
    root.draftDirty = true
    root.creatingProfile = false
    root.activePage = "layout"
    root.keyboardLayoutPane = "canvas"
    root.lastError = ""
  }

  function deleteSelectedSavedProfile() {
    var name = String(root.selectedSavedProfileName || "")
    if (name === "" || root.previewTransaction !== "") return
    root.lastError = ""
    root.send("delete", { name: name }, { name: name })
  }

  function beginExecEdit() {
    if (!root.selectedSavedProfile) return
    root.execDraft = String(root.selectedSavedProfile.exec || "")
    root.execEditing = true
    Qt.callLater(function() { profileExecInput.forceActiveFocus() })
  }

  function commitExecEdit() {
    if (!root.selectedSavedProfile) {
      root.execEditing = false
      return
    }
    var profile = Model.clone(root.selectedSavedProfile)
    profile.exec = String(root.execDraft || "").trim()
    root.execEditing = false
    root.send("save", { profile: profile }, { kind: "exec", name: profile.name })
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function workspaceKeyboardCount() {
    var settings = ((root.draftProfile || {}).workspaces || {})
    if (root.workspaceStrategy === "manual")
      return root.workspaceListKeyboardStart + root.manualWorkspaceRows.length
    var order = settings.monitor_order || []
    return root.workspaceListKeyboardStart + order.length
  }

  function normalizeWorkspaceCursor() {
    root.workspaceKeyboardIndex = Model.wrapIndex(
      root.workspaceKeyboardIndex, root.workspaceKeyboardCount())
    if (manualAssignmentList.visible
        && root.workspaceKeyboardIndex >= root.workspaceListKeyboardStart)
      manualAssignmentList.positionViewAtIndex(
        root.workspaceKeyboardIndex - root.workspaceListKeyboardStart, ListView.Contain)
  }

  function moveWorkspaceCursor(delta) {
    root.workspaceKeyboardIndex = Model.wrapIndex(
      root.workspaceKeyboardIndex + delta, root.workspaceKeyboardCount())
    if (manualAssignmentList.visible
        && root.workspaceKeyboardIndex >= root.workspaceListKeyboardStart)
      manualAssignmentList.positionViewAtIndex(
        root.workspaceKeyboardIndex - root.workspaceListKeyboardStart, ListView.Contain)
  }

  function adjustWorkspaceKeyboard(delta) {
    if (!root.managedChecked || root.editPending || root.previewTransaction !== "") return
    var settings = Model.clone((root.draftProfile || {}).workspaces || {}) || {}
    var index = root.workspaceKeyboardIndex
    if (index === 0) root.editWorkspaces({ enabled: !settings.enabled })
    else if (index === 1) root.changeWorkspaceStrategy(
      Model.cycleOptionValue(["manual", "sequential", "interleave"],
        String(settings.strategy || "manual"), delta))
    else if (index === 2) root.setWorkspaceCount(
      (String(settings.strategy || "") === "manual"
        ? Model.manualWorkspaceCount(settings)
        : Number(settings.max_workspaces || 9)) + delta)
    else if (index === 3 && root.workspaceGroupSizeApplicable) {
      root.editWorkspaces({
        group_size: Math.floor(root.bounded(Number(settings.group_size || 3) + delta,
          1, root.workspaceValueMaximum))
      })
    }
    else {
      if (String(settings.strategy || "") === "manual") {
        root.moveManualWorkspace(index - root.workspaceListKeyboardStart, delta)
        return
      }
      var order = settings.monitor_order instanceof Array ? settings.monitor_order : []
      var orderIndex = index - root.workspaceListKeyboardStart
      var target = orderIndex + delta
      if (orderIndex < 0 || orderIndex >= order.length || target < 0 || target >= order.length) return
      root.moveWorkspaceMonitor(String(order[orderIndex] || ""), delta)
      root.workspaceKeyboardIndex = root.workspaceListKeyboardStart + target
    }
  }

  function draftName() {
    return root.sourceProfile !== "" ? root.sourceProfile : String(root.saveName || "").trim()
  }

  function previewCoordinatorReady(method) {
    return !!root.previewCoordinator
      && root.previewCoordinator.connected === true
      && typeof root.previewCoordinator[method] === "function"
  }

  // Flash the Windows-style rank overlay on every physical screen. The
  // windows are owned by the bar widget host (hostWidget.identifyProxy), so
  // the flash survives closing this panel.
  property var identifyProxy: null

  function identify() {
    if (root.identifyProxy && typeof root.identifyProxy.identifyDisplays === "function") {
      root.identifyProxy.identifyDisplays()
    } else if (root.hostWidget && typeof root.hostWidget.identifyDisplays === "function") {
      root.hostWidget.identifyDisplays()
    } else {
      root.lastError = "Display identification is unavailable right now."
    }
  }

  function previewDraft() {
    if (!root.managedChecked) return
    var name = root.draftName()
    if (name === "") {
      root.lastError = "Give this layout a profile name before previewing it."
      return
    }
    root.lastError = ""
    root.previewPending = true
    if (root.previewCoordinatorReady("startDraftPreview")) {
      if (!root.previewCoordinator.startDraftPreview(
          Model.namedProfile(root.draftProfile, name), 10)) {
        root.previewPending = false
        root.lastError = String(root.previewCoordinator.errorMessage
          || "Could not open the display confirmation.")
      }
      return
    }
    root.send("preview", {
      profile: Model.namedProfile(root.draftProfile, name),
      timeout_seconds: 10,
      save_on_commit: true
    }, { kind: "draft" })
  }

  function applyDraft() {
    if (!root.managedChecked || root.previewTransaction !== "" || root.previewPending) return
    var name = root.draftName() || "draft"
    var profile = Model.namedProfile(root.draftProfile, name)
    root.lastError = ""
    root.previewPending = true
    if (root.previewCoordinatorReady("startDraftApply")) {
      if (!root.previewCoordinator.startDraftApply(profile, 10)) {
        root.previewPending = false
        root.lastError = String(root.previewCoordinator.errorMessage
          || "Could not open the display confirmation.")
      }
      return
    }
    root.send("preview", {
      profile: profile,
      timeout_seconds: 10,
      save_on_commit: false
    }, { kind: "draft-apply" })
  }

  function keyboardSaveDraft() {
    if (root.draftName() !== "") {
      root.previewDraft()
      return
    }
    root.creatingProfile = true
    root.saveName = ""
    Qt.callLater(function() { profileNameInput.forceActiveFocus() })
  }

  function handleExpandedMove(dx, dy) {
    if (root.keyboardHelpOpen) {
      root.keyboardHelpOpen = false
      return
    }
    if (root.previewTransaction !== "") return
    if (root.activePage === "layout") {
      if (root.keyboardLayoutPane === "canvas") root.nudgeSelectedOutput(dx * 100, dy * 100)
      else if (dy !== 0) root.moveInspectorCursor(dy)
      else if (dx !== 0) root.adjustInspectorField(dx)
    } else if (root.activePage === "profiles") {
      if (dy !== 0) root.selectSavedProfile(dy)
    } else if (root.activePage === "workspaces") {
      if (dy !== 0) root.moveWorkspaceCursor(dy)
      else if (dx !== 0) root.adjustWorkspaceKeyboard(dx)
    }
  }

  function handleExpandedActivate(returnPressed) {
    if (root.keyboardHelpOpen) {
      root.keyboardHelpOpen = false
      return
    }
    if (root.previewTransaction !== "") {
      root.keepPreview()
      return
    }
    if (root.activePage === "layout") {
      if (root.keyboardLayoutPane === "canvas") {
        if (returnPressed) root.cycleLayoutKeyboardPane(1)
        else if (root.selectedOutput) root.editOutput({ enabled: root.selectedOutput.enabled === false })
      } else root.activateInspectorField()
    } else if (root.activePage === "profiles") {
      if (returnPressed) root.activateSelectedSavedProfile()
      else root.setProfileAutomatic(!root.profileAutomatic)
    } else if (root.activePage === "workspaces") {
      root.adjustWorkspaceKeyboard(1)
    }
  }

  function handleExpandedTab(direction) {
    if (root.keyboardHelpOpen) {
      root.keyboardHelpOpen = false
      return
    }
    if (root.activePage === "layout") root.cycleLayoutKeyboardPane(direction)
  }

  function handleExpandedText(text) {
    var key = String(text || "")
    if (root.keyboardHelpOpen) {
      root.keyboardHelpOpen = false
      return
    }
    if (root.previewTransaction !== "") {
      if (key === "y" || key === "Y") root.keepPreview()
      else if (key === "n" || key === "N") root.revertPreview()
      return
    }
    if (key === "1" || key === "2" || key === "3") {
      root.activePage = key === "1" ? "layout" : (key === "2" ? "profiles" : "workspaces")
      return
    }
    if (key === "?") {
      root.keyboardHelpOpen = true
      return
    }
    if (key === "q") {
      root.close()
      return
    }
    if (key === "R") {
      if (root.daemonOutdated) root.restartService()
      return
    }
    if (key === "r") {
      root.requestEditorState()
      return
    }
    if (key === "s") {
      root.keyboardSaveDraft()
      return
    }
    if (key === "a") {
      if (root.activePage === "profiles") root.activateSelectedSavedProfile()
      else root.applyDraft()
      return
    }

    if (root.activePage === "layout") {
      if (key === "0") root.editOutput({ x: 0, y: 0 })
      else if (key === "[") root.selectOutput(-1)
      else if (key === "]") root.selectOutput(1)
      else if (root.keyboardLayoutPane === "canvas" && key === "H") root.nudgeSelectedOutput(-500, 0)
      else if (root.keyboardLayoutPane === "canvas" && key === "L") root.nudgeSelectedOutput(500, 0)
      else if (root.keyboardLayoutPane === "canvas" && key === "K") root.nudgeSelectedOutput(0, -500)
      else if (root.keyboardLayoutPane === "canvas" && key === "J") root.nudgeSelectedOutput(0, 500)
      else if (root.keyboardLayoutPane !== "canvas" && (key === "-" || key === "_")) root.adjustInspectorField(-1)
      else if (root.keyboardLayoutPane !== "canvas" && (key === "+" || key === "=")) root.adjustInspectorField(1)
    } else if (root.activePage === "profiles") {
      if (key === "e") root.beginExecEdit()
      else if (key === "d") root.deleteSelectedSavedProfile()
    } else if (root.activePage === "workspaces") {
      if (key === "-" || key === "_") root.adjustWorkspaceKeyboard(-1)
      else if (key === "+" || key === "=") root.adjustWorkspaceKeyboard(1)
    }
  }

  function previewProfile(name) {
    var selected = String(name || root.profileChoice || "")
    if (selected === "") return
    if (!root.managedChecked) return
    if (root.profileAutomatic) {
      root.lastError = "Turn off automatic profile selection before activating a profile."
      return
    }
    root.lastError = ""
    root.previewPending = true
    if (root.previewCoordinatorReady("startSavedProfilePreview")) {
      if (!root.previewCoordinator.startSavedProfilePreview(selected, 10)) {
        root.previewPending = false
        root.lastError = String(root.previewCoordinator.errorMessage
          || "Could not open the display confirmation.")
      }
      return
    }
    root.send("preview", { profile_name: selected, timeout_seconds: 10 }, {
      kind: "profile",
      name: selected
    })
  }

  function activateSelectedSavedProfile() {
    var selected = String(root.selectedSavedProfileName || "")
    if (selected === "" || selected === root.activeProfile) return
    root.profileChoice = selected
    root.previewProfile(selected)
  }

  function setProfileAutomatic(enabled) {
    if (!root.managedChecked || !root.backendConnected || root.profileModePending || root.previewTransaction !== "") return
    root.lastError = ""
    if (enabled && root.activeProfile !== "") {
      root.profileChoice = root.activeProfile
      root.selectedSavedProfileName = root.activeProfile
    }
    root.profileModePending = true
    root.send("set_profile_auto", { enabled: enabled })
  }

  function beginCreateProfile() {
    if (!root.managedChecked || !root.editorReady || root.previewTransaction !== "" || root.previewPending) return
    root.lastError = ""
    root.profileDefaults = Model.clone(root.draftProfile)
    root.sourceProfile = ""
    root.saveName = ""
    root.creatingProfile = true
    root.activePage = "layout"
    root.expanded = true
    Qt.callLater(function() { profileNameInput.forceActiveFocus() })
  }

  function keepPreview() {
    if (root.previewTransaction === "" || root.previewPending) return
    root.previewPending = true
    if (root.previewCoordinator
        && String(root.previewCoordinator.transactionId || "") === root.previewTransaction) {
      if (!root.previewCoordinator.keep()) root.previewPending = false
      return
    }
    root.send("commit", {
      transaction_id: root.previewTransaction,
      save: root.previewKind === "draft"
    }, { kind: root.previewKind })
  }

  function revertPreview() {
    if (root.previewTransaction === "" || root.previewPending) return
    root.previewPending = true
    if (root.previewCoordinator
        && String(root.previewCoordinator.transactionId || "") === root.previewTransaction) {
      if (!root.previewCoordinator.revert()) root.previewPending = false
      return
    }
    root.send("revert", { transaction_id: root.previewTransaction }, { kind: root.previewKind })
  }

  function clearPreview(reload) {
    root.previewTransaction = ""
    root.previewKind = ""
    root.previewDeadline = ""
    root.previewSeconds = 0
    root.previewPending = false
    previewTimer.stop()
    if (reload) root.requestEditorState()
  }

  function updatePreviewClock() {
    var deadline = Date.parse(root.previewDeadline)
    if (!isFinite(deadline)) return
    root.previewSeconds = Math.max(0, Math.ceil((deadline - Date.now()) / 1000))
    if (root.previewSeconds === 0) root.clearPreview(true)
  }

  function updateDocument(value) {
    if (!value || typeof value !== "object") return
    root.document = value
    root.documentReady = true
    root.syncDaemonPreview(value.daemon ? value.daemon.preview : null)
    if (root.serviceActionPending) {
      var unmanaged = !!(value.daemon && value.daemon.unmanaged)
      if (root.serviceTargetManaged === !unmanaged) {
        root.serviceActionPending = false
        root.serviceAction = ""
        serviceConfirmationTimer.stop()
      }
    }
  }

  function syncDaemonPreview(pending) {
    var id = pending ? String(pending.transaction_id || "") : ""
    if (id !== "") {
      var coordinated = root.previewCoordinator
        && String(root.previewCoordinator.transactionId || "") === id
      if (!coordinated && !Model.canConfirmPreview(pending, root.previewTransaction)) return
      // The shell service recovers abandoned previews when it is available.
      if (!coordinated && root.previewTransaction !== id
          && root.previewCoordinatorReady("keep")) return
      root.previewTransaction = id
      root.previewKind = pending.save_on_commit ? "draft" : "profile"
      root.previewDeadline = String(pending.deadline || "")
      if (pending.profile && pending.profile.outputs instanceof Array) {
        root.draftProfile = Model.clone(pending.profile)
        root.profileChoice = String(pending.profile_name || pending.profile.name || "")
        root.selectedSavedProfileName = root.profileChoice
      }
      root.updatePreviewClock()
      previewTimer.start()
      if ((!root.previewCoordinator || !root.previewCoordinator.connected)
          && !root.opened && !previewRecoveryTimer.running)
        previewRecoveryTimer.start()
      return
    }
    if (root.previewTransaction !== "" && !root.previewPending) root.clearPreview(false)
  }

  function handleMessage(line) {
    var envelope = Model.parseEnvelope(line)
    if (!envelope) {
      root.lastError = "hyprmoncfg returned an invalid IPC message."
      return
    }
    if (envelope.type === "event") {
      if (envelope.event === "status") root.updateDocument(envelope.data)
      return
    }

    var method = root.pendingMethods[String(envelope.id)] || ""
    var context = root.pendingContexts[String(envelope.id)] || ({})
    delete root.pendingMethods[String(envelope.id)]
    delete root.pendingContexts[String(envelope.id)]
    if (envelope.error) {
      if (method === "editor_state") root.editorLoading = false
      if (method === "edit_profile") root.editPending = false
      if (method === "preview" || method === "commit" || method === "revert") root.previewPending = false
      if (method === "set_profile_auto") root.profileModePending = false
      if (root.universalScaleActive) {
        // Abandon the queue on error: a mid-sequence failure leaves the draft
        // partially edited; the user reviews lastError and the editor state.
        root.universalScaleQueue = []
        root.universalScaleActive = false
      }
      root.lastError = String(envelope.error.message || "hyprmoncfg request failed")
      return
    }
    if (method === "status" || method === "subscribe") {
      root.updateDocument(envelope.result)
      if (method === "subscribe" && root.opened) root.requestEditorState()
    }
    else if (method === "editor_state") root.updateEditor(envelope.result)
    else if (method === "edit_profile") {
      var result = envelope.result || {}
      if (!result.profile || !(result.profile.outputs instanceof Array)) {
        root.editPending = false
        root.lastError = "hyprmoncfg returned an invalid edited profile."
        return
      }
      root.draftProfile = result.profile
      root.workspacePlan = result.workspace_plan instanceof Array ? result.workspace_plan : []
      root.editPending = false
      root.draftDirty = true
      if (root.universalScaleActive) Qt.callLater(function() { root.drainUniversalScaleQueue() })
      Qt.callLater(function() {
        root.normalizeWorkspaceCursor()
        if (root.activePage === "workspaces") root.ensureManualWorkspaceRules()
      })
    } else if (method === "preview") {
      var transaction = envelope.result || {}
      root.previewTransaction = String(transaction.id || "")
      root.previewKind = String(context.kind || "profile")
      root.previewDeadline = String(transaction.deadline || "")
      root.previewPending = false
      root.updatePreviewClock()
      previewTimer.start()
    } else if (method === "commit" || method === "revert") {
      root.clearPreview(true)
    } else if (method === "set_profile_auto") {
      root.profileModePending = false
    } else if (method === "save" || method === "delete") {
      root.requestEditorState()
    }
  }

  function itemCount() {
    if (!root.compatible) return 1
    return root.layoutRowIndex + 1
  }

  function moveCursor(delta) {
    root.cursorActive = true
    root.cursorIndex = Math.max(0, Math.min(root.itemCount() - 1, root.cursorIndex + delta))
  }

  function activateCursor() {
    if (root.compactTab !== "layout") return
    if (!root.compatible) {
      Qt.openUrlExternally("https://github.com/crmne/hyprmoncfg#install")
      return
    }
    if (root.cursorIndex === 0) {
      root.setManaged(!root.managedChecked)
      return
    }
    var row = root.actionRows[root.cursorIndex - 1]
    if (row) {
      root.activateRow(String(row.id))
      return
    }
    root.launchTui()
  }

  function activateRow(id) {
    if (id === "restart-service") root.restartService()
    else if (id === "panel-updates")
      Qt.openUrlExternally("https://plugins.omarchy.org/plugin.html?id=crmne.hyprmoncfg")
  }

  Component.onCompleted: root.checkInstallation()
  onCompactTabChanged: {
    // Profiles can change outside the panel (CLI, daemon); refresh the
    // picker's source whenever the Display tab (which hosts it) is shown.
    if (root.compactTab === "display" && root.backendConnected) root.requestEditorState()
  }
  onActivePageChanged: {
    if (root.activePage === "workspaces")
      Qt.callLater(function() { root.ensureManualWorkspaceRules() })
  }

  Connections {
    target: root.previewCoordinator
    ignoreUnknownSignals: true
    function onTransactionIdChanged() { root.syncDaemonPreview(root.daemonPreview) }
    function onRequestFinished(success, message) {
      root.previewPending = false
      if (!success && String(message || "") !== "") root.lastError = String(message)
    }
  }

  onOpenedChanged: {
    if (opened) {
      root.cursorIndex = 0
      root.cursorActive = false
      root.keyboardLayoutPane = "canvas"
      root.keyboardInspectorField = 0
      root.workspaceKeyboardIndex = 0
      root.checkInstallation()
      if (root.compatible) root.checkServiceState()
      if (root.backendConnected) root.requestEditorState()
      root.refreshWindowMode()
      root.refreshBarWidth()
      brightnessSelectionTimer.restart()
    } else {
      brightnessSetDebounce.stop()
    }
  }

  Socket {
    id: backendSocket
    path: root.socketPath
    connected: false
    parser: SplitParser {
      splitMarker: "\n"
      onRead: function(line) { root.handleMessage(line) }
    }
    onConnectedChanged: {
      if (connected) {
        root.connectionGrace = false
        root.lastError = ""
        root.subscribe()
      } else {
        root.pendingMethods = ({})
        root.pendingContexts = ({})
        root.editorReady = false
        root.editorLoading = false
        root.editPending = false
        root.profileModePending = false
        root.clearPreview(false)
        if (root.compatible && (root.serviceEnabled || root.serviceActive))
          serviceRefreshTimer.restart()
      }
    }
    onError: function(error) { backendSocket.connected = false }
  }

  Process {
    id: whichProcess
    stdout: StdioCollector { id: versionOutput; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("which", exitCode, exitStatus)
      root.checkingInstallation = false
      root.installationStateKnown = true
      var probedInstalled = exitCode === 0
      var probedCompatible = probedInstalled && Model.versionAtLeast(versionOutput.text, "1.18.3")

      root.installed = probedInstalled
      root.installedVersion = probedInstalled ? String(versionOutput.text || "") : ""
      root.compatible = probedCompatible
      if (root.compatible) {
        root.checkServiceState()
      } else {
        backendSocket.connected = false
        root.serviceStateKnown = false
      }
    }
  }

  Process {
    id: windowModeProbe
    stdout: StdioCollector { id: windowModeOutput; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("windowMode", exitCode, exitStatus)
      root.windowModeKnown = true
      // exit 0 only: a deadline (124) or any other death must not read as "available"
      root.windowModeAvailable = exitCode === 0
      if (root.windowModeAvailable) {
        var status = String(windowModeOutput.text || "").trim()
        root.windowMode = ["float", "tile", "off"].indexOf(status) >= 0 ? status : "off"
      }
    }
  }

  Process {
    id: barWidthProbe
    stdout: StdioCollector { id: barWidthOutput; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("barWidth", exitCode, exitStatus)
      var pct = Math.round(Number(String(barWidthOutput.text || "").trim()))
      root.barWidthPercent = isFinite(pct) && pct >= 50 && pct <= 100 ? pct : 100
    }
  }

  Process {
    id: barWidthSet
    onExited: function(exitCode, exitStatus) {
      root.barWidthPending = false
      if (exitCode !== 0) {
        root.lastError = "ultrawide-bar-width failed (exit " + exitCode + ")"
        root.refreshBarWidth()
      }
      root.noteProbeExit("barWidthSet", exitCode, exitStatus)
    }
  }

  Process {
    id: windowModeSet
    onExited: function(exitCode, exitStatus) {
      if (exitCode === 0) {
        root.windowMode = root.windowModePending
        root.windowModePending = ""
      } else {
        root.windowModePending = ""
        root.lastError = "ultrawide-mode failed (exit " + exitCode + ")"
        root.refreshWindowMode()
      }
      root.noteProbeExit("windowModeSet", exitCode, exitStatus)
    }
  }

  Process {
    id: enabledProcess
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("service", exitCode, exitStatus)
      root.serviceEnabled = exitCode === 0
      activeProcess.command = Probe.wrap(Probe.DEADLINE_MS.service,
        ["systemctl", "--user", "is-active", "--quiet", "hyprmoncfgd.service"])
      activeProcess.running = true
    }
  }

  Process {
    id: activeProcess
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("service", exitCode, exitStatus)
      var wasActive = root.serviceActive
      root.serviceActive = exitCode === 0
      root.serviceStateKnown = true
      if (root.serviceActive) {
        if (!root.backendConnected) {
          if (!wasActive) {
            root.connectionGrace = true
            connectionGraceTimer.restart()
          }
          root.connectBackend()
        }
      } else {
        root.connectionGrace = false
        backendSocket.connected = false
      }
      if (root.serviceActionPending && !serviceProcess.running) {
        // Turning management off no longer stops the unit, so only the
        // managed direction can be confirmed from systemctl. The other one is
        // confirmed by the daemon's status document in updateDocument.
        var confirmed = root.serviceTargetManaged
          && root.serviceEnabled
          && root.serviceActive
        if (confirmed) {
          root.serviceActionPending = false
          root.serviceAction = ""
          serviceConfirmationTimer.stop()
        } else {
          serviceRefreshTimer.restart()
        }
      }
    }
  }

  Process {
    id: serviceProcess
    stderr: StdioCollector { id: serviceStderr; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      var action = root.serviceAction
      if (exitCode !== 0) {
        root.serviceActionPending = false
        root.serviceAction = ""
        var fallback = action === "disable" ? "Could not return display management to Omarchy." : "Could not start hyprmoncfg."
        root.lastError = String(serviceStderr.text || fallback).trim()
      } else if (action === "disable") {
        root.checkServiceState()
      } else {
        root.connectionGrace = true
        connectionGraceTimer.restart()
        reconnectTimer.restart()
      }
      root.noteProbeExit("serviceAction", exitCode, exitStatus)
      if (exitCode === 0) serviceConfirmationTimer.restart()
      serviceRefreshTimer.restart()
    }
  }

  Process { id: tuiProcess }

  Timer {
    id: brightnessSelectionTimer
    interval: 80
    repeat: false
    onTriggered: root.refreshBrightness()
  }

  Timer {
    id: brightnessSetDebounce
    interval: 180
    repeat: false
    onTriggered: root.setBrightness(root.brightnessPercent)
  }

  Timer {
    interval: 5000
    repeat: true
    running: root.opened && root.brightnessConnector !== ""
    onTriggered: root.refreshBrightness()
  }

  Process {
    id: brightnessReadProcess
    stdout: StdioCollector { id: brightnessReadOutput; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("brightness", exitCode, exitStatus)
      var connector = root.brightnessReadConnector
      var parsed = Number(String(brightnessReadOutput.text || "").trim())
      if (connector === root.brightnessConnector) {
        root.brightnessLoading = false
        root.brightnessAvailable = exitCode === 0 && isFinite(parsed)
        if (root.brightnessAvailable) root.brightnessPercent = Model.clampBrightness(parsed)
      }
      if (root.brightnessReadQueued) {
        root.brightnessReadQueued = false
        brightnessSelectionTimer.restart()
      }
    }
  }

  Process {
    id: brightnessSetProcess
    onExited: function(exitCode, exitStatus) {
      root.noteProbeExit("brightnessSet", exitCode, exitStatus)
      var completedConnector = root.brightnessSetConnector
      if (exitCode !== 0 && completedConnector === root.brightnessConnector) {
        root.brightnessAvailable = false
      }

      if (root.brightnessSetQueued) {
        root.brightnessSetQueued = false
        if (root.pendingBrightnessConnector === root.brightnessConnector)
          root.startBrightnessSet(root.pendingBrightnessConnector, root.pendingBrightnessPercent)
        return
      }

      if (root.brightnessReadQueued) {
        root.brightnessReadQueued = false
        // Avoid Omarchy's known immediate-read race after a successful write.
        // A new selection needs a read now; this display can wait for the
        // regular five-second reconciliation.
        if (completedConnector !== root.brightnessConnector || exitCode !== 0)
          brightnessSelectionTimer.restart()
      }
    }
  }

  Timer {
    id: serviceRefreshTimer
    interval: 250
    onTriggered: root.checkServiceState()
  }

  Timer {
    id: serviceDiscoveryTimer
    interval: 2000
    repeat: true
    running: root.compatible && !root.backendConnected && !root.serviceActionPending
    onTriggered: root.checkServiceState()
  }

  Timer {
    id: connectionGraceTimer
    interval: 2000
    onTriggered: root.connectionGrace = false
  }

  Timer {
    id: serviceConfirmationTimer
    interval: 5000
    onTriggered: {
      if (!root.serviceActionPending) return
      root.serviceActionPending = false
      root.serviceAction = ""
      root.lastError = "Could not confirm the automatic switching state."
      root.checkServiceState()
    }
  }

  Timer {
    id: reconnectTimer
    interval: 1000
    repeat: true
    running: root.compatible
      && (root.serviceActive || (root.serviceActionPending && root.serviceTargetManaged))
      && !root.backendConnected
    onTriggered: {
      root.checkServiceState()
      root.connectBackend()
    }
  }

  Timer {
    id: previewTimer
    interval: 250
    repeat: true
    onTriggered: root.updatePreviewClock()
  }

  // Applying a profile can rebuild Omarchy's per-screen bar and destroy the
  // panel that initiated the preview. The daemon keeps the transaction alive;
  // ask the shared bar host to reopen this widget on the focused output so the
  // replacement instance can show the same Keep/Revert choice.
  Timer {
    id: previewRecoveryTimer
    property int attempts: 0
    interval: 150
    repeat: true
    onRunningChanged: if (running) attempts = 0
    onTriggered: {
      attempts++
      if (root.previewTransaction === "" || root.opened) {
        stop()
        return
      }
      if (root.bar && typeof root.bar.summonBarWidget === "function")
        root.bar.summonBarWidget(root.moduleName)
      if (attempts >= 20) stop()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root  // must be an object with close() (the Panel itself);
                 // barIdentity (the widget) makes KeyboardPanel.close()
                 // assign open=false statically, severing the open binding
                 // on first dismiss-overlay close — panel wedges until reload.
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(root.expanded ? 1120 : 430))
    contentHeight: root.expanded
      ? panel.fittedContentHeight(Style.space(780))
      : panel.fittedContentHeight(compactColumn.implicitHeight)

    Item {
      width: 0
      height: 0

      Shortcut {
        sequence: "Shift+Left"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(-10, 0)
      }
      Shortcut {
        sequence: "Shift+Right"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(10, 0)
      }
      Shortcut {
        sequence: "Shift+Up"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(0, -10)
      }
      Shortcut {
        sequence: "Shift+Down"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(0, 10)
      }
      Shortcut {
        sequence: "Ctrl+Left"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(-1, 0)
      }
      Shortcut {
        sequence: "Ctrl+Right"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(1, 0)
      }
      Shortcut {
        sequence: "Ctrl+Up"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(0, -1)
      }
      Shortcut {
        sequence: "Ctrl+Down"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.nudgeSelectedOutput(0, 1)
      }
      Shortcut {
        sequence: "Alt+Left"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.snapSelectedOutput("left")
      }
      Shortcut {
        sequence: "Alt+Right"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.snapSelectedOutput("right")
      }
      Shortcut {
        sequence: "Alt+Up"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.snapSelectedOutput("up")
      }
      Shortcut {
        sequence: "Alt+Down"
        enabled: root.opened && root.expanded && root.activePage === "layout"
          && root.keyboardLayoutPane === "canvas" && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.snapSelectedOutput("down")
      }
      Shortcut {
        sequence: "L"
        enabled: root.opened && root.expanded && root.activePage === "profiles"
          && !root.keyboardHelpOpen && !root.execEditing && !keyCatcher.blocked
        onActivated: root.loadSelectedSavedProfile()
      }
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      property bool returnPressed: false
      blocked: root.execEditing
        || profileNameInput.activeFocus
        || positionXField.field.activeFocus || positionYField.field.activeFocus
        || workspaceCountField.field.activeFocus || workspaceGroupSizeField.field.activeFocus
        || sdrBrightnessField.input.activeFocus || sdrSaturationField.input.activeFocus
        || sdrMinLuminanceField.input.activeFocus || sdrMaxLuminanceField.input.activeFocus
        || minLuminanceField.input.activeFocus || maxLuminanceField.input.activeFocus
        || maxAvgLuminanceField.input.activeFocus || iccProfileInput.activeFocus
        || modeDropdown.popupOpen || scaleDropdown.popupOpen || vrrDropdown.popupOpen
        || rotationDropdown.popupOpen || mirrorDropdown.popupOpen
        || bitdepthDropdown.popupOpen || colorManagementDropdown.popupOpen
        || sdrCurveDropdown.popupOpen || forceWideDropdown.popupOpen || forceHdrDropdown.popupOpen
        || workspaceStrategyDropdown.popupOpen
      onMoveRequested: function(dx, dy) {
        if (!root.expanded && dy !== 0) root.moveCursor(dy)
        else if (root.expanded) root.handleExpandedMove(dx, dy)
      }
      onReturnRequested: returnPressed = true
      onActivateRequested: {
        if (!root.expanded) root.activateCursor()
        else root.handleExpandedActivate(returnPressed)
        returnPressed = false
      }
      onCloseRequested: {
        if (root.keyboardHelpOpen) root.keyboardHelpOpen = false
        else if (root.previewTransaction !== "") root.revertPreview()
        else root.close()
      }
      onTabRequested: function(direction) {
        if (root.expanded) root.handleExpandedTab(direction)
        else root.switchPanel(direction)
      }
      onTextKey: function(text) { if (root.expanded) root.handleExpandedText(text) }

      Column {
        id: compactColumn
        visible: !root.expanded
        width: parent.width
        spacing: Style.space(14)

        Item {
          width: parent.width
          implicitHeight: Math.max(compactHeroIcon.implicitHeight, compactHeroLabels.implicitHeight, compactExpandButton.implicitHeight)

          Item {
            id: compactHeroIcon
            implicitWidth: compactHeroGlyph.implicitWidth
            implicitHeight: compactHeroGlyph.implicitHeight
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.backendConnected ? 1.0 : 0.6

            Text {
              textFormat: Text.PlainText
              id: compactHeroGlyph
              text: root.monitorCount > 1 ? "󰍺" : "󰍹"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }

            Text {
              textFormat: Text.PlainText
              visible: root.backendConnected
              anchors.right: compactHeroGlyph.right
              anchors.bottom: compactHeroGlyph.bottom
              anchors.rightMargin: -Style.space(2)
              anchors.bottomMargin: -Style.space(1)
              text: "󰄬"
              color: Color.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }

          Column {
            id: compactHeroLabels
            anchors.left: compactHeroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: compactExpandButton.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: "Display"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: "hyprmoncfg"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              elide: Text.ElideRight
            }
          }

          Button {
            id: compactExpandButton
            visible: root.compatible
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "Expand"
            iconText: "󰊓"
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            onClicked: root.expanded = true
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: root.lastError !== ""
          width: parent.width
          text: root.lastError
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }

        Column {
          visible: !root.compatible && !root.checkingInstallation
          width: parent.width
          spacing: Style.space(14)

          PanelSeparator { foreground: root.foreground }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.installed
              ? "Update hyprmoncfg to use the visual editor."
              : "Install hyprmoncfg to manage monitor layouts."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
          }

          Button {
            width: parent.width
            text: root.installed ? "Update hyprmoncfg" : "Install hyprmoncfg"
            iconText: root.installed ? "󰚰" : "󰏔"
            selected: !root.installed
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: Qt.openUrlExternally("https://github.com/crmne/hyprmoncfg#install")
          }
        }

        Column {
          visible: root.compatible
          width: parent.width
          spacing: Style.space(14)

          Row {
            width: parent.width
            spacing: Style.space(2)

            Repeater {
              model: root.compactTabs

              Button {
                required property var modelData
                text: String(modelData.label || "")
                selected: String(modelData.value || "") === root.compactTab
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                horizontalPadding: Style.space(8)
                verticalPadding: Style.space(4)
                onClicked: root.compactTab = String(modelData.value || "display")
              }
            }
          }

          Column {
            visible: root.compactTab === "display" && root.savedProfiles.length > 0
            width: parent.width
            spacing: Style.space(6)
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

            PanelSectionHeader {
              text: "PROFILE"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Row {
              width: parent.width
              height: compactProfilePicker.implicitHeight
              spacing: Style.space(8)

              PanelDropdown {
                id: compactProfilePicker
                width: parent.width - compactApplyProfile.width - compactNewProfile.width - parent.spacing * 2
                label: ""
                showLabel: false
                popupParent: keyCatcher
                value: root.profileChoice !== "" ? root.profileChoice
                  : (root.activeProfile !== "" ? root.activeProfile : "")
                options: {
                  var opts = []
                  for (var i = 0; i < root.savedProfiles.length; i++)
                    opts.push(String(root.savedProfiles[i].name || ""))
                  return opts
                }
                foreground: root.foreground
                background: Color.popups.background
                popupBorder: Color.popups.border
                accent: Color.accent
                fontFamily: root.fontFamily
                onChanged: function(value) {
                  if (root.profileAutomatic) {
                    root.setProfileAutomatic(false)
                  }
                  root.profileChoice = value
                }
              }

              Button {
                id: compactApplyProfile
                anchors.verticalCenter: parent.verticalCenter
                text: "Apply"
                selected: true
                bordered: true
                enabled: root.managedChecked && root.profileChoice !== ""
                  && root.profileChoice !== root.activeProfile
                  && root.previewTransaction === "" && !root.previewPending
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                onClicked: root.previewProfile(root.profileChoice)
              }

              Button {
                id: compactNewProfile
                anchors.verticalCenter: parent.verticalCenter
                text: "New"
                iconText: "󰐗"
                bordered: true
                enabled: root.managedChecked && root.editorReady
                  && root.previewTransaction === "" && !root.previewPending
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                onClicked: root.beginCreateProfile()
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: root.profileAutomatic
              width: parent.width
              text: "Automatic — best profile for the connected displays"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Button {
              width: parent.width
              visible: !root.profileAutomatic
              text: root.profileModePending ? "Resuming automatic matching…" : "Resume automatic matching"
              bordered: true
              enabled: root.managedChecked && !root.profileModePending
                && root.previewTransaction === "" && !root.previewPending
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.setProfileAutomatic(true)
            }
          }

          BrightnessControl {
            visible: root.compactTab === "display" && root.brightnessConnector !== ""
            width: parent.width
            bar: root.bar
            connector: root.brightnessConnector
            displayLabel: root.brightnessDisplayLabel
            value: root.brightnessPercent
            available: root.brightnessAvailable
            loading: root.brightnessLoading
            foreground: root.foreground
            dim: root.dim
            accent: Color.accent
            fontFamily: root.fontFamily
            onPreviewed: function(value) { root.previewBrightness(value) }
            onCommitted: function(value) {
              brightnessSetDebounce.stop()
              root.setBrightness(value)
            }
          }

          TextSizeControl {
            visible: root.compactTab === "display"
            width: parent.width
            bar: root.bar
            foreground: root.foreground
            dim: root.dim
            accent: Color.accent
            fontFamily: root.fontFamily
            onProbeExited: function(which, code, status) { root.noteProbeExit(which, code, status) }
          }

          PerMonitorScaleControl {
            visible: root.compactTab === "display"
            width: parent.width
            bar: root.bar
            profile: root.draftProfile
            editorDisplays: root.editorDocument.displays || []
            foreground: root.foreground
            dim: root.dim
            accent: Color.accent
            fontFamily: root.fontFamily
            editPending: root.editPending
            previewBusy: root.previewPending || root.previewTransaction !== ""
            errorText: root.lastError
            onRequested: function(fieldsByKey) { root.applyUniversalScale(fieldsByKey) }
          }

          Column {
            visible: root.compactTab === "layout"
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "MONITOR MANAGEMENT"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Toggle {
              width: parent.width
              label: "Managed by hyprmoncfg"
              description: {
                if (root.serviceActionPending)
                  return root.serviceTargetManaged ? "Taking control of display configuration…" : "Handing display control back…"
                if (root.serviceBroken) return "The background service could not start"
                if (root.managedChecked && root.profileAutomatic)
                  return "Switch layouts on monitor, lid, and resume events"
                if (root.managedChecked) return "Owns and applies monitor configuration"
                return "Read-only — display configuration is controlled elsewhere"
              }
              checked: root.managedChecked
              enabled: !root.serviceActionPending
              hasCursor: root.cursorActive && root.cursorIndex === 0
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.setManaged(!root.managedChecked)
            }
          }

          Repeater {
            visible: root.compactTab === "layout"
            model: root.actionRows

            ActionRow {
              required property var modelData
              required property int index
              width: parent.width
              rowIndex: 1 + index
              icon: String(modelData.icon)
              title: String(modelData.title)
              subtitle: String(modelData.subtitle)
              onActivated: root.activateRow(String(modelData.id))
            }
          }

          EditorPane {
            visible: root.compactTab === "layout"
            width: parent.width
            height: Style.space(250)
            title: "Monitor Layout"
            meta: root.monitorCount + (root.monitorCount === 1 ? " display" : " displays")
            actionLabel: "Identify"
            active: true
            foreground: root.foreground
            dim: root.dim
            accent: Color.accent
            fontFamily: root.fontFamily
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity
            onActionActivated: root.identify()

            DisplayCanvas {
              anchors.fill: parent
              profile: root.draftProfile
              editorDisplays: root.editorDocument.displays
              workspacePlan: root.workspacePlan
              emphasis: "layout"
              selectedKey: root.selectedOutputKey
              interactive: false
              selectable: root.editorReady
              movable: root.managedChecked && root.editorReady && !root.editPending && root.previewTransaction === ""
              detailed: true
              framed: false
              foreground: root.foreground
              dim: root.dim
              accent: Color.accent
              fontFamily: root.fontFamily
              onOutputSelected: function(key) { root.selectedOutputKey = key }
              onOutputMoved: function(key, x, y, snapDistance) {
                root.editOutput({ x: x, y: y, snap_distance: snapDistance }, key)
              }
            }
          }

          BorderSurface {
            visible: root.compactTab === "layout" && (root.draftDirty || root.previewTransaction !== "")
            width: parent.width
            implicitHeight: compactDraftActions.implicitHeight + Style.space(16)
            color: Style.selectedFillFor(root.foreground, Color.accent)
            borderSpec: Border.controlSpec("selected", root.foreground, Color.accent)
            radius: Style.cornerRadius
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

            Row {
              id: compactDraftActions
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(7)

              Column {
                width: parent.width - compactDiscardDraft.width - compactApplyDraft.width - parent.spacing * 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(1)

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: root.previewTransaction !== ""
                    ? (root.previewKind === "profile" ? "Keep this profile?" : "Keep this layout?")
                    : (root.editPending ? "Checking layout…" : "Layout changed")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  elide: Text.ElideRight
                }

                Text {
                  textFormat: Text.PlainText
                  visible: root.previewTransaction !== ""
                  width: parent.width
                  text: root.previewSeconds + " seconds to decide"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
              }

              Button {
                id: compactDiscardDraft
                text: root.previewTransaction !== "" ? "Revert" : "Discard"
                bordered: true
                enabled: root.previewTransaction !== ""
                  ? !root.previewPending
                  : (!root.editorLoading && !root.editPending)
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                horizontalPadding: Style.space(8)
                verticalPadding: Style.space(4)
                onClicked: {
                  if (root.previewTransaction !== "") root.revertPreview()
                  else root.requestEditorState()
                }
              }

              Button {
                id: compactApplyDraft
                text: root.previewTransaction !== ""
                  ? "Keep"
                  : (root.sourceProfile !== "" ? "Preview" : "Finish in editor")
                selected: true
                bordered: true
                enabled: !root.editPending && !root.previewPending
                  && root.managedChecked
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                horizontalPadding: Style.space(8)
                verticalPadding: Style.space(4)
                onClicked: {
                  if (root.previewTransaction !== "") root.keepPreview()
                  else if (root.sourceProfile !== "") root.previewDraft()
                  else root.expanded = true
                }
              }
            }
          }

          PanelSeparator { visible: root.compactTab === "layout"; foreground: root.foreground }

          Column {
            visible: root.compactTab === "layout"
            width: parent.width
            spacing: Style.space(6)
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

            Button {
              width: parent.width
              visible: root.profileAutomatic && root.documentReady
                && root.connectedDisplayCount > 0 && !root.exactDisplayProfile
                && root.previewTransaction === "" && !root.previewPending
              text: "Create profile"
              selected: true
              bordered: true
              enabled: root.managedChecked && root.editorReady
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.beginCreateProfile()
            }
          }

          Column {
            visible: root.compactTab === "windows"
            width: parent.width
            spacing: Style.space(10)

            PanelSectionHeader {
              text: "WINDOW MODE"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              textFormat: Text.PlainText
              visible: root.windowModeKnown && !root.windowModeAvailable
              width: parent.width
              text: "Window mode needs the Ultrawide Bar plugin (--full install): github.com/gdeyoung/omarchy-ultrawide-bar"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }

            Column {
              visible: root.windowModeAvailable
              width: parent.width
              spacing: Style.space(6)

              Row {
                width: parent.width
                spacing: Style.space(4)

                Repeater {
                  model: root.windowModeChoices

                  Button {
                    required property var modelData
                    width: (parent.width - parent.spacing * 2) / 3
                    text: String(modelData.label || "")
                    selected: root.windowMode === String(modelData.value || "")
                      || root.windowModePending === String(modelData.value || "")
                    bordered: true
                    enabled: root.windowModePending === ""
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(4)
                    verticalPadding: Style.space(6)
                    onClicked: root.setWindowMode(String(modelData.value || "off"))
                  }
                }
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: {
                  var pending = root.windowModePending !== ""
                    ? root.windowModePending : root.windowMode
                  for (var i = 0; i < root.windowModeChoices.length; i++) {
                    if (root.windowModeChoices[i].value === pending)
                      return root.windowModeChoices[i].hint
                  }
                  return ""
                }
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }

            Column {
              visible: !root.ultrawideBarActive
              width: parent.width
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: "Bar width: switch to the Ultrawide Bar to control it here — omarchy bar use gdeyoung.ultrawide-bar"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }

            Column {
              visible: root.ultrawideBarActive
              width: parent.width
              spacing: Style.space(6)

              PanelSeparator { foreground: root.foreground }

              PanelSectionHeader {
                text: "BAR WIDTH"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              PanelSlider {
                id: barWidthSlider
                width: parent.width
                bar: root.bar
                minimum: 50
                maximum: 100
                step: 5
                integer: true
                value: root.barWidthPercent
                onReleased: function(next) { root.setBarWidth(Math.round(next)) }
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.barWidthPending
                  ? "Applying…"
                  : (root.barWidthPercent < 100
                    ? root.barWidthPercent + "% of screen, centered on the midpoint"
                    : "Full width")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }

            PanelSeparator { visible: root.savedProfiles.length > 0; foreground: root.foreground }

            Column {
              visible: root.savedProfiles.length > 0 && root.windowModeAvailable
              width: parent.width
              spacing: Style.space(6)

              PanelSectionHeader {
                text: "WHEN A PROFILE APPLIES"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Repeater {
                model: root.savedProfiles

                Column {
                  required property var modelData
                  width: parent.width
                  spacing: Style.space(3)

                  Text {
                    textFormat: Text.PlainText
                    text: String(modelData.name || "")
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Row {
                    width: parent.width
                    spacing: Style.space(3)

                    Repeater {
                      model: root.windowModeChoices

                      Button {
                        id: profileModeButton
                        required property var modelData
                        readonly property var profile: parent.parent.modelData
                        width: (parent.width - parent.spacing * 2) / 3
                        text: String(modelData.label || "")
                        selected: root.profileWindowMode(profile) === String(modelData.value || "")
                        bordered: true
                        enabled: root.profileWindowModePending === ""
                          && root.managedChecked && root.previewTransaction === ""
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        fontSize: Style.font.caption
                        horizontalPadding: Style.space(2)
                        verticalPadding: Style.space(4)
                        onClicked: root.setProfileWindowMode(
                          profile, String(modelData.value || "off"))
                      }
                    }
                  }
                }
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: "Runs when the daemon applies the profile (dock, undock, lid). Super+U flips the live mode any time."
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }
          }
        }
      }

      Item {
        id: expandedEditor
        visible: root.expanded
        anchors.fill: parent

        Item {
          id: editorNav
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          height: Style.space(38)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Repeater {
              model: root.pageOptions

              Button {
                required property var modelData
                text: String(modelData.label || "")
                selected: String(modelData.value || "") === root.activePage
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                horizontalPadding: Style.space(7)
                verticalPadding: Style.space(3)
                onClicked: root.activePage = String(modelData.value || "layout")
              }
            }
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(10)

            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: "Current setup  ·  " + root.profileStatusTitle
                + (!root.managedChecked ? " · read-only"
                  : (root.profileAutomatic ? " · automatic" : " · pinned"))
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }

            Button {
              id: keyboardHelpButton
              text: ""
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              implicitWidth: keyboardHelpButtonContent.implicitWidth
                + horizontalPadding * 2 + Style.normalBorderWidth * 2
              implicitHeight: compactButton.implicitHeight

              Row {
                id: keyboardHelpButtonContent
                anchors.centerIn: parent
                spacing: Style.space(4)

                Text {
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.verticalCenterOffset: 1
                  text: "?"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                Text {
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  text: "Keys"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              onClicked: root.keyboardHelpOpen = true
            }

            Button {
              id: compactButton
              text: "Compact"
              iconText: "󰊔"
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              onClicked: root.expanded = false
            }
          }

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22)
          }
        }

        BorderSurface {
          id: previewBanner
          visible: root.previewTransaction !== ""
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: editorNav.bottom
          anchors.topMargin: Style.space(8)
          height: Style.space(58)
          color: Style.selectedFillFor(root.foreground, Color.accent)
          borderSpec: Border.controlSpec("selected", root.foreground, Color.accent)
          radius: Style.cornerRadius

          Row {
            anchors.fill: parent
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
            spacing: Style.space(10)

            Column {
              width: parent.width - keepExpandedPreview.width - revertExpandedPreview.width - parent.spacing * 2
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(1)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: "Keep this layout?"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.previewSeconds + " seconds before the previous layout returns"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            Button {
              id: revertExpandedPreview
              anchors.verticalCenter: parent.verticalCenter
              text: "Revert"
              bordered: true
              enabled: !root.previewPending
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.revertPreview()
            }

            Button {
              id: keepExpandedPreview
              anchors.verticalCenter: parent.verticalCenter
              text: root.previewKind === "draft" ? "Keep & save" : "Keep"
              selected: true
              bordered: true
              enabled: !root.previewPending
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.keepPreview()
            }
          }
        }

        Item {
          id: editorBody
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: previewBanner.visible ? previewBanner.bottom : editorNav.bottom
          anchors.bottom: editorFooter.top
          anchors.topMargin: Style.space(10)
          anchors.bottomMargin: Style.space(10)

          Item {
            visible: root.activePage === "layout"
            anchors.fill: parent

            EditorPane {
              id: layoutPane
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.round(parent.width * 0.65)
              title: "Monitor Layout"
              meta: root.hiddenDisplays
              active: root.keyboardLayoutPane === "canvas"
              foreground: root.foreground
              dim: root.dim
              accent: Color.accent
              fontFamily: root.fontFamily
              opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

              DisplayCanvas {
                anchors.fill: parent
                profile: root.draftProfile
                editorDisplays: root.editorDocument.displays
                workspacePlan: root.workspacePlan
                emphasis: "layout"
                selectedKey: root.selectedOutputKey
                interactive: false
                selectable: root.editorReady
                movable: root.managedChecked && root.editorReady && !root.editPending && root.previewTransaction === ""
                detailed: true
                framed: false
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily
                onOutputSelected: function(key) { root.selectedOutputKey = key }
                onOutputMoved: function(key, x, y, snapDistance) {
                  root.editOutput({ x: x, y: y, snap_distance: snapDistance }, key)
                }
              }
            }

            Column {
              anchors.left: layoutPane.right
              anchors.leftMargin: Style.space(10)
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              spacing: Style.space(10)

              EditorPane {
                id: inspectorPane
                width: parent.width
                height: Style.space(185)
                title: "Info"
                meta: root.selectedOutput ? String(root.selectedOutput.name || "") : ""
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily
                opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

                Column {
                  anchors.fill: parent
                  spacing: Style.space(3)

                  InfoRow {
                    label: "Connector"
                    value: root.selectedOutput ? String(root.selectedOutput.name || "—") : "—"
                  }
                  InfoRow {
                    label: "Type"
                    value: Model.displayType(root.selectedOutputMetadata, root.selectedOutput)
                  }
                  InfoRow {
                    label: "Model"
                    value: root.selectedOutput ? Model.displayModelLabel(root.selectedOutput, false) : "—"
                  }
                  InfoRow {
                    label: "Serial"
                    value: root.selectedOutput && String(root.selectedOutput.serial || "").trim() !== ""
                      ? String(root.selectedOutput.serial) : "(none)"
                  }
                  InfoRow {
                    label: "Layout px"
                    value: root.selectedOutput
                      ? Model.outputLogicalSize(root.selectedOutput).width + " × " + Model.outputLogicalSize(root.selectedOutput).height
                      : "—"
                  }
                  InfoRow {
                    label: "Workspace"
                    value: String(root.selectedOutputMetadata.workspace || "(none)")
                  }
                  InfoRow {
                    label: "DPMS"
                    value: Model.onOff(root.selectedOutputMetadata.dpms === true)
                  }
                  InfoRow {
                    visible: Number(root.selectedOutputMetadata.physical_width || 0) > 0
                    label: "Panel mm"
                    value: Number(root.selectedOutputMetadata.physical_width || 0)
                      + " × " + Number(root.selectedOutputMetadata.physical_height || 0) + " mm"
                  }
                }
              }

              EditorPane {
                width: parent.width
                height: parent.height - Style.space(195)
                title: "Display  -  Color"
                active: root.keyboardLayoutPane !== "canvas"
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily

                ButtonGroup {
                  id: inspectorTabs
                  anchors.left: parent.left
                  anchors.top: parent.top
                  options: root.inspectorOptions
                  value: root.inspectorPage
                  foreground: root.foreground
                  background: root.bar ? root.bar.background : Color.background
                  accent: Color.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  onChanged: function(value) {
                    root.inspectorPage = value
                    root.keyboardLayoutPane = value
                  }
                }

                InspectorViewport {
                  id: inspectorViewport
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: inspectorTabs.bottom
                  anchors.bottom: parent.bottom
                  anchors.topMargin: Style.space(8)
                  scrollBarGap: Style.space(4)
                  formHeight: root.inspectorPage === "display"
                    ? displayControls.implicitHeight : colorControls.implicitHeight
                  property string page: root.inspectorPage
                  onPageChanged: contentY = 0
                  currentField: root.keyboardLayoutPane === root.inspectorPage
                    ? [displayEnabledToggle, modeDropdown, scaleDropdown, bitdepthDropdown,
                       colorManagementDropdown, vrrDropdown, rotationDropdown, positionXField,
                       positionYField, mirrorDropdown, sdrBrightnessField, sdrSaturationField,
                       sdrMinLuminanceField, sdrMaxLuminanceField, sdrCurveDropdown,
                       minLuminanceField, maxLuminanceField, maxAvgLuminanceField,
                       forceWideDropdown, forceHdrDropdown, iccProfileInput][root.keyboardInspectorField]
                    : null

                  Column {
                    id: displayControls
                    visible: root.inspectorPage === "display"
                    width: parent.width
                    spacing: Style.space(9)

                    BrightnessControl {
                      visible: root.brightnessConnector !== ""
                      width: parent.width
                      bar: root.bar
                      connector: root.brightnessConnector
                      displayLabel: root.brightnessDisplayLabel
                      value: root.brightnessPercent
                      available: root.brightnessAvailable
                      loading: root.brightnessLoading
                      foreground: root.foreground
                      dim: root.dim
                      accent: Color.accent
                      fontFamily: root.fontFamily
                      onPreviewed: function(value) { root.previewBrightness(value) }
                      onCommitted: function(value) {
                        brightnessSetDebounce.stop()
                        root.setBrightness(value)
                      }
                    }

                    PanelSeparator {
                      visible: root.brightnessConnector !== ""
                      width: parent.width
                      foreground: root.foreground
                    }

                    Item {
                      width: parent.width
                      height: displayEnabledToggle.height

                      Toggle {
                        id: displayEnabledToggle
                        anchors.left: parent.left
                        anchors.right: enabledResetAction.visible ? enabledResetAction.left : parent.right
                        anchors.rightMargin: enabledResetAction.visible ? Style.spacing.xxs : 0
                        label: "Enabled"
                        description: checked ? "This display participates in the layout" : "Saved as off"
                        checked: root.selectedOutput ? root.selectedOutput.enabled !== false : false
                        enabled: root.managedChecked && !!root.selectedOutput && !root.editPending
                          && (checked ? Model.enabledOutputCount(root.draftProfile) > 1 : true)
                        opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity
                        hasCursor: root.inspectorHasCursor(0)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        onClicked: root.editOutput({ enabled: !checked })
                      }

                      PanelActionButton {
                        id: enabledResetAction
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.outputFieldChanged("enabled")
                        enabled: displayEnabledToggle.enabled
                        iconText: "󰑐"
                        tooltipText: root.outputFieldResetTooltip("enabled state")
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        focusable: true
                        onClicked: root.resetOutputField("enabled")
                      }
                    }

                    Grid {
                      width: parent.width
                      columns: 2
                      spacing: Style.space(8)
                      enabled: root.managedChecked
                      opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity
                      readonly property real cellWidth: (width - spacing) / 2

                      PanelDropdown {
                        id: modeDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "MODE"
                        options: Model.modeOptions(root.editorDocument.displays, root.selectedOutputKey)
                        value: root.selectedOutput ? Model.outputMode(root.selectedOutput) : ""
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(1)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("mode")
                        resetTooltip: root.outputFieldResetTooltip("display mode")
                        onChanged: function(value) { root.editOutput({ mode: value }) }
                        onResetRequested: root.resetOutputField("mode")
                      }

                      PanelDropdown {
                        id: scaleDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "SCALE"
                        options: Model.scaleOptions(root.editorDocument.displays, root.selectedOutputKey,
                          root.selectedOutput ? root.selectedOutput.scale : 1)
                        value: root.selectedOutput ? Model.formatScale(root.selectedOutput.scale) : "1"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(2)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("scale")
                        resetTooltip: root.outputFieldResetTooltip("display scale")
                        onChanged: function(value) { root.editOutput({ scale: Number(value) }) }
                        onResetRequested: root.resetOutputField("scale")
                      }

                      PanelDropdown {
                        id: vrrDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "VRR"
                        options: root.vrrOptions
                        value: root.selectedOutput ? String(root.selectedOutput.vrr || 0) : "0"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(5)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("vrr")
                        resetTooltip: root.outputFieldResetTooltip("VRR mode")
                        onChanged: function(value) { root.editOutput({ vrr: Number(value) }) }
                        onResetRequested: root.resetOutputField("vrr")
                      }

                      PanelDropdown {
                        id: rotationDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "ROTATION"
                        options: root.transformOptions
                        value: root.selectedOutput ? String(root.selectedOutput.transform || 0) : "0"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(6)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("transform")
                        resetTooltip: root.outputFieldResetTooltip("rotation")
                        onChanged: function(value) { root.editOutput({ transform: Number(value) }) }
                        onResetRequested: root.resetOutputField("transform")
                      }

                      Item {
                        width: parent.cellWidth
                        height: positionXField.height

                        NumberField {
                          id: positionXField
                          anchors.left: parent.left
                          anchors.right: positionXResetAction.visible ? positionXResetAction.left : parent.right
                          anchors.rightMargin: positionXResetAction.visible ? Style.spacing.xxs : 0
                          fieldWidth: width
                          label: "POSITION X"
                          from: -20000
                          to: 20000
                          value: root.selectedOutput ? Number(root.selectedOutput.x || 0) : 0
                          enabled: !!root.selectedOutput && !root.editPending
                          hasCursor: root.inspectorHasCursor(7)
                          foreground: root.foreground
                          fontFamily: root.fontFamily
                          onModified: function(value) {
                            root.editOutput({ x: value })
                            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                          }
                        }

                        PanelActionButton {
                          id: positionXResetAction
                          anchors.right: parent.right
                          anchors.bottom: parent.bottom
                          visible: root.outputFieldChanged("x")
                          enabled: !!root.selectedOutput && !root.editPending
                          iconText: "󰑐"
                          tooltipText: root.outputFieldResetTooltip("horizontal position")
                          foreground: root.foreground
                          fontFamily: root.fontFamily
                          focusable: true
                          onClicked: root.resetOutputField("x")
                        }
                      }

                      Item {
                        width: parent.cellWidth
                        height: positionYField.height

                        NumberField {
                          id: positionYField
                          anchors.left: parent.left
                          anchors.right: positionYResetAction.visible ? positionYResetAction.left : parent.right
                          anchors.rightMargin: positionYResetAction.visible ? Style.spacing.xxs : 0
                          fieldWidth: width
                          label: "POSITION Y"
                          from: -20000
                          to: 20000
                          value: root.selectedOutput ? Number(root.selectedOutput.y || 0) : 0
                          enabled: !!root.selectedOutput && !root.editPending
                          hasCursor: root.inspectorHasCursor(8)
                          foreground: root.foreground
                          fontFamily: root.fontFamily
                          onModified: function(value) {
                            root.editOutput({ y: value })
                            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                          }
                        }

                        PanelActionButton {
                          id: positionYResetAction
                          anchors.right: parent.right
                          anchors.bottom: parent.bottom
                          visible: root.outputFieldChanged("y")
                          enabled: !!root.selectedOutput && !root.editPending
                          iconText: "󰑐"
                          tooltipText: root.outputFieldResetTooltip("vertical position")
                          foreground: root.foreground
                          fontFamily: root.fontFamily
                          focusable: true
                          onClicked: root.resetOutputField("y")
                        }
                      }
                    }

                    PanelDropdown {
                      id: mirrorDropdown
                      popupParent: keyCatcher
                      ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                      width: parent.width
                      label: "MIRROR"
                      options: Model.mirrorOptions(root.draftProfile, root.selectedOutputKey)
                      value: root.selectedOutput ? String(root.selectedOutput.mirror_of || "") : ""
                      enabled: root.managedChecked && !!root.selectedOutput && !root.editPending
                      hasCursor: root.inspectorHasCursor(9)
                      opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      resetVisible: root.outputFieldChanged("mirror_of")
                      resetTooltip: root.outputFieldResetTooltip("mirror target")
                      onChanged: function(value) { root.editOutput({ mirror_of: value }) }
                      onResetRequested: root.resetOutputField("mirror_of")
                    }
                  }

                  Column {
                    id: colorControls
                    visible: root.inspectorPage === "color"
                    width: parent.width
                    spacing: Style.space(8)
                    enabled: root.managedChecked
                    opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

                    Grid {
                      width: parent.width
                      columns: 2
                      spacing: Style.space(7)
                      readonly property real cellWidth: (width - spacing) / 2

                      PanelDropdown {
                        id: bitdepthDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "COLOR DEPTH (BPC)"
                        tooltipText: "Bits per color component."
                        options: root.bitdepthOptions
                        value: root.selectedOutput ? String(root.selectedOutput.bitdepth || 8) : "8"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(3)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("bitdepth")
                        resetTooltip: root.outputFieldResetTooltip("color depth")
                        onChanged: function(value) { root.editOutput({ bitdepth: Number(value) }) }
                        onResetRequested: root.resetOutputField("bitdepth")
                      }

                      PanelDropdown {
                        id: colorManagementDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "COLOR SPACE / EOTF"
                        tooltipText: "Color space and electro-optical transfer function."
                        options: root.colorManagementOptions
                        value: root.selectedOutput && String(root.selectedOutput.cm || "") !== ""
                          ? String(root.selectedOutput.cm) : "srgb"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(4)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("cm")
                        resetTooltip: root.outputFieldResetTooltip("color space and EOTF")
                        onChanged: function(value) { root.editOutput({ cm: value }) }
                        onResetRequested: root.resetOutputField("cm")
                      }

                      DecimalField {
                        id: sdrBrightnessField
                        width: parent.cellWidth
                        label: "SDR LUMINANCE SCALE"
                        value: root.selectedOutput ? Number(root.selectedOutput.sdr_brightness || 1) : 1
                        decimals: 2
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(10)
                        resetVisible: root.outputFieldChanged("sdr_brightness")
                        resetTooltip: root.outputFieldResetTooltip("SDR luminance scale")
                        onModified: function(value) { root.editOutput({ sdr_brightness: value }) }
                        onResetRequested: root.resetOutputField("sdr_brightness")
                      }

                      DecimalField {
                        id: sdrSaturationField
                        width: parent.cellWidth
                        label: "SDR SATURATION SCALE"
                        value: root.selectedOutput ? Number(root.selectedOutput.sdr_saturation || 1) : 1
                        decimals: 2
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(11)
                        resetVisible: root.outputFieldChanged("sdr_saturation")
                        resetTooltip: root.outputFieldResetTooltip("SDR saturation scale")
                        onModified: function(value) { root.editOutput({ sdr_saturation: value }) }
                        onResetRequested: root.resetOutputField("sdr_saturation")
                      }

                      DecimalField {
                        id: sdrMinLuminanceField
                        width: parent.cellWidth
                        label: "SDR BLACK LEVEL (cd/m²)"
                        value: root.selectedOutput ? Number(root.selectedOutput.sdr_min_luminance || 0) : 0
                        decimals: 3
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(12)
                        resetVisible: root.outputFieldChanged("sdr_min_luminance")
                        resetTooltip: root.outputFieldResetTooltip("SDR black level")
                        onModified: function(value) { root.editOutput({ sdr_min_luminance: value }) }
                        onResetRequested: root.resetOutputField("sdr_min_luminance")
                      }

                      DecimalField {
                        id: sdrMaxLuminanceField
                        width: parent.cellWidth
                        label: "SDR WHITE LEVEL (cd/m²)"
                        value: root.selectedOutput ? Number(root.selectedOutput.sdr_max_luminance || 0) : 0
                        decimals: 0
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(13)
                        resetVisible: root.outputFieldChanged("sdr_max_luminance")
                        resetTooltip: root.outputFieldResetTooltip("SDR white level")
                        onModified: function(value) { root.editOutput({ sdr_max_luminance: Math.round(value) }) }
                        onResetRequested: root.resetOutputField("sdr_max_luminance")
                      }

                      PanelDropdown {
                        id: sdrCurveDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "SDR EOTF"
                        tooltipText: "SDR electro-optical transfer function."
                        options: [
                          { value: "default", label: "Default" },
                          { value: "gamma22", label: "Gamma 2.2" },
                          { value: "srgb", label: "sRGB" }
                        ]
                        value: root.selectedOutput && String(root.selectedOutput.sdr_eotf || "") !== ""
                          ? String(root.selectedOutput.sdr_eotf) : "default"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(14)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("sdr_eotf")
                        resetTooltip: root.outputFieldResetTooltip("SDR EOTF")
                        onChanged: function(value) { root.editOutput({ sdr_eotf: value }) }
                        onResetRequested: root.resetOutputField("sdr_eotf")
                      }

                      DecimalField {
                        id: minLuminanceField
                        width: parent.cellWidth
                        label: "DISPLAY BLACK (cd/m²)"
                        tooltipText: "All display luminance values at 0: use EDID."
                        value: root.selectedOutput ? Number(root.selectedOutput.min_luminance || 0) : 0
                        decimals: 3
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(15)
                        resetVisible: root.outputFieldChanged("min_luminance")
                        resetTooltip: root.outputFieldResetTooltip("display black level")
                        onModified: function(value) { root.editOutput({ min_luminance: value }) }
                        onResetRequested: root.resetOutputField("min_luminance")
                      }

                      DecimalField {
                        id: maxLuminanceField
                        width: parent.cellWidth
                        label: "DISPLAY PEAK (cd/m²)"
                        tooltipText: "All display luminance values at 0: use EDID."
                        value: root.selectedOutput ? Number(root.selectedOutput.max_luminance || 0) : 0
                        decimals: 0
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(16)
                        resetVisible: root.outputFieldChanged("max_luminance")
                        resetTooltip: root.outputFieldResetTooltip("display peak luminance")
                        onModified: function(value) { root.editOutput({ max_luminance: Math.round(value) }) }
                        onResetRequested: root.resetOutputField("max_luminance")
                      }

                      DecimalField {
                        id: maxAvgLuminanceField
                        width: parent.cellWidth
                        label: "MAX FRAME-AVERAGE (cd/m²)"
                        tooltipText: "All display luminance values at 0: use EDID."
                        value: root.selectedOutput ? Number(root.selectedOutput.max_avg_luminance || 0) : 0
                        decimals: 0
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(17)
                        resetVisible: root.outputFieldChanged("max_avg_luminance")
                        resetTooltip: root.outputFieldResetTooltip("maximum frame-average luminance")
                        onModified: function(value) { root.editOutput({ max_avg_luminance: Math.round(value) }) }
                        onResetRequested: root.resetOutputField("max_avg_luminance")
                      }

                      PanelDropdown {
                        id: forceWideDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "WCG CAPABILITY"
                        tooltipText: "Override wide color gamut support."
                        options: root.triStateOptions
                        value: root.selectedOutput ? String(root.selectedOutput.supports_wide_color || 0) : "0"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(18)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("supports_wide_color")
                        resetTooltip: root.outputFieldResetTooltip("wide-color-gamut capability")
                        onChanged: function(value) { root.editOutput({ supports_wide_color: Number(value) }) }
                        onResetRequested: root.resetOutputField("supports_wide_color")
                      }

                      PanelDropdown {
                        id: forceHdrDropdown
                        popupParent: keyCatcher
                        ownerOpen: root.opened && root.expanded && !inspectorViewport.moving
                        width: parent.cellWidth
                        label: "HDR CAPABILITY"
                        options: root.triStateOptions
                        value: root.selectedOutput ? String(root.selectedOutput.supports_hdr || 0) : "0"
                        enabled: !!root.selectedOutput && !root.editPending
                        hasCursor: root.inspectorHasCursor(19)
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        resetVisible: root.outputFieldChanged("supports_hdr")
                        resetTooltip: root.outputFieldResetTooltip("HDR capability")
                        onChanged: function(value) { root.editOutput({ supports_hdr: Number(value) }) }
                        onResetRequested: root.resetOutputField("supports_hdr")
                      }
                    }

                    Column {
                      width: parent.width
                      spacing: Style.space(4)

                      PanelSectionHeader {
                        text: "ICC DEVICE PROFILE"
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                      }

                      Item {
                        width: parent.width
                        height: iccProfileInput.height

                        TextField {
                          id: iccProfileInput
                          anchors.left: parent.left
                          anchors.right: iccResetAction.visible ? iccResetAction.left : parent.right
                          anchors.rightMargin: iccResetAction.visible ? Style.spacing.xxs : 0
                          text: root.selectedOutput ? String(root.selectedOutput.icc || "") : ""
                          placeholderText: "None — enter an absolute ICC profile path"
                          enabled: !!root.selectedOutput && !root.editPending
                          hasCursor: root.inspectorHasCursor(20)
                          foreground: root.foreground
                          onEditingFinished: {
                            var returnToKeyboard = activeFocus
                            if (text !== String((root.selectedOutput || {}).icc || ""))
                              root.editOutput({ icc: text })
                            if (returnToKeyboard)
                              Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                          }
                        }

                        PanelActionButton {
                          id: iccResetAction
                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          visible: root.outputFieldChanged("icc")
                          enabled: !!root.selectedOutput && !root.editPending
                          iconText: "󰑐"
                          tooltipText: root.outputFieldResetTooltip("ICC device profile")
                          foreground: root.foreground
                          fontFamily: root.fontFamily
                          fontSize: Style.font.body
                          size: Math.min(iccProfileInput.height, Style.space(24))
                          focusable: true
                          onClicked: root.resetOutputField("icc")
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          Item {
            visible: root.activePage === "profiles"
            anchors.fill: parent
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

            EditorPane {
              id: profileListPane
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.round(parent.width * 0.34)
              title: "Saved Profiles"
              meta: root.savedProfiles.length + " saved"
              active: true
              foreground: root.foreground
              dim: root.dim
              accent: Color.accent
              fontFamily: root.fontFamily

              Column {
                anchors.fill: parent
                spacing: Style.space(6)

                Toggle {
                  width: parent.width
                  label: "Automatically use the best profile"
                  description: {
                    if (root.profileModePending) return "Updating profile selection mode…"
                    return "Matches your connected displays to your saved profiles"
                  }
                  checked: root.profileAutomatic
                  enabled: root.managedChecked && !root.profileModePending
                    && root.previewTransaction === "" && !root.previewPending
                    && (!root.profileAutomatic || root.activeProfile !== "")
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onClicked: root.setProfileAutomatic(!checked)
                }

                PanelSeparator { foreground: root.foreground }

                Row {
                  width: parent.width
                  height: Style.space(22)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width - Style.space(58)
                    text: "PROFILE"
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: Style.space(58)
                    text: "MATCH"
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                  }
                }

                Repeater {
                  model: root.document && root.document.profiles instanceof Array ? root.document.profiles : []

                  BorderSurface {
                    id: savedEntry
                    required property var modelData
                    width: parent.width
                    height: Style.space(32)
                    readonly property bool selected: String(modelData.name || "") === root.selectedSavedProfileName
                    readonly property bool current: Model.profileIsCurrent(modelData, root.document)
                    color: selected
                      ? Style.selectedFillFor(root.foreground, Color.accent)
                      : "transparent"
                    borderSpec: selected ? Border.controlSpec("selected", root.foreground, Color.accent) : Border.none()
                    radius: Style.cornerRadius

                    Row {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(7)
                      anchors.rightMargin: Style.space(7)

                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - profileMatchText.width - Style.space(8)
                        text: (savedEntry.current ? "›  " : "   ") + String(modelData.name || "Profile")
                        color: savedEntry.current || savedEntry.selected ? root.foreground : root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.bold: savedEntry.current
                        elide: Text.ElideRight
                      }

                      Text {
                        textFormat: Text.PlainText
                        id: profileMatchText
                        anchors.verticalCenter: parent.verticalCenter
                        text: Number(modelData.match_score || 0) > 0 ? String(modelData.match_score) : "—"
                        color: modelData.recommended ? Color.accent : root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.bold: modelData.recommended
                      }
                    }

                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      enabled: String(parent.modelData.name || "") !== ""
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        var selected = String(parent.modelData.name || "")
                        root.selectedSavedProfileName = selected
                      }
                    }
                  }
                }
              }
            }

            Column {
              anchors.left: profileListPane.right
              anchors.leftMargin: Style.space(10)
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              spacing: Style.space(10)

              EditorPane {
                id: profileDetailsPane
                width: parent.width
                height: Math.min(parent.height - Style.space(180),
                  Math.max(Style.space(190), Style.space(38 + root.selectedSavedDetailRowCount * 18)))
                title: "Profile Details"
                meta: root.selectedSavedProfileCurrent ? "Active" : ""
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily

                Column {
                  anchors.fill: parent
                  spacing: Style.space(4)

                  InfoRow {
                    label: "Name"
                    value: root.selectedSavedProfile ? String(root.selectedSavedProfile.name || "—") : "—"
                    valueBold: true
                  }
                  InfoRow {
                    label: "Updated"
                    value: root.selectedSavedProfile ? Model.profileUpdatedLabel(root.selectedSavedProfile.updated_at) : "—"
                  }
                  InfoRow {
                    label: "Match"
                    value: root.selectedSavedSummary
                      ? Model.profileMatchLabel(root.selectedSavedSummary, root.selectedSavedProfileCurrent) : "—"
                    valueAccent: !!root.selectedSavedSummary
                      && (root.selectedSavedProfileCurrent || root.selectedSavedSummary.recommended)
                  }

                  Repeater {
                    model: root.selectedSavedMatchReasons

                    InfoRow {
                      required property var modelData
                      label: ""
                      value: String(modelData.value || "")
                    }
                  }

                  InfoRow {
                    label: "Displays"
                    value: root.selectedSavedSummary
                      ? Number(root.selectedSavedSummary.output_count || 0) + " saved · "
                        + Number(root.selectedSavedSummary.connected_outputs || 0) + " connected"
                      : "—"
                  }

                  Repeater {
                    model: root.selectedSavedHiddenRows

                    InfoRow {
                      required property var modelData
                      label: String(modelData.label || "")
                      value: String(modelData.value || "")
                    }
                  }

                  InfoRow {
                    label: "Exec"
                    value: root.selectedSavedProfile && String(root.selectedSavedProfile.exec || "").trim() !== ""
                      ? String(root.selectedSavedProfile.exec) : "(not set)"
                  }

                  Repeater {
                    model: root.selectedSavedWorkspaceRows

                    ProfileWorkspaceInfoRow {
                      required property var modelData
                      required property int index
                      label: index === 0 ? "Workspaces" : ""
                      displayName: String(modelData.name || "Display")
                      workspaces: String(modelData.workspaces || "—")
                    }
                  }

                  InfoRow {
                    visible: root.selectedSavedWorkspaceRows.length === 0
                    label: "Workspaces"
                    value: "(not managed)"
                  }
                }
              }

              EditorPane {
                width: parent.width
                height: parent.height - profileDetailsPane.height - parent.spacing
                title: "Monitor Layout"
                meta: root.selectedSavedProfileName
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily

                DisplayCanvas {
                  anchors.fill: parent
                  profile: root.selectedSavedProfile || ({ outputs: [] })
                  editorDisplays: root.editorDocument.displays
                  workspacePlan: root.selectedSavedWorkspacePlan
                  emphasis: "profile"
                  selectedKey: ""
                  interactive: false
                  detailed: true
                  framed: false
                  markDisconnected: true
                  foreground: root.foreground
                  dim: root.dim
                  accent: Color.accent
                  fontFamily: root.fontFamily
                }
              }
            }
          }

          Item {
            visible: root.activePage === "workspaces"
            anchors.fill: parent
            enabled: root.managedChecked
            opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

            EditorPane {
              id: workspaceSettingsPane
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.round(parent.width * 0.34)
              title: "Workspace Planner"
              active: true
              foreground: root.foreground
              dim: root.dim
              accent: Color.accent
              fontFamily: root.fontFamily

              Column {
                anchors.fill: parent
                spacing: Style.space(12)

                Toggle {
                  id: workspaceEnabledToggle
                  width: parent.width
                  label: "Enabled"
                  description: checked ? "Place workspaces with this profile" : "Leave placement unchanged"
                  checked: !!((root.draftProfile || {}).workspaces || {}).enabled
                  enabled: root.editorReady && !root.editPending
                  hasCursor: root.expanded && root.activePage === "workspaces"
                    && root.workspaceKeyboardIndex === 0
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onClicked: root.editWorkspaces({ enabled: !checked })
                }

                PanelDropdown {
                  id: workspaceStrategyDropdown
                  popupParent: keyCatcher
                  ownerOpen: root.opened && root.expanded
                  width: parent.width
                  label: "STRATEGY"
                  options: [
                    { value: "manual", label: "Manual" },
                    { value: "sequential", label: "Sequential" },
                    { value: "interleave", label: "Interleaved" }
                  ]
                  value: String(((root.draftProfile || {}).workspaces || {}).strategy || "manual")
                  enabled: root.editorReady && !root.editPending
                  hasCursor: root.expanded && root.activePage === "workspaces"
                    && root.workspaceKeyboardIndex === 1
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onChanged: function(value) { root.changeWorkspaceStrategy(value) }
                }

                Row {
                  width: parent.width
                  spacing: Style.space(10)

                  NumberField {
                    id: workspaceCountField
                    width: root.workspaceGroupSizeApplicable
                      ? (parent.width - parent.spacing) / 2 : parent.width
                    fieldWidth: width
                    label: "WORKSPACES"
                    from: 1
                    to: root.workspaceValueMaximum
                    value: String(((root.draftProfile || {}).workspaces || {}).strategy || "") === "manual"
                      ? Model.manualWorkspaceCount((root.draftProfile || {}).workspaces || {})
                      : Number(((root.draftProfile || {}).workspaces || {}).max_workspaces || 9)
                    enabled: !root.editPending
                    hasCursor: root.expanded && root.activePage === "workspaces"
                      && root.workspaceKeyboardIndex === 2
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    onModified: function(value) {
                      var returnToKeyboard = workspaceCountField.field.activeFocus
                      if (!root.editPending) root.setWorkspaceCount(value)
                      if (returnToKeyboard)
                        Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                    }
                  }

                  NumberField {
                    id: workspaceGroupSizeField
                    visible: root.workspaceGroupSizeApplicable
                    width: (parent.width - parent.spacing) / 2
                    fieldWidth: width
                    label: "GROUP SIZE"
                    from: 1
                    to: root.workspaceValueMaximum
                    value: Number(((root.draftProfile || {}).workspaces || {}).group_size || 3)
                    enabled: !root.editPending
                      && String(((root.draftProfile || {}).workspaces || {}).strategy || "") === "sequential"
                    hasCursor: root.expanded && root.activePage === "workspaces"
                      && root.workspaceKeyboardIndex === 3
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    onModified: function(value) {
                      root.editWorkspaces({ group_size: value })
                      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                    }
                  }

                }

                PanelSeparator { foreground: root.foreground }

                PanelSectionHeader {
                  text: String(((root.draftProfile || {}).workspaces || {}).strategy || "") === "manual"
                    ? "WORKSPACE → DISPLAY" : "MONITOR ORDER"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }

                Repeater {
                  model: String(((root.draftProfile || {}).workspaces || {}).strategy || "") === "manual"
                    ? [] : (((root.draftProfile || {}).workspaces || {}).monitor_order || [])

                  BorderSurface {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Style.space(42)
                    readonly property bool hasKeyboardCursor: root.expanded
                      && root.activePage === "workspaces"
                      && root.workspaceKeyboardIndex === root.workspaceListKeyboardStart + index
                    color: hasKeyboardCursor
                      ? Style.selectedFillFor(root.foreground, Color.accent)
                      : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.025)
                    borderSpec: Border.controlSpec(hasKeyboardCursor ? "focus" : "normal",
                      root.foreground, Color.accent)
                    radius: Style.cornerRadius

                    Row {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(10)
                      anchors.rightMargin: Style.space(6)
                      spacing: Style.space(6)

                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - orderLeft.width - orderRight.width - parent.spacing * 2
                        text: (index + 1) + ".  " + Model.outputDisplayLabel(root.draftProfile, String(modelData))
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.body
                        elide: Text.ElideRight
                      }

                      Button {
                        id: orderLeft
                        anchors.verticalCenter: parent.verticalCenter
                        text: "←"
                        bordered: true
                        enabled: index > 0 && !root.editPending
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        onClicked: root.moveWorkspaceMonitor(String(modelData), -1)
                      }

                      Button {
                        id: orderRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: "→"
                        bordered: true
                        enabled: index < (((root.draftProfile || {}).workspaces || {}).monitor_order || []).length - 1
                          && !root.editPending
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        onClicked: root.moveWorkspaceMonitor(String(modelData), 1)
                      }
                    }
                  }
                }

                ListView {
                  id: manualAssignmentList
                  visible: String(((root.draftProfile || {}).workspaces || {}).strategy || "") === "manual"
                  width: parent.width
                  height: visible ? Math.max(Style.space(90), parent.height - y) : 0
                  clip: true
                  spacing: Style.space(6)
                  boundsBehavior: Flickable.StopAtBounds
                  model: visible ? root.manualWorkspaceRows : []
                  currentIndex: root.workspaceKeyboardIndex >= root.workspaceListKeyboardStart
                    ? root.workspaceKeyboardIndex - root.workspaceListKeyboardStart : -1
                  ScrollBar.vertical: ScrollBar {
                    id: manualScrollBar
                    policy: ScrollBar.AsNeeded
                  }

                  delegate: BorderSurface {
                    required property var modelData
                    required property int index
                    width: manualAssignmentList.width - (manualScrollBar.visible
                      ? manualScrollBar.width + Style.space(4) : 0)
                    height: Style.space(42)
                    readonly property bool hasKeyboardCursor: root.expanded
                      && root.activePage === "workspaces"
                      && root.workspaceKeyboardIndex === root.workspaceListKeyboardStart + index
                    color: hasKeyboardCursor
                      ? Style.selectedFillFor(root.foreground, Color.accent)
                      : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.025)
                    borderSpec: Border.controlSpec(hasKeyboardCursor ? "focus" : "normal",
                      root.foreground, Color.accent)
                    radius: Style.cornerRadius

                    Row {
                      anchors.fill: parent
                      anchors.leftMargin: Style.space(10)
                      anchors.rightMargin: Style.space(6)
                      spacing: Style.space(6)

                      Text {
                        id: manualWorkspaceLabel
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(82)
                        text: "Workspace " + String(modelData.workspace || "?")
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        elide: Text.ElideRight
                      }

                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - manualWorkspaceLabel.width
                          - manualLeft.width - manualRight.width - parent.spacing * 3
                        text: String(modelData.display_name || "Display")
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.body
                        font.bold: root.expanded && root.activePage === "workspaces"
                          && root.workspaceKeyboardIndex === root.workspaceListKeyboardStart + index
                        elide: Text.ElideRight
                      }

                      Button {
                        id: manualLeft
                        anchors.verticalCenter: parent.verticalCenter
                        text: "←"
                        bordered: true
                        enabled: root.manualWorkspaceTargetCount > 1 && !root.editPending
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        onClicked: root.moveManualWorkspace(index, -1)
                      }

                      Button {
                        id: manualRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: "→"
                        bordered: true
                        enabled: root.manualWorkspaceTargetCount > 1 && !root.editPending
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        onClicked: root.moveManualWorkspace(index, 1)
                      }
                    }
                  }
                }
              }
            }

            Column {
              anchors.left: workspaceSettingsPane.right
              anchors.leftMargin: Style.space(10)
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              spacing: Style.space(10)

              EditorPane {
                width: parent.width
                height: Style.space(145)
                title: "Workspace Plan"
                meta: ((root.draftProfile || {}).workspaces || {}).enabled ? "" : "preview only"
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily

                Column {
                  anchors.fill: parent
                  spacing: Style.space(5)

                  Repeater {
                    model: root.workspaceRows

                    InfoRow {
                      required property var modelData
                      label: String(modelData.name || "Display")
                      value: String(modelData.workspaces || "—")
                      valueAccent: true
                    }
                  }

                  Text {
                    textFormat: Text.PlainText
                    visible: root.workspaceRows.length === 0
                    text: "No workspace rules configured"
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }

              EditorPane {
                width: parent.width
                height: parent.height - Style.space(155)
                title: "Monitor Layout"
                foreground: root.foreground
                dim: root.dim
                accent: Color.accent
                fontFamily: root.fontFamily

                DisplayCanvas {
                  anchors.fill: parent
                  profile: root.draftProfile
                  editorDisplays: root.editorDocument.displays
                  workspacePlan: root.workspacePlan
                  emphasis: "workspaces"
                  selectedKey: root.selectedWorkspaceDisplayKey
                  interactive: false
                  detailed: true
                  framed: false
                  foreground: root.foreground
                  dim: root.dim
                  accent: Color.accent
                  fontFamily: root.fontFamily
                }
              }
            }
          }
        }

        BorderSurface {
          id: editorFooter
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          readonly property real controlHeight: Math.ceil(Math.max(
            openTuiButton.implicitHeight, profileNameInput.implicitHeight,
            currentProfileBadge.implicitHeight, activateFooterButton.implicitHeight,
            discardDraftButton.implicitHeight, saveDraftButton.implicitHeight))
          height: Math.max(Style.space(58), controlHeight + Style.space(18))
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.025)
          borderSpec: Border.controlSpec(root.draftDirty || root.creatingProfile ? "selected" : "normal", root.foreground, Color.accent)
          radius: Style.cornerRadius
          opacity: root.managedChecked ? 1.0 : root.unmanagedOpacity

          Row {
            anchors.fill: parent
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
            spacing: Style.space(9)

            Button {
              id: openTuiButton
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              text: "TUI"
              iconText: "󰆍"
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.launchTui()
            }

            Column {
              width: Math.max(0, parent.width
                - openTuiButton.width
                - (currentProfileBadge.visible ? currentProfileBadge.width + parent.spacing : 0)
                - (activateFooterButton.visible ? activateFooterButton.width + parent.spacing : 0)
                - (discardDraftButton.visible ? discardDraftButton.width + parent.spacing : 0)
                - (saveDraftButton.visible ? saveDraftButton.width + parent.spacing : 0)
                - (profileNameInput.visible ? profileNameInput.width + parent.spacing : 0)
                - parent.spacing)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(1)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.lastError !== ""
                  ? root.lastError
                  : (root.creatingProfile ? "Creating a profile for this setup"
                    : (root.draftDirty ? "Unsaved display changes"
                    : (root.activePage === "profiles"
                      ? (root.selectedSavedProfileCurrent
                        ? "This profile is active"
                        : "Browsing " + root.selectedSavedProfileName)
                      : "Editing " + root.profileStatusTitle)))
                color: root.lastError !== "" ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: root.draftDirty
                elide: Text.ElideRight
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.editPending ? "Checking layout…"
                  : (root.creatingProfile ? "Name it, arrange the displays, then preview and save."
                  : (root.activePage === "profiles"
                    ? (root.profileAutomatic
                      ? "Turn off automatic selection to activate a profile."
                      : "Activation uses a safe 10-second preview.")
                    : "Changes are previewed safely before they can be saved."))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            TextField {
              id: profileNameInput
              visible: root.creatingProfile || (root.draftDirty && root.sourceProfile === "")
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              width: Style.space(190)
              text: root.saveName
              placeholderText: root.creatingProfile ? "Name this display setup" : "New profile name"
              foreground: root.foreground
              enabled: root.managedChecked
              onTextEdited: root.saveName = text
              onAccepted: root.previewDraft()
            }

            BorderSurface {
              id: currentProfileBadge
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              visible: root.activePage === "profiles"
                && root.selectedSavedProfileCurrent
              implicitWidth: currentProfileBadgeRow.implicitWidth + contentLeftInset + contentRightInset
              implicitHeight: currentProfileBadgeRow.implicitHeight + contentTopInset + contentBottomInset
              leftPadding: Style.spacing.controlPaddingX
              rightPadding: Style.spacing.controlPaddingX
              topPadding: Style.spacing.controlPaddingY
              bottomPadding: Style.spacing.controlPaddingY
              color: Style.selectedFillFor(root.foreground, Color.accent)
              borderSpec: Border.controlSpec("selected", root.foreground, Color.accent)
              radius: Style.cornerRadius

              Row {
                id: currentProfileBadgeRow
                anchors.centerIn: parent
                spacing: Style.spacing.controlGap

                Text {
                  textFormat: Text.PlainText
                  text: "󰄬"
                  color: Style.selectedStateColor(root.foreground, Color.accent)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.icon
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: "Current profile"
                  color: Style.selectedStateColor(root.foreground, Color.accent)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }

            Button {
              id: activateFooterButton
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              visible: root.activePage === "profiles"
                && !root.selectedSavedProfileCurrent
              text: "Activate"
              selected: enabled
              bordered: true
              enabled: !root.draftDirty && !!root.selectedSavedProfile
                && !root.profileAutomatic && root.managedChecked
                && root.previewTransaction === "" && !root.previewPending
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.activateSelectedSavedProfile()
            }

            Button {
              id: discardDraftButton
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              visible: root.draftDirty || root.creatingProfile
              text: "Discard"
              bordered: true
              enabled: !root.editorLoading && !root.editPending
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.requestEditorState()
            }

            Button {
              id: saveDraftButton
              anchors.verticalCenter: parent.verticalCenter
              height: editorFooter.controlHeight
              visible: root.draftDirty || root.creatingProfile
              text: "Preview & save"
              selected: true
              bordered: true
              enabled: root.managedChecked && !root.editPending && !root.previewPending
                && (root.sourceProfile !== "" || String(root.saveName || "").trim() !== "")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.previewDraft()
            }
          }
        }
      }

      KeyboardHelp {
        anchors.fill: parent
        z: 100
        visible: root.keyboardHelpOpen
        page: root.activePage
        foreground: root.foreground
        background: root.bar ? root.bar.background : Color.background
        accent: Color.accent
        fontFamily: root.fontFamily
        onCloseRequested: root.keyboardHelpOpen = false
      }

      Item {
        anchors.fill: parent
        z: 110
        visible: root.execEditing

        Rectangle {
          anchors.fill: parent
          color: Qt.rgba(0, 0, 0, 0.58)

          MouseArea {
            anchors.fill: parent
            onClicked: root.execEditing = false
          }
        }

        BorderSurface {
          anchors.centerIn: parent
          width: Math.min(parent.width - Style.space(48), Style.space(660))
          height: execContent.implicitHeight + Style.space(30)
          color: root.bar ? root.bar.background : Color.background
          borderSpec: Border.controlSpec("focus", root.foreground, Color.accent)
          radius: Style.cornerRadius

          Column {
            id: execContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(18)
            anchors.rightMargin: Style.space(18)
            spacing: Style.space(10)

            Text {
              textFormat: Text.PlainText
              text: "Edit Exec for " + root.selectedSavedProfileName
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }

            TextField {
              id: profileExecInput
              width: parent.width
              text: root.execDraft
              placeholderText: "/path/to/script.sh"
              foreground: root.foreground
              onTextEdited: root.execDraft = text
              onAccepted: root.commitExecEdit()
              Keys.onEscapePressed: function(event) {
                root.execEditing = false
                Qt.callLater(function() { keyCatcher.forceActiveFocus() })
                event.accepted = true
              }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: "Enter saves. Leave empty to clear. Esc discards."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
  }

  component InfoRow: Item {
    id: infoRow
    property string label: ""
    property string value: ""
    property bool valueAccent: false
    property bool valueBold: false

    width: parent ? parent.width : 0
    implicitHeight: Math.max(infoLabel.implicitHeight, infoValue.implicitHeight)

    Text {
      textFormat: Text.PlainText
      id: infoLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(parent.width * 0.34, Style.space(105))
      text: infoRow.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Text {
      textFormat: Text.PlainText
      id: infoValue
      anchors.left: infoLabel.right
      anchors.leftMargin: Style.space(8)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: infoRow.value
      color: infoRow.valueAccent ? Color.accent : root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: infoRow.valueAccent || infoRow.valueBold
      elide: Text.ElideRight
    }
  }

  component DecimalField: Column {
    id: decimalField
    property string label: ""
    property string tooltipText: ""
    property real value: 0
    property int decimals: 2
    property bool hasCursor: false
    property bool resetVisible: false
    property string resetTooltip: "Reset to loaded profile value"
    property alias input: decimalInput
    signal modified(real value)
    signal resetRequested()

    spacing: Style.space(4)

    function formatted() {
      var number = Number(decimalField.value || 0)
      return isFinite(number) ? number.toFixed(decimalField.decimals) : Number(0).toFixed(decimalField.decimals)
    }

    onValueChanged: {
      if (!decimalInput.activeFocus) decimalInput.text = decimalField.formatted()
    }

    PanelSectionHeader {
      text: decimalField.label
      foreground: root.foreground
      fontFamily: root.fontFamily

      HoverHandler { id: labelHover }
      PanelToolTip {
        visible: decimalField.tooltipText !== "" && labelHover.hovered
        text: decimalField.tooltipText
        fontFamily: root.fontFamily
      }
    }

    Item {
      width: parent.width
      height: decimalInput.height

      TextField {
        id: decimalInput
        anchors.left: parent.left
        anchors.right: resetAction.visible ? resetAction.left : parent.right
        anchors.rightMargin: resetAction.visible ? Style.spacing.xxs : 0
        text: decimalField.formatted()
        enabled: decimalField.enabled
        hasCursor: decimalField.hasCursor
        foreground: root.foreground
        validator: DoubleValidator { notation: DoubleValidator.StandardNotation }
        onEditingFinished: {
          var returnToKeyboard = activeFocus
          var parsed = Number(text)
          if (!isFinite(parsed)) text = decimalField.formatted()
          else if (text !== decimalField.formatted() && parsed !== decimalField.value)
            decimalField.modified(parsed)
          if (returnToKeyboard)
            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
        }
      }

      PanelActionButton {
        id: resetAction
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: decimalField.resetVisible
        enabled: decimalField.enabled
        iconText: "󰑐"
        tooltipText: decimalField.resetTooltip
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.body
        size: Math.min(decimalInput.height, Style.space(24))
        focusable: true
        onClicked: decimalField.resetRequested()
      }
    }
  }

  component ActionRow: CursorSurface {
    id: actionRow
    property int rowIndex: 0
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    signal activated()

    hasCursor: root.cursorActive && root.cursorIndex === rowIndex
    foreground: root.foreground
    implicitHeight: actionContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: actionRow.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      enabled: actionRow.enabled
      onEntered: {
        root.cursorActive = true
        root.cursorIndex = actionRow.rowIndex
      }
      onClicked: actionRow.activated()
    }

    Row {
      id: actionContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      spacing: Style.space(12)

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: actionRow.icon
        color: actionRow.enabled ? root.foreground : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
      }

      Column {
        width: parent.width - parent.children[0].width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: actionRow.title
          color: actionRow.enabled ? root.foreground : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: actionRow.subtitle
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
      }
    }
  }

  component ProfileWorkspaceInfoRow: Item {
    id: workspaceInfoRow
    property string label: ""
    property string displayName: ""
    property string workspaces: ""

    width: parent ? parent.width : 0
    implicitHeight: Math.max(workspaceLabel.implicitHeight, workspaceDisplay.implicitHeight, workspaceValues.implicitHeight)

    Text {
      textFormat: Text.PlainText
      id: workspaceLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(parent.width * 0.34, Style.space(105))
      text: workspaceInfoRow.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Text {
      textFormat: Text.PlainText
      id: workspaceValues
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: workspaceInfoRow.workspaces
      color: Color.accent
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }

    Text {
      textFormat: Text.PlainText
      id: workspaceDisplay
      anchors.left: workspaceLabel.right
      anchors.leftMargin: Style.space(8)
      anchors.right: workspaceValues.left
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      text: workspaceInfoRow.displayName
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }
}
