#!/usr/bin/env node
// deadline.test.mjs — every one-shot Process has a hard deadline (v2.8.0).
//
// Marketplace review (#16029, on a sibling plugin) blocked a plugin whose
// "recurring probe processes have no hard deadline, output cap, or timeout
// cleanup. A stalled local helper leaves that probe permanently running; the
// refresh guards then prevent recovery." The same shape was here: all 12
// `Process {}` blocks ran bare — the brightness read behind a `.running`
// guard on a 5 s tick, the service probes behind `.running` guards on a 1–2 s
// tick, the actions behind `pending` flags — so one hung helper kept the
// slider on "…", the service toggle on "Starting hyprmoncfg…", or the
// bar-width slider on "Applying…" until the shell restarted. These tests pin
// the fix:
//   1. every QML file starts no one-shot command without timeout(1) in front,
//   2. a stalled helper is TERM'd at its deadline and KILL'd a second later,
//      together with every descendant it spawned, and never looks like success,
//   3. a healthy command passes through untouched,
//   4. the real read-only commands finish far inside their deadlines,
//   5. every wrapped Process notes its exit under the key it was wrapped with,
//      the busy flags come down in onExited, and the deadline decode lives in
//      one handler seam (Panel.noteProbeExit),
//   6. a deadline never reads as "available" (window mode) and shows as the
//      error line, not as a loading state.
// Producer caps: none added. Every output is bounded by construction — each
// command is a fixed argv of a system tool printing one short line (a
// brightness percent, a width percent, a version string, `status` output) or
// nothing; nothing lists rows.
// Run: node --test tests/deadline.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const TIMEOUT = "/usr/bin/timeout";

// Every *.qml file in the plugin, recursively, as [relative path, text].
const qmlFiles = readdirSync(root, { recursive: true })
  .map(String)
  .filter((f) => f.endsWith(".qml") && !f.includes(".git"))
  .sort()
  .map((f) => [f, readFileSync(path.join(root, f), "utf8")]);
const qml = (name) => {
  const hit = qmlFiles.find(([f]) => f === name || f.endsWith("/" + name));
  assert.ok(hit, `${name} not found`);
  return hit[1];
};
const panelQml = qml("Panel.qml");

// Probe.js is a QML JS library (`.pragma library`), not an ES module: evaluate
// it the way the QML engine does — one shared, stateless scope.
const Probe = vm.createContext({});
vm.runInContext(
  readFileSync(path.join(root, "Probe.js"), "utf8").replace(/^\.pragma library\s*$/m, ""),
  Probe, { filename: "Probe.js" });

// Probe.js is evaluated in its own realm, so its arrays carry another
// Array.prototype; copy them into this one before a strict deepEqual.
const argv = (a) => [...a];
const run = (argv_, timeout = 30_000, env = process.env) =>
  spawnSync(argv_[0], argv_.slice(1), { encoding: "utf8", timeout, env });

const withScript = (source, fn) => {
  const dir = mkdtempSync(path.join(tmpdir(), "displayplus-deadline-"));
  const file = path.join(dir, "probe.sh");
  writeFileSync(file, source);
  try {
    return fn(file);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
};

// Survivors of a stalled run, counted by the stub's own argv[0] (pgrep -f on a
// marker would also match every shell that merely mentions it).
const survivors = (marker) => {
  let left = "";
  for (let i = 0; i < 20; i++) {
    left = spawnSync("/usr/bin/ps", ["-eo", "args"], { encoding: "utf8" }).stdout
      .split("\n").filter((l) => l.startsWith(marker + " ")).join(", ");
    if (left === "") break;
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 100);
  }
  return left;
};

// A Panel.qml function, lifted out of the QML the way tests/model.test.js
// does it, with `root` and a few globals supplied by the test.
const panelFunction = (name, rootObj, globals = {}) => {
  const source = panelQml.match(new RegExp("^  function " + name + "\\([\\s\\S]*?^  \\}", "m"));
  assert.ok(source, `Panel.qml: function ${name}() not found`);
  return vm.runInNewContext("(" + source[0] + ")", { root: rootObj, Probe, ...globals });
};

// Every `Process {}` block of a file as { id, body }: the multi-line form
// and the one-liner `Process { id: x }`.
const processBlocks = (text) => [
  ...[...text.matchAll(/^  Process \{\n([\s\S]*?)^  \}$/gm)].map((m) => m[1]),
  ...[...text.matchAll(/^  Process \{ id: (\w+) \}$/gm)].map((m) => "    id: " + m[1]),
].map((body) => ({ id: (body.match(/^ {4}id: (\w+)$/m) || [])[1], body }));

