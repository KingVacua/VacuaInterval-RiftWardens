import json
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import rbac

ROLES = {
    "roles": {
        "founder": {"title": "Vacua (Owner)", "perms": ["*"]},
        "architect": {"title": "Systems Architect", "perms": ["members.view", "repo.merge"]},
        "guest": {"title": "Observer", "perms": ["repo.read"]},
    },
    "members": {"KingVacua": {"role": "founder"}, "Ada": {"role": "architect"}},
}


@pytest.fixture
def roles_file(tmp_path, monkeypatch):
    path = tmp_path / "roles.json"
    path.write_text(json.dumps(ROLES))
    monkeypatch.setattr(rbac, "P", path)
    return path


def test_founder_all(roles_file):
    assert rbac.can("KingVacua", "anything")


def test_unknown_denied(roles_file):
    assert not rbac.can("nobody", "repo.read")


def test_perm_from_role(roles_file):
    assert rbac.can("Ada", "repo.merge")
    assert not rbac.can("Ada", "ci.edit")


def test_assign_writes_role(roles_file):
    rbac.assign("KingVacua", "Bo", "guest")
    assert json.loads(roles_file.read_text())["members"]["Bo"] == {"role": "guest"}
    assert rbac.can("Bo", "repo.read")


def test_assign_denied_for_non_manager(roles_file):
    with pytest.raises(PermissionError):
        rbac.assign("Ada", "Bo", "guest")
    assert "Bo" not in json.loads(roles_file.read_text())["members"]


def test_assign_unknown_role(roles_file):
    with pytest.raises(ValueError):
        rbac.assign("KingVacua", "Bo", "wizard")


def test_assign_founder_refused(roles_file):
    with pytest.raises(ValueError):
        rbac.assign("KingVacua", "Bo", "founder")


def test_assign_blank_member(roles_file):
    with pytest.raises(ValueError):
        rbac.assign("KingVacua", "   ", "guest")


def _assert_one_error(capsys, rc, forbidden=()):
    out, err = capsys.readouterr()
    assert rc != 0
    assert out == ""
    lines = err.splitlines()
    assert len(lines) == 1, err
    assert lines[0].startswith("Error: "), err
    assert "Traceback" not in err
    assert "usage:" not in err.lower()
    for text in forbidden:
        assert text not in out and text not in err
    return err


def test_cli_bad_args(capsys):
    for args in (
        ["rbac.py"],
        ["rbac.py", "assign", "KingVacua"],
        ["rbac.py", "can", "KingVacua"],
        ["rbac.py", "assign", "KingVacua", "Bo", "guest", "extra"],
        ["rbac.py", "--unknown"],
        ["rbac.py", "can", "--unknown", "repo.read"],
    ):
        rc = rbac.main(args)
        _assert_one_error(capsys, rc, forbidden=("--unknown", "usage", "Traceback"))


def test_cli_assign_ok(roles_file, capsys):
    assert rbac.main(["rbac.py", "assign", "KingVacua", "Cy", "guest"]) == 0
    assert "ok: Cy -> guest" in capsys.readouterr().out


def test_cli_reports_error(roles_file, capsys):
    rc = rbac.main(["rbac.py", "assign", "Ada", "Bo", "guest"])
    err = _assert_one_error(capsys, rc)
    assert "cannot manage members" in err


def test_atomic_write_keeps_valid_json(roles_file):
    rbac.assign("KingVacua", "Dee", "guest")
    rbac.assign("KingVacua", "Eve", "guest")
    data = json.loads(roles_file.read_text())
    assert {"Dee", "Eve"} <= set(data["members"])


def _snapshot_folder(root):
    return {
        str(path.relative_to(root)): path.read_bytes()
        for path in sorted(root.rglob("*"))
        if path.is_file()
    }


