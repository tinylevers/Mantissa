# History: organising and keeping problems

Design note for 1.2 of `docs/roadmap.md`, written on 2026-11-16 before the code and brought up to date with it. The owner asked for a
history that can be organised and saved better, with filters by the kind of calculation and by value or text.

## Before

`HistoryStore` kept up to 300 problems, newest first, in `history.json` in the app's own storage, grouped by day. A star kept a
problem through "Clear history" and the limit; a filter showed the starred ones. Nothing told a derivative from a sum of fractions, and there
was no search.

## What it does now

### Kind

Every problem has a kind: arithmetic, algebra, functions, calculus, matrices, statistics, number theory, or graph (a function that is only
drawn, which has no answer). The engine decides it from how the text parses, never from words in it (`ProblemKind`, in
`Sources/MantissaCore/ProblemKind.swift`; the rules and their order are in its documentation): a statistic, regression, distribution or
special function makes it *statistics*; `diff`, `int`, `lim`, `sum` *calculus*; a matrix or a matrix function *matrices*; `gcd`, `lcm`, `mod`,
`nCr`, `nPr` *number theory*; an equation, an inequality, a system or a letter *algebra*; a trigonometric, hyperbolic, exponential or
logarithmic function or a complex number *functions*; the rest *arithmetic*. The kind is stored with the problem when it is recorded;
a problem from a version 1 file gets its kind when the file is first read.

### Search and filters

- A **search field** matches the problem, its answers (exact and decimal), its note and the name of its list, as plain text. Several
  words must all be found. It ignores case, spaces, round brackets and the typographic signs (`-` finds `−`, `/` finds `÷`, `x^2` finds
  `x²`), so `0.5` finds `1/2 = 0.5` and `sin` every problem with a sine.
- **Chips**: *Saved*, a menu of the kinds (with how many problems each has), and a menu of the lists. Search and the three filters
  combine: a problem is shown only if it passes all that are set. When something narrows the history a line says "12 of 87 problems",
  and when nothing is left the screen says so and offers to clear the filters.
- **Grouping** by day (as before) or by kind, from the ellipsis menu; the choice is kept.
- The same screen is the sheet on the iPhone and the column on the iPad.

### Keeping

- A **list** is a name the person makes (an exam, a lab). A problem is in one list at most, and a problem in a list is saved: it is never
  dropped to make room, and "Clear history" keeps it. Removing a list keeps its problems, saved. Lists are made and renamed in the
  "Lists…" screen or from a problem's Edit screen.
- A **note** is one line of the person's own words (200 characters), shown under the problem and found by search.
- A problem's **Edit** screen (a swipe, a long press, or the VoiceOver action "Edit") has the note, the list, saved, share and delete.
- **Share** gives the problem, or what is shown, as plain text, one per line (`x^2-5x+6=0 → x = 2, x = 3 — note`), through the system's share
  sheet, under the name of the list when the history is narrowed to one.
- **Export** writes the whole history, lists and notes included, as a JSON file through the system's file panel; **Import** reads
  such a file, or a file that version 1 of the app wrote, and adds it to the history: a problem that is already there (by its text)
  keeps its identity and takes the later date, the star, the note and the list that it lacked; a list is matched by its name and made when
  there is none; nothing is removed. A file that is not a Mantissa history, that a newer version made, or that is over 20 MB is refused with a message and changes nothing.

### What it will not do

No cloud, no sync, no accounts, no tags, no nested lists, no rich text. The history holds problems and answers; it is not a notebook.

## Storage

`history.json` is `{"version": 2, "entries": […], "lists": […]}`; a problem has the optional `kind`, `note` and `listID` besides what it had.
A version 1 file (a bare array) is read; the first write of the new format leaves the old file's bytes in `history-v1.json`. A file that
cannot be read, or that a newer version made, is moved to `history-unreadable.json` or `history-from-a-newer-version.json` and never written over (it used to be
replaced by an empty history). A list that a problem names and that does not exist is dropped from the problem.
The backup is the same format, written pretty-printed.

## Tests

- `ProblemKindTests` (engine): a table of 89 texts written by hand from the rules, including rows that pin the order, and the texts that
  cannot be read.
- `HistoryOrganisationTests` (app): the kind of each recorded problem, the version 1 file read and copied once, the file set aside, notes
  and lists, the limit and clearing, a table of searches and filters, the sharing text, the backup round trip, the merge rules, the refusals.
- `SpokenMathTests`: a row read with its note and list; `HistoryStoreTests`: the earlier behaviour still holds.
- The screen tour and the accessibility audit run on the new screens.

## Privacy

Nothing leaves the device except what the person exports or shares, to where they choose. The app reads no file's dates: the backup is read with
`FileHandle` from the file the person picked, and written by the system's file exporter, so no file-timestamp API is used. `PRIVACY.md` lists what is kept and says that an
exported file stays where it was saved.
