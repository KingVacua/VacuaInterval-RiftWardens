# Chapters

One chapter is one file in this folder: `chapter_01.json`. The game reads the
file and plays it. A file holds the shape of a chapter and placeholder text
only. It never holds story text.

## Shape

```json
{
  "id": "chapter-01",
  "title": "PLACEHOLDER: ...",
  "issue": 1,
  "text_status": "placeholder",
  "start": "beat-01",
  "beats": [
    { "id": "beat-01", "kind": "text", "text": "PLACEHOLDER: ...", "next": "beat-02" }
  ]
}
```

- `id` - the chapter name. `game/progression.json` uses the same id, so the
  plan can gate it.
- `title` - shown at the top of the chapter and in the chapter list.
- `issue` - the graphic-novel issue the chapter belongs to.
- `text_status` - `placeholder` while the text is a placeholder, `canon` once
  the real text is in.
- `start` - the beat that opens the chapter. Optional: when it is missing, the
  first beat in the list is used.
- `beats` - the beats, in order.

Each beat has:

- `id` - unique in the chapter. Other beats point at it.
- `kind` - `text`, `choice`, `combat` or `rest`.
- `text` - the words on screen.
- `next` - the beat after this one. `""` ends the chapter.
- `choices` - `choice` beats only. A list of `{ "text", "next" }`.

A `choice` beat takes its way on from each choice, so its own `next` stays `""`.

## The rule

**Story text comes from `KingVacua/VacuaInterval-Canon`, never from this repo.**

A placeholder is not canon. Every string a player reads starts with
`PLACEHOLDER:` until the real text arrives. The loader refuses text that breaks
that rule in either direction:

- with `text_status: "placeholder"`, any text without the marker is an error;
- with `text_status: "canon"`, any text with the marker is an error.

So a later reader can always tell a placeholder from a page.

`chapter_loader.gd` checks a file and lists what is wrong. It never crashes the
game. `chapter_list.gd` lists the files and gates them on the plan.
`chapter_runner.gd` plays one chapter. `PLAYTEST.md` says how to start one.