@pytest.mark.parametrize(
    "payload",
    [
        b"",
        b"{bad",
        b"[]",
        b'"text"',
        b"null",
        b"{}",
        b'{"roles": [], "members": {}}',
        b'{"roles": {"founder": {"perms": "not-a-list"}}, "members": {}}',
        b'{"roles": {"founder": {}}, "members": {}}',
        b'{"roles": {"founder": {"perms": [5]}}, "members": {}}',
        b'{"roles": {"founder": {"perms": ["*"]}}, "members": []}',
        b'{"roles": {"founder": {"perms": ["*"]}}, "members": {"Ada": "architect"}}',
        b'{"roles": {"founder": {"perms": ["*"]}}, "members": {"Ada": {"role": 5}}}',
        b'{"roles": {"founder": {"perms": ["*"]}}, "members": {"Ada": {"role": "wizard"}}}',
        b"\xff\xfe\x00",
    ],
)
def test_cli_bad_roles_file_is_one_plain_error_and_unchanged(
    payload, tmp_path, monkeypatch, capsys
):
    folder = tmp_path / "secret-token-folder"
    folder.mkdir()
    path = folder / "roles.json"
    path.write_bytes(payload)
    monkeypatch.setattr(rbac, "P", path)
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    _assert_one_error(
        capsys,
        rc,
        forbidden=(str(path), str(folder), "secret-token-folder", "secret-token"),
    )
    assert path.read_bytes() == payload


def test_cli_missing_and_huge_roles_files_are_one_plain_error(
    tmp_path, monkeypatch, capsys
):
    folder = tmp_path / "missing-secret-folder"
    folder.mkdir()
    missing = folder / "roles.json"
    monkeypatch.setattr(rbac, "P", missing)
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    _assert_one_error(capsys, rc, forbidden=(str(missing), str(folder), "secret"))
    assert not missing.exists()

    huge = folder / "roles.json"
    huge.write_bytes(b'{"roles": {}, "members": {}}' + b" " * 200_000)
    before = huge.read_bytes()
    monkeypatch.setattr(rbac, "P", huge)
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    err = _assert_one_error(capsys, rc, forbidden=(str(huge), str(folder), "secret"))
    assert "too large" in err
    assert huge.read_bytes() == before


def test_rbac_refuses_symlink_and_escaping_paths(tmp_path, monkeypatch, capsys):
    secret_dir = tmp_path / "secret-dir"
    secret_dir.mkdir()
    secret = secret_dir / "roles.json"
    secret.write_text(json.dumps(ROLES))
    before = secret.read_bytes()

    link = tmp_path / "linked.json"
    link.symlink_to(secret)
    monkeypatch.setattr(rbac, "P", link)
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    _assert_one_error(
        capsys, rc, forbidden=(str(link), str(secret), str(secret_dir), "secret-dir")
    )
    assert secret.read_bytes() == before

    real_dir = tmp_path / "real-dir"
    real_dir.mkdir()
    (real_dir / "roles.json").write_text(json.dumps(ROLES))
    linked_dir = tmp_path / "linked-dir"
    linked_dir.symlink_to(real_dir, target_is_directory=True)
    monkeypatch.setattr(rbac, "P", linked_dir / "roles.json")
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    _assert_one_error(
        capsys, rc, forbidden=(str(linked_dir), str(real_dir), "linked-dir", "real-dir")
    )

    inside = tmp_path / "inside"
    (inside / "sub").mkdir(parents=True)
    good = inside / "roles.json"
    good.write_text(json.dumps(ROLES))
    escaping = inside / "sub" / ".." / "roles.json"
    monkeypatch.setattr(rbac, "P", escaping)
    rc = rbac.main(["rbac.py", "can", "KingVacua", "repo.read"])
    _assert_one_error(capsys, rc, forbidden=(str(escaping), ".."))


