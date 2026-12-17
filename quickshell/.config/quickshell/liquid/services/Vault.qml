pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// The launcher's bw mode: the Bitwarden vault, by way of bin/liquid-bw and the bw CLI (logged in
// once with `bw login` in a terminal). The session key lives here, in memory only, and goes to
// each bw run as BW_SESSION; the master password goes to `bw unlock` on its stdin. `items` holds
// names, usernames and sites, never a password: a copy fetches the one secret straight into the
// clipboard, marked sensitive so cliphist leaves it out, and liquid-bw empties it 30 s later.
// The vault locks after 15 idle minutes, when the screen locks, and with the shell (nothing is
// kept). bw has one unlocked session at a time: unlocking here stops a terminal's BW_SESSION
// working, and locking either side locks both. SUPER P is `qs -c liquid ipc call vault toggle`.
Singleton {
    id: root

    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/liquid-bw"
    readonly property int idleMs: 15 * 60 * 1000

    property string session: ""
    readonly property bool unlocked: session !== ""
    property bool unlocking: false
    property bool syncing: false
    property var syncedAt: null
    property string copying: ""         // what a copy is fetching, e.g. "GitHub password"
    property string error: ""           // why the last unlock failed, or why the vault locked
    property var items: []              // { id, name, type (1 login, 2 note), user, uri, totp }
    property date lockAt: new Date()
    signal failed()

    // SUPER P and the bar's key: the launcher in bw mode, or closed if that's what's showing.
    function toggle() {
        if (Shell.drawer === "launcher" && Apps.mode === "bw") { Shell.close(); return; }
        Shell.open("launcher", "");
        Apps.setQuery("bw ");
    }

    function site(item) { return item.uri.replace(/^[a-z][a-z0-9+.-]*:\/\//i, "").split(/[\/?#]/)[0].replace(/^www\./, ""); }
    function touch() { idle.restart(); lockAt = new Date(Date.now() + idleMs); }
    Timer { id: idle; interval: root.idleMs; onTriggered: root.lock() }
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) root.lock(); } }

    // One liquid-bw run. It answers on stdout, with what was asked for or `error: why`. A helper
    // that isn't installed never starts and says nothing, so that becomes an answer as well.
    component Run: Process {
        id: run
        property bool began: false
        signal begun()
        signal answered(string text)
        function go(cmd) { began = false; command = cmd; running = true; }
        onStarted: { run.began = true; run.begun(); }
        onRunningChanged: if (!run.running && !run.began) run.answered("error: liquid-bw isn't installed (stow bin)")
        stdout: StdioCollector { onStreamFinished: run.answered(text) }
    }

    // ── Unlocking. The password waits here only until bw has started and can read it.
    property string pending: ""
    property bool abandoned: false      // locked again before bw answered
    function unlock(password) {
        if (unlocked || unlocking || password === "") return;
        pending = password;
        error = "";
        abandoned = false;
        unlocking = true;
        unlocker.stdinEnabled = true;
        unlocker.go([helper, "unlock"]);
    }
    Run {
        id: unlocker
        onBegun: { unlocker.write(root.pending + "\n"); root.pending = ""; unlocker.stdinEnabled = false; }
        onAnswered: text => root.opened(text)
    }
    // The session key, then the index; or why not.
    function opened(text) {
        unlocking = false;
        pending = "";
        const lines = text.split("\n");
        const key = lines[0] || "";
        if (key === "" || key.startsWith("error: ")) {
            if (!abandoned) { error = key.slice(7) || "bw said nothing"; failed(); }
            return;
        }
        if (abandoned) { Quickshell.execDetached([helper, "lock"]); return; }
        session = key;
        take(lines[1] || "");
        touch();
        sync();
    }

    // An index line from unlock or sync, or what went wrong.
    function take(line) {
        if (line.startsWith("error: ")) { trouble(line.slice(7)); return; }
        try { items = JSON.parse(line); syncedAt = new Date(); }
        catch (e) { trouble("couldn't read bw's list"); }
    }
    // Something went wrong while unlocked. A stale key means a terminal locked or unlocked the
    // vault since; anything else goes to the island.
    function trouble(why) {
        if (/vault is locked/i.test(why)) { forget("locked from somewhere else · unlock again"); return; }
        Shell.msg(Icons.x, "bw · " + why, Theme.danger);
    }

    function lock() {
        if (unlocking) abandoned = true;
        if (!unlocked) return;
        forget("");
        Quickshell.execDetached([helper, "lock"]);
    }
    function forget(why) {
        session = "";
        items = [];
        copying = "";
        error = why;
        Apps.pick = null;
        idle.stop();
    }

    function sync() {
        if (!unlocked || syncing) return;
        syncing = true;
        syncer.go([helper, "sync"]);
    }
    Run {
        id: syncer
        environment: ({ BW_SESSION: root.session })
        onAnswered: text => { root.syncing = false; if (root.unlocked) root.take(text.trim()); }
    }

    // ── Copying: the launcher stays open on "Copying …" until bw has fetched it.
    readonly property var fields: ({ password: "password", notes: "note", totp: "2FA code" })
    function copy(item, field) {
        if (!unlocked || copying !== "") return;
        copying = item.name + " " + fields[field];
        touch();
        copier.go([helper, "copy", field, item.id]);
    }
    Run {
        id: copier
        environment: ({ BW_SESSION: root.session })
        onAnswered: text => root.copied(text.trim())
    }
    function copied(answer) {
        const what = copying;
        copying = "";
        if (answer !== "ok") { trouble(answer.replace(/^error: /, "") || "copy failed"); return; }
        if (Shell.drawer === "launcher") Shell.close();
        Shell.msg(Icons.check, what + " copied · clears in 30 s", Theme.success);
    }
    // A username isn't a secret: straight from the index, and into the clipboard history.
    function copyUser(item) {
        Quickshell.execDetached(["wl-copy", "--", item.user]);
        touch();
        if (Shell.drawer === "launcher") Shell.close();
        Shell.msg(Icons.check, item.name + " username copied", Theme.success);
    }
    function open(item) {
        Quickshell.execDetached(["xdg-open", item.uri]);
        touch();
        if (Shell.drawer === "launcher") Shell.close();
    }

    IpcHandler {
        target: "vault"
        function toggle(): void { root.toggle(); }
        function lock(): void { root.lock(); }
    }
}
