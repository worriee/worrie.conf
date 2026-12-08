#!/usr/bin/env bash
# sessions.sh — daily 6 PM backup: opencode + CommandCode sessions for every project
#               under /home/julry/repo, + ~/.local/bin scripts -> worriee/sessions repo
#               (private) -> GitHub.
# Layout: session/opencode/<project>/*.md (opencode exports)
#         session/commandcode/<project>/*.jsonl (raw CommandCode transcripts)
# Lanes: (1) opencode export from the LIVE session_message store — reasoning omitted,
#        compaction summaries kept, one file per 500k-word segment (overflow continues
#        as -1, -2, ...), content-refreshed in place, + /tmp sweep; (1c) prune exports
#        whose session id vanished from BOTH stores (deleted in the CLI); (1e) CommandCode
#        raw .jsonl + sidecar copy, one file per session, no segmentation; (2) scripts
#        mirror (*.sh only), (3) change-gated git commit + push.
# Naming: <project>_<M-D-YYYY>_<H-MM>_<AM|PM>[-N].md ; timestamp = export moment.
# Console: ONE summary line per run (mirrored into sessions.log).
set -u

HOME_DIR=/home/julry
SESSIONS_REPO=/home/julry/repo/sessions
LOG=/home/julry/.local/state/sessions.log
mkdir -p "$(dirname "$LOG")"
log() { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
say() { echo "  sessions.sh | $*"; log "sessions.sh | $*"; }

log "=== sessions start ==="

# ------------------------------------------------
# 1. opencode sessions -> $SESSIONS_REPO/session/opencode/<project>/
#    filename time = export moment; one file per session segment, max 500k words each
#    stdout = ONE fragment line ("opencode: N exported"); detail prints go to stderr
# ------------------------------------------------
sess_frag=$(python3 - "$SESSIONS_REPO" <<'PY'
import glob, hashlib, json, os, re, shutil, sqlite3, sys, time
from datetime import datetime

repo = sys.argv[1]
sessions_root = os.path.join(repo, "session", "opencode")
state_path = os.path.join(sessions_root, ".sessions-state.json")
db_path = "/home/julry/.local/share/opencode/opencode.db"
EXCLUDE_FILE = "/home/julry/.local/state/rotated-sessions.txt"
MAX_WORDS = 500_000
LABELS = {"user": "User", "assistant": "Assistant", "compaction": "Compaction"}
NEW_NAME = re.compile(r".+_\d{1,2}-\d{1,2}-\d{4}_\d{1,2}-\d{2}_(?:AM|PM)(?:-\d+)?\.md$")

rotated = set()
if os.path.exists(EXCLUDE_FILE):
    with open(EXCLUDE_FILE, encoding="utf-8") as ef:
        rotated = {ln.strip() for ln in ef if ln.strip()}
HDR_ID = re.compile(r"\*\*Session ID:\*\*\s*(ses_[A-Za-z0-9]+)")
HDR_UPD = re.compile(r"\*\*Updated:\*\*\s*(.+)")

def fmt_ts(ms):
    return datetime.fromtimestamp(ms / 1000).strftime("%-m/%-d/%Y, %-I:%M:%S %p")

def fmt_name(ms):
    return datetime.fromtimestamp(ms / 1000).strftime("%-m-%-d-%Y_%-I-%M_%p")

def now_ms():
    return int(time.time() * 1000)

db = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
db.row_factory = sqlite3.Row

def project_of(directory):
    """First path component under /home/julry/repo, else None."""
    if not directory:
        return None
    p = directory.rstrip("/")
    if not p.startswith("/home/julry/repo/"):
        return None
    return (p[len("/home/julry/repo/"):].split("/")[0]) or None

# existing repo session files: id -> [(path, Updated header, sha256)]
existing = {}
for root, _dirs, files in os.walk(sessions_root):
    for fn in files:
        if not fn.endswith(".md"):
            continue
        fp = os.path.join(root, fn)
        try:
            with open(fp, "r", encoding="utf-8", errors="replace") as fh:
                head = fh.read(4096)
            with open(fp, "rb") as fh:
                sha = hashlib.sha256(fh.read()).hexdigest()
        except OSError:
            continue
        m = HDR_ID.search(head)
        if not m:
            continue
        u = HDR_UPD.search(head)
        existing.setdefault(m.group(1), []).append((fp, u.group(1).strip() if u else None, sha))

# segment bookkeeping: id -> {active, first_seq, next_index}
state = {}
if os.path.exists(state_path):
    try:
        with open(state_path, encoding="utf-8") as fh:
            loaded = json.load(fh)
        state = loaded.get("sessions", {}) if isinstance(loaded, dict) else {}
        if not isinstance(state, dict):
            state = {}
    except (OSError, ValueError) as e:
        print(f"  [state] unreadable, re-seeding: {e}", file=sys.stderr)
        state = {}

def alloc_ts(folder, project, start_ms):
    """Export-minute timestamp for a project, bumped forward if another file owns it."""
    ts = (int(start_ms) // 60000) * 60000
    while glob.glob(os.path.join(folder, f"{project}_{fmt_name(ts)}*.md")):
        ts += 60000
    return ts

def base_file(folder, project, ts):
    return os.path.join(folder, f"{project}_{fmt_name(ts)}.md")

def next_segment(folder, project, ts_ms, start_idx):
    idx = start_idx
    while True:
        p = os.path.join(folder, f"{project}_{fmt_name(ts_ms)}-{idx}.md")
        if not os.path.exists(p):
            return p, idx + 1
        idx += 1

def header_lines(sess):
    return [f"# {sess['title'] or 'Untitled session'}", "",
            f"**Session ID:** {sess['id']}",
            f"**Created:** {fmt_ts(sess['time_created'])}",
            f"**Updated:** {fmt_ts(sess['time_updated'])}",
            "", "---", ""]

def tool_output(st):
    """Tool result text: state.output, state.content[], or state.error."""
    out = st.get("output")
    if out is not None:
        return out
    cont = st.get("content")
    if isinstance(cont, list):
        texts = [c.get("text") for c in cont
                 if isinstance(c, dict) and c.get("type") == "text" and c.get("text")]
        return "\n".join(texts) if texts else (
            json.dumps(cont, indent=2, ensure_ascii=False) if cont else None)
    if cont is not None:
        return str(cont)
    return st.get("error")

def block_of(msg):
    d = json.loads(msg["data"])
    body = []
    kind = msg["type"]
    if kind == "user":
        txt = (d.get("text") or "").rstrip()
        if txt:
            body = [txt, ""]
    elif kind == "compaction":
        summary = (d.get("summary") or "").rstrip()
        if summary:
            body = [f"_compaction ({d.get('reason') or 'unknown'})_", "", summary, ""]
    else:
        content = d.get("content") or []
        if not content:
            # newer assistant messages keep their parts in session_part
            content = [json.loads(r["data"]) for r in db.execute(
                "SELECT data FROM session_part WHERE message_id=? ORDER BY ordinal",
                (msg["id"],))]
        for item in content:
            t = item.get("type")
            if t == "text":
                txt = (item.get("text") or "").rstrip()
                if txt:
                    body.extend([txt, ""])
            elif t == "tool":
                name = item.get("name") or "tool"
                st = item.get("state") or {}
                inp = st.get("input")
                out = tool_output(st)
                body.extend([f"**Tool: {name}**", ""])
                if inp is not None:
                    body.extend(["**Input:**", "```json",
                                 json.dumps(inp, indent=2, ensure_ascii=False), "```", ""])
                if out is not None:
                    if not isinstance(out, str):
                        out = json.dumps(out, indent=2, ensure_ascii=False)
                    body.extend([out.rstrip(), ""])
            # t == "reasoning": deliberately omitted from the export
    if not body:
        return None                 # empty message (attachments-only etc.) — skip
    lines = [f"## {LABELS.get(kind, kind.title())}", ""] + body + ["---", ""]
    return {"seq": msg["seq"], "words": len("\n".join(lines).split()), "lines": lines}

def build_blocks(sess, start_seq):
    msgs = db.execute(
        "SELECT id, seq, type, data FROM session_message "
        "WHERE session_id=? AND seq>=? AND type IN ('user','assistant','compaction') "
        "ORDER BY seq, time_created, id", (sess["id"], start_seq)).fetchall()
    return [b for b in (block_of(m) for m in msgs) if b]

def trim_block(b, budget):
    words = "\n".join(b["lines"]).split()
    txt = " ".join(words[:budget])
    return {"seq": b["seq"], "words": len(txt.split()),
            "lines": [txt, "", "_(message truncated to fit the word cap)_", ""]}

def split_blocks(blocks, budget):
    segs, cur, curw = [], [], 0
    for b in blocks:
        if b["words"] > budget:
            b = trim_block(b, budget)
        if cur and curw + b["words"] > budget:
            segs.append(cur)
            cur, curw = [], 0
        cur.append(b)
        curw += b["words"]
    if cur:
        segs.append(cur)
    return segs

def compose(sess, seg):
    lines = header_lines(sess)
    for b in seg:
        lines.extend(b["lines"])
    text = "\n".join(lines) + "\n"
    words = text.split()
    if len(words) > MAX_WORDS:      # safety net; split_blocks should prevent this
        text = " ".join(words[:MAX_WORDS]) + "\n_(file truncated to the word cap)_\n"
    return text

def existing_sha(sid, path):
    for p, _u, s in existing.get(sid, []):
        if p == path:
            return s
    return None

write_events = []

def export_one(sess, project):
    sid = sess["id"]
    st = state.get(sid)
    active_abs = os.path.join(sessions_root, st["active"]) if st else None
    if st and not os.path.exists(active_abs):
        print(f"  [export] skipped {sid}: tracked file missing ({st['active']})", file=sys.stderr)
        return
    blocks = build_blocks(sess, st["first_seq"] if st else 0)
    if not blocks:
        return
    head = header_lines(sess)
    budget = MAX_WORDS - len("\n".join(head).split())
    if budget < 1000:
        budget = 1000
    segs = split_blocks(blocks, budget)
    folder = os.path.join(sessions_root, project)
    os.makedirs(folder, exist_ok=True)
    ts = alloc_ts(folder, project, now_ms())
    idx = st["next_index"] if st else 1
    new_paths = []
    wrote = False
    content0 = compose(sess, segs[0])
    sha0 = hashlib.sha256(content0.encode()).hexdigest()
    if st:
        if existing_sha(sid, active_abs) != sha0:
            with open(active_abs, "w", encoding="utf-8") as fh:
                fh.write(content0)
            wrote = True
        new_paths.append(active_abs)
    else:
        target = base_file(folder, project, ts)
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(content0)
        new_paths.append(target)
        wrote = True
    for seg in segs[1:]:
        target, idx = next_segment(folder, project, ts, idx)
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(compose(sess, seg))
        new_paths.append(target)
        wrote = True
    if not st:
        # first export under the segmented scheme: the old single file is superseded
        keep = set(new_paths)
        for p, _u, _s in existing.get(sid, []):
            if p not in keep:
                try:
                    os.remove(p)
                except OSError:
                    pass
    if wrote:
        state[sid] = {"active": os.path.relpath(new_paths[-1], sessions_root),
                      "first_seq": segs[-1][0]["seq"],
                      "next_index": idx}
        write_events.append(project)

# --- 1a. DB lane: every top-level session of every repo project ---
for sess in db.execute(
        "SELECT id, directory, title, time_created, time_updated, parent_id "
        "FROM session_v2 ORDER BY time_created").fetchall():
    if sess["parent_id"] is not None:
        continue
    if sess["id"] in rotated:
        continue          # deliberately retired by the owner — never re-exported
    project = project_of(sess["directory"])
    if not project:
        continue
    export_one(sess, project)

# --- 1b. sweep manual TUI exports in /tmp (details -> stderr) ---
for fp in glob.glob("/tmp/session-*.md"):
    try:
        with open(fp, "r", encoding="utf-8", errors="replace") as fh:
            head = fh.read(4096)
    except OSError as e:
        print(f"  [tmp] unreadable {fp}: {e}", file=sys.stderr)
        continue
    m = HDR_ID.search(head)
    if not m:
        print(f"  [tmp] no session id header, left in place: {fp}", file=sys.stderr)
        continue
    sid = m.group(1)
    if sid in rotated:
        print(f"  [tmp] session {sid} rotated out of repo, left in place: {fp}", file=sys.stderr)
        continue
    row = db.execute("SELECT id, directory FROM session_v2 WHERE id=?", (sid,)).fetchone()
    if row is None:
        print(f"  [tmp] session {sid} not in db, left in place: {fp}", file=sys.stderr)
        continue
    project = project_of(row["directory"])
    if not project:
        print(f"  [tmp] no repo project for {sid}, left in place: {fp}", file=sys.stderr)
        continue
    with open(fp, "rb") as fh:
        sha = hashlib.sha256(fh.read()).hexdigest()
    if any(s == sha for _p, _u, s in existing.get(sid, [])):
        os.remove(fp)
        print(f"  [tmp] duplicate, removed: {fp}", file=sys.stderr)
        continue
    if sid in state:
        # DB lane already wrote the canonical active segment from the live store
        print(f"  [tmp] session already exported from DB, left in place: {fp}", file=sys.stderr)
        continue
    try:
        with open(fp, "r", encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError as e:
        print(f"  [tmp] unreadable {fp}: {e}", file=sys.stderr)
        continue
    if len(text.split()) > MAX_WORDS:
        print(f"  [tmp] over {MAX_WORDS} words, left in place: {fp}", file=sys.stderr)
        continue
    folder = os.path.join(sessions_root, project)
    os.makedirs(folder, exist_ok=True)
    target = base_file(folder, project, alloc_ts(folder, project, now_ms()))
    shutil.move(fp, target)
    state[sid] = {"active": os.path.relpath(target, sessions_root),
                  "first_seq": 0, "next_index": 1}
    write_events.append(project)
    print(f"  [tmp] synced into repo: {sid} -> {project}/", file=sys.stderr)

# --- 1c. prune exports whose session id vanished from BOTH stores ---
# legacy `session` still holds pre-v2 sessions; union keeps their exports alive
alive = None
try:
    alive = {r[0] for r in db.execute("SELECT id FROM session_v2")}
    alive |= {r[0] for r in db.execute("SELECT id FROM session")}
except sqlite3.Error as e:
    print(f"  [prune] skipped, session tables unreadable: {e}", file=sys.stderr)
if alive is not None and len(alive) < 10:
    # tiny store = fresh/reset DB; wiping every export would be a false positive
    print(f"  [prune] skipped, only {len(alive)} sessions in DB", file=sys.stderr)
elif alive is not None:
    for sid in [s for s in existing if s not in alive]:
        for fp in [p for p, _u, _s in existing[sid]]:
            try:
                os.remove(fp)
                print(f"  [prune] removed: {fp}", file=sys.stderr)
                try:
                    os.rmdir(os.path.dirname(fp))   # only succeeds when empty
                except OSError:
                    pass
            except OSError as e:
                print(f"  [prune] failed {fp}: {e}", file=sys.stderr)
        existing.pop(sid, None)
    for sid in [s for s in state if s not in alive]:
        state.pop(sid, None)

# --- 1d. rename legacy filenames to <project>_<M-D-YYYY>_<H-MM>_<AM|PM>[-N].md ---
disk = {}
for root, _dirs, files in os.walk(sessions_root):
    for fn in files:
        if not fn.endswith(".md"):
            continue
        fp = os.path.join(root, fn)
        try:
            with open(fp, "r", encoding="utf-8", errors="replace") as fh:
                head = fh.read(4096)
        except OSError:
            continue
        m = HDR_ID.search(head)
        if not m:
            continue
        sid = m.group(1)
        if not NEW_NAME.match(fn):
            try:
                ts = os.path.getmtime(fp) * 1000
            except OSError:
                ts = now_ms()
            target = base_file(root, os.path.basename(root), alloc_ts(root, os.path.basename(root), ts))
            try:
                os.rename(fp, target)
                old_rel = os.path.relpath(fp, sessions_root)
                st = state.get(sid)
                if st and st.get("active") == old_rel:
                    st["active"] = os.path.relpath(target, sessions_root)
                print(f"  [rename] {fn} -> {os.path.basename(target)}", file=sys.stderr)
                fp = target
            except OSError as e:
                print(f"  [rename] failed {fp}: {e}", file=sys.stderr)
        disk.setdefault(sid, []).append(fp)

# seed segment state for v2 sessions that were only renamed (content unchanged)
try:
    v2_top = {r[0] for r in db.execute("SELECT id FROM session_v2 WHERE parent_id IS NULL")}
except sqlite3.Error:
    v2_top = set()
for sid, paths in disk.items():
    if sid in state or sid not in v2_top:
        continue
    newest = max(paths, key=lambda p: os.path.getmtime(p))
    state[sid] = {"active": os.path.relpath(newest, sessions_root),
                  "first_seq": 0, "next_index": 1}

try:
    with open(state_path, "w", encoding="utf-8") as fh:
        json.dump({"version": 1, "sessions": state}, fh, indent=2, sort_keys=True)
        fh.write("\n")
except OSError as e:
    print(f"  [state] write failed: {e}", file=sys.stderr)

# --- fragment for the bash summary line (git/scripts parts are composed there) ---
print(f"opencode: {len(write_events)} exported")
PY
)
sess_rc=$?
if [ "$sess_rc" -ne 0 ]; then
  log "opencode export failed (rc=$sess_rc)"
  sess_frag="opencode: export failed (rc=$sess_rc)"
fi

# ------------------------------------------------
# 1e. CommandCode sessions -> $SESSIONS_REPO/session/commandcode/<project>/
#     raw .jsonl transcript copied byte-for-byte (no conversion, no segmentation);
#     sidecars (*.checkpoints.jsonl, *.prompts.jsonl) copied alongside it;
#     *.meta.json is never touched
#     stdout = ONE fragment line ("commandcode: N exported"); detail -> stderr
# ------------------------------------------------
cc_frag=$(python3 - "$SESSIONS_REPO" <<'PY'
import glob, hashlib, json, os, shutil, sys, time
from datetime import datetime

repo = sys.argv[1]
sessions_root = os.path.join(repo, "session", "commandcode")
src_root = "/home/julry/.commandcode/projects"
SIDECARS = (".checkpoints.jsonl", ".prompts.jsonl")

def now_ms():
    return int(time.time() * 1000)

def fmt_name(ms):
    return datetime.fromtimestamp(ms / 1000).strftime("%-m-%-d-%Y_%-I-%M_%p")

def project_of(directory):
    """First path component under /home/julry/repo, else None."""
    if not directory:
        return None
    p = directory.rstrip("/")
    if not p.startswith("/home/julry/repo/"):
        return None
    return (p[len("/home/julry/repo/"):].split("/")[0]) or None

def sha_of(path):
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()

def sidecar_of(main_path, suffix):
    """Sidecar path sharing the main transcript's timestamp base."""
    return main_path[:-len(".jsonl")] + suffix

def main_of(sidecar_path):
    for suf in SIDECARS:
        if sidecar_path.endswith(suf):
            return sidecar_path[:-len(suf)] + ".jsonl"
    return None

def header_of(path):
    with open(path, "rb") as fh:
        return json.loads(fh.readline())

def header_ms(hdr):
    ts = hdr.get("timestamp") if isinstance(hdr, dict) else None
    if isinstance(ts, str):
        try:
            return int(datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp() * 1000)
        except ValueError:
            pass
    return now_ms()

def alloc_ts(folder, project, start_ms):
    """Export-minute timestamp for a project, bumped forward if another file owns it."""
    ts = (int(start_ms) // 60000) * 60000
    while glob.glob(os.path.join(folder, f"{project}_{fmt_name(ts)}*.jsonl")):
        ts += 60000
    return ts

# existing destination files: session id -> path (id lives in the first-line header)
# sidecars are skipped — checkpoint files carry their own `id`, not a session id
existing = {}
orphan_sidecars = []
for root, _dirs, files in os.walk(sessions_root):
    for fn in files:
        if not fn.endswith(".jsonl"):
            continue
        fp = os.path.join(root, fn)
        if fn.endswith(SIDECARS):
            if not os.path.exists(main_of(fp)):
                orphan_sidecars.append(fp)
            continue
        try:
            hdr = header_of(fp)
        except (OSError, ValueError):
            continue
        sid = hdr.get("id") if isinstance(hdr, dict) else None
        if sid:
            existing.setdefault(sid, fp)

touched = set()          # session ids with any file copied or removed this run
alive = set()
uncertain = False        # a source we cannot read must not cost someone their backup
for fp in sorted(glob.glob(os.path.join(src_root, "*", "*.jsonl"))):
    if fp.endswith(SIDECARS):
        continue
    try:
        hdr = header_of(fp)
    except (OSError, ValueError) as e:
        print(f"  [commandcode] unreadable header, skipped {fp}: {e}", file=sys.stderr)
        uncertain = True
        continue
    sid = hdr.get("id") if isinstance(hdr, dict) else None
    if not sid:
        print(f"  [commandcode] no session id, skipped: {fp}", file=sys.stderr)
        uncertain = True
        continue
    alive.add(sid)
    dest = existing.get(sid)
    if dest:
        try:
            same = sha_of(fp) == sha_of(dest)
        except OSError as e:
            print(f"  [commandcode] unreadable, skipped {fp}: {e}", file=sys.stderr)
            uncertain = True
            continue
        if not same:
            try:
                shutil.copyfile(fp, dest)
            except OSError as e:
                print(f"  [commandcode] copy failed {fp} -> {dest}: {e}", file=sys.stderr)
                continue
            touched.add(sid)
            print(f"  [commandcode] wrote: {os.path.relpath(dest, sessions_root)}", file=sys.stderr)
    else:
        project = project_of(hdr.get("cwd")) or os.path.basename(os.path.dirname(fp))
        folder = os.path.join(sessions_root, project)
        os.makedirs(folder, exist_ok=True)
        dest = os.path.join(folder, f"{project}_{fmt_name(alloc_ts(folder, project, header_ms(hdr)))}.jsonl")
        try:
            shutil.copyfile(fp, dest)          # raw bytes, no metadata, no truncation
        except OSError as e:
            print(f"  [commandcode] copy failed {fp} -> {dest}: {e}", file=sys.stderr)
            continue
        existing[sid] = dest
        touched.add(sid)
        print(f"  [commandcode] wrote: {os.path.relpath(dest, sessions_root)}", file=sys.stderr)
    for suf in SIDECARS:
        s_src = sidecar_of(fp, suf)
        s_dst = sidecar_of(dest, suf)
        if os.path.exists(s_src):
            try:
                if os.path.exists(s_dst) and sha_of(s_src) == sha_of(s_dst):
                    continue
                shutil.copyfile(s_src, s_dst)
            except OSError as e:
                print(f"  [commandcode] sidecar failed {s_src} -> {s_dst}: {e}", file=sys.stderr)
                uncertain = True
                continue
            touched.add(sid)
            print(f"  [commandcode] wrote: {os.path.relpath(s_dst, sessions_root)}", file=sys.stderr)
        elif os.path.exists(s_dst):
            try:
                os.remove(s_dst)               # source gone -> stale copy
            except OSError as e:
                print(f"  [commandcode] sidecar remove failed {s_dst}: {e}", file=sys.stderr)
                uncertain = True
                continue
            print(f"  [commandcode] removed stale sidecar: {os.path.relpath(s_dst, sessions_root)}",
                  file=sys.stderr)

if alive and not uncertain and os.path.isdir(src_root):
    for sid, dest in list(existing.items()):
        if sid in alive:
            continue
        for path in [dest] + [sidecar_of(dest, suf) for suf in SIDECARS]:
            if not os.path.exists(path):
                continue
            try:
                os.remove(path)
                print(f"  [commandcode] pruned: {os.path.relpath(path, sessions_root)}", file=sys.stderr)
            except OSError as e:
                print(f"  [commandcode] prune failed {path}: {e}", file=sys.stderr)
        try:
            os.rmdir(os.path.dirname(dest))     # only succeeds when empty
        except OSError:
            pass
        existing.pop(sid, None)

for fp in orphan_sidecars:
    if not os.path.exists(fp) or os.path.exists(main_of(fp)):
        continue
    try:
        os.remove(fp)
        print(f"  [commandcode] removed orphan sidecar: {os.path.relpath(fp, sessions_root)}", file=sys.stderr)
    except OSError as e:
        print(f"  [commandcode] orphan sidecar remove failed {fp}: {e}", file=sys.stderr)

print(f"commandcode: {len(touched)} exported")
PY
)
cc_rc=$?
if [ "$cc_rc" -ne 0 ]; then
  log "commandcode export failed (rc=$cc_rc)"
  cc_frag="commandcode: export failed (rc=$cc_rc)"
fi

# ------------------------------------------------
# 2. scripts mirror (live -> repo): only *.sh, no binaries/symlinks
# ------------------------------------------------
mkdir -p "$SESSIONS_REPO/.local/bin"
SCRIPT_CHANGED=()
SC_DELETED=()
sc_out=$(rsync -ai --delete --include='*.sh' --exclude='*' "$HOME_DIR/.local/bin/" "$SESSIONS_REPO/.local/bin/" 2>&1)
while IFS= read -r line; do
  case "$line" in
    '>f'*|'<f'*) sc_name="${line##* }"; SCRIPT_CHANGED+=("$sc_name") ;;
    '*deleting'*) sc_del="${line##* }"; SC_DELETED+=("$sc_del") ;;
  esac
done <<< "$sc_out"
SCRIPT_N=${#SCRIPT_CHANGED[@]}
SCRIPT_SEG="scripts: $SCRIPT_N updated"

DEL_N=${#SC_DELETED[@]}
DEL_SEG=""
if [ "$DEL_N" -gt 0 ]; then
  DEL_SEG=" | removed: $DEL_N scripts"
fi

# ------------------------------------------------
# 3. commit + push (change-gated) — same lane as dots.sh
# ------------------------------------------------
cd "$SESSIONS_REPO" || { log "repo path missing: $SESSIONS_REPO"; exit 1; }
GIT_SEG="git: no changes — nothing to commit"
if ! git add -A 2>>"$LOG"; then
  GIT_SEG="git: ERROR. git add failed (details in sessions.log)"
else
  if ! git diff --cached --quiet; then
    msg="automated backup: $(date '+%-m-%-d-%Y %-l:%M %p')"
    c_out=$(git commit -m "$msg" 2>&1); c_rc=$?
    if [ "$c_rc" -ne 0 ]; then
      log "commit failed"
      GIT_SEG="git: ERROR. $(printf '%s\n' "$c_out" | grep -Em2 'fatal:|error:' | sed 's/^[[:space:]]*//' | paste -sd ' | ' -)"
      GIT_SEG="${GIT_SEG:-git: ERROR. commit failed}"
    else
      log "committed: $msg"
      push_out=$(git push origin main 2>&1); push_rc=$?
      if [ "$push_rc" -eq 0 ]; then
        log "pushed origin/main"
        GIT_SEG="git: PUSHED. msg \"$msg\""
      else
        log "push failed — will retry next run"
        GIT_SEG="git: ERROR. $(printf '%s\n' "$push_out" | grep -Em2 '^\s*!|^fatal:|^error:' | sed 's/^[[:space:]]*//' | paste -sd ' | ' -)"
        GIT_SEG="${GIT_SEG:-git: ERROR. $(printf '%s\n' "$push_out" | head -1)}"
      fi
    fi
  fi
fi

say "$sess_frag | $cc_frag | $SCRIPT_SEG$DEL_SEG | $GIT_SEG"
log "=== sessions done ==="
