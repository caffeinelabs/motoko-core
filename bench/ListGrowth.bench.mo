import Bench "mo:bench";

import Array "../src/Array";
import List "../src/List";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";

module {
  // A growable array that doubles its capacity when it is full, the usual
  // alternative to List. Growing copies every element.
  class DoublingArray(capacity : Nat, size : Nat) {
    var data = VarArray.tabulate<?Nat>(capacity, func i = if (i < size) ?i else null);
    var count = size;

    public func add(x : Nat) {
      if (count == data.size()) {
        let old = data;
        data := VarArray.tabulate(2 * old.size(), func i = if (i < count) old[i] else null)
      };
      data[count] := ?x;
      count += 1
    }
  };

  public func init() : Bench.Bench {
    let bench = Bench.Bench();

    bench.name("List worst-case add");
    bench.description("The cost of one `add`, depending on what it has to do. In a List, an `add` usually writes one slot; at the start of a data block it allocates the block, and when the index block is full it also copies the index block. Both are O(sqrt n). A doubling array copies all n elements when it is full. Each cell measures a single `add` into a structure of about the column's size: the first size at or above it where that case happens.");

    bench.rows([
      "List add, typical",
      "List add, new data block",
      "List add, index block grows",
      "doubling array add, typical",
      "doubling array add, grows"
    ]);
    bench.cols([
      "1_000",
      "100_000",
      "1_000_000"
    ]);

    type Case = { #typical; #newDataBlock; #indexBlockGrows };

    // a List of at least `n` elements whose next add is `case_`
    func listBefore(n : Nat, case_ : Case) : List.List<Nat> {
      let list = List.tabulate<Nat>(n, func i = i);
      func ready() : Bool {
        let startsBlock = list.elementIndex == 0;
        let indexBlockFull = list.blockIndex == list.blocks.size();
        switch case_ {
          case (#typical) not startsBlock;
          case (#newDataBlock) startsBlock and not indexBlockFull and list.blocks[list.blockIndex].size() == 0;
          case (#indexBlockGrows) startsBlock and indexBlockFull
        }
      };
      while (not ready()) list.add(0);
      list
    };

    // inputs are built once, outside the measured runner; each cell runs once
    let sizes = [1_000, 100_000, 1_000_000];
    let typical = sizes.map(func n = listBefore(n, #typical));
    let newDataBlock = sizes.map(func n = listBefore(n, #newDataBlock));
    let indexBlockGrows = sizes.map(func n = listBefore(n, #indexBlockGrows));
    let doublingTypical = sizes.map(func n = DoublingArray(2 * n, n));
    let doublingGrows = sizes.map(func n = DoublingArray(n, n));

    bench.runner(
      func(row, col) {
        let c = switch col {
          case "1_000" 0;
          case "100_000" 1;
          case "1_000_000" 2;
          case _ Runtime.unreachable()
        };
        switch row {
          case "List add, typical" typical[c].add(0);
          case "List add, new data block" newDataBlock[c].add(0);
          case "List add, index block grows" indexBlockGrows[c].add(0);
          case "doubling array add, typical" doublingTypical[c].add(0);
          case "doubling array add, grows" doublingGrows[c].add(0);
          case _ Runtime.unreachable()
        }
      }
    );

    bench
  }
}