// --- the command QML starts ------------------------------------------------------
test("Probe.wrap: timeout(1) with --kill-after goes in front of the argv", () => {
  assert.deepEqual(argv(Probe.wrap(3000, ["systemctl", "--user", "is-active", "--quiet", "hyprmoncfgd.service"])),
    [TIMEOUT, "-k", "1", "3", "systemctl", "--user", "is-active", "--quiet", "hyprmoncfgd.service"]);
  // whole seconds, rounded up: a 2.5 s deadline must not shorten to 2
  assert.deepEqual(argv(Probe.wrap(2500, ["omarchy-display-text-size", "16"])),
    [TIMEOUT, "-k", "1", "3", "omarchy-display-text-size", "16"]);
  // the reference library ships script() too; Display+ has no probe script of its own
  assert.deepEqual(argv(Probe.script(3000, "/p/x.sh", ["a"])), [TIMEOUT, "-k", "1", "3", "/bin/bash", "/p/x.sh", "a"]);
});

test("deadlines: whole seconds, at least 2 s; the DDC/CI brightness path and the actions have their own reasoning", () => {
  for (const [which, ms] of Object.entries(Probe.DEADLINE_MS)) {
    assert.ok(Number.isInteger(ms) && ms % 1000 === 0, `${which}: ${ms} is not whole seconds`);
    assert.ok(ms >= 2000, `${which}: ${ms} ms is under the 2 s floor`);
  }
  // Fire-and-forget actions (slider release, button click, TUI launch): a
  // deadline here only bounds a wedged run, so it is generous on purpose.
  for (const key of ["barWidthSet", "windowModeSet", "textSize", "tui"]) {
    assert.ok(Probe.DEADLINE_MS[key] >= 5000, `${key}: an action wants at least 5 s, got ${Probe.DEADLINE_MS[key]}`);
  }
  // An external display answers brightness over DDC/CI (ddcutil getvcp /
  // setvcp, plus a bus detect on first use): seconds per exchange. The read
  // ticks every 5 s and the write follows a slider release; both must outlast
  // a slow-but-healthy monitor, measured at 10 ms on the internal panel.
  assert.ok(Probe.DEADLINE_MS.brightness >= 10000, "brightness: a DDC/CI read wants 10 s");
  assert.ok(Probe.DEADLINE_MS.brightnessSet > Probe.DEADLINE_MS.brightness, "brightnessSet: a DDC/CI write outlasts the read");
  // systemctl start of the Type=simple unit returns after the fork; the
  // `hyprmoncfg manage` / `unmanage` calls after it talk to the daemon socket.
  // The 5 s confirmation timer only arms after a clean exit, so this deadline
  // is the only bound on serviceActionPending.
  assert.ok(Probe.DEADLINE_MS.serviceAction >= 10000, "serviceAction: wants 10 s");
});

// --- the deadline itself ----------------------------------------------------------
test("a stalled helper is terminated at its deadline, with every descendant, and reports failure", () => {
  const marker = `displayplus-deadline-test-${process.pid}`;
  withScript(
    `#!/bin/bash
# a helper that hangs, with a child of its own hanging alongside
exec -a ${marker} /usr/bin/sleep 30 &
wait
`, (file) => {
    const t0 = Date.now();
    const r = run(Probe.script(1000, file));
    const ms = Date.now() - t0;
    assert.equal(r.status, 124, `exit ${r.status} signal ${r.signal}: a stalled run must not look like a success`);
    assert.ok(ms >= 900 && ms < 5000, `deadline 1 s + 1 s grace, the run took ${ms} ms`);
    assert.equal(survivors(marker), "", `a descendant of the stalled helper survived: ${survivors(marker)}`);
  });
});

test("a helper that ignores TERM is KILL'd a second later, descendants included — the death the engine reports as code 9", () => {
  const marker = `displayplus-deadline-kill-${process.pid}`;
  withScript(
    `#!/bin/bash
# ignores TERM (so does the child: SIG_IGN survives exec)
trap '' TERM
exec -a ${marker} /usr/bin/sleep 30 &
wait
`, (file) => {
    const t0 = Date.now();
    const r = run(Probe.script(1000, file));
    const ms = Date.now() - t0;
    // timeout sends the KILL to its whole process group, itself included, so a
    // direct parent sees it die by SIGKILL — Quickshell's Process reports that
    // as exit code 9 with exit status 1 (QProcess::CrashExit); a shell prints 137.
    assert.ok(r.status === 137 || (r.status === null && r.signal === "SIGKILL"),
      `exit ${r.status} signal ${r.signal}`);
    assert.ok(ms >= 1900 && ms < 6000, `deadline 1 s + 1 s kill grace, the run took ${ms} ms`);
    assert.equal(survivors(marker), "", `a descendant survived the KILL: ${survivors(marker)}`);
  });
});

