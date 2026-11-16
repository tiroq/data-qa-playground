"""Root command contract tests; no Docker or subprocess services needed."""
import os
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]


@pytest.mark.parametrize("script", ["lab.sh", "test.sh", "interview.sh", "seed-clean.sh"])
def test_shell_syntax_and_help(script):
    path = ROOT / script
    subprocess.run(["bash", "-n", str(path)], check=True)
    assert os.access(path, os.X_OK)
    result = subprocess.run(["bash", str(path), "--help"], cwd=ROOT.parent,
                            text=True, capture_output=True, check=True)
    assert "Usage:" in result.stdout


@pytest.mark.parametrize("args", [
    ["lab.sh", "core", "load", "10"],
    ["lab.sh", "unified", "check"],
    ["interview.sh", "scenario", "unknown"],
    ["test.sh", "unknown"],
])
def test_invalid_commands_fail_without_docker(args):
    result = subprocess.run(["bash", str(ROOT / args[0]), *args[1:]],
                            cwd=ROOT.parent, text=True, capture_output=True)
    assert result.returncode == 2


def test_backup_scenario_checks_same_run_and_expected_rule(tmp_path):
    # Stand-in Docker only validates the wrapper's dispatch, not live DQ.
    docker = tmp_path / "docker"
    docker.write_text("""#!/bin/bash
printf '%s\\n' "$*" >> "$CALL_LOG"
case "$*" in
  *producer.py*) printf 'RUN_ID=demo-123\\n';;
esac
""")
    docker.chmod(0o755)
    log = tmp_path / "calls"
    env = {**os.environ, "PATH": str(tmp_path) + os.pathsep + os.environ["PATH"],
           "CALL_LOG": str(log)}
    subprocess.run(["bash", str(ROOT / "interview.sh"), "scenario", "corrupt"],
                   env=env, cwd=ROOT.parent, check=True, capture_output=True)
    calls = log.read_text()
    assert "producer.py --scenario corrupt" in calls
    assert "check.py --run-id demo-123 --expect FAIL" in calls
    assert "--require-rule payload_mismatch" in calls


@pytest.mark.parametrize("code,message,expected", [
    (3, "Session 13 DQ gate blocked", 0),
    (2, "connection error", 1),
    (3, "unrelated SQL error", 1),
    (0, "unexpected pass", 1),
])
def test_negative_gate_only_accepts_expected_failure(tmp_path, code, message, expected):
    docker = tmp_path / "docker"
    docker.write_text(f"#!/bin/bash\necho '{message}'\nexit {code}\n")
    docker.chmod(0o755)
    env = {**os.environ, "PATH": str(tmp_path) + os.pathsep + os.environ["PATH"]}
    result = subprocess.run(["bash", str(ROOT / "test.sh"), "dq-negative"],
                            env=env, capture_output=True)
    assert result.returncode == expected


@pytest.mark.parametrize("args", [["0"], ["bad"], ["1", "-1"], ["1", "01"], ["1", "2", "3"]])
def test_seed_worker_rejects_invalid_args(args):
    result = subprocess.run(["bash", str(ROOT / "seed-clean.sh"), *args],
                            capture_output=True, timeout=5)
    assert result.returncode == 2


@pytest.mark.parametrize("fail,expected_calls,expected_code", [(False, 3, 0), (True, 1, 7)])
def test_seed_worker_batches_and_failure(tmp_path, fail, expected_calls, expected_code):
    docker = tmp_path / "docker"
    docker.write_text("#!/bin/bash\nprintf '%s\\n' \"$*\" >> \"$CALL_LOG\"\n"
                      + ("exit 7\n" if fail else "echo RUN_ID=demo\n"))
    docker.chmod(0o755)
    sleeper = tmp_path / "sleep"
    sleeper.write_text("#!/bin/bash\nexit 0\n")
    sleeper.chmod(0o755)
    log = tmp_path / "calls"
    env = {**os.environ, "PATH": str(tmp_path) + os.pathsep + os.environ["PATH"],
           "CALL_LOG": str(log)}
    result = subprocess.run(["bash", str(ROOT / "seed-clean.sh"), "1", "3"],
                            env=env, cwd=ROOT.parent, capture_output=True, timeout=10)
    assert result.returncode == expected_code
    calls = log.read_text().splitlines()
    assert len(calls) == expected_calls
    assert all("producer.py --scenario clean" in call for call in calls)
