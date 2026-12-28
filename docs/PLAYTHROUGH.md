# Session playthrough

`game/tests/session_playthrough_check.gd` runs one headless session through
Unacceptable Online on the real server and shared game classes. It is a
blocking workflow step in `.github/workflows/godot.yml`.

Run it with:

```bash
godot --headless --path game --script res://tests/session_playthrough_check.gd
```

The check prints one line per step, a summary line, and ends with
`SESSION PLAYTHROUGH OK` when every step passes.

## Steps

1. Start a listening server, create Ash, connect a client, and confirm the
   character is saved in the server store.
2. Work once at the work tile and confirm the repair skill percent rises on
   the server, while a client skill claim is refused as server-owned.
3. Forge a part weapon, enhance it, harden it, make a second weapon from other
   parts, and confirm the build count, stable id, trait, hardening, and
   different stats.
4. Capture and feed a pet through the real pet panel, confirm the trust-loss
   confirm step, let server time together raise loyalty and bond, and confirm
   the hourly cap holds.
5. Let the pet stray while Ash is offline, catch it with Birch on the second
   account, confirm Ash is told in the journal, and confirm Ash can no longer
   feed it.
6. Learn `bend_lock` through the hidden mark, teacher, old text, practice,
   proof, and learn actions, then confirm Birch's cast is refused as not
   learned.
7. Run the low strong-enemy fight with the same low attack at basic and
   mastery, print the landed damage and chance numbers, and confirm careful
   mastery wins while basic and careless mastery lose.
8. Disconnect and reconnect both accounts and compare character, skills,
   weapon, pets, magic, and money.
9. Copy the skill percent assertion with a wrong expected value, confirm it
   fails, restore the value, and confirm it passes again.