test("a healthy command passes through untouched: same output, exit 0", () => {
  withScript(`#!/bin/bash
echo '80'
`, (file) => {
    const r = run(Probe.script(3000, file));
    assert.equal(r.status, 0, `exit ${r.status} signal ${r.signal}: ${r.stderr}`);
    assert.equal(r.stdout, "80\n");
    assert.equal(r.stderr, "");
  });
});

// --- the real commands, started the way QML starts them --------------------------
test("every real read-only command finishes well inside its deadline", async (t) => {
  // key, how QML builds it. Only read-only commands run here: brightness
  // set, text size set, systemctl enable/restart, hyprmoncfg manage/unmanage,
  // the ultrawide helpers and the TUI launch are sized by reasoning and
  // pinned above.
  const plan = [
    ["which", () => Probe.wrap(Probe.DEADLINE_MS.which,
      ["sh", "-c", "if command -v hyprmoncfg >/dev/null 2>&1; then hyprmoncfg version; else exit 1; fi"])],
    ["barWidth", () => Probe.wrap(Probe.DEADLINE_MS.barWidth,
      ["sh", "-c", 'jq -r \'.bar.widthPercent // 100\' "$HOME/.config/omarchy/shell.json" 2>/dev/null || echo 100'])],
    ["brightness", () => Probe.wrap(Probe.DEADLINE_MS.brightness, ["omarchy-brightness-display", "--monitor", "eDP-1"])],
    ["textSize", () => Probe.wrap(Probe.DEADLINE_MS.textSize, ["omarchy-display-text-size"])],
    ["service", () => Probe.wrap(Probe.DEADLINE_MS.service, ["systemctl", "--user", "is-enabled", "--quiet", "hyprmoncfgd.service"])],
    ["service", () => Probe.wrap(Probe.DEADLINE_MS.service, ["systemctl", "--user", "is-active", "--quiet", "hyprmoncfgd.service"])],
  ];
  for (const [name, build] of plan) {
    await t.test(`${name}`, (t) => {
      const deadlineMs = Probe.DEADLINE_MS[name];
      assert.ok(Number.isInteger(deadlineMs) && deadlineMs > 0, `${name}: no deadline`);
      // The bare command first: a machine that cannot answer it (no
      // hyprmoncfg, no user bus, no shell.json) is skipped, with the reason.
      const wrapped = argv(build());
      const bare = run(wrapped.slice(4));
      const notRunnable = bare.error ? bare.error.code
        : (/Failed to connect to|cannot open display|No such file or directory/.test(String(bare.stderr)) ? String(bare.stderr).trim().split("\n")[0] : "");
      if (notRunnable) { t.skip(`${name}: not runnable here (${notRunnable.slice(0, 160)})`); return; }
      const t0 = Date.now();
      const r = run(wrapped);
      const ms = Date.now() - t0;
      assert.equal(r.status, bare.status, `${name}: wrapped exit ${r.status} vs bare ${bare.status}: ${r.stderr}`);
      assert.ok(ms * 5 < deadlineMs, `${name}: ${ms} ms against a ${deadlineMs} ms deadline (want >= 5x headroom)`);
    });
  }
});

