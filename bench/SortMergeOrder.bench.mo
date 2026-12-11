import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat64 "../src/Nat64";
import VarArray "../src/VarArray";
import PRNG "../src/internal/PRNG";

// Sorted runs of very different lengths next to each other, where the
// order in which a natural merge sort merges the runs it keeps matters
// most: a long run among shorter ones, at the start or at the end, and runs
// that halve or double in length. Runs of equal length are the control,
// where every reasonable order costs the same.
module {
  public func init() : Bench.V1 {
    let description = "`VarArray.sortInPlace` on arrays made of sorted runs of different lengths, one after another, records sorted by `Nat.compare` on their `key` field. Each run holds random keys, sorted, so the runs interleave when merged. `n/2, then 4 × n/8`: a run of half the array followed by four runs of an eighth; `halving`: runs of n/2, n/4, n/8, n/16 and n/16; `doubling`: the same in reverse order. A sort that keeps runs of at least `max(32, n / 8)` elements, or `n / log2(n)` from 8,192 elements on (log2(n) being the number of bits of n, 17 at 100,000), keeps the runs of n/8 at every size here, and those of n/16 at 100,000 only. 100 arrays per cell at 256 elements, 10 at 1,000, one from 10,000.";

    let rng = PRNG.sfc64a();
    rng.init(0x3c3c_3c3c_3c3c_3c3c);
    func next() : Nat = (rng.next() >> 33).toNat();

    // random keys, sorted in consecutive runs of the given lengths (as
    // fractions of n: numerator, denominator); the last run takes the rest
    func runs(n : Nat, parts : [(Nat, Nat)]) : [Nat] {
      let a = VarArray.tabulate<Nat>(n, func _ = next());
      var s = 0;
      for (k in Nat.range(0, parts.size())) {
        let (num, den) = parts[k];
        let e = if (k + 1 == parts.size()) n else Nat.min(n, s + n * num / den);
        let part = a.sliceToArray(s, e).sort(Nat.compare);
        for (i in Nat.range(0, e - s : Nat)) a[s + i] := part[i];
        s := e
      };
      a.toArray()
    };

    let eighths = [(1, 8), (1, 8), (1, 8), (1, 8)];
    let sixteenths = [(1, 16), (1, 16), (1, 16), (1, 16), (1, 16), (1, 16), (1, 16), (1, 16)];
    let shapes : [(Text, [(Nat, Nat)])] = [
      ("n/2, then 4 × n/8", [(1, 2)].concat(eighths)),
      ("4 × n/8, then n/2", eighths.concat([(1, 2)])),
      ("n/2, then 8 × n/16", [(1, 2)].concat(sixteenths)),
      ("8 × n/16, then n/2", sixteenths.concat([(1, 2)])),
      ("3n/4, then 4 × n/16", [(3, 4), (1, 16), (1, 16), (1, 16), (1, 16)]),
      ("halving", [(1, 2), (1, 4), (1, 8), (1, 16), (1, 16)]),
      ("doubling", [(1, 16), (1, 16), (1, 8), (1, 4), (1, 2)]),
      ("8 × n/8", eighths.concat(eighths)),
      ("16 × n/16", sixteenths.concat(sixteenths))
    ];

    let rows = ["random"].concat(shapes.map(func s = s.0));
    let sizes = [256, 1_000, 10_000, 100_000];
    let calls = [100, 10, 1, 1];
    let cols = sizes.map(func n = n.toText());

    func keys(row : Nat, n : Nat) : [Nat] = if (row == 0) Array.tabulate(n, func _ = next()) else runs(n, shapes[row - 1].1);

    type Record = { key : Nat; id : Nat };
    func records(k : [Nat]) : [var Record] = VarArray.tabulate(k.size(), func i = { key = k[i]; id = i });
    let inputs = Array.tabulate(rows.size(), func r = Array.tabulate(sizes.size(), func c = Array.tabulate(calls[c], func _ = records(keys(r, sizes[c])))));

    func byKey(a : Record, b : Record) : { #less; #equal; #greater } = Nat.compare(a.key, b.key);

    Bench.V1(
      { name = "Merging runs of different lengths"; description; rows; cols },
      func(r, c) {
        for (a in inputs[r][c].values()) a.sortInPlace(byKey)
      }
    )
  }
}
