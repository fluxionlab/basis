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
let mixed_faults : Array[(Int, Int)] = [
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
