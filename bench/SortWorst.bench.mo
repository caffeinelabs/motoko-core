import Bench "mo:bench-helper";

import Array "../src/Array";
import Nat "../src/Nat";
import Nat64 "../src/Nat64";
import VarArray "../src/VarArray";
import PRNG "../src/internal/PRNG";

module {
  public func init() : Bench.V1 {
    let description = "`VarArray.sortInPlace` on the inputs that cost it the most, records sorted by `Nat.compare` on their `key` field. Random keys; the worst case of the top-down merge sort, where every merge alternates between its halves to the end and every leaf of at most 8 elements is reversed; sorted runs one element shorter than the runs a natural merge sort would keep (`max(9, n / 4) - 1` below 64 elements, `max(32, n / 8) - 1` below 8,192, and `n / log2(n) - 1` from 8,192 on, where log2(n) is the number of bits of n), which such a sort reads to the end of before it gives up on them; and four sorted blocks one after another. Up to 256 elements each cell sorts 1,000 different arrays, at 1,000 elements 10, at 100,000 one. Each cell sorts its own arrays, built before the measurement.";

    let rng = PRNG.sfc64a();
    rng.init(0x5f5f_5f5f_5f5f_5f5f);
    func next() : Nat = (rng.next() >> 33).toNat();

    // the length of the shortest run that a natural merge sort keeps:
    // max(9, n / 4) below 64 elements, max(32, n / 8) below 8,192, and
    // n / log2(n) from 8,192 on, log2(n) being the number of bits of n
    func longRun(n : Nat) : Nat {
      if (n < 64) return Nat.max(9, n / 4);
      if (n < 8_192) return Nat.max(32, n / 8);
      var bits = 0;
      var m = n;
      while (m > 0) {
        bits += 1;
        m /= 2
      };
      n / bits
    };

    // `vals`, sorted, arranged so that the merge sort makes the most
    // comparisons: dealt alternately to the two halves (lower half n / 2),
    // starting with the larger one, and each leaf reversed
    func worst(vals : [Nat]) : [Nat] {
      let n = vals.size();
      if (n <= 8) return Array.tabulate(n, func i = vals[n - 1 - i : Nat]);
      let l = n / 2;
      let r = n - l : Nat;
      let left = VarArray.repeat<Nat>(0, l);
      let right = VarArray.repeat<Nat>(0, r);
      var li = 0;
      var ri = 0;
      var takeRight = r > l;
      for (v in vals.values()) {
        if ((takeRight and ri < r) or li == l) {
          right[ri] := v;
          ri += 1
        } else {
          left[li] := v;
          li += 1
        };
        takeRight := not takeRight
      };
      worst(left.toArray()).concat(worst(right.toArray()))
    };

    // random keys, sorted in blocks of `len`
    func blocks(n : Nat, len : Nat) : [Nat] {
      let a = VarArray.tabulate<Nat>(n, func _ = next());
      var s = 0;
      while (s < n) {
        let e = Nat.min(n, s + len);
        let part = a.sliceToArray(s, e).sort(Nat.compare);
        var i = 0;
        while (i < part.size()) {
          a[s + i] := part[i];
          i += 1
        };
        s := e
      };
      a.toArray()
    };

    let rows = ["random", "merge sort worst case", "runs one shorter than kept", "4 sorted blocks"];
    func keys(row : Nat, n : Nat) : [Nat] = switch row {
      case 0 Array.tabulate(n, func _ = next());
      case 1 worst(Array.tabulate(n, func i = i));
      case 2 blocks(n, longRun(n) - 1 : Nat);
      case _ blocks(n, (n + 3) / 4)
    };

    let sizes = [17, 32, 63, 64, 100, 128, 256, 1_000, 100_000];
    let calls = [1_000, 1_000, 1_000, 1_000, 1_000, 1_000, 1_000, 10, 1];
    let cols = sizes.map(func n = n.toText());

    type Record = { key : Nat; id : Nat };
    func records(k : [Nat]) : [var Record] = VarArray.tabulate(k.size(), func i = { key = k[i]; id = i });
    let inputs = Array.tabulate(rows.size(), func r = Array.tabulate(sizes.size(), func c = Array.tabulate(calls[c], func _ = records(keys(r, sizes[c])))));

    func byKey(a : Record, b : Record) : { #less; #equal; #greater } = Nat.compare(a.key, b.key);

    Bench.V1(
      { name = "Sorting the costliest inputs"; description; rows; cols },
      func(r, c) {
        for (a in inputs[r][c].values()) a.sortInPlace(byKey)
      }
    )
  }
}
