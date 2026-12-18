// @testmode wasi

// Every sort is the stable sort, at every size up to 300 and at a few large
// ones, in many shapes. A file of its own, as a wasi test never frees what it
// allocates; the checks are in shared/SortChecks.mo.

import Array "../src/Array";
import Nat "../src/Nat";
import { test; suite } "mo:test";
import { Random; runThreshold; checkAllSorts } "shared/SortChecks";

suite(
  "every sort is the stable sort",
  func() {
    test(
      "every size up to 300 and around powers of two, in several shapes",
      func() {
        let random = Random(7);
        let sizes = Array.tabulate(301, func i = i).concat([511, 512, 513, 1_023, 1_024, 1_025, 4_095, 4_096, 4_097]);
        for (n in sizes.values()) {
          let context = "size " # n.toText();
          checkAllSorts(context # " ascending", Array.tabulate(n, func i = i));
          checkAllSorts(context # " descending", Array.tabulate(n, func i = (n - i : Nat)));
          checkAllSorts(context # " all equal", Array.repeat(5, n));
          checkAllSorts(context # " sawtooth", Array.tabulate(n, func i = i % 7));
          checkAllSorts(context # " two keys", Array.tabulate(n, func _ = random.below(2)));
          checkAllSorts(context # " ten keys", Array.tabulate(n, func _ = random.below(10)));
          checkAllSorts(context # " random", Array.tabulate(n, func _ = random.below(n + 1)));
          // a sorted array with duplicates after some additions, and a
          // descending start that turns
          for (added in [1, 3, 9, n / 4, n / 2, n / 2 + 1].values()) {
            if (added <= n) {
              checkAllSorts(context # " sorted + " # added.toText() # " added", Array.tabulate(n, func i = if (i + added < n) i / 3 else random.below(n / 3 + 1)))
            }
          };
          checkAllSorts(context # " descending, then ascending", Array.tabulate(n, func i = if (i < n / 2) (n - i : Nat) else i));
          // descending with equal neighbours, which a stable sort must keep
          // in their order: ties in pairs, in threes, in groups of random
          // length, after equal keys at the start, and ascending after equal
          // keys at the start
          checkAllSorts(context # " descending with ties in pairs", Array.tabulate(n, func i = (n - i : Nat) / 2));
          checkAllSorts(context # " descending with ties in threes", Array.tabulate(n, func i = (n - i : Nat) / 3));
          let groups = Array.tabulate(n, func _ = random.below(4));
          var key = 4 * n;
          checkAllSorts(context # " descending with random ties", Array.tabulate(n, func i { if (groups[i] == 0) key -= 1; key }));
          checkAllSorts(context # " equal, then descending", Array.tabulate(n, func i = if (i < n / 3) n else (n - i : Nat)));
          checkAllSorts(context # " equal, then ascending", Array.tabulate(n, func i = if (i < n / 3) 0 else i));
          // sorted parts anywhere: sorted blocks of 2, 3 and 7 with keys
          // that tie across blocks, ascending and strictly descending runs of
          // 40 and 100, and a sorted array with a few random keys in the
          // middle
          for (blocks in [2, 3, 7].values()) {
            checkAllSorts(context # " " # blocks.toText() # " sorted blocks", Array.tabulate(n, func i = (i % (n / blocks + 1)) / 2))
          };
          for (run in [40, 100].values()) {
            checkAllSorts(context # " ascending runs of " # run.toText(), Array.tabulate(n, func i = (i % run) / 2));
            checkAllSorts(context # " descending runs of " # run.toText(), Array.tabulate(n, func i = (run - i % run : Nat) + (i / run) % 3));
            checkAllSorts(context # " descending runs with ties of " # run.toText(), Array.tabulate(n, func i = (run - i % run : Nat) / 2 + (i / run) % 3))
          };
          checkAllSorts(context # " sorted with keys inserted in the middle", Array.tabulate(n, func i = if (i % 97 == 50) random.below(n + 1) else i));
          // a sorted or strictly descending prefix of lengths around 9 and
          // n / 8, then random keys that tie with the prefix
          if (n >= 16) for (p in [9, n / 16, (n / 8 - 1 : Nat), n / 8, n / 8 + 1, n / 4, n / 3, (n / 2 - 1 : Nat)].values()) {
            if (p < n) {
              checkAllSorts(context # " ascending prefix of " # p.toText(), Array.tabulate(n, func i = if (i < p) i / 3 else random.below(p / 3 + 1)));
              checkAllSorts(context # " descending prefix of " # p.toText(), Array.tabulate(n, func i = if (i < p) (p - i : Nat) else random.below(p + 2)));
              checkAllSorts(context # " descending prefix with ties of " # p.toText(), Array.tabulate(n, func i = if (i < p) (p - i : Nat) / 2 else random.below(p / 2 + 2)))
            }
          };
          checkAllSorts(context # " descending, then one larger", Array.tabulate(n, func i = if (i + 1 < n) (n - i : Nat) else n + 1))
        }
      }
    )
  }
);

test(
  "every sort is the stable sort from 8,192 elements on",
  func() {
    // Sorted blocks, and descending blocks with ties, of n / 12 elements
    // and of lengths around runThreshold(n), which changes at 8,192; and a
    // sorted array with a random middle tenth.
    let random = Random(17);
    for (n in [8_191, 8_192, 10_000, 40_000].values()) {
      let threshold = runThreshold(n);
      let context = "size " # n.toText();
      for (block in [n / 12, (threshold - 1 : Nat), threshold, threshold + threshold / 2].values()) {
        checkAllSorts(context # " sorted blocks of " # block.toText(), Array.tabulate(n, func i = (i % block) / 2));
        checkAllSorts(context # " descending blocks with ties of " # block.toText(), Array.tabulate(n, func i = (block - i % block : Nat) / 2))
      };
      checkAllSorts(context # " sorted, random middle tenth", Array.tabulate(n, func i = if (i >= n * 45 / 100 and i < n * 55 / 100) random.below(n) else i))
    }
  }
);
