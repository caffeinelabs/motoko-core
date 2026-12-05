import Bench "mo:bench-helper";

import List "../src/List";
import Nat "../src/Nat";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  public func init() : Bench.V1 {
    let name = "List traversals";
    let description = "Functions that read every element of a List, or every element of a range, without building a new List: iterators, folds, searches that find nothing, comparisons, conversions to arrays, and updates in place. Each cell makes one call that covers a List of the given size. Rows that change a List get their own List, built before the measurement. The `VarArray values` row iterates over a mutable array of the same size, for comparison.";

    let rows = [
      "values",
      "enumerate",
      "reverseValues",
      "reverseEnumerate",
      "range (iterate all)",
      "reader (read all)",
      "forEach",
      "forEachEntry",
      "reverseForEach",
      "reverseForEachEntry",
      "forEachInRange (all)",
      "foldLeft",
      "foldRight",
      "all",
      "any (not found)",
      "find (not found)",
      "findIndex (not found)",
      "findLastIndex (not found)",
      "nextIndexOf (not found)",
      "prevIndexOf (not found)",
      "max",
      "min",
      "isSorted",
      "equal",
      "compare",
      "toText",
      "toArray",
      "toVarArray",
      "sliceToArray (all)",
      "sliceToVarArray (all)",
      "toPure",
      "mapInPlace",
      "fill",
      "reverseInPlace",
      "sortInPlace (sorted)",
      "VarArray values (baseline)"
    ];
    let cols = [
      "1_000",
      "100_000"
    ];

    // inputs are built once, outside the measured runner; each cell runs once
    func make(n : Nat) : List.List<Nat> = List.tabulate(n, func i = i);
    func inputs(n : Nat) : {
      list : List.List<Nat>;
      copy : List.List<Nat>;
      toMap : List.List<Nat>;
      toFill : List.List<Nat>;
      toReverse : List.List<Nat>;
      toSort : List.List<Nat>;
      array : [var Nat]
    } = {
      list = make(n);
      copy = make(n);
      toMap = make(n);
      toFill = make(n);
      toReverse = make(n);
      toSort = make(n);
      array = VarArray.tabulate(n, func i = i)
    };
    let small = inputs(1_000);
    let large = inputs(100_000);

    Bench.V1(
      { name; description; rows; cols },
      func(ri, ci) {
        let { list; copy; toMap; toFill; toReverse; toSort; array } = switch ci {
          case 0 small;
          case 1 large;
          case _ Runtime.unreachable()
        };
        let n = list.size();
        switch ri {
          case 0 for (_ in list.values()) {};
          case 1 for (_ in list.enumerate()) {};
          case 2 for (_ in list.reverseValues()) {};
          case 3 for (_ in list.reverseEnumerate()) {};
          case 4 for (_ in list.range(0, n)) {};
          case 5 {
            let next = list.reader(0);
            var i = 0;
            while (i < n) { ignore next(); i += 1 }
          };
          case 6 list.forEach(func _ = ());
          case 7 list.forEachEntry(func(_, _) = ());
          case 8 list.reverseForEach(func _ = ());
          case 9 list.reverseForEachEntry(func(_, _) = ());
          case 10 list.forEachInRange(func _ = (), 0, n);
          // the accumulators count, so they stay small Nats: a sum of the
          // elements would measure bignum arithmetic
          case 11 ignore list.foldLeft(0, func(a, _) = a + 1);
          case 12 ignore list.foldRight(0, func(_, a) = a + 1);
          case 13 ignore list.all(func x = x < n);
          case 14 ignore list.any(func x = x >= n);
          case 15 ignore list.find(func x = x >= n);
          case 16 ignore list.findIndex(func x = x >= n);
          case 17 ignore list.findLastIndex(func x = x >= n);
          case 18 ignore list.nextIndexOf(Nat.equal, n, 0);
          case 19 ignore list.prevIndexOf(Nat.equal, n, n);
          case 20 ignore list.max(Nat.compare);
          case 21 ignore list.min(Nat.compare);
          case 22 ignore list.isSorted(Nat.compare);
          case 23 ignore list.equal(copy, Nat.equal);
          case 24 ignore list.compare(copy, Nat.compare);
          case 25 ignore list.toText(Nat.toText);
          case 26 ignore list.toArray();
          case 27 ignore list.toVarArray();
          case 28 ignore list.sliceToArray(0, n);
          case 29 ignore list.sliceToVarArray(0, n);
          case 30 ignore list.toPure();
          case 31 toMap.mapInPlace(func x = x);
          case 32 toFill.fill(0);
          case 33 toReverse.reverseInPlace();
          case 34 toSort.sortInPlace(Nat.compare);
          case 35 for (_ in array.values()) {};
          case _ Runtime.unreachable()
        }
      }
    )
  }
}
