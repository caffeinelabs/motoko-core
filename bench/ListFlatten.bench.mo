import Bench "mo:bench-helper";

import List "../src/List";
import Runtime "../src/Runtime";

module {
  public func init() : Bench.V1 {
    let name = "List.flatten vs. List.join";
    let description = "Flattening a List of Lists with `flatten` and with `join` over its values. Columns are the number of sublists x the size of each sublist.";

    let rows = [
      "flatten",
      "join"
    ];
    // number of sublists x size of each sublist
    let cols = [
      "10 x 10",
      "100 x 100",
      "1000 x 10",
      "10 x 1000"
    ];

    // inputs are built once, outside the measured runner
    func make(outer : Nat, inner : Nat) : List.List<List.List<Nat>> = List.tabulate(outer, func _ = List.tabulate(inner, func j = j));
    let small = make(10, 10);
    let square = make(100, 100);
    let manyShort = make(1000, 10);
    let fewLong = make(10, 1000);

    Bench.V1(
      { name; description; rows; cols },
      func(ri, ci) {
        let lists = switch ci {
          case 0 small;
          case 1 square;
          case 2 manyShort;
          case 3 fewLong;
          case _ Runtime.unreachable()
        };
        switch ri {
          case 0 ignore lists.flatten();
          case 1 ignore lists.values().join();
          case _ Runtime.unreachable()
        }
      }
    )
  }
}
