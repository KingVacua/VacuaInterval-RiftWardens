"""Keep docs/AWARENESS.md aligned with the awareness data and code.

Usage:
    python3 tools/awareness_doc_sync.py --check

The tool reads game/fight/awareness.json, game/fight/awareness.gd,
game/fight/fight.gd and the live game sources, then checks the factor table,
observation claims, literal PLACEHOLDER: list and numeric claims in
docs/AWARENESS.md. Prose with no number or claim is skipped.

A factor that exists in the data but has no live supplier in the game fails
unless it is on the explicit allowlist below. A stale allowlist entry also
fails. Every failure names the file, line, doc value and real value.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_PATH = Path("game/fight/awareness.json")
CODE_PATH = Path("game/fight/awareness.gd")
FIGHT_PATH = Path("game/fight/fight.gd")
DOC_PATH = Path("docs/AWARENESS.md")
TOOL_PATH = Path("tools/awareness_doc_sync.py")
PLACEHOLDER = "PLACEHOLDER:"
PLACEHOLDER_MARKER = (
    "Every literal `PLACEHOLDER:` value in `game/fight/awareness.json` "
    "is listed here for Jermont:"
)

# Jermont has not yet decided whether fights supply a wall value.
UNOBSERVED_ALLOWLIST = {
    "walls": "Jermont has not yet decided whether fights supply it",
}


@dataclass(frozen=True)
class Factor:
    id: str
    doc_name: str
    weight_keys: tuple[str, ...]
    extra_data_keys: tuple[str, ...]
    code_tokens: tuple[str, ...]
    observations: tuple[str, ...]


FACTORS = (
    Factor(
        "surroundings",
        "Surroundings",
        ("open_ground", "cornered", "cover_each", "cover_max", "wall_each"),
        (),
        (
            'weights.get("open_ground"',
            'weights.get("cornered"',
            'weights.get("cover_each"',
            'weights.get("cover_max"',
            'weights.get("wall_each"',
        ),
        ("space", "cover", "walls"),
    ),
    Factor(
        "weather",
        "Weather",
        ("weather",),
        (),
        ('weights.get("weather"',),
        ("weather",),
    ),
    Factor(
        "light",
        "Light and dark",
        ("light",),
        (),
        ('weights.get("light"',),
        ("light",),
    ),
    Factor(
        "footing",
        "Footing",
        ("footing",),
        (),
        ('weights.get("footing"',),
        ("footing",),
    ),
    Factor(
        "balance",
        "Balance",
        ("balance_center", "balance_point"),
        (),
        (
            'weights.get("balance_center"',
            'weights.get("balance_point"',
        ),
        ("balance",),
    ),
    Factor(
        "distance",
        "Distance",
        ("distance",),
        (),
        ('weights.get("distance"',),
        ("distance",),
    ),
    Factor(
        "timing",
        "The moment (timing)",
        ("timing",),
        (),
        ('weights.get("timing"',),
        ("timing",),
    ),
    Factor(
        "chance",
        "Chance",
        (),
        ("min_chance", "max_chance", "outcomes"),
        ("OUTCOME_ORDER", "min_chance", "max_chance"),
        ("chance",),
    ),
    Factor(
        "knowledge",
        "Combat knowledge",
        ("wits_point", "combat_skill_point", "notice_tier_point"),
        (),
        (
            'weights.get("wits_point"',
            'weights.get("combat_skill_point"',
            'weights.get("notice_tier_point"',
        ),
        ("knowledge",),
    ),
    Factor(
        "defending_skill",
        "The defending skill that fits the attack",
        ("defend_level_point", "defend_tier_point"),
        ("defending_for_attack", "skill_ids"),
        (
            "defending_skill",
            'weights.get("defend_level_point"',
            'weights.get("defend_tier_point"',
        ),
        ("defending",),
    ),
    Factor(
        "attacker_skill",
        "The attacker's skill in the incoming attack",
        ("attacker_skill_point", "attacker_tier_point"),
        (),
        (
            'weights.get("attacker_skill_point"',
            'weights.get("attacker_tier_point"',
        ),
        ("attacker",),
    ),
)

KNOWN_TOP_KEYS = {
    "note",
    "base_score",
    "min_chance",
    "max_chance",
    "skill_ids",
    "defending_for_attack",
    "weights",
    "outcomes",
    "practice",
    "words",
    "lines",
}
CODE_ENV_KEYS = {
    "space",
    "cover",
    "walls",
    "weather",
    "light",
    "footing",
    "distance",
    "timing",
}
OBSERVATION_LABELS = {
    "space": "surroundings: open ground",
    "cover": "surroundings: cover",
    "walls": "surroundings: walls",
    "weather": "weather",
    "light": "light and dark",
    "footing": "footing",
    "balance": "balance",
    "distance": "distance",
    "timing": "the moment",
    "chance": "chance",
    "knowledge": "combat knowledge",
    "defending": "defending skill",
    "attacker": "attacker skill",
}


@dataclass(frozen=True)
class DocRow:
    line: int
    factor: Factor
    label: str
    status: str


def _read(root: Path, rel: Path) -> str | None:
    path = root / rel
    if not path.is_file():
        return None
    return path.read_text(encoding="utf-8")


def _line_of(text: str, needle: str, default: int = 1) -> int:
    at = text.find(needle)
    if at < 0:
        return default
    return text.count("\n", 0, at) + 1


def _json_key_line(text: str, key: str, default: int = 1) -> int:
    pattern = re.compile(rf'"{re.escape(key)}"\s*:')
    match = pattern.search(text)
    if match is None:
        return default
    return text.count("\n", 0, match.start()) + 1


def _fail(
    failures: list[str],
    file_name: str,
    line: int,
    message: str,
    doc_value: object,
    real_value: object,
) -> None:
    failures.append(
        f"{file_name}:{line}: {message}: doc value '{doc_value}', "
        f"real value '{real_value}'"
    )


def _load_json(
    root: Path, failures: list[str]
) -> tuple[dict, str]:
    data_text = _read(root, DATA_PATH)
    if data_text is None:
        _fail(
            failures,
            DATA_PATH.as_posix(),
            1,
            "awareness data file is missing",
            "(missing)",
            "file not found",
        )
        return {}, ""
    try:
        parsed = json.loads(data_text)
    except json.JSONDecodeError as error:
        _fail(
            failures,
            DATA_PATH.as_posix(),
            error.lineno,
            "awareness data is not valid JSON",
            "(unreadable)",
            error.msg,
        )
        return {}, data_text
    if not isinstance(parsed, dict):
        _fail(
            failures,
            DATA_PATH.as_posix(),
            1,
            "awareness data is not an object",
            "(unreadable)",
            type(parsed).__name__,
        )
        return {}, data_text
    return parsed, data_text


def _parse_factor_rows(doc_text: str, failures: list[str]) -> list[DocRow]:
    lines = doc_text.splitlines()
    start = 0
    section_line = 1
    for index, line in enumerate(lines):
        if line.startswith("## The eleven awareness factors today"):
            start = index + 1
            section_line = index + 1
            break
    rows: list[DocRow] = []
    for offset, line in enumerate(lines[start:], start):
        if line.startswith("## "):
            break
        if not line.startswith("|"):
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if len(cells) < 3 or not re.match(r"^\d+\.\s+", cells[0]):
            continue
        label = re.sub(r"^\d+\.\s+", "", cells[0]).strip()
        matched = None
        low = label.lower()
        for factor in FACTORS:
            name = factor.doc_name.lower()
            if low == name or low.startswith((name + ":", name)):
                matched = factor
                break
        if matched is None:
            _fail(
                failures,
                DOC_PATH.as_posix(),
                offset + 1,
                "factor named in the doc does not exist in data or code",
                label,
                "no matching factor in game/fight/awareness.json or awareness.gd",
            )
            continue
        rows.append(DocRow(offset + 1, matched, label, cells[2]))
    for factor in FACTORS:
        if not any(row.factor.id == factor.id for row in rows):
            _fail(
                failures,
                DOC_PATH.as_posix(),
                section_line,
                f"factor '{factor.id}' from data and code is not named in the doc",
                "(missing)",
                factor.doc_name,
            )
    return rows


def _check_factors_and_code(
    root: Path,
    data: dict,
    data_text: str,
    rows: list[DocRow],
    failures: list[str],
) -> int:
    weights = data.get("weights", {})
    if not isinstance(weights, dict):
        weights = {}
    expected_weights = [key for factor in FACTORS for key in factor.weight_keys]
    for factor in FACTORS:
        for key in factor.weight_keys:
            if key not in weights:
                _fail(
                    failures,
                    DATA_PATH.as_posix(),
                    1,
                    f"factor '{factor.id}' is missing from weights",
                    factor.doc_name,
                    f"missing weight '{key}'",
                )
        for key in factor.extra_data_keys:
            if key not in data:
                _fail(
                    failures,
                    DATA_PATH.as_posix(),
                    1,
                    f"factor '{factor.id}' is missing from data",
                    factor.doc_name,
                    f"missing key '{key}'",
                )
    for key in weights:
        if key not in expected_weights:
            _fail(
                failures,
                DATA_PATH.as_posix(),
                _json_key_line(data_text, str(key)),
                "weight in data is not named in docs/AWARENESS.md",
                "(not named)",
                key,
            )
    for key in data:
        if key not in KNOWN_TOP_KEYS:
            _fail(
                failures,
                DATA_PATH.as_posix(),
                _json_key_line(data_text, str(key)),
                "data key is not a known awareness field or a documented factor",
                "(not named)",
                key,
            )
    code_text = _read(root, CODE_PATH)
    if code_text is None:
        _fail(
            failures,
            CODE_PATH.as_posix(),
            1,
            "awareness code file is missing",
            "(missing)",
            "file not found",
        )
        return len(rows)
    for factor in FACTORS:
        for token in factor.code_tokens:
            if token not in code_text:
                _fail(
                    failures,
                    CODE_PATH.as_posix(),
                    1,
                    f"factor '{factor.id}' code is missing",
                    factor.doc_name,
                    f"missing code token '{token}'",
                )
    code_keys = re.findall(r'weights\.get\("([^"]+)"', code_text)
    for key in code_keys:
        if key not in expected_weights:
            _fail(
                failures,
                CODE_PATH.as_posix(),
                _line_of(code_text, f'weights.get("{key}"'),
                "weight read in code is not a documented factor or data weight",
                "(not named)",
                key,
            )
    for row in rows:
        factor = row.factor
        data_ok = all(key in weights for key in factor.weight_keys) and all(
            key in data for key in factor.extra_data_keys
        )
        code_ok = all(token in code_text for token in factor.code_tokens)
        if not data_ok or not code_ok:
            _fail(
                failures,
                DOC_PATH.as_posix(),
                row.line,
                "factor named in the doc no longer exists in the data or code",
                row.label,
                f"data present={data_ok}, code present={code_ok}",
            )
    code_env = re.findall(r'env\.get\("([^"]+)"', code_text)
    for key in sorted(set(code_env)):
        if key not in CODE_ENV_KEYS:
            _fail(
                failures,
                CODE_PATH.as_posix(),
                _line_of(code_text, f'env.get("{key}"'),
                "environment field read in code is not a documented factor",
                "(not named)",
                key,
            )
    return len(rows)


def _live_sources(root: Path) -> list[tuple[str, str]]:
    game = root / "game"
    out: list[tuple[str, str]] = []
    if not game.is_dir():
        return out
    for path in sorted(game.rglob("*.gd")):
        rel = path.relative_to(root).as_posix()
        if rel.startswith(("game/tests/", "game/tools/")):
            continue
        if rel == CODE_PATH.as_posix():
            continue
        out.append((rel, path.read_text(encoding="utf-8")))
    return out


def _regex_find(
    sources: list[tuple[str, str]], pattern: str, flags: int = 0
) -> tuple[bool, str, int]:
    rx = re.compile(pattern, flags)
    for rel, text in sources:
        match = rx.search(text)
        if match is not None:
            return True, rel, text.count("\n", 0, match.start()) + 1
    return False, "", 1


def _supplier(
    root: Path, observation: str
) -> tuple[bool, str, int]:
    fight_text = _read(root, FIGHT_PATH) or ""
    sources = _live_sources(root)

    def in_fight(pattern: str, flags: int = 0) -> tuple[bool, str, int]:
        match = re.search(pattern, fight_text, flags)
        if match is None:
            return False, "", 1
        return (
            True,
            FIGHT_PATH.as_posix(),
            fight_text.count("\n", 0, match.start()) + 1,
        )

    if observation == "space":
        return in_fight(r'"space":\s*String\(env\.get\("space"')
    if observation == "cover":
        return in_fight(r'"cover":\s*cover_count\b')
    if observation == "walls":
        for rel, text in sources:
            for index, line in enumerate(text.splitlines(), 1):
                if 'env["walls"] =' in line:
                    return True, rel, index
                match = re.search(r'"walls"\s*:\s*(.+)', line)
                if match is None:
                    continue
                rhs = match.group(1).strip().rstrip(",")
                if 'env.get("walls"' in rhs or rhs in {"0", "0.0"}:
                    continue
                if re.match(r"^0(?:\.0+)?\b", rhs):
                    continue
                if "defender.get" in rhs or "state.get" in rhs:
                    continue
                return True, rel, index
        return False, "", 1
    if observation == "weather":
        return in_fight(r'"weather":\s*String\(env\.get\("weather"')
    if observation == "light":
        return in_fight(r'"light":\s*String\(env\.get\("light"')
    if observation == "footing":
        return in_fight(
            r'"footing":\s*String\(env\.get\("ground", \{\}\)\.get\("condition"'
        )
    if observation == "balance":
        return in_fight(r'"balance":\s*int\(defender\.get\("balance"')
    if observation == "distance":
        return in_fight(r'"distance":\s*band\(\)')
    if observation == "timing":
        return in_fight(r'"timing":\s*String\(attacker\.get\("phase"')
    if observation == "chance":
        return in_fight(r"awareness_rng\.randi_range\(1,\s*100\)")
    if observation == "knowledge":
        checks = [
            r'"wits":\s*int\(defender\.get\("stats"',
            r'"combat_level":\s*_awareness_combat_level',
            r'"notice_tier":\s*Tiers\.tier_of',
        ]
        for pattern in checks:
            found = in_fight(pattern)
            if not found[0]:
                return found
        return in_fight(checks[0])
    if observation == "defending":
        checks = [
            r"Awareness\.defending_skill\(",
            r'"defend_level":\s*clampi\(\s*Progress\.level_of',
            r'"defend_tier":\s*Tiers\.tier_of',
        ]
        for pattern in checks:
            found = in_fight(pattern, re.DOTALL)
            if not found[0]:
                return found
        return in_fight(checks[0])
    if observation == "attacker":
        checks = [
            r'"skill_level":\s*_skill_level\(\s*attacker_id,\s*attack_skill\)',
            r'"tier_strength":\s*int\(attacker\.get\("tier_strength"',
        ]
        for pattern in checks:
            found = in_fight(pattern, re.DOTALL)
            if not found[0]:
                return found
        return in_fight(checks[0])
    return False, "", 1


def _observation_claims(
    rows: list[DocRow], failures: list[str]
) -> list[tuple[str, int, str]]:
    claims: list[tuple[str, int, str]] = []
    for row in rows:
        low = row.status.lower()
        factor = row.factor
        if factor.id == "surroundings":
            if "open ground and cover are observed" in low:
                claims.append(("space", row.line, "observed"))
                claims.append(("cover", row.line, "observed"))
            elif "not observed" in low:
                claims.append(("space", row.line, "not observed"))
                claims.append(("cover", row.line, "not observed"))
            if re.search(r"walls? (?:are|is) not observed", low):
                claims.append(("walls", row.line, "not observed"))
            elif re.search(r"walls? (?:are|is) observed", low):
                claims.append(("walls", row.line, "observed"))
        else:
            if "not observed" in low:
                claims.append((factor.observations[0], row.line, "not observed"))
            elif "observed" in low:
                claims.append((factor.observations[0], row.line, "observed"))
        for observation in factor.observations:
            if not any(obs == observation for obs, _, _ in claims):
                _fail(
                    failures,
                    DOC_PATH.as_posix(),
                    row.line,
                    f"observation claim for '{observation}' is missing",
                    "(not stated)",
                    OBSERVATION_LABELS.get(observation, observation),
                )
    return claims


def _check_observations(
    root: Path,
    data: dict,
    data_text: str,
    rows: list[DocRow],
    failures: list[str],
    allowlist: dict[str, str],
) -> tuple[int, int]:
    claims = _observation_claims(rows, failures)
    supplied_cache: dict[str, tuple[bool, str, int]] = {}
    for observation, line, claimed in claims:
        result = supplied_cache.setdefault(observation, _supplier(root, observation))
        supplied, rel, source_line = result
        actual = "observed" if supplied else "not observed"
        if claimed != actual:
            real = (
                f"observed by {rel}:{source_line}"
                if supplied
                else "not observed by any live game code"
            )
            _fail(
                failures,
                DOC_PATH.as_posix(),
                line,
                f"observation claim for '{observation}' no longer matches the code",
                claimed,
                real,
            )
    data_observations: list[str] = []
    for factor in FACTORS:
        for observation in factor.observations:
            if observation not in data_observations:
                data_observations.append(observation)
    for observation in data_observations:
        result = supplied_cache.setdefault(observation, _supplier(root, observation))
        supplied, rel, source_line = result
        if not supplied and observation not in allowlist:
            factor_name = next(
                (
                    factor.doc_name
                    for factor in FACTORS
                    if observation in factor.observations
                ),
                observation,
            )
            _fail(
                failures,
                DATA_PATH.as_posix(),
                1,
                f"factor '{observation}' exists in data but has no live supplier in the game",
                factor_name,
                "no live supplier in game",
            )
    tool_text = _read(root, TOOL_PATH) or ""
    for observation, reason in allowlist.items():
        if observation not in data_observations:
            _fail(
                failures,
                TOOL_PATH.as_posix(),
                _line_of(tool_text, f'"{observation}"'),
                "allowlist entry is stale: observation is not a data factor",
                f"allowlisted {observation}: {reason}",
                "not a data observation",
            )
            continue
        result = supplied_cache.setdefault(observation, _supplier(root, observation))
        supplied, rel, source_line = result
        if supplied:
            _fail(
                failures,
                TOOL_PATH.as_posix(),
                _line_of(tool_text, f'"{observation}"'),
                "allowlist entry is stale: factor is now supplied in the game",
                f"allowlisted {observation}: {reason}",
                f"supplied by {rel}:{source_line}",
            )
    return len(claims), len(data_observations)


def _collect_placeholders(
    value: object, prefix: str = ""
) -> dict[str, str]:
    out: dict[str, str] = {}
    if isinstance(value, dict):
        for key, item in value.items():
            path = f"{prefix}.{key}" if prefix else str(key)
            out.update(_collect_placeholders(item, path))
    elif isinstance(value, str) and value.startswith(PLACEHOLDER):
        out[prefix] = value
    return out


def _parse_doc_placeholders(
    doc_text: str, failures: list[str]
) -> dict[str, int]:
    lines = doc_text.splitlines()
    marker_index = None
    for index, line in enumerate(lines):
        if line.strip() == PLACEHOLDER_MARKER:
            marker_index = index
            break
    if marker_index is None:
        _fail(
            failures,
            DOC_PATH.as_posix(),
            1,
            "placeholder list heading is missing",
            "(missing)",
            PLACEHOLDER_MARKER,
        )
        return {}
    in_block = False
    listed: dict[str, int] = {}
    for index in range(marker_index + 1, len(lines)):
        stripped = lines[index].strip()
        if not in_block:
            if stripped.startswith("```"):
                in_block = True
            continue
        if stripped.startswith("```"):
            break
        if stripped:
            listed[stripped] = index + 1
    if not listed:
        _fail(
            failures,
            DOC_PATH.as_posix(),
            marker_index + 1,
            "placeholder list block is empty",
            "(empty)",
            "expected literal PLACEHOLDER: data paths",
        )
    return listed


def _check_placeholders(
    data: dict,
    data_text: str,
    doc_text: str,
    failures: list[str],
) -> int:
    data_paths = _collect_placeholders(data)
    doc_paths = _parse_doc_placeholders(doc_text, failures)
    for path in sorted(data_paths):
        if path not in doc_paths:
            leaf = path.split(".")[-1]
            _fail(
                failures,
                DATA_PATH.as_posix(),
                _json_key_line(data_text, leaf),
                "PLACEHOLDER: value in data is not listed in docs/AWARENESS.md",
                "(not listed)",
                data_paths[path],
            )
    for path, line in sorted(doc_paths.items(), key=lambda item: item[1]):
        parts = path.split(".")
        node: object = data
        present = True
        for part in parts:
            if isinstance(node, dict) and part in node:
                node = node[part]
            else:
                present = False
                break
        if not present:
            _fail(
                failures,
                DOC_PATH.as_posix(),
                line,
                "listed placeholder path is not in game/fight/awareness.json",
                path,
                "not in data",
            )
            continue
        value = node
        if not isinstance(value, str) or not value.startswith(PLACEHOLDER):
            _fail(
                failures,
                DOC_PATH.as_posix(),
                line,
                "listed placeholder has been filled in data",
                path,
                f"not PLACEHOLDER: ({value!r})",
            )
    return len(data_paths)


def _lookup(data: dict, path: str) -> object:
    node: object = data
    for part in path.split("."):
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    return node


def _code_value(root: Path, key: str) -> int | None:
    code_text = _read(root, CODE_PATH) or ""
    fight_text = _read(root, FIGHT_PATH) or ""
    if key in {"roll_min", "roll_max"}:
        match = re.search(r"awareness_rng\.randi_range\((\d+),\s*(\d+)\)", fight_text)
        if match is None:
            return None
        return int(match.group(1 if key == "roll_min" else 2))
    cap = re.search(r"MAX_SKILL_STEP\s*:=\s*(\d+)", code_text)
    if cap is None:
        return None
    if key == "cap_min":
        return 1
    if key == "cap_max":
        return 1 + int(cap.group(1))
    return None


@dataclass(frozen=True)
class NumericRule:
    pattern: str
    groups: tuple[tuple[str, str], ...]


NUMERIC_RULES = (
    NumericRule(
        r"^\|\s*1\. Surroundings[^\n]*?`open_road`\s*(?P<g1>[+-]?\d+),\s*"
        r"`cornered`\s*(?P<g2>[+-]?\d+)\),\s*`env\.cover`\s*\(each street prop\s*"
        r"(?P<g3>[+-]?\d+),\s*cap\s*(?P<g4>[+-]?\d+)\)[^\n]*?`env\.walls`\s*"
        r"\(each\s*(?P<g5>[+-]?\d+)\)",
        (
            ("g1", "weights.open_ground"),
            ("g2", "weights.cornered"),
            ("g3", "weights.cover_each"),
            ("g4", "weights.cover_max"),
            ("g5", "weights.wall_each"),
        ),
    ),
    NumericRule(
        r"^\|\s*2\. Weather[^\n]*Observed\.\s*Clear\s*(?P<g1>[+-]?\d+);\s*"
        r"rain\s*(?P<g2>[+-]?\d+);\s*wind\s*(?P<g3>[+-]?\d+);\s*"
        r"cold\s*(?P<g4>[+-]?\d+)",
        (
            ("g1", "weights.weather.clear"),
            ("g2", "weights.weather.rain"),
            ("g3", "weights.weather.wind"),
            ("g4", "weights.weather.cold"),
        ),
    ),
    NumericRule(
        r"^\|\s*3\. Light and dark[^\n]*Observed\.\s*Day\s*(?P<g1>[+-]?\d+);\s*"
        r"dusk\s*(?P<g2>[+-]?\d+);\s*night\s*(?P<g3>[+-]?\d+);\s*"
        r"lamp_pool\s*(?P<g4>[+-]?\d+);\s*shadow\s*(?P<g5>[+-]?\d+);\s*"
        r"glare\s*(?P<g6>[+-]?\d+)",
        (
            ("g1", "weights.light.day"),
            ("g2", "weights.light.dusk"),
            ("g3", "weights.light.night"),
            ("g4", "weights.light.lamp_pool"),
            ("g5", "weights.light.shadow"),
            ("g6", "weights.light.glare"),
        ),
    ),
    NumericRule(
        r"^\|\s*4\. Footing[^\n]*Observed\.\s*Dry\s*(?P<g1>[+-]?\d+);\s*"
        r"wet\s*(?P<g2>[+-]?\d+);\s*gravel\s*(?P<g3>[+-]?\d+);\s*"
        r"mud\s*(?P<g4>[+-]?\d+);\s*slope\s*(?P<g5>[+-]?\d+);\s*"
        r"stairs\s*(?P<g6>[+-]?\d+)",
        (
            ("g1", "weights.footing.dry"),
            ("g2", "weights.footing.wet"),
            ("g3", "weights.footing.gravel"),
            ("g4", "weights.footing.mud"),
            ("g5", "weights.footing.slope"),
            ("g6", "weights.footing.stairs"),
        ),
    ),
    NumericRule(
        r"^\|\s*5\. Balance[^\n]*center\s*(?P<g1>\d+),\s*"
        r"(?P<g2>\d+)\s*points per step",
        (
            ("g1", "weights.balance_center"),
            ("g2", "weights.balance_point"),
        ),
    ),
    NumericRule(
        r"^\|\s*6\. Distance[^\n]*Observed\.\s*Close\s*(?P<g1>[+-]?\d+);\s*"
        r"near\s*(?P<g2>[+-]?\d+);\s*mid\s*(?P<g3>[+-]?\d+);\s*"
        r"far\s*(?P<g4>[+-]?\d+)",
        (
            ("g1", "weights.distance.close"),
            ("g2", "weights.distance.near"),
            ("g3", "weights.distance.mid"),
            ("g4", "weights.distance.far"),
        ),
    ),
    NumericRule(
        r"^\|\s*7\. The moment \(timing\)[^\n]*Wind-up\s*(?P<g1>[+-]?\d+);\s*"
        r"active\s*(?P<g2>[+-]?\d+);\s*recovery\s*(?P<g3>[+-]?\d+);\s*"
        r"idle\s*(?P<g4>\d+)",
        (
            ("g1", "weights.timing.windup"),
            ("g2", "weights.timing.active"),
            ("g3", "weights.timing.recovery"),
            ("g4", "weights.timing.idle"),
        ),
    ),
    NumericRule(
        r"^\|\s*8\. Chance[^\n]*`awareness_rng`\s*(?P<g1>\d+)\s*to\s*"
        r"(?P<g2>\d+)[^\n]*outcome margins\s*(?P<g3>\d+)/(?P<g4>\d+)/"
        r"(?P<g5>\d+)/(?P<g6>-?\d+)",
        (
            ("g1", "code:roll_min"),
            ("g2", "code:roll_max"),
            ("g3", "outcomes.slip.margin"),
            ("g4", "outcomes.catch.margin"),
            ("g5", "outcomes.half.margin"),
            ("g6", "outcomes.take.margin"),
        ),
    ),
    NumericRule(
        r"^\|\s*9\. Combat knowledge[^\n]*wits` stat\s*\((?P<g1>\d+)\s*each\),\s*"
        r"best fight skill capped\s*(?P<g2>\d+)\s*to\s*(?P<g3>\d+)\s*"
        r"\((?P<g4>\d+)\s*each\),\s*notice tier capped\s*(?P<g5>\d+)\s*to\s*"
        r"(?P<g6>\d+)\s*\((?P<g7>\d+)\s*each\)",
        (
            ("g1", "weights.wits_point"),
            ("g2", "code:cap_min"),
            ("g3", "code:cap_max"),
            ("g4", "weights.combat_skill_point"),
            ("g5", "code:cap_min"),
            ("g6", "code:cap_max"),
            ("g7", "weights.notice_tier_point"),
        ),
    ),
    NumericRule(
        r"^\|\s*10\. The defending skill[^\n]*`defend_level` capped\s*"
        r"(?P<g1>\d+)\s*to\s*(?P<g2>\d+)\s*\((?P<g3>\d+)\s*each\)\s*and\s*"
        r"`defend_tier` capped\s*(?P<g4>\d+)\s*to\s*(?P<g5>\d+)\s*"
        r"\((?P<g6>\d+)\s*each\)",
        (
            ("g1", "code:cap_min"),
            ("g2", "code:cap_max"),
            ("g3", "weights.defend_level_point"),
            ("g4", "code:cap_min"),
            ("g5", "code:cap_max"),
            ("g6", "weights.defend_tier_point"),
        ),
    ),
    NumericRule(
        r"^\|\s*11\. The attacker's skill[^\n]*move's skill capped\s*"
        r"(?P<g1>\d+)\s*to\s*(?P<g2>\d+)\s*\((?P<g3>-?\d+)\s*each\)\s*and\s*"
        r"`tier_strength` capped\s*(?P<g4>\d+)\s*to\s*(?P<g5>\d+)\s*"
        r"\((?P<g6>-?\d+)\s*each\)",
        (
            ("g1", "code:cap_min"),
            ("g2", "code:cap_max"),
            ("g3", "weights.attacker_skill_point"),
            ("g4", "code:cap_min"),
            ("g5", "code:cap_max"),
            ("g6", "weights.attacker_tier_point"),
        ),
    ),
    NumericRule(
        r"Base score\s*(?P<g1>[+-]?\d+);\s*chance floor\s*(?P<g2>\d+);\s*"
        r"chance ceiling\s*(?P<g3>\d+)\.",
        (
            ("g1", "base_score"),
            ("g2", "min_chance"),
            ("g3", "max_chance"),
        ),
    ),
    NumericRule(
        r"Weights:\s*open ground\s*(?P<g1>[+-]?\d+),\s*cornered\s*"
        r"(?P<g2>[+-]?\d+),\s*cover\s*(?P<g3>[+-]?\d+)\s*each up to\s*"
        r"(?P<g4>[+-]?\d+),\s*wall\s*(?P<g5>[+-]?\d+)\s*each,\s*the weather, "
        r"light, footing and distance tables above,\s*balance center\s*"
        r"(?P<g6>\d+)\s*and\s*(?P<g7>\d+)\s*per step,\s*timing windup\s*"
        r"(?P<g8>[+-]?\d+)\s*/\s*active\s*(?P<g9>[+-]?\d+)\s*/\s*recovery\s*"
        r"(?P<g10>[+-]?\d+),\s*wits\s*(?P<g11>[+-]?\d+),\s*best\s+"
        r"combat skill\s*(?P<g12>[+-]?\d+)\s*per step,\s*notice tier\s*"
        r"(?P<g13>[+-]?\d+)\s*per step,\s*defend level\s*(?P<g14>[+-]?\d+)\s*"
        r"per step,\s*defend tier\s*(?P<g15>[+-]?\d+)\s*per step,\s*attacker "
        r"skill\s*(?P<g16>[+-]?\d+)\s*per step and attacker tier\s*"
        r"(?P<g17>[+-]?\d+)\s*per step\.",
        (
            ("g1", "weights.open_ground"),
            ("g2", "weights.cornered"),
            ("g3", "weights.cover_each"),
            ("g4", "weights.cover_max"),
            ("g5", "weights.wall_each"),
            ("g6", "weights.balance_center"),
            ("g7", "weights.balance_point"),
            ("g8", "weights.timing.windup"),
            ("g9", "weights.timing.active"),
            ("g10", "weights.timing.recovery"),
            ("g11", "weights.wits_point"),
            ("g12", "weights.combat_skill_point"),
            ("g13", "weights.notice_tier_point"),
            ("g14", "weights.defend_level_point"),
            ("g15", "weights.defend_tier_point"),
            ("g16", "weights.attacker_skill_point"),
            ("g17", "weights.attacker_tier_point"),
        ),
    ),
    NumericRule(
        r"Outcome margins:\s*slip\s*(?P<g1>\d+),\s*catch\s*(?P<g2>\d+),\s*"
        r"half\s*(?P<g3>\d+),\s*take below\s*(?P<g4>\d+)\.\s*Damage and poise "
        r"are\s*(?P<g5>\d+)\s*for slip and catch,\s*(?P<g6>\d+)\s*percent with "
        r"minimum\s*(?P<g7>\d+)\s*damage for half, and\s*(?P<g8>\d+)\s*"
        r"percent for take\.",
        (
            ("g1", "outcomes.slip.margin"),
            ("g2", "outcomes.catch.margin"),
            ("g3", "outcomes.half.margin"),
            ("g4", "outcomes.half.margin"),
            ("g5", "outcomes.slip.damage_percent"),
            ("g5", "outcomes.slip.poise_percent"),
            ("g5", "outcomes.catch.damage_percent"),
            ("g5", "outcomes.catch.poise_percent"),
            ("g6", "outcomes.half.damage_percent"),
            ("g6", "outcomes.half.poise_percent"),
            ("g7", "outcomes.half.min_damage"),
            ("g8", "outcomes.take.damage_percent"),
            ("g8", "outcomes.take.poise_percent"),
        ),
    ),
)


def _normalize_with_lines(doc_text: str) -> tuple[str, list[int]]:
    chars: list[str] = []
    line_at: list[int] = []
    line = 1
    in_space = False
    for char in doc_text:
        if char == "\n":
            line += 1
            in_space = True
            continue
        if char in " \t\r":
            in_space = True
            continue
        if in_space and chars:
            chars.append(" ")
            line_at.append(line)
        in_space = False
        chars.append(char)
        line_at.append(line)
    return "".join(chars), line_at


def _check_numeric(
    root: Path,
    data: dict,
    doc_text: str,
    failures: list[str],
) -> int:
    count = 0
    normalized, line_at = _normalize_with_lines(doc_text)
    for index, rule in enumerate(NUMERIC_RULES):
        text = doc_text if index < 11 else normalized
        lines = list(range(1, doc_text.count("\n") + 2)) if index < 11 else line_at
        for match in re.finditer(rule.pattern, text, re.MULTILINE):
            line = (
                text.count("\n", 0, match.start()) + 1
                if index < 11
                else lines[match.start()]
            )
            for group, path in rule.groups:
                token = match.group(group)
                doc_value = int(token)
                if path.startswith("code:"):
                    real = _code_value(root, path.split(":", 1)[1])
                else:
                    real = _lookup(data, path)
                count += 1
                if not isinstance(real, (int, float)):
                    _fail(
                        failures,
                        DOC_PATH.as_posix(),
                        line,
                        f"numeric claim for '{path}' has no real value",
                        token,
                        "missing value",
                    )
                    continue
                if int(real) != doc_value:
                    _fail(
                        failures,
                        DOC_PATH.as_posix(),
                        line,
                        f"numeric claim for '{path}' does not match data or code",
                        token,
                        real,
                    )
    return count


def check_repo(
    root: Path = ROOT,
    allowlist: dict[str, str] | None = None,
) -> tuple[list[str], dict[str, int]]:
    failures: list[str] = []
    data, data_text = _load_json(root, failures)
    doc_text = _read(root, DOC_PATH)
    if doc_text is None:
        _fail(
            failures,
            DOC_PATH.as_posix(),
            1,
            "awareness doc is missing",
            "(missing)",
            "file not found",
        )
        return failures, {"factors": 0, "observations": 0, "placeholders": 0, "numbers": 0}
    rows = _parse_factor_rows(doc_text, failures)
    factor_count = _check_factors_and_code(root, data, data_text, rows, failures)
    observation_count, _ = _check_observations(
        root, data, data_text, rows, failures, UNOBSERVED_ALLOWLIST if allowlist is None else allowlist
    )
    placeholder_count = _check_placeholders(data, data_text, doc_text, failures)
    numeric_count = _check_numeric(root, data, doc_text, failures)
    stats = {
        "factors": factor_count,
        "observations": observation_count,
        "placeholders": placeholder_count,
        "numbers": numeric_count,
    }
    return failures, stats


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check awareness docs against data and code.")
    parser.add_argument("--root", type=Path, default=ROOT, help="Repository root")
    parser.add_argument(
        "--check", action="store_true", help="Check without changing files (default)"
    )
    args = parser.parse_args(argv)
    failures, stats = check_repo(args.root.resolve())
    if failures:
        for failure in failures:
            print("AWARENESS DOC SYNC FAIL: " + failure, file=sys.stderr)
        return 1
    print(
        f"AWARENESS DOC SYNC OK: {stats['factors']} factors, "
        f"{stats['observations']} observation claims, "
        f"{stats['placeholders']} placeholders, "
        f"{stats['numbers']} numeric claims match awareness data and code"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
