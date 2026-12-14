"""Fails when a test file holds a test that pytest will never run.

pytest finds a plain class only when its name starts with ``Test``, and a
function only when its name starts with ``test_``. A class named ``TheRule``
keeps its tests forever unrun, and the suite still shows green. This test walks
every ``test_*.py`` under ``tests/`` and names each test that pytest would skip.

A class that subclasses ``unittest.TestCase`` is always collected, so its name
does not matter. A module-level function that pytest would collect is a test;
the other module-level functions are helpers, and they may have any name.
"""
import ast
from pathlib import Path

TESTS = Path(__file__).resolve().parent
FUNCTIONS = (ast.FunctionDef, ast.AsyncFunctionDef)


def hidden_tests(folder=TESTS):
    """The test-like names in the folder that pytest would not collect."""
    hidden = []
    for path in sorted(folder.glob("test_*.py")):
        tree = ast.parse(path.read_text(encoding="utf-8"))
        for node in tree.body:
            if isinstance(node, ast.ClassDef):
                hidden.extend(_class_problems(path, node))
            elif isinstance(node, FUNCTIONS) and _looks_like_a_test(node.name):
                hidden.append(f"{path.name}: function {node.name}() does not start with test_")
    return hidden


def _class_problems(path, node):
    problems = []
    unittest_case = _is_unittest_case(node)
    if not unittest_case and not node.name.startswith("Test"):
        problems.append(f"{path.name}: class {node.name} does not start with Test")
    if any(_is_method(item, "__init__") for item in node.body):
        problems.append(f"{path.name}: class {node.name} has __init__, so pytest skips it")
    for item in node.body:
        if isinstance(item, FUNCTIONS) and _looks_like_a_test(item.name):
            problems.append(f"{path.name}: {node.name}.{item.name}() does not start with test_")
    return problems


def _is_method(item, name):
    return isinstance(item, FUNCTIONS) and item.name == name


def _looks_like_a_test(name):
    """True for a name pytest should collect, and would skip as written."""
    return name.startswith("test") and not name.startswith("test_")


def _is_unittest_case(node):
    for base in node.bases:
        name = base.attr if isinstance(base, ast.Attribute) else getattr(base, "id", "")
        if str(name).endswith("TestCase"):
            return True
    return False


def test_every_test_in_this_repo_is_collected():
    hidden = hidden_tests()
    assert not hidden, "pytest will not run these:\n" + "\n".join(hidden)


def test_the_guard_names_the_file_it_catches(tmp_path):
    bad = tmp_path / "test_misnamed.py"
    bad.write_text(
        "class TheRule:\n"
        "    def test_one(self):\n"
        "        assert True\n"
        "\n"
        "class BadName:\n"
        "    def testFoo(self):\n"
        "        assert True\n"
        "\n"
        "def testMissingUnderscore():\n"
        "    assert True\n",
        encoding="utf-8",
    )
    found = hidden_tests(tmp_path)
    assert any("test_misnamed.py: class TheRule" in line for line in found), found
    assert any("test_misnamed.py: BadName.testFoo()" in line for line in found), found
    assert any("test_misnamed.py: function testMissingUnderscore()" in line for line in found), found
