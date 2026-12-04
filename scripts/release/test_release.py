import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parent
BASE = "1" * 40
REVISION = "2" * 40
IMAGE = f"simon-ledger-ci-admin:{REVISION}"

def run(*args, **kwargs):
    return subprocess.run(args, capture_output=True, text=True, **kwargs)

class ChangeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.git("init", "-q")
        self.git("config", "user.email", "ci@example.invalid")
        self.git("config", "user.name", "CI")
        self.base = self.commit("AGENTS.md")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True).strip()

    def commit(self, *paths):
        for path in paths:
            file = self.root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text("fixture\n")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def changes(self, base, head):
        result = run("python3", str(SCRIPTS / "changes.py"), base, head, cwd=self.root)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_range_includes_changes_from_skipped_pushes(self):
        self.commit("simon-ledger-admin/src/new.ts")
        head = self.commit("simon_ledger_flutter/lib/new.dart", "README.md")
        self.assertEqual(self.changes(self.base, head), {"services":["admin","web"],"migration":False})

    def test_migration_remains_pending_until_baseline_advances(self):
        self.commit("simon-ledger-api/sql/999_change.sql")
        head = self.commit("simon_ledger_flutter/lib/new.dart")
        self.assertEqual(self.changes(self.base, head), {"services":["api","web"],"migration":True})

    def test_stale_dispatch_selects_nothing(self):
        head = self.commit("simon-ledger-api/src/Api.java")
        self.assertEqual(self.changes(head, self.base), {"services":[],"migration":False})

    def test_deleting_migration_still_selects_the_gate(self):
        base = self.commit("simon-ledger-api/sql/999_change.sql")
        self.git("rm", "-q", "simon-ledger-api/sql/999_change.sql")
        self.git("commit", "-qm", "remove")
        self.assertEqual(self.changes(base, self.git("rev-parse", "HEAD")), {"services":["api"],"migration":True})

class RolloutTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.state = self.root / "state"
        self.state.write_text(json.dumps({"simon_ledger-admin": ["old", True]}))
        self.release = self.root / "ci"
        self.release.mkdir()
        (self.release / "revision").write_text(BASE + "\n")
        self.env = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}", STATE=str(self.state),
                        LEDGER_RELEASE_DIR=str(self.release), LEDGER_HEALTH_ATTEMPTS="1")
        for name, body in {
            "docker": """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
path = Path(os.environ['STATE'])
state = json.loads(path.read_text())
args = sys.argv[1:]
if args[:2] == ['container','inspect']:
    name = args[-1]
    if name not in state: sys.exit(1)
    if '{{.State.Running}}' in args: print(str(state[name][1]).lower())
    if '{{.Config.Image}}' in args or '{{.Image}}' in args: print(state[name][0])
elif args[0] == 'load':
    assert Path(args[-1]).read_bytes() == b'release image'
elif args[:2] == ['image','inspect']:
    if '{{.Id}}' in args: print(args[-1])
    if '{{index .Config.Labels "org.opencontainers.image.revision"}}' in args:
        print(args[-1].rsplit(':',1)[1])
elif args[:3] == ['update','--restart','unless-stopped']: Path(str(path) + '.restart').write_text(args[-1])
elif args[0] in ('stop','start'): state[args[-1]][1] = args[0] == 'start'
elif args[0] == 'rename':
    assert args[2] not in state
    state[args[2]] = state.pop(args[1])
elif args[0] == 'run': state[args[args.index('--name')+1]] = [args[-1],True]
elif args[0] == 'rm': del state[args[-1]]
else: raise AssertionError(args)
path.write_text(json.dumps(state))
""",
            "curl": """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
name, running = json.loads(Path(os.environ['STATE']).read_text())['simon_ledger-admin']
if not running or name == os.environ.get('BROKEN_IMAGE'): sys.exit(1)
print('<html>healthy</html>')
""",
        }.items():
            executable = self.root / name
            executable.write_text(body)
            executable.chmod(0o755)

    def invoke(self, command, payload="", **env):
        return run("bash", str(SCRIPTS / "production.sh"), input=payload,
                   env=dict(self.env, SSH_ORIGINAL_COMMAND=command, **env))

    def claim(self, number):
        result = self.invoke(f"claim {number} {BASE}")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_partial_rollout_is_reported_until_the_full_release_completes(self):
        self.assertEqual(self.deploy().returncode, 0)
        status = self.invoke("status")
        self.assertEqual(json.loads(status.stdout), {"base": BASE, "dirty": ["admin"]})
        self.assertEqual(self.invoke(f"commit {REVISION} 1").returncode, 0)
        status = self.invoke("status")
        self.assertEqual(json.loads(status.stdout), {"base": REVISION, "dirty": []})

    def test_older_job_cannot_change_production_after_a_newer_job_claims_it(self):
        self.claim(2)
        result = self.invoke(f"claim 1 {BASE}")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        result = self.invoke(f"commit {REVISION} 1")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual((self.release / "revision").read_text().strip(), BASE)

    def deploy(self, digest=None, **env):
        self.claim(1)
        digest = digest or hashlib.sha256(b"release image").hexdigest()
        return self.invoke(f"deploy admin {REVISION} {digest} 1", "release image", **env)

    def containers(self):
        return json.loads(self.state.read_text())

    def test_bad_payload_preserves_running_container(self):
        result = self.deploy("0" * 64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("checksum mismatch", result.stderr)
        self.assertEqual(self.containers(), {"simon_ledger-admin":["old", True]})

    def test_failed_health_restores_the_healthy_container_and_revision(self):
        result = self.deploy(BROKEN_IMAGE=IMAGE)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.containers(), {"simon_ledger-admin":["old", True]})
        self.assertEqual((self.release / "revision").read_text().strip(), BASE)

    def test_failed_rollback_restores_the_current_container(self):
        self.assertEqual(self.deploy().returncode, 0)
        result = self.invoke("rollback admin 1", BROKEN_IMAGE="old")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.containers(), {"simon_ledger-admin":[IMAGE, True],
                                             "simon_ledger-admin-ci-previous":["old", False]})

    def test_rollout_keeps_previous_and_manual_rollback_can_swap(self):
        result = self.deploy()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.containers(), {"simon_ledger-admin":[IMAGE, True],
                                             "simon_ledger-admin-ci-previous":["old", False]})
        self.assertEqual(Path(str(self.state) + ".restart").read_text(), "simon_ledger-admin")
        result = self.invoke("rollback admin 1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.containers(), {"simon_ledger-admin":["old", True],
                                             "simon_ledger-admin-ci-previous":[IMAGE, False]})

    def test_force_command_rejects_unlisted_operation(self):
        result = self.invoke(f"commit {REVISION}; id")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.release / "revision").read_text().strip(), BASE)

if __name__ == "__main__":
    unittest.main()
