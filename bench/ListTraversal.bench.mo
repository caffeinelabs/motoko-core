import Bench "mo:bench";

import List "../src/List";
import Nat "../src/Nat";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  public func init() : Bench.Bench {
    let bench = Bench.Bench();

    bench.name("List traversals");
    bench.description("Functions that read every element of a List, or every element of a range, without building a new List: iterators, folds, searches that find nothing, comparisons, conversions to arrays, and updates in place. Each cell makes one call that covers a List of the given size. Rows that change a List get their own List, built before the measurement. The `VarArray values` row iterates over a mutable array of the same size, for comparison.");

    bench.rows([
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
    ]);
    bench.cols([
      "1_000",
      "100_000"
    ]);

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

    bench.runner(
      func(row, col) {
        let { list; copy; toMap; toFill; toReverse; toSort; array } = switch col {
          case "1_000" small;
          case "100_000" large;
          case _ Runtime.unreachable()
        };
        let n = list.size();
        switch row {
          case "values" for (_ in list.values()) {};
          case "enumerate" for (_ in list.enumerate()) {};
          case "reverseValues" for (_ in list.reverseValues()) {};
          case "reverseEnumerate" for (_ in list.reverseEnumerate()) {};
          case "range (iterate all)" for (_ in list.range(0, n)) {};
          case "reader (read all)" {
            let next = list.reader(0);
            var i = 0;
            while (i < n) { ignore next(); i += 1 }
          };
          case "forEach" list.forEach(func _ = ());
          case "forEachEntry" list.forEachEntry(func(_, _) = ());
          case "reverseForEach" list.reverseForEach(func _ = ());
          case "reverseForEachEntry" list.reverseForEachEntry(func(_, _) = ());
          case "forEachInRange (all)" list.forEachInRange(func _ = (), 0, n);
          // the accumulators count, so they stay small Nats: a sum of the
          // elements would measure bignum arithmetic
          case "foldLeft" ignore list.foldLeft(0, func(a, _) = a + 1);
          case "foldRight" ignore list.foldRight(0, func(_, a) = a + 1);
          case "all" ignore list.all(func x = x < n);
          case "any (not found)" ignore list.any(func x = x >= n);
          case "find (not found)" ignore list.find(func x = x >= n);
          case "findIndex (not found)" ignore list.findIndex(func x = x >= n);
          case "findLastIndex (not found)" ignore list.findLastIndex(func x = x >= n);
          case "nextIndexOf (not found)" ignore list.nextIndexOf(Nat.equal, n, 0);
          case "prevIndexOf (not found)" ignore list.prevIndexOf(Nat.equal, n, n);
          case "max" ignore list.max(Nat.compare);
          case "min" ignore list.min(Nat.compare);
          case "isSorted" ignore list.isSorted(Nat.compare);
          case "equal" ignore list.equal(copy, Nat.equal);
          case "compare" ignore list.compare(copy, Nat.compare);
          case "toText" ignore list.toText(Nat.toText);
          case "toArray" ignore list.toArray();
          case "toVarArray" ignore list.toVarArray();
          case "sliceToArray (all)" ignore list.sliceToArray(0, n);
          case "sliceToVarArray (all)" ignore list.sliceToVarArray(0, n);
          case "toPure" ignore list.toPure();
          case "mapInPlace" toMap.mapInPlace(func x = x);
          case "fill" toFill.fill(0);
          case "reverseInPlace" toReverse.reverseInPlace();
          case "sortInPlace (sorted)" toSort.sortInPlace(Nat.compare);
          case "VarArray values (baseline)" for (_ in array.values()) {};
          case _ Runtime.unreachable()
        }
      }
    );

    bench
  }
}
