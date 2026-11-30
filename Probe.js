.pragma library
// Probe.js — how the widget starts a process. Pure JS so the command shape and
// the deadlines are unit-tested without QML (tests/deadline.test.mjs).
//
// v2.8.0, marketplace review #16029: every Process ran bare, so a stalled
// helper kept its `running` guard (or the `pending` flag set before it) until
// the shell restarted — the brightness read every 5 s, the systemctl probes
// every 1–2 s, the one-shot actions from the sliders and buttons. Every
// command now goes through timeout(1):
//
//   timeout -k 1 <deadline> omarchy-brightness-display --monitor <connector>
//
// timeout puts itself and the command in one process group; at the deadline
// the whole group gets SIGTERM, a second later SIGKILL — a stalled helper
// takes its children with it. The run then exits non-zero (124, or 137 after
// a KILL; Quickshell reports the KILL as exit code 9, CrashExit), its output
// is ignored by the existing non-zero paths and `running` clears on process
// death, which re-arms the widget's guards for the next tick or action.
//
// Deadlines are whole seconds and sit at least 5x above the runtime measured
// on the reference machine (each command 2–10 ms: sh/jq/systemctl/gtk-launch,
// the internal-panel brightness read 10 ms). The DDC/CI brightness path of an
// external display and the daemon actions are sized by reasoning — see the
// notes beside each key.

var TIMEOUT = "/usr/bin/timeout"
var KILL_AFTER_S = 1

// Milliseconds a run may take before it is terminated.
var DEADLINE_MS = {
  which: 3000,          // sh -c "command -v hyprmoncfg && hyprmoncfg version" — once per open.
                        // Not runnable on the reference machine (2 ms on the missing path); a
                        // Go binary's version print, one step up from the floor.
  service: 2000,        // systemctl --user is-enabled / is-active — 1–2 s poll while the daemon
                        // is not connected (4 ms with the user bus)
  brightness: 10000,    // omarchy-brightness-display --monitor <connector> (read) — every 5 s
                        // while open (10 ms on the internal panel). An external display answers
                        // over DDC/CI: ddcutil getvcp, plus a bus detect on first use — seconds.
  brightnessSet: 15000, // omarchy-brightness-display --no-osd --monitor <connector> N% — slider
                        // release. DDC/CI setvcp plus a range re-read when the 10 s cache is stale.
  barWidth: 2000,       // jq on shell.json — once per open (4 ms)
  barWidthSet: 5000,    // ultrawide-bar-width <pct> — fire-and-forget, slider release
  windowMode: 3000,     // ultrawide-mode status — once per open. The helper was dropped from
                        // Ultrawide Bar 1.4.1 (always exit 127 today); one step up when it returns.
  windowModeSet: 5000,  // ultrawide-mode float|tile|off — fire-and-forget
  serviceAction: 10000, // systemctl --user enable --now && hyprmoncfg manage / hyprmoncfg
                        // unmanage / systemctl --user restart — button. The 5 s confirmation timer
                        // arms only after a clean exit, so this is the only bound on the pending flag.
  textSize: 5000,       // omarchy-display-text-size <px> — slider drag, fire-and-forget
  tui: 5000             // gtk-launch hyprmoncfg-omarchy — detached launch, fire-and-forget
}

// [timeout, -k, 1, <seconds>, argv…]. The deadline rounds UP to whole seconds.
function wrap(deadlineMs, argv) {
  var out = [TIMEOUT, "-k", String(KILL_AFTER_S), String(Math.ceil(deadlineMs / 1000))]
  for (var i = 0; i < argv.length; i++) out.push(argv[i])
  return out
}

// A probe script under /bin/bash, its own arguments after the path.
function script(deadlineMs, scriptPath, args) {
  var argv = ["/bin/bash", scriptPath]
  if (args) {
    for (var i = 0; i < args.length; i++) argv.push(args[i])
  }
  return wrap(deadlineMs, argv)
}
