// Helpers shared by the List tests: the structural invariant check, the
// list sizes and positions at data block boundaries, an array oracle, and
// a small deterministic pseudo-random generator.

import Array "../../src/Array";
import List "../../src/List";
import Nat "../../src/Nat";
import Nat32 "../../src/Nat32";
import Nat64 "../../src/Nat64";
import Option "../../src/Option";
import VarArray "../../src/VarArray";
import Runtime "../../src/Runtime";
import { expect } "mo:test";

module {
  /// The first broken internal invariant of `list`, or `null` if it is
  /// valid. These are the invariants described in the implementation notes
  /// at the top of test/List.internals.test.mo:
  /// - the index block length is a power of two or three times one, and
  ///   at least `blockIndex >= 1`,
  /// - `elementIndex` is less than the size of data block `blockIndex`,
  /// - every allocated data block has its canonical size, and every data
  ///   block before the insertion point is allocated,
  /// - exactly the slots before the insertion point hold elements,
  /// - at most the data block at the insertion point and the next one are
  ///   partly empty,
  /// - adding and removing an element goes to the insertion point.
  public func invariantError(list : List.List<Nat>) : ?Text {
    let blocks = list.blocks;
    let blockCount = blocks.size();
    let size = list.size();

    func good(x : Nat) : Bool {
      if (x == 0) return false;
      var y = x;
      while (y % 2 == 0) y := y / 2;
      y == 1 or y == 3
    };

    if (not good(blockCount)) return ?("index block length " # blockCount.toText() # " is not 2^k or 3 * 2^k");
    if (blocks[0].size() != 0) return ?"data block 0 is not empty";

    func canonicalSize(b : Nat) : Nat = Nat32.toNat(1 <>> Nat32.bitcountLeadingZero(b.toNat32() / 3));
    if (list.blockIndex == 0) return ?"blockIndex is 0";
    if (list.blockIndex > blockCount) return ?("blockIndex " # list.blockIndex.toText() # " is past the index block of length " # blockCount.toText());
    if (list.elementIndex >= canonicalSize(list.blockIndex)) {
      return ?("elementIndex " # list.elementIndex.toText() # " is not less than the size " # canonicalSize(list.blockIndex).toText() # " of data block " # list.blockIndex.toText())
    };

    var index = 0;
    var i = 1;
    var partlyEmpty = 0;
    while (i < blockCount) {
      let db = blocks[i];
      let sz = db.size();
      let canonical = canonicalSize(i);
      if ((i < list.blockIndex or sz != 0) and sz != canonical) {
        return ?("data block " # i.toText() # " has size " # sz.toText() # ", not " # canonical.toText())
      };
      if (sz == 0 and index < size) return ?("data block " # i.toText() # " is missing, but holds elements");

      var j = 0;
      while (j < sz) {
        if (index == size and (i != list.blockIndex or j != list.elementIndex)) {
          return ?("the insertion point is (" # list.blockIndex.toText() # ", " # list.elementIndex.toText() # "), but size " # size.toText() # " is at (" # i.toText() # ", " # j.toText() # ")")
        };
        switch (db[j], index < size) {
          case (null, true) return ?("element " # index.toText() # " at (" # i.toText() # ", " # j.toText() # ") is empty");
          case (?x, false) return ?("slot (" # i.toText() # ", " # j.toText() # ") past the end holds " # x.toText());
          case _ {}
        };
        index += 1;
        j += 1
      };

      if (db.any(Option.isNull)) {
        partlyEmpty += 1;
        if (i != list.blockIndex and i != list.blockIndex + 1) {
          return ?("data block " # i.toText() # " is partly empty, but the insertion point is in block " # list.blockIndex.toText())
        }
      };
      i += 1
    };
    if (partlyEmpty > 2) return ?(partlyEmpty.toText() # " data blocks are partly empty");

    let b = list.blockIndex;
    let e = list.elementIndex;
    list.add(2 ** 64);
    if (list.blocks[b][e] != ?(2 ** 64)) return ?("add did not write to the insertion point (" # b.toText() # ", " # e.toText() # ")");
    if (list.removeLast() != ?(2 ** 64)) return ?"removeLast did not return the element add wrote";
    null
  };

  /// Traps with the first broken internal invariant of `list`.
  public func assertValid(list : List.List<Nat>) {
    switch (invariantError(list)) {
      case (?error) Runtime.trap("invalid List: " # error);
      case null {}
    }
  };

  /// `[0, 1, ..., n - 1]`
  public func iota(n : Nat) : [Nat] = Array.tabulate(n, func i = i);

  /// `[n - 1, ..., 1, 0]`
  public func reversedIota(n : Nat) : [Nat] = Array.tabulate(n, func i = n - 1 - i : Nat);

  /// Expects two arrays of `Nat` to be equal, showing both on failure.
  public func expectNats(actual : [Nat], expected : [Nat]) {
    expect.array(actual, Nat.toText, Nat.equal).equal(expected)
  };

  /// Checks the invariants of `list`, then expects it to hold `expected`.
  public func expectList(list : List.List<Nat>, expected : [Nat]) {
    assertValid(list);
    expectNats(list.toArray(), expected)
  };

  /// Expects `list` to hold `expected`, with `context` in the trap
  /// message. Use it in loops, where the failing case is not obvious from
  /// the arrays alone.
  public func checkList(context : Text, list : List.List<Nat>, expected : [Nat]) {
    switch (invariantError(list)) {
      case (?error) Runtime.trap(context # ": invalid List: " # error);
      case null {}
    };
    let actual = list.toArray();
    if (actual != expected) {
      Runtime.trap(context # ": expected " # debug_show expected # ", got " # debug_show actual)
    }
  };

  /// Traps with `context` and both values if `actual != expected`.
  public func check<T>(context : Text, actual : T, expected : T, equal : (T, T) -> Bool, toText : T -> Text) {
    if (not equal(actual, expected)) {
      Runtime.trap(context # ": expected " # toText(expected) # ", got " # toText(actual))
    }
  };

  /// The sizes at which a List built by `add` starts a new data block,
  /// up to `limit`: 1, 2, 4, 6, 8, 12, 16, 24, 32, 48, ...
  public func blockBoundaries(limit : Nat) : [Nat] {
    let boundaries = List.empty<Nat>();
    let probe = List.empty<Nat>();
    while (probe.size() < limit) {
      probe.add(0);
      if (probe.elementIndex == 0) boundaries.add(probe.size())
    };
    boundaries.toArray()
  };

  /// 0 and every size on either side of a data block boundary up to
  /// `limit`, ascending and without duplicates.
  public func boundarySizes(limit : Nat) : [Nat] {
    let sizes = List.singleton<Nat>(0);
    for (b in blockBoundaries(limit).values()) {
      for (s in [b - 1 : Nat, b, b + 1].values()) {
        if (s > sizes.at(sizes.size() - 1 : Nat) and s <= limit) sizes.add(s)
      }
    };
    sizes.toArray()
  };

  /// 0, `size`, and every position on and just after a data block
  /// boundary of a List of `size` elements, ascending.
  public func boundaryPositions(size : Nat) : [Nat] {
    let positions = List.singleton<Nat>(0);
    for (b in blockBoundaries(size).values()) {
      if (b > 0 and b <= size and positions.at(positions.size() - 1 : Nat) < b) positions.add(b);
      if (b + 1 <= size) positions.add(b + 1)
    };
    if (positions.at(positions.size() - 1 : Nat) < size) positions.add(size);
    positions.toArray()
  };

  /// A deterministic linear congruential generator (Knuth's MMIX
  /// constants), so that failures reproduce.
  public class Random(seed : Nat64) {
    var state = seed;

    /// A pseudo-random number in `[0, bound)`. `bound` must be positive.
    public func below(bound : Nat) : Nat {
      state := state *% 6364136223846793005 +% 1442695040888963407;
      (state >> 33).toNat() % bound
    };

    /// True with probability `1 / n`.
    public func oneIn(n : Nat) : Bool = below(n) == 0
  }
}
