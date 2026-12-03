// @testmode wasi

// Sweeps of List functions over the sizes and positions where data blocks
// start and end. Every result is compared with the same operation on an
// array and checked with assertValid. List.test.mo covers the same
// functions on small lists; this file adds sizes up to 600 and every
// combination of boundary positions.

import Array "../src/Array";
import Iter "../src/Iter";
import List "../src/List";
import Nat "../src/Nat";
import VarArray "../src/VarArray";
import { suite; test } "mo:test";
import {
  assertValid;
  boundaryPositions;
  boundarySizes;
  check;
  checkList;
  iota;
  reversedIota
} "shared/ListHelpers";

func showNats(xs : [Nat]) : Text = debug_show xs;
func natsEqual(a : [Nat], b : [Nat]) : Bool = a == b;
func showOpt(x : ?Nat) : Text = debug_show x;
func optEqual(a : ?Nat, b : ?Nat) : Bool = a == b;

suite(
  "ranges between boundary positions of a 100-element List",
  func() {
    let size = 100;
    let list = List.tabulate<Nat>(size, func i = i);
    let positions = boundaryPositions(size);

    test(
      "range, sliceToArray, sliceToVarArray, forEachInRange and reader",
      func() {
        for (left in positions.values()) {
          for (right in positions.values()) {
            if (left <= right) {
              let context = left.toText() # ".." # right.toText();
              let expected = Array.tabulate(right - left : Nat, func i = left + i);
              check("range " # context, list.range(left, right).toArray(), expected, natsEqual, showNats);
              check("sliceToArray " # context, list.sliceToArray(left, right), expected, natsEqual, showNats);
              check("sliceToVarArray " # context, list.sliceToVarArray(left, right).toArray(), expected, natsEqual, showNats);
              let visited = List.empty<Nat>();
              list.forEachInRange(func x = visited.add(x), left, right);
              check("forEachInRange " # context, visited.toArray(), expected, natsEqual, showNats);
              if (left < size) {
                let next = list.reader(left);
                check("reader " # context, Array.tabulate(right - left : Nat, func _ = next()), expected, natsEqual, showNats)
              }
            }
          }
        }
      }
    );

    // values equal indices, so every lookup has a known answer
    test(
      "nextIndexOf and prevIndexOf",
      func() {
        for (from in positions.values()) {
          for (x in positions.values()) {
            let context = x.toText() # " from " # from.toText();
            if (from < size and x < size) {
              check("nextIndexOf " # context, list.nextIndexOf(Nat.equal, x, from), if (x >= from) ?x else null, optEqual, showOpt)
            };
            if (x < size) {
              check("prevIndexOf " # context, list.prevIndexOf(Nat.equal, x, from), if (x < from) ?x else null, optEqual, showOpt)
            }
          }
        }
      }
    )
  }
);

// sizes up to 260 cover data blocks of up to 32 elements
test(
  "constructors and resizing at every boundary size up to 260",
  func() {
    for (size in boundarySizes(260).values()) {
      let context = " of size " # size.toText();
      let expected = iota(size);
      checkList("tabulate" # context, List.tabulate(size, func i = i), expected);
      checkList("fromArray" # context, List.fromArray(expected), expected);
      checkList("fromVarArray" # context, List.fromVarArray<Nat>(expected.toVarArray()), expected);
      checkList("repeat" # context, List.repeat(7, size), Array.repeat(7, size));

      let half = size / 2;
      let appended = List.repeat<Nat>(1, half);
      appended.addRepeat(2, size - half : Nat);
      checkList("addRepeat" # context, appended, Array.tabulate(size, func i = if (i < half) 1 else 2));

      let reversed = List.tabulate<Nat>(size, func i = i);
      reversed.reverseInPlace();
      checkList("reverseInPlace" # context, reversed, reversedIota(size));

      let truncated = List.tabulate<Nat>(size + 5, func i = i);
      truncated.truncate(size);
      checkList("truncate to" # context, truncated, expected)
    }
  }
);

// sizes up to 130 cover data blocks of up to 16 elements
test(
  "builders, in-place updates and iterators at every boundary size up to 130",
  func() {
    for (size in boundarySizes(130).values()) {
      let context = " of size " # size.toText();
      let all = iota(size);
      let evens = Array.tabulate((size + 1) / 2, func i = 2 * i);
      let list = List.fromArray<Nat>(all);

      checkList("fromIter" # context, List.fromIter(all.values()), all);
      checkList("fromPure" # context, List.fromPure(list.toPure()), all);
      checkList("clone" # context, list.clone(), all);
      checkList("map" # context, list.map(func(x : Nat) : Nat = x), all);
      checkList("filter (all)" # context, list.filter(func _ = true), all);
      checkList("filter (evens)" # context, list.filter(func x = x % 2 == 0), evens);
      checkList("filterMap (evens)" # context, list.filterMap(func x = if (x % 2 == 0) ?x else null), evens);
      checkList("flatMap (twice)" # context, list.flatMap(func x = [x, x].values()), Array.tabulate(2 * size, func i = i / 2));
      checkList("reverse" # context, list.reverse(), reversedIota(size));

      // pieces of every length around the block boundaries
      let pieces = List.fromArray<List.List<Nat>>([list, List.empty(), List.fromArray(evens), list]);
      let joined = [all, evens, all].flatten();
      checkList("flatten" # context, pieces.flatten(), joined);
      checkList("join" # context, pieces.values().join(), joined);

      let appended = List.fromArray<Nat>(evens);
      appended.append(list);
      checkList("append" # context, appended, evens.concat(all));
      let doubled = list.clone();
      doubled.append(doubled);
      checkList("append to itself" # context, doubled, all.concat(all));

      let retained = list.clone();
      retained.retain(func x = x % 2 == 0);
      checkList("retain" # context, retained, evens);
      let pairs = List.tabulate<Nat>(2 * size, func i = i / 2);
      pairs.deduplicate(Nat.equal);
      checkList("deduplicate" # context, pairs, all);

      let added = List.empty<Nat>();
      for (x in all.values()) added.add(x);
      checkList("add" # context, added, all);
      var removed = 0;
      while (added.removeLast() != null) removed += 1;
      assert removed == size;
      checkList("removeLast" # context, added, []);

      check("toVarArray" # context, list.toVarArray().toArray(), all, natsEqual, showNats);
      check("values" # context, list.values().toArray(), all, natsEqual, showNats);
      check("reverseValues" # context, list.reverseValues().toArray(), reversedIota(size), natsEqual, showNats);
      assert list.enumerate().toArray() == Array.tabulate(size, func i = (i, i));
      assert list.reverseEnumerate().toArray() == Array.tabulate(size, func i = (size - 1 - i : Nat, size - 1 - i : Nat));
      assertValid(list)
    }
  }
);

test(
  "binarySearch at every boundary size up to 600",
  func() {
    for (size in boundarySizes(600).values()) {
      // odd values, so every even value falls between two elements
      let list = List.tabulate<Nat>(size, func i = 2 * i + 1);
      assert list.binarySearch(Nat.compare, 0) == #insertionIndex(0);
      for (i in Nat.range(0, size)) {
        if (list.binarySearch(Nat.compare, 2 * i + 1) != #found(i)) {
          check("binarySearch found, size " # size.toText(), 0, i, Nat.equal, Nat.toText)
        };
        if (list.binarySearch(Nat.compare, 2 * i + 2) != #insertionIndex(i + 1)) {
          check("binarySearch insertion, size " # size.toText(), 0, i + 1, Nat.equal, Nat.toText)
        }
      }
    }
  }
)
