import Bench "mo:bench-helper";

import List "../src/List";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  public func init() : Bench.V1 {
    let name = "List point operations";
    let description = "Operations on one position of a List: `at`, `get`, `put`, `size`, `add` and `removeLast`, each called once per element of a List of the given size. The `loop` row is the bare loop: subtract it to get the cost of the operations. The `VarArray` rows do the same on a mutable array, for comparison. Rows that change a List get their own List, built before the measurement.";

    let rows = [
      "loop",
      "at",
      "get",
      "get (out of range)",
      "put",
      "size",
      "add",
      "removeLast",
      "VarArray read (baseline)",
      "VarArray write (baseline)"
    ];
    let cols = [
      "1_000",
      "100_000"
    ];

    // inputs are built once, outside the measured runner; each cell runs once
    func make(n : Nat) : List.List<Nat> = List.tabulate(n, func i = i);
    let small = make(1_000);
    let large = make(100_000);
    let smallToPut = make(1_000);
    let largeToPut = make(100_000);
    let smallToRemove = make(1_000);
    let largeToRemove = make(100_000);
    let smallArray = VarArray.tabulate<Nat>(1_000, func i = i);
    let largeArray = VarArray.tabulate<Nat>(100_000, func i = i);

    Bench.V1(
      { name; description; rows; cols },
      func(ri, ci) {
        let (list, toPut, toRemove, array) = switch ci {
          case 0 (small, smallToPut, smallToRemove, smallArray);
          case 1 (large, largeToPut, largeToRemove, largeArray);
          case _ Runtime.unreachable()
        };
        let n = list.size();
        switch ri {
          case 0 {
            var i = 0;
            while (i < n) { i += 1 }
          };
          case 1 {
            var i = 0;
            while (i < n) { ignore list.at(i); i += 1 }
          };
          case 2 {
            var i = 0;
            while (i < n) { ignore list.get(i); i += 1 }
          };
          case 3 {
            var i = 0;
            while (i < n) { ignore list.get(n + i); i += 1 }
          };
          case 4 {
            var i = 0;
            while (i < n) { toPut.put(i, i); i += 1 }
          };
          case 5 {
            var i = 0;
            while (i < n) { ignore list.size(); i += 1 }
          };
          case 6 {
            let result = List.empty<Nat>();
            var i = 0;
            while (i < n) { result.add(i); i += 1 }
          };
          case 7 {
            var i = 0;
            while (i < n) { ignore toRemove.removeLast(); i += 1 }
          };
          case 8 {
            var i = 0;
            while (i < n) { ignore array[i]; i += 1 }
          };
          case 9 {
            var i = 0;
            while (i < n) { array[i] := i; i += 1 }
          };
          case _ Runtime.unreachable()
        }
      }
    )
  }
}
