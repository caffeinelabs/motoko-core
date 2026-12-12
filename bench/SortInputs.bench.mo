import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat32 "../src/Nat32";
import Nat64 "../src/Nat64";
import VarArray "../src/VarArray";
import PRNG "../src/internal/PRNG";

module {
  public func init() : Bench.V1 {
    let schema : Bench.Schema = {
      name = "VarArray.sortInPlace by input";
      description = "`VarArray.sortInPlace` on records `{ key : Nat; id : Nat }` with `func (a, b) = Nat.compare(a.key, b.key)`, on inputs of different shapes: random keys, already sorted, sorted with 10 random keys appended (a sorted array after a few additions), reversed, reversed with one larger key appended, the first 70%, 30%, 15% or 5% sorted and the rest random, 8 distinct keys, all keys equal, four sorted blocks one after another, a sorted array whose middle 10% is random, a sorted array with one key in the middle changed, and descending keys in pairs of equal ones (so not strictly descending). Each cell sorts its own array, built before the measurement.";
      rows = [
        "random",
        "sorted",
        "sorted + 10 appended",
        "reversed",
        "reversed + 1 larger",
        "70% sorted",
        "30% sorted",
        "15% sorted",
        "5% sorted",
        "8 distinct keys",
        "all equal",
        "4 sorted blocks",
        "sorted, random middle 10%",
        "sorted, 1 changed in the middle",
        "descending with ties"
      ];
      cols = ["1_000", "100_000"]
    };
    let sizes = [1_000, 100_000];

    // The elements are records sorted by a field, as most callers sort:
    // moving one stores a pointer, and compare reads the field of each.
    type Record = { key : Nat; id : Nat };
    func byKey(a : Record, b : Record) : { #less; #equal; #greater } = Nat.compare(a.key, b.key);

    let rng = PRNG.sfc64a();
    rng.init(0x5f5f_5f5f_5f5f_5f5f);
    func random(bound : Nat64) : Nat32 = (rng.next() % bound).toNat32();

    // the first `percent`% of n ascending, the rest random keys
    func sortedPrefix(n : Nat, percent : Nat) : [var Nat32] {
      let p = n * percent / 100;
      VarArray.tabulate(n, func i = if (i < p) Nat32.fromIntWrap(i * (2 ** 32) / p) else random(2 ** 32))
    };

    func input(row : Nat, n : Nat) : [var Nat32] {
      let size32 = Nat32.fromIntWrap(n);
      switch row {
        case 0 VarArray.tabulate(n, func _ = random(2 ** 32));
        case 1 VarArray.tabulate(n, func i = Nat32.fromIntWrap(i));
        case 2 VarArray.tabulate(n, func i = if (i + 10 < n) Nat32.fromIntWrap(i) else random(size32.toNat64()));
        case 3 VarArray.tabulate(n, func i = size32 -% Nat32.fromIntWrap(i));
        case 4 VarArray.tabulate(n, func i = if (i + 1 < n) size32 -% Nat32.fromIntWrap(i) else size32 +% 1);
        case 5 sortedPrefix(n, 70);
        case 6 sortedPrefix(n, 30);
        case 7 sortedPrefix(n, 15);
        case 8 sortedPrefix(n, 5);
        case 9 VarArray.tabulate(n, func _ = random(8));
        case 10 VarArray.repeat<Nat32>(7, n);
        // four sorted lists one after another, as after concatenating them
        case 11 VarArray.tabulate(n, func i = Nat32.fromIntWrap((i % (n / 4)) * 4 + (i * 4 / n)));
        case 12 VarArray.tabulate(n, func i = if (i >= n * 45 / 100 and i < n * 55 / 100) random(size32.toNat64()) else Nat32.fromIntWrap(i));
        // a sorted array after one key was updated in place
        case 13 VarArray.tabulate(n, func i = if (i == n / 2) Nat32.fromIntWrap(n / 4) else Nat32.fromIntWrap(i));
        case _ VarArray.tabulate(n, func i = Nat32.fromIntWrap((n - i) / 2))
      }
    };

    // one array per cell, sorted in place by that cell only
    let inputs = Array.tabulate(schema.rows.size(), func row = sizes.map(func n = input(row, n).mapEntries<Nat32, Record>(func(k, i) = { key = k.toNat(); id = i })));

    Bench.V1(schema, func(r, c) = inputs[r][c].sortInPlace(byKey))
  }
}
