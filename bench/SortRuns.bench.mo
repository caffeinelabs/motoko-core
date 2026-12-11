import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat64 "../src/Nat64";
import VarArray "../src/VarArray";
import PRNG "../src/internal/PRNG";

// Runs whose length is a fixed fraction of the array or a fixed number of
// elements, so that the inputs stay the same when a sort changes how long a
// run must be for it to use; and runs one element shorter than
// max(32, n / log2(n)), a length such a sort might use, where log2(n) is
// the number of bits of n (14 at 10,000 elements). A sort that keeps runs
// of n / log2(n) on large arrays only, and of n / 8 below, meets this length
// in the 10,000 and 100,000 columns; SortWorst's "runs one shorter than
// kept" covers n / 8.
module {
  public func init() : Bench.V1 {
    let description = "`VarArray.sortInPlace` on random keys with sorted runs of fixed length, records sorted by `Nat.compare` on their `key` field. `one run of L`: random keys with one sorted run of L elements (random keys, sorted) starting at a third of the array. `runs of L`: random keys sorted in consecutive blocks of L. `runs of n / log2(n) - 1`: blocks of `max(32, n / log2(n)) - 1` elements, where log2(n) is the number of bits of n (7 at 64 elements, 14 at 10,000), one shorter than the runs a sort keeping runs of `n / log2(n)` would keep; that threshold applies to large arrays, so the 10,000 and 100,000 columns are the ones at it. 200 arrays per cell up to 256 elements, 10 at 1,000, 2 at 4,096, one from 10,000.";

    let rng = PRNG.sfc64a();
    rng.init(0x2b2b_2b2b_2b2b_2b2b);
    func next() : Nat = (rng.next() >> 33).toNat();

    // random keys with a[from, from + len) sorted
    func withRun(n : Nat, from : Nat, len : Nat) : [Nat] {
      let a = VarArray.tabulate<Nat>(n, func _ = next());
      let run = a.sliceToArray(from, from + len).sort(Nat.compare);
      for (i in Nat.range(0, len)) a[from + i] := run[i];
      a.toArray()
    };

    // the number of bits of n
    func bits(n : Nat) : Nat {
      var b = 0;
      var m = n;
      while (m > 0) {
        b += 1;
        m /= 2
      };
      b
    };

    func blocks(n : Nat, len : Nat) : [Nat] {
      let a = VarArray.tabulate<Nat>(n, func _ = next());
      var s = 0;
      while (s < n) {
        let e = Nat.min(n, s + len);
        let part = a.sliceToArray(s, e).sort(Nat.compare);
        for (i in Nat.range(0, e - s : Nat)) a[s + i] := part[i];
        s := e
      };
      a.toArray()
    };

    // (name, length of the run for n)
    let fractions : [(Text, Nat -> Nat)] = [
      ("n/24", func n = n / 24),
      ("n/16", func n = n / 16),
      ("n/12", func n = n / 12),
      ("n/10", func n = n / 10),
      ("n/8", func n = n / 8),
      ("n/6", func n = n / 6),
      ("n/4", func n = n / 4),
      ("24", func _ = 24),
      ("40", func _ = 40),
      ("56", func _ = 56)
    ];
    let blockFractions : [(Text, Nat -> Nat)] = [
      ("n/16", func n = n / 16),
      ("n/12", func n = n / 12),
      ("n/8", func n = n / 8),
      ("24", func _ = 24),
      ("40", func _ = 40)
    ];

    func random(n : Nat) : [Nat] = Array.tabulate(n, func _ = next());
    let shapes : [(Text, Nat -> [Nat])] = [("random", random)].concat(
      fractions.map<(Text, Nat -> Nat), (Text, Nat -> [Nat])>(func(name, len) = ("one run of " # name, func n = withRun(n, n / 3, Nat.min(len n, n - n / 3 : Nat))))
    ).concat(
      [("runs of n / log2(n) - 1", func(n : Nat) : [Nat] = blocks(n, Nat.max(32, n / bits(n)) - 1 : Nat))]
    ).concat(
      blockFractions.map<(Text, Nat -> Nat), (Text, Nat -> [Nat])>(func(name, len) = ("runs of " # name, func n = blocks(n, Nat.max(1, len n))))
    );

    let rows = shapes.map(func s = s.0);
    let sizes = [64, 128, 256, 1_000, 4_096, 10_000, 100_000];
    let calls = [200, 200, 200, 10, 2, 1, 1];
    let cols = sizes.map(func n = n.toText());

    type Record = { key : Nat; id : Nat };
    func records(k : [Nat]) : [var Record] = VarArray.tabulate(k.size(), func i = { key = k[i]; id = i });
    let inputs = Array.tabulate(rows.size(), func r = Array.tabulate(sizes.size(), func c = Array.tabulate(calls[c], func _ = records(shapes[r].1(sizes[c])))));

    func byKey(a : Record, b : Record) : { #less; #equal; #greater } = Nat.compare(a.key, b.key);

    Bench.V1(
      { name = "Sorting runs of fixed length"; description; rows; cols },
      func(r, c) {
        for (a in inputs[r][c].values()) a.sortInPlace(byKey)
      }
    )
  }
}
