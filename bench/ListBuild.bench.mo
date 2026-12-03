import Bench "mo:bench";

import List "../src/List";
import Nat "../src/Nat";
import PureList "../src/pure/List";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  public func init() : Bench.Bench {
    let bench = Bench.Bench();

    bench.name("List builders");
    bench.description("Functions that build a new List, or rebuild one in place: constructors, conversions to a List, `map` and `filter` and their variants, appends, and shrinking. Each cell makes one call that builds or rebuilds a List of the given size. Rows that change a List get their own List, built before the measurement. The `VarArray.tabulate` row builds a mutable array of the same size, for comparison. `flatten` and `join` of other shapes are in ListFlatten.");

    bench.rows([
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
    ]);
    bench.cols([
      "1_000",
      "100_000"
    ]);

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

    bench.runner(
      func(row, col) {
        let { list; array; varArray; pure; nested; toTruncate; toRetain; toDeduplicate } = switch col {
          case "1_000" small;
          case "100_000" large;
          case _ Runtime.unreachable()
        };
        let n = list.size();
        switch row {
          case "tabulate" ignore List.tabulate(n, func i = i);
          case "fromArray" ignore List.fromArray(array);
          case "fromVarArray" ignore List.fromVarArray(varArray);
          case "repeat" ignore List.repeat(0, n);
          case "addRepeat (to empty)" List.empty<Nat>().addRepeat(0, n);
          case "fromIter" ignore List.fromIter(Nat.range(0, n));
          case "addAll (to empty)" List.empty<Nat>().addAll(Nat.range(0, n));
          case "append (to empty)" List.empty<Nat>().append(list);
          case "fromPure" ignore List.fromPure(pure);
          case "clone" ignore list.clone();
          case "map" ignore list.map(func x = x + 1);
          case "mapEntries" ignore list.mapEntries(func(x, i) = x + i);
          case "mapResult" ignore list.mapResult<Nat, Nat, ()>(func x = #ok x);
          case "filter (keep half)" ignore list.filter(func x = x % 2 == 0);
          case "filterMap (keep half)" ignore list.filterMap(func x = if (x % 2 == 0) ?x else null);
          case "flatMap (one each)" ignore list.flatMap(func x = Nat.range(x, x + 1));
          case "reverse" ignore list.reverse();
          case "flatten (rows of 100)" ignore nested.flatten();
          case "join (rows of 100)" ignore nested.values().join();
          case "truncate (to half)" toTruncate.truncate(n / 2);
          case "retain (keep half)" toRetain.retain(func x = x % 2 == 0);
          case "deduplicate (pairs)" toDeduplicate.deduplicate(Nat.equal);
          case "VarArray.tabulate (baseline)" ignore VarArray.tabulate(n, func i = i);
          case _ Runtime.unreachable()
        }
      }
    );

    bench
  }
}
