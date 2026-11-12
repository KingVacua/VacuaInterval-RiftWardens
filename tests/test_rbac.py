import sys; sys.path.insert(0, "scripts")
import rbac

def test_founder_all(): assert rbac.can("KingVacua", "anything")

def test_unknown_denied(): assert not rbac.can("nobody", "repo.read")
