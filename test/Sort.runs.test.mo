// @testmode wasi

// Stability around the lengths of sorted runs at which a sort that keeps
// them may change what it does, at every size from 17 to 300. A file of its
// own, as a wasi test never frees what it allocates; the checks are in
// shared/SortChecks.mo.

import Array "../src/Array";
import Nat "../src/Nat";
import VarArray "../src/VarArray";
import { test } "mo:test";
import { type E; Random; byKey; runThreshold; checkStableSort } "shared/SortChecks";

test(
  "runs just shorter and longer than runThreshold(n), at every size from 17 to 300",
  func() {
    // Runs of threshold - 1, threshold and threshold + 1 elements, and of
    // 1.5 * threshold and one less. Each is ascending with ties, strictly
    // descending or descending with ties, and starts the array, sits in the
    // middle, or starts threshold / 2 + 1 elements in, behind random keys.
    // The other keys are random and tie with the run's. Only
    // VarArray.sortInPlace, whose sort every other sort but Array.sort runs,
    // and Array.sort are checked: Sort.test.mo and Sort.sizes.test.mo check
    // that the others make the same comparisons.
    let random = Random(11);
    let sizes = Array.tabulate(284, func i = i + 17).concat([511, 1_000, 4_097, 8_191]);
    for (n in sizes.values()) {
      let threshold = runThreshold(n);
      for (len in [(threshold - 1 : Nat), threshold, threshold + 1, (3 * threshold / 2 - 1 : Nat), 3 * threshold / 2].values()) {
        if (len <= n) {
          for (at in [0, (n - len : Nat) / 2, threshold / 2 + 1].values()) {
            if (at + len <= n) {
              let context = "size " # n.toText() # ", run of " # len.toText() # " at " # at.toText();
              func check(shape : Text, run : Nat -> Nat) {
                let input = Array.tabulate(n, func i = (if (i >= at and i < at + len) run(i - at) else random.below(len / 2 + 2), i));
                let inPlace = input.toVarArray<E>();
                inPlace.sortInPlace(byKey);
                checkStableSort(context # ", " # shape # ", VarArray.sortInPlace", input, inPlace.toArray());
                checkStableSort(context # ", " # shape # ", Array.sort", input, input.sort(byKey))
              };
              check("ascending with ties", func j = j / 2);
              check("strictly descending", func j = len - j);
              check("descending with ties", func j = (len - j : Nat) / 2)
            }
          }
        }
      }
    }
  }
)
