import json, sys
from pathlib import Path
P = Path(__file__).resolve().parent.parent / "roles.json"

def load(): return json.loads(P.read_text())

def can(member, perm):
    d = load(); m = d["members"].get(member)
    if not m: return False
    perms = d["roles"][m["role"]]["perms"]
    return "*" in perms or perm in perms

def assign(actor, member, role):
    d = load()
    if not can(actor, "members.manage"):
        raise PermissionError("Only founders can assign roles")
    if role not in d["roles"]: raise ValueError("unknown role")
    d["members"][member] = {"role": role}
    P.write_text(json.dumps(d, indent=2))

if __name__ == "__main__":
    c = sys.argv[1]
    if c == "assign": assign(*sys.argv[2:5]); print("ok")
    elif c == "can": print(can(sys.argv[2], sys.argv[3]))
