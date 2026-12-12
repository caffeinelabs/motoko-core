import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat32 "../src/Nat32";
import Nat64 "../src/Nat64";
import Text "../src/Text";
import VarArray "../src/VarArray";
import PRNG "../src/internal/PRNG";

module {
  public func init() : Bench.V1 {
    let description = "`VarArray.sortInPlace` with three compares of increasing cost, on the same keys in the same order: `Nat32.compare` on `Nat32` keys; `Nat.compare` on the `key` field of a record, as in a typical `func (a, b) = Nat.compare(a.key, b.key)`; and `Text.compare` on keys like `item-0004294967` (`item-` and 10 digits, so that their order is that of the numbers). Inputs: random keys; already sorted; sorted with a few random keys appended (2 at 12 and 24 elements, 10 from 1,000); the first 30% sorted and the rest random; and four sorted blocks one after another. The 12 and 24 columns each sort 1,000 different arrays of that size, the others one array. Each cell sorts its own arrays, built before the measurement.";

    let kinds = ["Nat32", "record field", "Text"];
    let shapes = ["random", "sorted", "sorted + few appended", "30% sorted", "4 sorted blocks"];
    let rows = kinds.flatMap(func kind = shapes.map(func shape = kind # ", " # shape).values());
    let cols = ["12 ×1000", "24 ×1000", "1_000", "100_000"];
    let sizes = [12, 24, 1_000, 100_000];
    let calls = [1_000, 1_000, 1, 1];

    let rng = PRNG.sfc64a();
    rng.init(0x5f5f_5f5f_5f5f_5f5f);
    func next() : Nat32 = (rng.next() >> 32).toNat32();

    // the keys of one input of `shape`, as Nat32
    func keys(shape : Nat, n : Nat) : [Nat32] {
      let n32 = Nat32.fromIntWrap(n);
      switch shape {
        case 0 Array.tabulate(n, func _ = next());
        case 1 Array.tabulate(n, func i = Nat32.fromIntWrap(i * 4));
        case 2 {
          let few = if (n < 1_000) 2 else 10;
          Array.tabulate(n, func i = if (i + few < n) Nat32.fromIntWrap(i * 4) else next() % (4 * n32))
        };
        case 3 {
          let p = n * 30 / 100;
          Array.tabulate(n, func i = if (i < p) Nat32.fromIntWrap(i * (2 ** 32) / p) else next())
        };
        case _ {
          let block = (n + 3) / 4;
          Array.tabulate(n, func i = Nat32.fromIntWrap((i % block) * 4 + i / block))
        }
      }
    };

    func padded(key : Nat32) : Text {
      var digits = key.toNat().toText();
      while (digits.size() < 10) digits := "0" # digits;
      "item-" # digits
    };

    type Record = { key : Nat; id : Nat };

    // inputs[shape][col][call] as Nat32 keys; each kind gets its own arrays
    let inputs = Array.tabulate(shapes.size(), func s = Array.tabulate(sizes.size(), func c = Array.tabulate(calls[c], func _ = keys(s, sizes[c]))));
    let nat32s = inputs.map(func byCol = byCol.map(func byCall = byCall.map(func a = a.toVarArray())));
    let records = inputs.map(func byCol = byCol.map(func byCall = byCall.map(func a = VarArray.tabulate<Record>(a.size(), func i = { key = a[i].toNat(); id = i }))));
    let texts = inputs.map(func byCol = byCol.map(func byCall = byCall.map(func a = VarArray.tabulate(a.size(), func i = padded(a[i])))));

    func byKey(a : Record, b : Record) : { #less; #equal; #greater } = Nat.compare(a.key, b.key);

    Bench.V1(
      { name = "Sorting with compares of different cost"; description; rows; cols },
      func(r, c) {
        let s = r % shapes.size();
        // one loop per kind, so that every row pays the same loop overhead
        switch (r / shapes.size()) {
          case 0 for (a in nat32s[s][c].values()) a.sortInPlace(Nat32.compare);
          case 1 for (a in records[s][c].values()) a.sortInPlace(byKey);
          case _ for (a in texts[s][c].values()) a.sortInPlace(Text.compare)
        }
      }
    )
  }
}
