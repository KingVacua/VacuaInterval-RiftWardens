"""Role-based access control for the VacuaInterval member list.

`roles.json` is the permission source for tooling (CI, scripts). The game
server enforces in-game abilities separately, in `game/net/roles.gd`.
"""
import fcntl
import hashlib
import json
import os
import stat
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
P = ROOT / "roles.json"
FOUNDER_ROLE = "founder"
MANAGE_PERM = "members.manage"
MAX_ROLES_BYTES = 64 * 1024


class ToolError(ValueError):
    """A plain, safe error that can be shown to the user."""


class UsageError(Exception):
    """A command-line usage error."""


def path_of(path=None):
    raw = P if path is None else path
    try:
        target = Path(raw)
    except TypeError:
        raise ToolError("roles path is not allowed") from None
    if ".." in target.parts:
        raise ToolError("roles path is not allowed")
    try:
        absolute = Path(os.path.abspath(target))
        resolved = target.resolve(strict=False)
    except (OSError, RuntimeError):
        raise ToolError("roles path is not allowed") from None
    if resolved != absolute:
        raise ToolError("roles path is not allowed")
    return absolute


def _read_bytes(target):
    flags = os.O_RDONLY
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    try:
        fd = os.open(target, flags)
    except FileNotFoundError:
        raise ToolError("roles file is missing") from None
    except OSError:
        raise ToolError("roles file cannot be read") from None
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode):
            raise ToolError("roles file is not a regular file")
        if info.st_size > MAX_ROLES_BYTES:
            raise ToolError("roles file is too large")
        chunks = []
        total = 0
        while True:
            chunk = os.read(fd, 8192)
            if not chunk:
                break
            total += len(chunk)
            if total > MAX_ROLES_BYTES:
                raise ToolError("roles file is too large")
            chunks.append(chunk)
        return b"".join(chunks)
    except OSError:
        raise ToolError("roles file cannot be read") from None
    finally:
        os.close(fd)


def _validate(data):
    if not isinstance(data, dict):
        raise ToolError("roles file must be an object")
    roles = data.get("roles")
    members = data.get("members")
    if not isinstance(roles, dict):
        raise ToolError("roles file must have a roles object")
    if not isinstance(members, dict):
        raise ToolError("roles file must have a members object")
    for name, role in roles.items():
        if not isinstance(name, str) or not name:
            raise ToolError("roles file has a bad role name")
        if not isinstance(role, dict):
            raise ToolError("roles file has a bad role row")
        if "title" in role and not isinstance(role["title"], str):
            raise ToolError("roles file has a bad role title")
        perms = role.get("perms")
        if not isinstance(perms, list):
            raise ToolError("roles file has a bad role perms list")
        for perm in perms:
            if not isinstance(perm, str) or not perm:
                raise ToolError("roles file has a bad permission")
    for name, entry in members.items():
        if not isinstance(name, str) or not name:
            raise ToolError("roles file has a bad member name")
        if not isinstance(entry, dict):
            raise ToolError("roles file has a bad member row")
        role_name = entry.get("role")
        if not isinstance(role_name, str) or role_name not in roles:
            raise ToolError("roles file has a member with an unknown role")


def load(path=None):
    target = path_of(path)
    raw = _read_bytes(target)
    if not raw:
        raise ToolError("roles file is empty")
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError, RecursionError):
        raise ToolError("roles file is not valid JSON") from None
    _validate(data)
    return data


def _lock_path(target):
    uid = os.getuid() if hasattr(os, "getuid") else 0
    root = Path(tempfile.gettempdir()) / f"rbac-{uid}"
    try:
        if root.is_symlink():
            raise ToolError("lock cannot be opened")
        root.mkdir(mode=0o700, exist_ok=True)
        if root.is_symlink() or not root.is_dir():
            raise ToolError("lock cannot be opened")
    except OSError:
        raise ToolError("lock cannot be opened") from None
    digest = hashlib.sha256(str(target).encode("utf-8")).hexdigest()[:32]
    return root / f"{digest}.lock"


def _open_lock(target):
    lock = _lock_path(target)
    flags = os.O_CREAT | os.O_RDWR
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    try:
        fd = os.open(lock, flags, 0o600)
    except OSError:
        raise ToolError("lock cannot be opened") from None
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
    except OSError:
        os.close(fd)
        raise ToolError("lock cannot be opened") from None
    return fd


def _write_atomic(data, path=None):
    target = path_of(path)
    try:
        mode = stat.S_IMODE(target.stat().st_mode) if target.exists() else 0o600
    except OSError:
        raise ToolError("roles file cannot be written") from None
    try:
        fd, tmp = tempfile.mkstemp(dir=str(target.parent), prefix=".roles.", suffix=".tmp")
    except OSError:
        raise ToolError("roles file cannot be written") from None
    tmp_path = Path(tmp)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, target)
    except (OSError, TypeError, ValueError):
        raise ToolError("roles file cannot be written") from None
    finally:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass


def update(mutate, path=None):
    """Read-modify-write under a lock, so two admins cannot drop an update."""
    target = path_of(path)
    lock_fd = _open_lock(target)
    try:
        data = load(target)
        result = mutate(data)
        _write_atomic(data, target)
        return result
    finally:
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
        finally:
            os.close(lock_fd)


def can(member, perm, path=None):
    if (
        not isinstance(member, str)
        or not isinstance(perm, str)
        or not member
        or not perm
    ):
        return False
    data = load(path)
    entry = data["members"].get(member)
    if not entry:
        return False
    role = data["roles"].get(entry.get("role", ""))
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
        if any(ord(char) < 32 or ord(char) == 127 for char in value):
            raise ValueError(f"{label} must be plain text")
    if not can(actor, MANAGE_PERM, path):
        raise PermissionError("cannot manage members")
    if role == FOUNDER_ROLE:
        raise ValueError("refusing to assign the founder role from the CLI")

    def mutate(data):
        if role not in data.get("roles", {}):
            raise ValueError("unknown role")
        data.setdefault("members", {})[member] = {"role": role}
        return True

    return update(mutate, path)


def _fail(message):
    line = " ".join(str(message).splitlines()).strip() or "operation failed"
    sys.stderr.write(f"Error: {line}\n")


def main(argv=None):
    if argv is None:
        argv = sys.argv
    try:
        if len(argv) < 2:
            raise UsageError("missing command")
        cmd, args = argv[1], argv[2:]
        if cmd.startswith("-"):
            raise UsageError("unknown option or argument")
        if any(arg.startswith("-") for arg in args):
            raise UsageError("unknown option or argument")
        if cmd == "can":
            if len(args) != 2:
                raise UsageError("can needs 2 arguments")
            print(can(args[0], args[1]))
            return 0
        if cmd == "assign":
            if len(args) != 3:
                raise UsageError("assign needs 3 arguments")
            assign(*args)
            print(f"ok: {args[1]} -> {args[2]}")
            return 0
        raise UsageError("unknown command")
    except UsageError as exc:
        _fail(str(exc))
        return 2
    except PermissionError as exc:
        _fail(str(exc) or "permission denied")
        return 1
    except ValueError as exc:
        _fail(str(exc) or "invalid input")
        return 1
    except (OSError, UnicodeError, TypeError, KeyError, json.JSONDecodeError):
        _fail("file operation failed")
        return 1
    except Exception:  # noqa: BLE001 - never show a traceback to the caller
        _fail("unexpected failure")
        return 1


if __name__ == "__main__":
    sys.exit(main())
