"""Role-based access control for the VacuaInterval member list.

`roles.json` is the permission source for tooling (CI, scripts). The game
server enforces in-game abilities separately, in `game/net/roles.gd`.
"""
import fcntl
import json
import os
import sys
import tempfile
from pathlib import Path

P = Path(__file__).resolve().parent.parent / "roles.json"
FOUNDER_ROLE = "founder"
MANAGE_PERM = "members.manage"

USAGE = """usage:
  rbac.py can <member> <permission>
  rbac.py assign <actor> <member> <role>
"""


def path_of(path=None):
    return Path(path) if path else P


def load(path=None):
    return json.loads(path_of(path).read_text())


def _write_atomic(data, path=None):
    target = path_of(path)
    fd, tmp = tempfile.mkstemp(dir=str(target.parent), prefix=".roles.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, target)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def update(mutate, path=None):
    """Read-modify-write under a lock, so two admins cannot drop an update."""
    target = path_of(path)
    lock = target.with_name(target.name + ".lock")
    with open(lock, "w") as lf:
        fcntl.flock(lf, fcntl.LOCK_EX)
        try:
            data = load(target)
            result = mutate(data)
            _write_atomic(data, target)
            return result
        finally:
            fcntl.flock(lf, fcntl.LOCK_UN)


def can(member, perm, path=None):
    if not member or not perm:
        return False
    data = load(path)
    entry = data.get("members", {}).get(member)
    if not entry:
        return False
    role = data.get("roles", {}).get(entry.get("role", ""))
    if not role:
        return False
    perms = role.get("perms", [])
    return "*" in perms or perm in perms


def assign(actor, member, role, path=None):
    """Give `member` the role `role`. Only a members.manage holder may do it.

    Raises ValueError for bad input, PermissionError when the actor lacks rights.
    """
    for label, value in (("actor", actor), ("member", member), ("role", role)):
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"{label} must be a non-empty string")
    if not can(actor, MANAGE_PERM, path):
        raise PermissionError(f"{actor} cannot manage members")
    if role == FOUNDER_ROLE:
        raise ValueError("refusing to assign the founder role from the CLI")
    def mutate(d):
        if role not in d.get("roles", {}):
            raise ValueError(f"unknown role: {role}")
        d.setdefault("members", {})[member] = {"role": role}
        return True

    return update(mutate, path)


def main(argv):
    if len(argv) < 2:
        sys.stderr.write(USAGE)
        return 2
    cmd, args = argv[1], argv[2:]
    try:
        if cmd == "can":
            if len(args) != 2:
                sys.stderr.write(USAGE)
                return 2
            print(can(args[0], args[1]))
            return 0
        if cmd == "assign":
            if len(args) != 3:
                sys.stderr.write(USAGE)
                return 2
            assign(*args)
            print(f"ok: {args[1]} -> {args[2]}")
            return 0
    except (ValueError, PermissionError, FileNotFoundError, json.JSONDecodeError) as exc:
        sys.stderr.write(f"rbac: {exc}\n")
        return 1
    sys.stderr.write(USAGE)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