def test_rbac_read_only_and_failed_commands_write_nothing_and_assign_only_changes_roles(
    tmp_path, monkeypatch, capsys
):
    folder = tmp_path / "repo-folder"
    folder.mkdir()
    path = folder / "roles.json"
    path.write_text(json.dumps(ROLES, indent=2) + "\n")
    monkeypatch.setattr(rbac, "P", path)
    before = _snapshot_folder(folder)
    assert rbac.main(["rbac.py", "can", "Ada", "repo.merge"]) == 0
    assert capsys.readouterr().out == "True\n"
    assert rbac.main(["rbac.py", "can", "nobody", "repo.read"]) == 0
    assert capsys.readouterr().out == "False\n"
    assert rbac.main(["rbac.py", "assign", "Ada", "Bo", "guest"]) == 1
    _assert_one_error(capsys, 1)
    assert _snapshot_folder(folder) == before

    assert rbac.main(["rbac.py", "assign", "KingVacua", "Bo", "guest"]) == 0
    assert capsys.readouterr().out == "ok: Bo -> guest\n"
    after = _snapshot_folder(folder)
    assert set(after) == {"roles.json"}
    assert set(after) == set(before)
    data = json.loads(path.read_text())
    assert list(data) == ["roles", "members"]
    assert list(data["roles"]) == list(ROLES["roles"])
    assert list(data["members"]) == list(ROLES["members"]) + ["Bo"]
    first = path.read_bytes()
    assert rbac.main(["rbac.py", "assign", "KingVacua", "Bo", "guest"]) == 0
    capsys.readouterr()
    assert path.read_bytes() == first


def test_rbac_failed_write_reports_one_error_and_leaves_target_and_folder_clean(
    roles_file, monkeypatch, capsys
):
    before = roles_file.read_bytes()

    def fail_replace(src, dst):
        raise OSError("write failed /secret/path TOKEN=abc")

    monkeypatch.setattr(rbac.os, "replace", fail_replace)
    rc = rbac.main(["rbac.py", "assign", "KingVacua", "Bo", "guest"])
    err = _assert_one_error(
        capsys,
        rc,
        forbidden=("write failed", "/secret/path", "TOKEN=abc", str(roles_file)),
    )
    assert "cannot be written" in err
    assert roles_file.read_bytes() == before
    assert {path.name for path in roles_file.parent.iterdir()} == {"roles.json"}


def test_rbac_errors_do_not_echo_inputs_or_paths(roles_file, capsys):
    before = roles_file.read_bytes()
    secret = "SECRET_TOKEN_123 /private/secret/path"
    rc = rbac.main(["rbac.py", "assign", "KingVacua", "Bo", secret])
    _assert_one_error(capsys, rc, forbidden=(secret, "SECRET_TOKEN_123", str(roles_file)))
    assert roles_file.read_bytes() == before
    rc = rbac.main(["rbac.py", "assign", secret, "Bo", "guest"])
    _assert_one_error(capsys, rc, forbidden=(secret, "SECRET_TOKEN_123", str(roles_file)))
    assert roles_file.read_bytes() == before


def test_rbac_script_starts_cleanly_on_bad_args_and_missing_file(tmp_path):
    script = Path(__file__).resolve().parent.parent / "scripts" / "rbac.py"
    result = subprocess.run(
        [sys.executable, str(script)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode != 0
    assert len(result.stderr.splitlines()) == 1
    assert result.stderr.startswith("Error: ")
    assert "Traceback" not in result.stderr and "usage:" not in result.stderr.lower()

    root = tmp_path / "secret-root-name"
    (root / "scripts").mkdir(parents=True)
    copied = root / "scripts" / "rbac.py"
    shutil.copy2(script, copied)
    result = subprocess.run(
        [sys.executable, str(copied), "can", "KingVacua", "repo.read"],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode != 0
    assert len(result.stderr.splitlines()) == 1
    assert result.stderr.startswith("Error: ")
    for text in (str(root), "secret-root-name", "Traceback", "usage:"):
        assert text not in result.stderr
    assert not (root / "roles.json").exists()
