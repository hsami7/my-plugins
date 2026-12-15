"""Only a current, user-facing T3 runtime request should surface on the island."""
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone

helper = Path(__file__).resolve().parents[1] / "bin" / "island-t3"
with tempfile.TemporaryDirectory() as home:
    data = Path(home) / "userdata"
    data.mkdir()
    db = sqlite3.connect(data / "statev2.sqlite")
    db.executescript("""
        CREATE TABLE orchestration_v2_projection_runs(thread_id, provider, status, requested_at, completed_at, ordinal);
        CREATE TABLE orchestration_v2_projection_threads(thread_id, title, project_id, archived_at, deleted_at);
        CREATE TABLE projection_projects(project_id, title);
        CREATE TABLE orchestration_v2_projection_subagents(child_thread_id, thread_id);
        CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, runtime_request_id, kind, created_at, status, resolved_at);
    """)
    now = datetime.now(timezone.utc)

    def ago(seconds):
        return (now - timedelta(seconds=seconds)).isoformat()

    def run():
        db.commit()
        result = subprocess.check_output([helper], env={**os.environ, "T3CODE_HOME": home})
        return json.loads(result)["runs"][0]

    db.execute("INSERT INTO orchestration_v2_projection_runs VALUES ('11111111', 'codex', 'running', ?, NULL, 1)", (ago(60),))
    db.executemany("INSERT INTO orchestration_v2_projection_runtime_requests VALUES ('11111111', ?, 'approval', ?, ?, ?)", [
        ("old", ago(120), "pending", None), ("done", ago(20), "resolved", ago(18)),
        ("expired", ago(15), "expired", None), ("review", ago(-2), "pending", None),
    ])
    assert not run()["waiting"]
    db.execute("UPDATE orchestration_v2_projection_runtime_requests SET created_at=? WHERE runtime_request_id='review'", (ago(5),))
    req = run()
    assert req["waiting"] and req["requestLevel"] == "permission" and len(req["requestId"]) == 64
    db.execute("UPDATE orchestration_v2_projection_runtime_requests SET resolved_at=? WHERE runtime_request_id='review'", (ago(1),))
    assert not run()["waiting"]
    db.execute("INSERT INTO orchestration_v2_projection_runtime_requests VALUES ('11111111','question','user_input',?,'pending',NULL)", (ago(4),))
    assert run()["requestLevel"] == "input"
    db.execute("CREATE TABLE orchestration_v2_projection_turn_items(thread_id,type,payload_json)")
    rid = "q" * 240
    db.execute("UPDATE orchestration_v2_projection_runtime_requests SET runtime_request_id=? WHERE runtime_request_id='question'", (rid,))
    question = {"requestId":rid, "responseMode":"message", "questions":[
        {"question":"Which one?", "options":[{"label":"First"},{"label":"Second"}]}]}
    db.execute("INSERT INTO orchestration_v2_projection_turn_items VALUES ('11111111','user_input_request',?)", (json.dumps(question),))
    req = run()
    assert req["questions"][0]["question"] == "Which one?"
    cli = Path(home) / "t3"
    cli.write_text("""#!/bin/bash
[[ $1 == thread && $2 == send && $3 == --base-dir && $4 == "$T3CODE_HOME" && $5 == 11111111 && $6 == - ]] || exit 2
cat > "$T3CODE_HOME/reply"
""")
    cli.chmod(0o700)
    def answer(picks):
        db.commit()
        return subprocess.run([helper, "answer"], text=True, input=json.dumps({"id":req["requestId"], "picks":picks}),
                              env={**os.environ, "T3CODE_HOME":home, "PATH":home+":"+os.environ["PATH"]}).returncode
    assert answer([[1]]) == 0 and (Path(home)/"reply").read_text() == "Second"
    assert answer(["my own response"]) == 0 and (Path(home)/"reply").read_text() == "my own response"
    assert answer([]) and answer([[2]])
    db.execute("UPDATE orchestration_v2_projection_runtime_requests SET resolved_at=? WHERE runtime_request_id=?", (ago(1),rid))
    assert answer(["stale"]) and (Path(home)/"reply").read_text() == "my own response"
    db.close()
print("ok - T3 runtime requests")
