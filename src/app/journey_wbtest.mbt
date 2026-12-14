///|
/// actions (0 idle, 1 press, 2 tint, 3 double press), first root, second
/// root, input sequence, confirmed frame, text reads, color reads.
/// The C and UIKit tests consume these same rows via scripts/journey.py.
let journey : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (0, 0, 10, 0, 1, 1, 1),
  (0, 0, 10, 0, 1, 1, 1),
  (1, 1, 12, 1, 2, 2, 1),
  (0, 1, 12, 1, 2, 2, 1),
  (2, 1, 12, 2, 3, 2, 2),
  (3, 3, 16, 4, 4, 3, 2),
]

///|
/// Offset and replacement value. Negative offsets resize the buffer to
/// the supplied length, preserving its prefix. Each fault gets a fresh mount.
let event_faults : Array[(Int32, Int32)] = [
  (-1, 31),
  (-1, 161),
  (0, 0),
  (4, 2),
  (8, 36),
  (12, 0),
  (16, 0),
  (16, 2),
  (20, 4),
  (20, 2),
  (24, 5),
  (28, 1),
  (28, 2147483647),
]

///|
let view_faults : Array[(Int32, Int32)] = [
  (-1, 79),
  (-1, 225),
  (0, 0),
  (4, 2),
  (8, 32),
  (12, 0),
  (16, 1),
  (16, 3),
  (20, 0),
  (24, 0),
  (24, 5),
  (24, 2147483647),
  (28, 31),
  (28, 2147483647),
  (32, 3),
  (36, 4),
  (36, 1),
  (40, 0),
  (40, 1),
  (40, 2147483647),
  (44, 1),
  (52, 2146959360),
  (60, 2146435072),
  (68, 0),
  (76, 0),
]

///|
let ink_faults : Array[(Int32, Int32)] = [
  (32, 1),
  (36, 3),
  (40, 2),
  (44, 1),
  (48, 1),
]

///|
/// Valid replacement followed by a malformed final color record.
let mixed_faults : Array[(Int32, Int32)] = [
  (-1, 127),
  (80, 1),
  (84, 3),
  (88, 2),
  (124, 1),
]

///|
/// S1 after initial mount. Action 4 rejects Press + Tint once. Columns match
/// journey. The two paths differ only in whether more input arrives on retry.
let recovery : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (4, 0, 10, 2, 1, 2, 2),
  (1, 2, 14, 3, 2, 3, 2),
  (0, 2, 14, 3, 2, 3, 2),
  (2, 2, 14, 4, 3, 3, 3),
  (1, 3, 16, 5, 4, 4, 3),
]

///|
let idle_recovery : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (4, 0, 10, 2, 1, 2, 2),
  (0, 1, 12, 2, 2, 2, 2),
  (0, 1, 12, 2, 2, 2, 2),
  (2, 1, 12, 3, 3, 2, 3),
  (1, 2, 14, 4, 4, 3, 3),
]

///|
/// S2. Instance, action, visible counter/pairs, inputs, base, queued.
/// 4 = Press+Tint interrupted after the label write. Press,Cancel arrive
/// during this write. 5 = interrupt the retry. 6 = close the first instance
/// before pressing the second.
let interleaved : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (0, 4, 0, 10, 4, 1, 2),
  (1, 1, 1, 12, 1, 2, 0),
  (0, 5, 0, 10, 4, 1, 0),
  (0, 0, 2, 14, 4, 2, 0),
  (0, 0, 2, 14, 4, 2, 0),
  (1, 6, 2, 14, 2, 3, 0),
]

///|
/// S3. Action, counter/pairs, inputs, base, logical width and height.
/// 4 = Press+Tint. 7 = resize. 8 = replace host and pool. Repeat replacement
/// to exercise two consecutive adoptions of ID 1 in different pools.
let rotated : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (4, 1, 12, 2, 2, 320, 480),
  (7, 1, 12, 2, 3, 480, 320),
  (7, 1, 12, 2, 4, 320, 480),
  (8, 1, 12, 2, 1, 320, 480),
  (8, 1, 12, 2, 1, 320, 480),
  (0, 1, 12, 2, 1, 320, 480),
  (1, 2, 14, 3, 2, 320, 480),
]

///|
/// S4. Event (negative means reject), tag, visible order, inputs, base,
/// active layout nodes, command count in this candidate.
let topology : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (5, 7, 23, 1, 2, 3, 1),
  (1, 7, 23, 2, 3, 3, 1),
  (6, 7, 2, 3, 4, 3, 2),
  (7, 7, 23, 4, 5, 3, 2),
  (8, 7, 32, 5, 6, 3, 3),
  (-5, 7, 32, 6, 6, 3, 1),
  (9, 0, 2, 7, 7, 2, 2),
  (3, 0, 2, 8, 8, 2, 1),
  (0, 0, 2, 8, 8, 2, 0),
]

///|
/// S5. Share, reject B, reacquire A, replace and reacquire across a
/// delayed draw, then delete one user per frame. Action 12 restores the
/// initial caption. Columns: action, base, measured, retired, freed,
/// number of display holds, paragraph token.
let ownership : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (10, 2, 1, 0, 0, 2, 1),
  (-4, 2, 2, 1, 0, 2, 1),
  (12, 2, 3, 2, 1, 2, 1),
  (1, 3, 4, 3, 1, 2, 4),
  (12, 4, 5, 4, 2, 2, 1),
  (9, 5, 5, 4, 2, 1, 1),
  (11, 6, 5, 5, 2, 0, 0),
]

///|
/// A tag-only migration. Corrupt parent, flags, previous and new tags,
/// mandatory padding and header limits without changing any geometry.
let structure_faults : Array[(Int32, Int32)] = [
  (36, 2),
  (40, 17),
  (40, 4),
  (40, 8),
  (44, 1),
  (48, 7),
  (52, 3),
  (52, 6),
  (52, -1),
  (56, 1),
  (76, 1),
  (24, -1),
  (28, -1),
  (8, -1),
  (16, -1),
]

///|
/// FR-02. Up to two actions before replacement, expected active button
/// tag (zero if hidden or removed) and label presence. Row 0 is a first
/// mount without replacement. Exercise every event before success and abort.
let attachments : Array[(Int32, Int32, Int32, Int32)] = [
  (0, 0, 3, 1),
  (2, 0, 3, 1),
  (5, 0, 7, 1),
  (6, 0, 0, 1),
  (9, 0, 0, 1),
  (11, 0, 3, 0),
  (5, 6, 0, 1),
  (9, 11, 0, 0),
]

///|
/// FR-03. BMP code point and synthetic advance in eighths of a logical unit.
/// The platform hosts measure the same strings with their own fonts.
let captions : Array[(Int32, Int32)] = [(8203, 0), (8205, 1), (10, 0), (65, 8)]
