import Bench "mo:bench-helper";

import List "../src/List";
import PureList "../src/pure/List";
import Runtime "../src/Runtime";

module {
  public func init() : Bench.V1 {
    let name = "List vs. pure/List for creating known-size arrays";
    let description = "Performance comparison between List and pure/List for creating a new array.";

    let rows = [
      "List",
      "pure/List"
    ];
    let cols = [
      "0 (baseline)",
      "1",
      "5",
      "10",
      "100 (for loop)"
    ];

    Bench.V1(
      { name; description; rows; cols },
      func(ri, ci) {
        switch ri {
          case 0 {
            switch ci {
              case 0 {
                let list = List.empty<Nat>();
                ignore list.toArray()
              };
              case 1 {
                let list = List.empty<Nat>();
                list.add(0);
                ignore list.toArray()
              };
              case 2 {
                let list = List.empty<Nat>();
                list.add(0);
                list.add(1);
                list.add(2);
                list.add(3);
                list.add(4);
                ignore list.toArray()
              };
              case 3 {
                let list = List.empty<Nat>();
                list.add(0);
                list.add(1);
                list.add(2);
                list.add(3);
                list.add(4);
                list.add(5);
                list.add(6);
                list.add(7);
                list.add(8);
                list.add(9);
                ignore list.toArray()
              };
              case 4 {
                let list = List.empty<Nat>();
                var i = 0;
                while (i < 100) {
                  list.add(i);
                  i += 1
                };
                ignore list.toArray()
              };
              case _ Runtime.unreachable()
            }
          };
          case 1 {
            switch ci {
              case 0 {
                let list = PureList.empty<Nat>();
                ignore list.toArray()
              };
              case 1 {
                var list = PureList.empty<Nat>();
                list := ?(0, list);
                ignore list.toArray()
              };
              case 2 {
                var list = PureList.empty<Nat>();
                list := ?(4, list);
                list := ?(3, list);
                list := ?(2, list);
                list := ?(1, list);
                list := ?(0, list);
                ignore list.toArray()
              };
              case 3 {
                var list = PureList.empty<Nat>();
                list := ?(9, list);
                list := ?(8, list);
                list := ?(7, list);
                list := ?(6, list);
                list := ?(5, list);
                list := ?(4, list);
                list := ?(3, list);
                list := ?(2, list);
                list := ?(1, list);
                list := ?(0, list);
                ignore list.toArray()
              };
              case 4 {
                var list = PureList.empty<Nat>();
                var i = 0;
                while (i < 100) {
                  list := ?(i, list);
                  i += 1
                };
                ignore list.toArray()
              };
              case _ Runtime.unreachable()
            }
          };
          case _ Runtime.unreachable()
        }
      }
    )
  }
}