// --- the QML side -----------------------------------------------------------------
const processOwners = qmlFiles.filter(([, text]) => /\bProcess \{/.test(text));
const wrapKeys = (text) => new Set([...text.matchAll(/Probe\.wrap\(Probe\.DEADLINE_MS\.(\w+),\s/g)].map((m) => m[1]));
const noteKeys = (text) => new Set([
  ...[...text.matchAll(/\bnoteProbeExit\("(\w+)", /g)].map((m) => m[1]),
  ...[...text.matchAll(/\bprobeExited\("(\w+)", /g)].map((m) => m[1]),
]);

test("every QML file that starts a process imports Probe.js, and starts no one-shot command without the wrapper", () => {
  assert.deepEqual(processOwners.map(([f]) => f), ["Panel.qml", "TextSizeControl.qml"], "the files that own a Process block");
  const bare = [];
  const marked = [];
  for (const [f, text] of processOwners) {
    // plain `import`, the form every stock plugin uses; Qt 6.12 rejects `.import`
    assert.match(text, /^import "Probe\.js" as Probe$/m, `${f}: starts processes but does not import Probe.js`);
    text.split("\n").forEach((line, i) => {
      if (!/\bcommand(?::| =) /.test(line)) return;
      if (/\/\/ (long-lived|unwrapped):/.test(line)) { marked.push(`${f}:${i + 1}`); return; }
      if (/command(?::| =) Probe\.wrap\(/.test(line)) return;
      bare.push(`${f}:${i + 1}: ${line.trim()}`);
    });
  }
  assert.deepEqual(bare, [], "build every Process command through Probe.js; bare:\n  " + bare.join("\n  "));
  // Display+ has no watcher of its own: the daemon's event stream arrives on
  // a Socket, not a Process. Anything claiming to be long-lived is a probe
  // that lost its deadline.
  assert.deepEqual(marked, [], "no Process is expected to be exempt; marked:\n  " + marked.join("\n  "));
});

test("every wrapped Process notes its exit under the key it was wrapped with, with the formal (exitCode, exitStatus) parameters", () => {
  for (const [f, text] of processOwners) {
    const wrapped = wrapKeys(text);
    for (const key of wrapped) assert.ok(key in Probe.DEADLINE_MS, `${f}: wrapped under "${key}", which has no deadline`);
    // A Process started detached (tuiProcess) never reports an exit, so its
    // key is wrapped but not noted.
    const detached = new Set([...text.matchAll(/(\w+)\.startDetached\(\)/g)].map((m) => m[1]));
    const detachedKeys = new Set();
    for (const id of detached)
      for (const m of text.matchAll(new RegExp(`\\b${id}\\.command = Probe\\.wrap\\(Probe\\.DEADLINE_MS\\.(\\w+),\\s`, "g")))
        detachedKeys.add(m[1]);
    assert.ok(detachedKeys.size <= detached.size, `${f}: a detached Process without a wrapped command`);
    const noted = noteKeys(text);
    const blocks = processBlocks(text);
    for (const b of blocks) {
      if (detached.has(b.id)) continue;
      const blockKeys = wrapKeys(b.body);
      // a block whose command is assigned elsewhere (the function that starts it) is checked through the file
      assert.match(b.body, /onExited: function\(exitCode, exitStatus\)/, `${f}:${b.id}: onExited must be function (exitCode, exitStatus)`);
      const notes = new Set([...b.body.matchAll(/\b(?:noteProbeExit|probeExited)\("(\w+)", exitCode, exitStatus\)/g)].map((m) => m[1]));
      for (const key of blockKeys) assert.ok(notes.has(key), `${f}:${b.id}: exit under "${key}" is not noted`);
    }
    assert.deepEqual([...noted].sort(), [...wrapped].filter((k) => !detachedKeys.has(k)).sort(),
      `${f}: the keys noted on exit do not match the keys wrapped`);
  }
  // the detached launch is the one exception, and it is wrapped too
  assert.match(panelQml, /tuiProcess\.command = Probe\.wrap\(Probe\.DEADLINE_MS\.tui, \["gtk-launch", "hyprmoncfg-omarchy"\]\)/);
  assert.match(panelQml, /Qt\.callLater\(function\(\) \{ tuiProcess\.startDetached\(\) \}\)/);
  // TextSizeControl hands its exit to the panel, which owns the counters
  assert.match(qml("TextSizeControl.qml"), /signal probeExited\(string which, int code, int status\)/);
  assert.match(panelQml, /onProbeExited: function\(which, code, status\) \{ root\.noteProbeExit\(which, code, status\) \}/);
});

test("the deadline decode: Panel.noteProbeExit counts the three timeout(1) deaths as deadlines and nothing else", () => {
  const rootObj = { probeExits: {}, probeFailures: 0, probeDeadlines: 0, lastError: "",
    probeLabels: { brightness: "Display brightness", service: "hyprmoncfg service" } };
  // No `ExitStatus` in the context on purpose: the engine resolves no such
  // name from a Panel — a live load threw `ReferenceError: ExitStatus is not
  // defined` on the KILL shape, which skipped the busy-flag clearing that
  // follows the note in every onExited. CrashExit arrives as the plain
  // number 1, decoded the way every sibling plugin decodes it.
  const note = panelFunction("noteProbeExit", rootObj, {});
  note("brightness", 0, 0);
  assert.deepEqual([rootObj.probeFailures, rootObj.probeDeadlines, rootObj.lastError], [0, 0, ""], "a clean exit is not a failure");
  assert.equal(rootObj.probeExits.brightness, 0);
  note("brightness", 1, 0);
  assert.deepEqual([rootObj.probeFailures, rootObj.probeDeadlines, rootObj.lastError], [1, 0, ""], "a plain failure is not a deadline");
  note("brightness", 15, 1);
  assert.deepEqual([rootObj.probeFailures, rootObj.probeDeadlines, rootObj.lastError], [2, 0, ""], "the guard's own TERM is a crash, not a deadline");
  for (const [code, status] of [[124, 0], [137, 0], [9, 1]]) {
    const before = rootObj.probeDeadlines;
    note("brightness", code, status);
    assert.equal(rootObj.probeDeadlines, before + 1, `(${code}, ${status}) must count as a deadline`);
    assert.equal(rootObj.probeExits.brightness, code);
  }
  assert.equal(rootObj.probeFailures, 5);
  assert.match(rootObj.lastError, /^Display brightness hit its \d+ s limit$/);
  assert.equal(rootObj.lastError, `Display brightness hit its ${Probe.DEADLINE_MS.brightness / 1000} s limit`);
  note("service", 124, 0);
  assert.equal(rootObj.lastError, `hyprmoncfg service hit its ${Probe.DEADLINE_MS.service / 1000} s limit`);
});

test("the busy flags come down in onExited, so a killed run re-arms every guard", () => {
  const body = (name, id) => {
    const b = processBlocks(qml(name)).find((x) => x.id === id);
    assert.ok(b, `${name}: Process block ${id} not found`);
    return b.body;
  };
  // Flags set before the run, cleared on every exit path (a deadline kill included).
  assert.match(body("Panel.qml", "whichProcess"), /root\.checkingInstallation = false/);
  assert.match(body("Panel.qml", "windowModeProbe"), /root\.windowModeKnown = true/);
  assert.match(body("Panel.qml", "barWidthSet"), /root\.barWidthPending = false/);
  assert.match(body("Panel.qml", "windowModeSet"), /root\.windowModePending = ""/);
  assert.match(body("Panel.qml", "activeProcess"), /root\.serviceStateKnown = true/);
  assert.match(body("Panel.qml", "serviceProcess"), /root\.serviceActionPending = false/);
  assert.match(body("Panel.qml", "brightnessReadProcess"), /root\.brightnessLoading = false/);
  assert.match(body("Panel.qml", "brightnessSetProcess"), /root\.brightnessAvailable = false/);
  // `running` clears on process death, so each `.running` guard that skipped a
  // busy probe lets the next tick through.
  for (const id of ["whichProcess", "windowModeProbe", "barWidthProbe"]) {
    assert.match(panelQml, new RegExp(`if \\([^)]*\\b${id}\\.running[^)]*\\) return`), `${id}: has no running guard`);
  }
  assert.match(panelQml, /if \(!root\.compatible \|\| serviceProcess\.running \|\| enabledProcess\.running \|\| activeProcess\.running\) return/);
  assert.match(panelQml, /if \([^)]*brightnessReadProcess\.running \|\| brightnessSetProcess\.running\) \{/);
  // The service toggle's own 5 s confirmation timer arms only after a clean
  // exit (serviceProcess.onExited); the deadline is what bounds a hung run.
  assert.match(body("Panel.qml", "serviceProcess"), /if \(exitCode === 0\) serviceConfirmationTimer\.restart\(\)/);
});

test("a deadline never reads as success: window mode is available only on exit 0, and the notice is the error line, not a loading state", () => {
  const probe = processBlocks(panelQml).find((x) => x.id === "windowModeProbe").body;
  assert.match(probe, /root\.windowModeAvailable = exitCode === 0$/m);
  // the brightness control's loading text belongs to "a run is in flight";
  // brightnessLoading comes down in onExited whatever the exit code (above)
  const control = qml("BrightnessControl.qml");
  assert.match(control, /text: root\.loading \? "…" : \(root\.available \? root\.value \+ "%" : "Unavailable"\)/);
  assert.match(control, /text: root\.loading \? "Reading selected display…" : "Brightness unavailable for this display"/);
  // the deadline notice is the panel's error line
  assert.match(panelQml, /^          text: root\.lastError$/m);
});
