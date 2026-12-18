import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat32 "../src/Nat32";
import Nat64 "../src/Nat64";
import PRNG "../src/internal/PRNG";

module {
  public func init() : Bench.V1 {
    let schema : Bench.Schema = {
      name = "Array.sort by input";
      description = "`Array.sort` on records `{ key : Nat; id : Nat }` with `func (a, b) = Nat.compare(a.key, b.key)`, on inputs of different shapes: random keys, already sorted, reversed, descending with ties (so not strictly), reversed with one larger key appended, sorted with one smaller key appended, and sorted with 10 random keys appended. The input is immutable, so it is built once, before the measurement.";
      rows = [
        "random",
        "sorted",
        "reversed",
        "descending with ties",
        "reversed + 1 larger",
        "sorted + 1 smaller",
        "sorted + 10 random appended"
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

    func input(row : Nat, n : Nat) : [Nat32] {
      let size32 = Nat32.fromIntWrap(n);
      switch row {
        case 0 Array.tabulate(n, func _ = random(2 ** 32));
        case 1 Array.tabulate(n, func i = Nat32.fromIntWrap(i));
        case 2 Array.tabulate(n, func i = size32 -% Nat32.fromIntWrap(i));
        case 3 Array.tabulate(n, func i = Nat32.fromIntWrap((n - i) / 2));
        case 4 Array.tabulate(n, func i = if (i + 1 < n) size32 -% Nat32.fromIntWrap(i) else size32 +% 1);
        case 5 Array.tabulate(n, func i = if (i + 1 < n) Nat32.fromIntWrap(i + 1) else (0 : Nat32));
        case _ Array.tabulate(n, func i = if (i + 10 < n) Nat32.fromIntWrap(i) else random(n.toNat64()))
      }
    };

    let inputs = Array.tabulate(schema.rows.size(), func row = sizes.map(func n = input(row, n).mapEntries(func(k, i) = { key = k.toNat(); id = i })));

    Bench.V1(schema, func(r, c) = ignore inputs[r][c].sort(byKey))
  }
}
