import json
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


def test_cli_bad_args(capsys):
    assert rbac.main(["rbac.py"]) == 2
    assert "usage:" in capsys.readouterr().err
    assert rbac.main(["rbac.py", "assign", "KingVacua"]) == 2


def test_cli_assign_ok(roles_file, capsys):
    assert rbac.main(["rbac.py", "assign", "KingVacua", "Cy", "guest"]) == 0
    assert "ok: Cy -> guest" in capsys.readouterr().out


def test_cli_reports_error(roles_file, capsys):
    assert rbac.main(["rbac.py", "assign", "Ada", "Bo", "guest"]) == 1
    assert "cannot manage members" in capsys.readouterr().err


def test_atomic_write_keeps_valid_json(roles_file):
    rbac.assign("KingVacua", "Dee", "guest")
    rbac.assign("KingVacua", "Eve", "guest")
    data = json.loads(roles_file.read_text())
    assert {"Dee", "Eve"} <= set(data["members"])
