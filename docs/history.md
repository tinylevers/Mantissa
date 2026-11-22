# History: organising and keeping problems

Draft of 2026-11-16, asked for by the owner. Not built yet; the owner decides the points marked **Decide**.

## What there is today

`HistoryStore` keeps up to 300 problems, newest first, in `history.json` in the app's own storage. The list is grouped by day. The only
organising tools are a star (a starred problem survives "Clear history" and is never dropped to make room) and a filter that shows
starred problems only. Nothing tells a derivative from a sum of fractions, and there is no search.

## What the owner wants

1. Filter by **kind of calculation** (arithmetic, calculus, matrices, statistics, …).
2. Filter by **value or text**: find the problem or the answer that contains something.
3. A way to **keep problems organised**, beyond one star.

## The design

### 1. Kind

Every entry has a kind, one of a short list of plain words, so that the filter fits on one row:

| Kind | A problem is of this kind when it is |
|---|---|
| Arithmetic | numbers only: the four operations, powers and roots, constants, factorials, percentages, `abs`, `floor`, `round`, `min`, `max`, `sign` |
| Algebra | an equation, an inequality or a system, or an expression with a letter in it (answered expanded, factored, simplified) |
| Functions | a function of a number that is not arithmetic: the trigonometric, hyperbolic, exponential and logarithmic functions, complex numbers (`re`, `im`, `conj`, `arg`) |
| Calculus | `diff`, `int`, `lim`, `sum` |
| Matrices | a matrix or a vector, or `det`, `inverse`, `transpose`, `trace`, `rank`, `rref`, `dot`, `cross`, `norm`, `identity`, `eigvals`, `eigvecs` |
| Statistics | the statistics of data, the regressions, and the distributions with the special functions they use (`FunctionName.isStatisticsFunction`, `isRegression`, `isDistribution`) |
| Number theory | `gcd`, `lcm`, `mod`, `nCr`, `nPr` (and the later integer functions of the roadmap) |
| Graph | an expression that is only drawn |

The kind is **decided by the engine's parse** (which functions the expression uses and what kind of answer it came to; the most specific wins, for example Calculus over Functions over
Arithmetic), never by looking for words in the text. It is computed when the problem is recorded and stored in the entry; entries from
older versions get theirs once, when the file is first read, by parsing the text they already have.

### 2. Search and filters

- A **search field** (`searchable`) matches the problem text and the answers (exact and decimal) as they are written in plain text,
  without case and without regard to spaces. `0.5` finds `1/2 = 0.5`; `sin` finds every problem that uses `sin`.
- A **row of filters** above the list: *All*, *Saved*, and a menu for the kind (and, once there are lists, for the list).
- Search, kind and Saved **combine** (all of them must match). A line under the list says how many problems match ("12 of 87"), and
  when none do, the empty state says which filter to loosen.
- Grouping: by day (as now), or by kind. A small menu; the choice is remembered.
- The same controls in the sheet (iPhone) and in the column (iPad, Mac).

### 3. Keeping: lists and notes

- A saved problem (a star) can be put in **one list** with a name the owner chooses (*Exam 1*, *Lab 3*). A list is a folder, not a tag, so
  there is no many-to-many screen to design. Problems in a list are never dropped to make room, as saved ones are not.
- A problem can have a short **note** (one line, plain text), shown under it and searched with it.
- **Share**: the problems shown (after the filters) or one list, as plain text, one per line, `problem = answer`, through the share sheet.
  The user starts it; nothing is sent anywhere by the app.
- **Backup**: export and import of the whole history as one file (`.json`, through the system file panels), so that it survives a new
  phone without an account. Import merges: entries already there (same problem text) are kept, with the newer date.

### What it will not do

No cloud, no sync, no accounts. No tags, no nested folders, no rich text. The history is not a notebook (Hyakka is for that); it
holds problems and answers.

## Storage

`history.json` becomes `{"version": 2, "entries": […], "lists": […]}`; an entry gains `kind`, `note` and `listID` (all optional when decoded, so a
version 1 file, a plain array, still reads). The first time the new version writes, the old file is copied to `history-v1.json`, and
that copy is kept. A file that cannot be decoded is not overwritten: it is renamed to `history-unreadable.json` and the app starts empty.
Deleting a list moves its problems back to Saved, never deletes them.

## Tests (the oracle is a table written by hand, not the code)

- Kind: a table of about 80 inputs, each with the expected kind written by hand from the table above; the mixed ones (a derivative of a
  sine, a regression on a matrix) pin the precedence.
- Search: a table of queries against a small fixed history, with the expected indexes; case, spaces, the decimal and the exact answer, the note.
- Filters combined; counts; empty states.
- Storage: a version 1 fixture (a real file from 1.1.1) reads and keeps ids, dates, stars; the first write keeps the copy; an unreadable
  file is set aside; lists and notes round-trip; deleting a list; the 300 limit never drops a saved or listed problem.
- Import: merge by text, newer date wins, stars and lists kept; a file from nowhere (not JSON, a version from the future) is refused with a
  message and changes nothing.
- The UI audit on the history screen with filters, the search field, a list, and an empty result; every new string in Japanese.

## Decide

1. **One list per problem** (a folder) as above, or several (tags)? Recommendation: one.
2. **Backup file**: in 1.2 with the rest, or after? Recommendation: in 1.2, because "keep" without a way to move it to a new phone is half a feature.
3. **Order of the releases**: see `roadmap.md`.
