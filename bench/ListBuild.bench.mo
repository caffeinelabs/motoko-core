import Bench "mo:bench-helper";

import List "../src/List";
import Nat "../src/Nat";
import PureList "../src/pure/List";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  public func init() : Bench.V1 {
    let name = "List builders";
    let description = "Functions that build a new List, or rebuild one in place: constructors, conversions to a List, `map` and `filter` and their variants, appends, and shrinking. Each cell makes one call that builds or rebuilds a List of the given size. Rows that change a List get their own List, built before the measurement. The `VarArray.tabulate` row builds a mutable array of the same size, for comparison. `flatten` and `join` of other shapes are in ListFlatten.";

    let rows = [
      "tabulate",
      "fromArray",
      "fromVarArray",
      "repeat",
      "addRepeat (to empty)",
      "fromIter",
      "addAll (to empty)",
      "append (to empty)",
      "fromPure",
      "clone",
      "map",
      "mapEntries",
      "mapResult",
      "filter (keep half)",
      "filterMap (keep half)",
      "flatMap (one each)",
      "reverse",
      "flatten (rows of 100)",
      "join (rows of 100)",
      "truncate (to half)",
      "retain (keep half)",
      "deduplicate (pairs)",
      "VarArray.tabulate (baseline)"
    ];
    let cols = [
      "1_000",
      "100_000"
    ];

    // inputs are built once, outside the measured runner; each cell runs once
    func make(n : Nat) : List.List<Nat> = List.tabulate(n, func i = i);
    func inputs(n : Nat) : {
      list : List.List<Nat>;
      array : [Nat];
      varArray : [var Nat];
      pure : PureList.List<Nat>;
      nested : List.List<List.List<Nat>>;
      toTruncate : List.List<Nat>;
      toRetain : List.List<Nat>;
      toDeduplicate : List.List<Nat>
    } = {
      list = make(n);
      array = make(n).toArray();
      varArray = make(n).toVarArray();
      pure = make(n).toPure();
      nested = List.tabulate(n / 100, func _ = make(100));
      toTruncate = make(n);
      toRetain = make(n);
      toDeduplicate = List.tabulate(n, func i = i / 2)
    };
    let small = inputs(1_000);
    let large = inputs(100_000);

    Bench.V1(
      { name; description; rows; cols },
      func(ri, ci) {
        let { list; array; varArray; pure; nested; toTruncate; toRetain; toDeduplicate } = switch ci {
          case 0 small;
          case 1 large;
          case _ Runtime.unreachable()
        };
        let n = list.size();
        switch ri {
          case 0 ignore List.tabulate(n, func i = i);
          case 1 ignore List.fromArray(array);
          case 2 ignore List.fromVarArray(varArray);
          case 3 ignore List.repeat(0, n);
          case 4 List.empty<Nat>().addRepeat(0, n);
          case 5 ignore List.fromIter(Nat.range(0, n));
          case 6 List.empty<Nat>().addAll(Nat.range(0, n));
          case 7 List.empty<Nat>().append(list);
          case 8 ignore List.fromPure(pure);
          case 9 ignore list.clone();
          case 10 ignore list.map(func x = x + 1);
          case 11 ignore list.mapEntries(func(x, i) = x + i);
          case 12 ignore list.mapResult<Nat, Nat, ()>(func x = #ok x);
          case 13 ignore list.filter(func x = x % 2 == 0);
          case 14 ignore list.filterMap(func x = if (x % 2 == 0) ?x else null);
          case 15 ignore list.flatMap(func x = Nat.range(x, x + 1));
          case 16 ignore list.reverse();
          case 17 ignore nested.flatten();
          case 18 ignore nested.values().join();
          case 19 toTruncate.truncate(n / 2);
          case 20 toRetain.retain(func x = x % 2 == 0);
          case 21 toDeduplicate.deduplicate(Nat.equal);
          case 22 ignore VarArray.tabulate(n, func i = i);
          case _ Runtime.unreachable()
        }
      }
    )
  }
}
