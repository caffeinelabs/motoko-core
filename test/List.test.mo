// @testmode wasi

// Tests of the public behavior of List.
//
// Most tests run a function on Lists of the sizes in `sizes`, which
// include every size on either side of a data block boundary up to 25,
// and compare the result with the same operation on an array. Every List
// a test builds or changes is checked with assertValid. Larger sizes and
// every combination of boundary positions are in List.boundaries.test.mo,
// the index arithmetic and the index block in List.internals.test.mo.

import Array "../src/Array";
import Int "../src/Int";
import Iter "../src/Iter";
import List "../src/List";
import Nat "../src/Nat";
import Nat64 "../src/Nat64";
import Order "../src/Order";
import PureList "../src/pure/List";
import Runtime "../src/Runtime";
import Text "../src/Text";
import VarArray "../src/VarArray";
import { suite; test; expect } "mo:test";
import {
  Random;
  assertValid;
  boundarySizes;
  check;
  checkList;
  expectList;
  expectNats;
  iota;
  reversedIota
} "shared/ListHelpers";

/// 0 to 25 around every data block boundary, and 100
let sizes : [Nat] = boundarySizes(25).concat([100]);

/// The sizes up to 13, for tests that try every pair of positions.
let smallSizes : [Nat] = sizes.filter(func n = n <= 13);

func showNats(xs : [Nat]) : Text = debug_show xs;
func natsEqual(a : [Nat], b : [Nat]) : Bool = a == b;
func showOpt(x : ?Nat) : Text = debug_show x;
func optEqual(a : ?Nat, b : ?Nat) : Bool = a == b;
func showPairs(xs : [(Nat, Nat)]) : Text = debug_show xs;
func pairsEqual(a : [(Nat, Nat)], b : [(Nat, Nat)]) : Bool = a == b;

/// A List of `n` elements `f(0), ..., f(n - 1)` built with `add`.
func build(n : Nat, f : Nat -> Nat) : List.List<Nat> {
  let list = List.empty<Nat>();
  for (i in Nat.range(0, n)) list.add(f(i));
  list
};

/// The interval that `range` and the slice functions read: negative
/// positions count from the end, and both ends are clamped to the list.
func interval(from : Int, to : Int, size : Nat) : (Nat, Nat) {
  func clamp(i : Int) : Nat {
    let j = if (i < 0) size + i else i;
    if (j < 0) 0 else if (j > size) size else Int.abs(j)
  };
  (clamp(from), clamp(to))
};

/// What `range(from, to)` and the slices of `array` return.
func slice(array : [Nat], from : Int, to : Int) : [Nat] {
  let (start, end) = interval(from, to, array.size());
  if (start >= end) [] else Array.tabulate(end - start : Nat, func i = array[start + i])
};

suite(
  "constructors",
  func() {
    test(
      "empty and singleton",
      func() {
        expectList(List.empty(), []);
        expectList(List.singleton(3), [3])
      }
    );

    test(
      "repeat, tabulate, fromArray, fromVarArray, fromIter, toList and fromPure",
      func() {
        for (n in sizes.values()) {
          let context = " of size " # n.toText();
          let expected = Array.tabulate(n, func i = i + 1);
          checkList("repeat" # context, List.repeat(1, n), Array.repeat(1, n));
          checkList("tabulate" # context, List.tabulate(n, func i = i + 1), expected);
          checkList("fromArray" # context, List.fromArray(expected), expected);
          checkList("fromVarArray" # context, List.fromVarArray<Nat>(expected.toVarArray()), expected);
          checkList("fromIter" # context, List.fromIter(Nat.range(1, n + 1)), expected);
          checkList("toList" # context, List.toList(Nat.range(1, n + 1)), expected);
          checkList("fromPure" # context, List.fromPure(PureList.fromArray(expected)), expected)
        }
      }
    );

    test(
      "clone is a copy",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          let copy = list.clone();
          checkList("clone of size " # n.toText(), copy, iota(n));
          copy.add(n);
          assert list.size() == n
        }
      }
    )
  }
);

suite(
  "conversions",
  func() {
    test(
      "toArray, toVarArray and toPure",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          check("toArray of size " # n.toText(), list.toArray(), iota(n), natsEqual, showNats);
          check("toVarArray of size " # n.toText(), list.toVarArray().toArray(), iota(n), natsEqual, showNats);
          assert list.toPure().equal(PureList.fromArray(iota(n)), Nat.equal)
        }
      }
    );

    test(
      "toText",
      func() {
        expect.text(List.empty<Nat>().toText(Nat.toText)).equal("List[]");
        expect.text(List.singleton<Nat>(3).toText(Nat.toText)).equal("List[3]");
        expect.text(List.fromArray<Nat>([0, 1, 2, 3, 4, 5]).toText(Nat.toText)).equal("List[0, 1, 2, 3, 4, 5]")
      }
    )
  }
);

suite(
  "add and removeLast",
  func() {
    test(
      "add one element at a time",
      func() {
        for (n in sizes.values()) {
          let list = List.empty<Nat>();
          for (i in Nat.range(0, n)) {
            assert list.size() == i;
            list.add(i);
            assertValid(list);
            assert list.last() == ?i;
            assert list.first() == ?0
          };
          checkList("add up to size " # n.toText(), list, iota(n))
        }
      }
    );

    test(
      "removeLast down to empty, then null",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          var i = n;
          while (i > 0) {
            i -= 1;
            check("removeLast from size " # n.toText(), list.removeLast(), ?i, optEqual, showOpt);
            assertValid(list);
            assert list.size() == i
          };
          assert list.removeLast() == null;
          assert list.removeLast() == null;
          checkList("emptied from size " # n.toText(), list, []);
          // the emptied List keeps working
          for (i in Nat.range(0, n)) list.add(i);
          checkList("refilled to size " # n.toText(), list, iota(n))
        }
      }
    );

    test(
      "addRepeat after removeLast left spare capacity",
      func() {
        for (n in smallSizes.values()) {
          for (i in Nat.range(0, n + 1)) {
            for (j in Nat.range(0, n + 1)) {
              let list = List.repeat<Nat>(0, i + n);
              for (_ in Nat.range(0, n)) ignore list.removeLast();
              list.addRepeat(1, j);
              checkList(
                "addRepeat " # j.toText() # " to size " # i.toText() # " shrunk from " # Nat.toText(i + n),
                list,
                Array.tabulate(i + j, func k = if (k < i) 0 else 1)
              )
            }
          }
        }
      }
    );

    test(
      "addAll",
      func() {
        for (n in sizes.values()) {
          let list = List.repeat<Nat>(0, n);
          list.addAll(Nat.range(1, n + 1));
          checkList("addAll to size " # n.toText(), list, Array.repeat(0, n).concat(Array.tabulate(n, func i = i + 1)))
        }
      }
    );

    test(
      "append",
      func() {
        for (n in smallSizes.values()) {
          for (j in Nat.range(0, n + 1)) {
            let context = "append " # j.toText() # " to " # n.toText();
            let expected = iota(n).concat(iota(j));
            let first = List.tabulate<Nat>(n, func x = x);
            first.append(List.tabulate<Nat>(j, func x = x));
            checkList(context, first, expected);
            // a target with a spare data block left by removeLast
            let shrunk = List.tabulate<Nat>(n + 3, func x = x);
            for (_ in Nat.range(0, 3)) ignore shrunk.removeLast();
            shrunk.append(List.tabulate<Nat>(j, func x = x));
            checkList(context # " (shrunk target)", shrunk, expected)
          }
        }
      }
    )
  }
);

suite(
  "access",
  func() {
    test(
      "at, get, first, last, size and isEmpty",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i + 1);
          assert list.size() == n;
          assert list.isEmpty() == (n == 0);
          assert list.first() == (if (n == 0) null else ?1);
          assert list.last() == (if (n == 0) null else ?n);
          for (i in Nat.range(0, n)) {
            check("at", list.at(i), i + 1, Nat.equal, Nat.toText);
            check("get", list.get(i), ?(i + 1), optEqual, showOpt)
          };
          for (i in Nat.range(n, 3 * n + 3)) {
            check("get past the end of size " # n.toText(), list.get(i), null, optEqual, showOpt)
          }
        }
      }
    );

    test(
      "get returns null for huge indices, including ones whose low 64 bits wrap to a valid index",
      func() {
        let list = List.tabulate<Nat>(10, func i = i);
        for (index in [10, 2 ** 32, 2_305_843_009_213_693_951, 2 ** 61, 2 ** 62, 18_446_744_073_709_551_615, 2 ** 64, 2 ** 64 + 1, 2 ** 65 + 3, 2 ** 100].values()) {
          check("get(" # index.toText() # ")", list.get(index), null, optEqual, showOpt)
        };
        assert list.get(9) == ?9
      }
    );

    test(
      "put",
      func() {
        for (n in sizes.values()) {
          let list = List.repeat<Nat>(0, n);
          for (i in Nat.range(0, n)) {
            list.put(i, i + 1);
            assert list.at(i) == i + 1
          };
          checkList("put on size " # n.toText(), list, Array.tabulate(n, func i = i + 1))
        }
      }
    );

    test(
      "reader",
      func() {
        for (n in sizes.values()) {
          let list = List.tabulate<Nat>(2 * n, func i = i);
          let next = list.reader(n);
          for (i in Nat.range(0, n)) assert next() == n + i
        }
      }
    )
  }
);

suite(
  "resizing in place",
  func() {
    test(
      "truncate to every size",
      func() {
        for (n in sizes.values()) {
          for (i in Nat.range(0, n + 1)) {
            let list = List.tabulate<Nat>(n, func j = j);
            list.truncate(i);
            checkList("truncate " # n.toText() # " to " # i.toText(), list, iota(i))
          };
          // truncating to the current size or more changes nothing
          let list = List.tabulate<Nat>(n, func j = j);
          list.truncate(n + 1);
          checkList("truncate " # n.toText() # " to " # Nat.toText(n + 1), list, iota(n))
        }
      }
    );

    test(
      "clear",
      func() {
        for (n in sizes.values()) {
          let list = List.tabulate<Nat>(n, func i = i);
          list.clear();
          checkList("clear size " # n.toText(), list, [])
        }
      }
    )
  }
);

suite(
  "in-place updates",
  func() {
    test(
      "fill, mapInPlace and reverseInPlace",
      func() {
        for (n in sizes.values()) {
          let filled = build(n, func i = i);
          filled.fill(42);
          checkList("fill size " # n.toText(), filled, Array.repeat(42, n));

          let doubled = build(n, func i = i);
          doubled.mapInPlace(func x = 2 * x);
          checkList("mapInPlace size " # n.toText(), doubled, Array.tabulate(n, func i = 2 * i));

          let reversed = build(n, func i = i);
          reversed.reverseInPlace();
          checkList("reverseInPlace size " # n.toText(), reversed, reversedIota(n))
        }
      }
    );

    test(
      "sortInPlace and sort",
      func() {
        for (n in sizes.values()) {
          let array = Array.tabulate<Int>(n, func i = (i * 123) % 100 - 50);
          let expected = array.sort(Int.compare);
          let list = List.fromArray(array);
          let sorted = list.sort(Int.compare);
          assert list.toArray() == array; // sort leaves the original alone
          list.sortInPlace(Int.compare);
          assert list.toArray() == expected;
          assert sorted.toArray() == expected
        };
        let list = List.fromArray<Nat>([8, 6, 9, 10, 0, 4, 2, 3, 7, 1, 5]);
        list.sortInPlace(Nat.compare);
        expectList(list, iota(11))
      }
    );

    test(
      "retain",
      func() {
        for (n in smallSizes.values()) {
          for (mod in Nat.range(1, n + 1)) {
            for (rem in Nat.range(0, mod + 1)) {
              let list = List.tabulate<Nat>(n, func i = i);
              list.retain(func x = x % mod == rem);
              checkList(
                "retain x % " # mod.toText() # " == " # rem.toText() # " of size " # n.toText(),
                list,
                iota(n).filter(func x = x % mod == rem)
              )
            }
          }
        };
        let list = List.tabulate<Nat>(10, func i = i);
        list.retain(func _ = false);
        expectList(list, [])
      }
    );

    test(
      "deduplicate",
      func() {
        for (array in [[1, 1, 2, 2, 3, 3], [1, 2, 3], [1, 1, 2, 3], [1, 1, 1, 2, 2, 3]].values()) {
          let list = List.fromArray<Nat>(array);
          list.deduplicate(Nat.equal);
          expectList(list, [1, 2, 3])
        };
        // only adjacent duplicates are removed
        let unsorted = List.fromArray<Nat>([1, 2, 1, 1, 2]);
        unsorted.deduplicate(Nat.equal);
        expectList(unsorted, [1, 2, 1, 2]);
        for (n in sizes.values()) {
          let same = List.repeat<Nat>(5, n);
          same.deduplicate(Nat.equal);
          checkList("deduplicate " # n.toText() # " equal elements", same, if (n == 0) [] else [5]);
          let runs = List.tabulate<Nat>(n, func i = i / 3);
          runs.deduplicate(Nat.equal);
          checkList("deduplicate runs of 3 in size " # n.toText(), runs, iota((n + 2) / 3))
        }
      }
    )
  }
);

suite(
  "iteration",
  func() {
    test(
      "values, keys, enumerate, reverseValues and reverseEnumerate",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = 2 * i + 1);
          let values = Array.tabulate(n, func i = 2 * i + 1);
          let entries = Array.tabulate(n, func i = (i, 2 * i + 1));
          check("values", list.values().toArray(), values, natsEqual, showNats);
          check("keys", list.keys().toArray(), iota(n), natsEqual, showNats);
          check("enumerate", list.enumerate().toArray(), entries, pairsEqual, showPairs);
          check("reverseValues", list.reverseValues().toArray(), values.reverse(), natsEqual, showNats);
          check("reverseEnumerate", list.reverseEnumerate().toArray(), entries.reverse(), pairsEqual, showPairs)
        }
      }
    );

    test(
      "forEach, forEachEntry, reverseForEach and reverseForEachEntry visit in order with the right indices",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = 2 * i + 1);
          let values = Array.tabulate(n, func i = 2 * i + 1);
          let entries = Array.tabulate(n, func i = (i, 2 * i + 1));

          let visited = List.empty<Nat>();
          list.forEach(func x = visited.add(x));
          check("forEach", visited.toArray(), values, natsEqual, showNats);
          visited.clear();
          list.reverseForEach(func x = visited.add(x));
          check("reverseForEach", visited.toArray(), values.reverse(), natsEqual, showNats);

          let visitedEntries = List.empty<(Nat, Nat)>();
          list.forEachEntry(func(i, x) = visitedEntries.add((i, x)));
          check("forEachEntry", visitedEntries.toArray(), entries, pairsEqual, showPairs);
          visitedEntries.clear();
          list.reverseForEachEntry(func(i, x) = visitedEntries.add((i, x)));
          check("reverseForEachEntry", visitedEntries.toArray(), entries.reverse(), pairsEqual, showPairs)
        }
      }
    );

    test(
      "foldLeft and foldRight",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          let array = iota(n);
          let left = func(acc : Text, x : Nat) : Text = acc # x.toText() # ",";
          let right = func(x : Nat, acc : Text) : Text = acc # x.toText() # ",";
          expect.text(list.foldLeft("", left)).equal(array.foldLeft("", left));
          expect.text(list.foldRight("", right)).equal(array.foldRight("", right))
        };
        expect.text(List.fromArray<Nat>([0, 1, 2, 3, 4, 5, 6]).foldRight("", func(x, acc) = acc # x.toText())).equal("6543210")
      }
    );

    test(
      "range, sliceToArray, sliceToVarArray and forEachInRange for every pair of positions",
      func() {
        for (n in smallSizes.values()) {
          let list = build(n, func i = i);
          for (left in Nat.range(0, n + 1)) {
            for (right in Nat.range(left, n + 1)) {
              let context = " " # left.toText() # ".." # right.toText() # " of size " # n.toText();
              let expected = slice(iota(n), left, right);
              check("range" # context, list.range(left, right).toArray(), expected, natsEqual, showNats);
              check("sliceToArray" # context, list.sliceToArray(left, right), expected, natsEqual, showNats);
              check("sliceToVarArray" # context, list.sliceToVarArray(left, right).toArray(), expected, natsEqual, showNats);
              let visited = List.empty<Nat>();
              list.forEachInRange(func x = visited.add(x), left, right);
              check("forEachInRange" # context, visited.toArray(), expected, natsEqual, showNats)
            }
          }
        }
      }
    );

    test(
      "range and slices clamp negative and out-of-bounds positions, and return nothing for an inverted range",
      func() {
        for (n in smallSizes.values()) {
          let list = build(n, func i = i);
          for (left in Int.range(-n - 2, n + 3)) {
            for (right in Int.range(-n - 2, n + 3)) {
              let context = " " # left.toText() # ".." # right.toText() # " of size " # n.toText();
              let expected = slice(iota(n), left, right);
              check("range" # context, list.range(left, right).toArray(), expected, natsEqual, showNats);
              check("sliceToArray" # context, list.sliceToArray(left, right), expected, natsEqual, showNats);
              check("sliceToVarArray" # context, list.sliceToVarArray(left, right).toArray(), expected, natsEqual, showNats)
            }
          }
        };
        let list = List.fromArray<Nat>([0, 1, 2, 3, 4]);
        expectNats(list.range(-3, 3).toArray(), [2]);
        expectNats(list.range(-100, 2).toArray(), [0, 1]);
        expectNats(list.range(-1, 4).toArray(), []);
        expectNats(list.sliceToArray(3, 1), []);
        expectNats(list.sliceToArray(-1, -3), []);
        expectNats(list.sliceToVarArray(-1, -3).toArray(), [])
      }
    )
  }
);

suite(
  "search",
  func() {
    test(
      "indexOf, lastIndexOf, contains, find, findIndex and findLastIndex",
      func() {
        for (n in sizes.values()) {
          // every value 0..n-1 twice: at i and at n + i
          let list = List.fromArray<Nat>(Array.tabulate(2 * n, func i = if (n == 0) 0 else i % n));
          for (i in Nat.range(0, n)) {
            check("indexOf", list.indexOf(Nat.equal, i), ?i, optEqual, showOpt);
            check("lastIndexOf", list.lastIndexOf(Nat.equal, i), ?(n + i), optEqual, showOpt);
            assert list.contains(Nat.equal, i);
            check("find", list.find(func x = x >= i), ?i, optEqual, showOpt);
            check("findIndex", list.findIndex(func x = x == i), ?i, optEqual, showOpt);
            check("findLastIndex", list.findLastIndex(func x = x == i), ?(n + i), optEqual, showOpt)
          };
          assert list.indexOf(Nat.equal, n) == null;
          assert list.lastIndexOf(Nat.equal, n) == null;
          assert not list.contains(Nat.equal, n);
          assert list.find(func x = x >= n) == null;
          assert list.findIndex(func x = x == n) == null;
          assert list.findLastIndex(func x = x == n) == null
        }
      }
    );

    test(
      "nextIndexOf and prevIndexOf from every position",
      func() {
        for (n in smallSizes.values()) {
          let array = Array.tabulate(n, func i = i % 4);
          let list = List.fromArray<Nat>(array);
          for (element in Nat.range(0, 5)) {
            for (from in Nat.range(0, n + 1)) {
              let context = element.toText() # " from " # from.toText() # " in size " # n.toText();
              var next : ?Nat = null;
              label l for (i in Nat.range(from, n)) if (array[i] == element) { next := ?i; break l };
              var prev : ?Nat = null;
              label l for (i in Int.rangeBy(from - 1, -1, -1)) if (array[Int.abs i] == element) {
                prev := ?Int.abs(i);
                break l
              };
              if (from < n) check("nextIndexOf " # context, list.nextIndexOf(Nat.equal, element, from), next, optEqual, showOpt);
              check("prevIndexOf " # context, list.prevIndexOf(Nat.equal, element, from), prev, optEqual, showOpt)
            }
          }
        }
      }
    );

    test(
      "all and any",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          assert list.all(func x = x < n);
          assert list.all(func x = x > 0) == (n <= 1 and n == 0);
          assert not list.any(func x = x >= n);
          assert list.any(func x = x + 1 == n) == (n > 0)
        }
      }
    );

    test(
      "min and max find the extreme at every position",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i + 1);
          for (i in Nat.range(0, n)) {
            list.put(i, 0);
            check("min", list.min(Nat.compare), ?0, optEqual, showOpt);
            list.put(i, n + 1);
            check("max", list.max(Nat.compare), ?(n + 1), optEqual, showOpt);
            list.put(i, i + 1)
          }
        };
        assert List.fromArray<Nat>([2, 1, 10, 1, 0, 3]).max(Nat.compare) == ?10;
        assert List.fromArray<Nat>([2, 1, 10, 1, 0, 3, 0]).min(Nat.compare) == ?0
      }
    );

    test(
      "isSorted",
      func() {
        for (n in sizes.values()) {
          assert build(n, func i = i).isSorted(Nat.compare);
          assert build(n, func i = i / 2).isSorted(Nat.compare);
          assert build(n, func i = n - i : Nat).isSorted(Nat.compare) == (n <= 1)
        }
      }
    );

    test(
      "binarySearch finds every element and every insertion point",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = 2 * i + 1);
          assert list.binarySearch(Nat.compare, 0) == #insertionIndex(0);
          for (i in Nat.range(0, n)) {
            assert list.binarySearch(Nat.compare, 2 * i + 1) == #found(i);
            assert list.binarySearch(Nat.compare, 2 * i + 2) == #insertionIndex(i + 1)
          };
          // all elements equal: any of them is found
          switch (List.repeat<Nat>(0, n).binarySearch(Nat.compare, 0)) {
            case (#found i) assert i < n;
            case (#insertionIndex i) assert n == 0 and i == 0
          }
        };
        switch (List.fromArray<Nat>([1, 2, 2, 2, 3]).binarySearch(Nat.compare, 2)) {
          case (#found i) assert 1 <= i and i <= 3;
          case (#insertionIndex _) Runtime.trap("binarySearch did not find a duplicate")
        }
      }
    );

    test(
      "an emptied List behaves like an empty one",
      func() {
        let emptied = List.singleton<Nat>(0);
        ignore emptied.removeLast();
        for (list in [List.empty<Nat>(), emptied].values()) {
          assert list.first() == null;
          assert list.last() == null;
          assert list.indexOf(Nat.equal, 0) == null;
          assert list.lastIndexOf(Nat.equal, 0) == null;
          assert list.find(func x = x == 0) == null;
          assert list.findIndex(func x = x == 0) == null;
          assert list.findLastIndex(func x = x == 0) == null;
          assert list.max(Nat.compare) == null;
          assert list.min(Nat.compare) == null;
          assert list.binarySearch(Nat.compare, 0) == #insertionIndex(0);
          assert not list.contains(Nat.equal, 0)
        }
      }
    )
  }
);

suite(
  "new Lists from a List",
  func() {
    test(
      "map, mapEntries and mapResult",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          checkList("map", list.map(func(x : Nat) : Nat = 2 * x), Array.tabulate(n, func i = 2 * i));
          checkList("mapEntries", list.mapEntries(func(x : Nat, i : Nat) : Nat = x * i), Array.tabulate(n, func i = i * i));
          switch (list.mapResult<Nat, Nat, Text>(func x = #ok(x + 1))) {
            case (#ok result) checkList("mapResult", result, Array.tabulate(n, func i = i + 1));
            case (#err _) Runtime.trap("mapResult returned #err")
          }
        };
        expect.array(List.fromArray<Nat>([0, 1, 2]).map(Nat.toText).toArray(), func t = t, Text.equal).equal(["0", "1", "2"]);

        func positive(x : Int) : { #ok : Nat; #err : Text } = if (x >= 0) #ok(Int.abs x) else #err "negative";
        for (array in [[-1, 2, 3], [1, -2, 3], [1, 2, -3]].values()) {
          switch (List.fromArray(array).mapResult<Int, Nat, Text>(positive)) {
            case (#err e) assert e == "negative";
            case (#ok _) Runtime.trap("mapResult returned #ok")
          }
        }
      }
    );

    test(
      "filter, filterMap and flatMap",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          let evens = Array.tabulate((n + 1) / 2, func i = 2 * i);
          checkList("filter evens", list.filter(func x = x % 2 == 0), evens);
          checkList("filter none", list.filter(func _ = false), []);
          checkList("filter all", list.filter(func _ = true), iota(n));
          checkList("filterMap doubled evens", list.filterMap(func x = if (x % 2 == 0) ?(2 * x) else null), evens.map(func x = 2 * x));
          checkList("filterMap none", list.filterMap(func _ = null : ?Nat), []);
          checkList("filterMap all", list.filterMap(func x = ?x), iota(n));
          checkList("flatMap twice", list.flatMap(func x = [x, x].values()), Array.tabulate(2 * n, func i = i / 2));
          checkList("flatMap none", list.flatMap(func _ = Iter.empty<Nat>()), [])
        }
      }
    );

    test(
      "reverse",
      func() {
        for (n in sizes.values()) {
          let list = build(n, func i = i);
          checkList("reverse of size " # n.toText(), list.reverse(), reversedIota(n));
          checkList("the original", list, iota(n))
        }
      }
    );

    test(
      "flatten and join",
      func() {
        for (n in sizes.values()) {
          // sublists of sizes 0, 1, 2, ..., n - 1
          let sublists = Array.tabulate(n, func i = List.tabulate<Nat>(i, func j = j));
          let expected = Array.tabulate(n, func i = iota(i)).flatten();
          checkList("flatten of " # n.toText() # " sublists", List.fromArray<List.List<Nat>>(sublists).flatten(), expected);
          checkList("join of " # n.toText() # " sublists", sublists.values().join(), expected)
        }
      }
    )
  }
);

suite(
  "comparison",
  func() {
    test(
      "equal",
      func() {
        let list = List.fromArray<Nat>([0, 1, 2, 3, 4, 5]);
        assert List.empty<Nat>().equal(List.empty<Nat>(), Nat.equal);
        assert list.equal(list.clone(), Nat.equal);
        assert not list.equal(List.empty<Nat>(), Nat.equal);
        assert not list.equal(List.fromArray<Nat>([0, 1, 2]), Nat.equal);
        assert not list.equal(List.fromArray<Nat>([0, 1, 2, 3, 4, 6]), Nat.equal)
      }
    );

    test(
      "compare",
      func() {
        let list = List.fromArray<Nat>([0, 1, 2, 3, 4, 5]);
        func expectOrder(actual : Order.Order, expected : Order.Order) {
          if (actual != expected) Runtime.trap("compare: expected " # debug_show expected # ", got " # debug_show actual)
        };
        expectOrder(List.empty<Nat>().compare(List.empty<Nat>(), Nat.compare), #equal);
        expectOrder(list.compare(list.clone(), Nat.compare), #equal);
        expectOrder(list.compare(List.empty<Nat>(), Nat.compare), #greater);
        expectOrder(list.compare(List.fromArray<Nat>([0, 1, 2]), Nat.compare), #greater);
        expectOrder(List.fromArray<Nat>([0, 1, 2]).compare(list, Nat.compare), #less);
        expectOrder(list.compare(List.fromArray<Nat>([2, 3, 4, 5]), Nat.compare), #less)
      }
    )
  }
);

// Each test reproduces a bug that a release had, and fails without its
// fix.
suite(
  "regressions",
  func() {
    test(
      "reverseForEachEntry passes each element's index, not a counter from the end",
      func() {
        let visited = List.empty<(Nat, Nat)>();
        List.fromArray<Nat>([10, 11, 12]).reverseForEachEntry(func(i, x) = visited.add((i, x)));
        check("reverseForEachEntry", visited.toArray(), [(2, 12), (1, 11), (0, 10)], pairsEqual, showPairs)
      }
    );

    test(
      "a List appended to itself is copied once",
      func() {
        for (n in sizes.values()) {
          // a list built directly, and one with a spare data block left by removeLast
          let direct = List.tabulate<Nat>(n, func i = i);
          let shrunk = List.tabulate<Nat>(n + 3, func i = i);
          for (_ in Nat.range(0, 3)) ignore shrunk.removeLast();
          for (list in [direct, shrunk].values()) {
            list.append(list);
            checkList("append to itself, size " # n.toText(), list, iota(n).concat(iota(n)))
          }
        }
      }
    );

    test(
      "exhausted iterators keep returning null",
      func() {
        for (n in sizes.values()) {
          let list = List.tabulate<Nat>(n, func i = i);
          let values = list.values();
          let reverseValues = list.reverseValues();
          let enumerate = list.enumerate();
          let reverseEnumerate = list.reverseEnumerate();
          let ranges = [list.range(0, 0), list.range(0, n), list.range(n / 2, n), list.range(0, n / 2), list.range(n, n)];
          for (_ in values) {};
          for (_ in reverseValues) {};
          for (_ in enumerate) {};
          for (_ in reverseEnumerate) {};
          for (range in ranges.values()) for (_ in range) {};
          for (_ in Nat.range(0, 3)) {
            assert values.next() == null;
            assert reverseValues.next() == null;
            assert enumerate.next() == null;
            assert reverseEnumerate.next() == null;
            for (range in ranges.values()) assert range.next() == null
          }
        }
      }
    );

    // removeLast keeps the data block after the last element allocated.
    // When values or enumerate reached the end at the start of that block,
    // they did not store their position, so they skipped the next element
    // added, and could trap once the List shrank.
    test(
      "values and enumerate resume after the end when the List changes",
      func() {
        for (n in sizes.values()) {
          for (removed in [1, 2, 3, 8].values()) {
            let context = "size " # n.toText() # " after removing " # removed.toText();
            let list = List.tabulate<Nat>(n + removed, func i = i);
            for (_ in Nat.range(0, removed)) ignore list.removeLast();
            let values = list.values();
            let enumerate = list.enumerate();
            for (_ in values) {};
            for (_ in enumerate) {};
            assert values.next() == null;
            assert enumerate.next() == null;
            // the slot after the last element is allocated, so the iterators
            // reach the new element
            list.add(n);
            check("values, " # context, values.next(), ?n, optEqual, showOpt);
            switch (enumerate.next()) {
              case (?(j, x)) assert j == n and x == n;
              case null Runtime.trap("enumerate ended early, " # context)
            };
            assert values.next() == null;
            assert enumerate.next() == null
          };
          for (removed in [1, 5, 28].values()) {
            let list = List.tabulate<Nat>(n + removed, func i = i);
            let values = list.values();
            let enumerate = list.enumerate();
            for (_ in Nat.range(0, n)) {
              ignore values.next();
              ignore enumerate.next()
            };
            for (_ in Nat.range(0, removed)) ignore list.removeLast();
            for (_ in Nat.range(0, 3)) {
              assert values.next() == null;
              assert enumerate.next() == null
            }
          }
        }
      }
    );

    // Removing more than the element just visited makes a reverse
    // iterator trap with "List shrunk during reverse iteration". A trap
    // cannot be caught in a test, so that case is not exercised here.
    test(
      "reverse iterators keep going when the element just visited is removed",
      func() {
        for (n in sizes.values()) {
          let a = List.tabulate<Nat>(n, func i = i);
          var countA = 0;
          for (_ in a.reverseValues()) {
            countA += 1;
            ignore a.removeLast()
          };
          let b = List.tabulate<Nat>(n, func i = i);
          var countB = 0;
          for ((i, x) in b.reverseEnumerate()) {
            assert i == x;
            countB += 1;
            ignore b.removeLast()
          };
          assert countA == n and countB == n;
          assert a.isEmpty() and b.isEmpty()
        }
      }
    );

    test(
      "map, mapEntries and mapResult map only the original elements when f appends to the source",
      func() {
        for (n in sizes.values()) {
          let expected = Array.tabulate(n, func i = 2 * i);

          let a = List.tabulate<Nat>(n, func i = i);
          checkList("map", a.map(func(x : Nat) : Nat { a.add(x); 2 * x }), expected);

          let b = List.tabulate<Nat>(n, func i = i);
          checkList("mapEntries", b.mapEntries(func(x : Nat, i : Nat) : Nat { b.add(x); x + i }), expected);

          let c = List.tabulate<Nat>(n, func i = i);
          switch (c.mapResult<Nat, Nat, ()>(func x { c.add(x); #ok(2 * x) })) {
            case (#ok result) checkList("mapResult", result, expected);
            case (#err _) Runtime.trap("mapResult returned #err")
          };

          // the sources got every element appended once
          assert a.size() == 2 * n and b.size() == 2 * n and c.size() == 2 * n
        }
      }
    );

    // retain and deduplicate trap with "List changed during ..." when the
    // callback changes the List, including a clear and a refill to the same
    // size. A trap cannot be caught in a test, so this checks that callbacks
    // that only read the List do not trigger it.
    test(
      "retain and deduplicate with callbacks that read the List",
      func() {
        for (n in sizes.values()) {
          let context = "size " # n.toText();
          let a = List.tabulate<Nat>(n, func i = i);
          // the reads come first, so that they run for every element
          a.retain(func x = a.size() == n and a.get(x) == ?x and x % 2 == 0);
          checkList("retain, " # context, a, Array.tabulate((n + 1) / 2, func i = 2 * i));
          let b = List.tabulate<Nat>(n, func i = i / 2);
          b.deduplicate(func(x : Nat, y : Nat) : Bool = b.size() == n and x == y);
          checkList("deduplicate, " # context, b, Array.tabulate((n + 1) / 2, func i = i))
        }
      }
    );

    // A callback that changes the List leaves unspecified elements, or
    // traps. These cases do not trap, and the List must still be valid.
    test(
      "retain and deduplicate leave a valid List when a callback changes it",
      func() {
        // (deduplicate, pattern, g, i, j) on 9 elements, keeping every
        // other element; pattern 0 adds g elements in call i and removes
        // them in call j, pattern 1 removes g in call i and adds them back
        // in call j, pattern 2 removes g and adds them back in call i. On
        // 9 elements retain makes calls 0 to 8 and deduplicate 0 to 7, or
        // more after elements are added; each case checks that its
        // changes ran. A clear and a refill traps in both, see above.
        let cases : [(Bool, Nat, Nat, Nat, Nat)] = [
          (false, 0, 1, 7, 8),
          (false, 0, 1, 7, 9),
          (false, 1, 2, 0, 1),
          (false, 2, 3, 1, 2),
          (true, 0, 1, 7, 8),
          (true, 0, 2, 0, 9),
          (true, 1, 2, 0, 1),
          (true, 1, 2, 4, 5),
          (true, 2, 3, 1, 2)
        ];
        for ((dedup, pattern, g, i, j) in cases.values()) {
          let list = List.tabulate<Nat>(9, func k = if dedup k / 2 else k);
          var call = 0;
          var removed = 0;
          var ran = 0;
          func change() : Bool {
            let c = call;
            call += 1;
            if (c == i or (c == j and pattern != 2)) ran += 1;
            switch pattern {
              case 0 {
                if (c == i) for (k in Nat.range(0, g)) list.add(1000 + k);
                if (c == j) for (_ in Nat.range(0, g)) ignore list.removeLast()
              };
              case 1 {
                if (c == i) for (_ in Nat.range(0, g)) if (list.removeLast() != null) removed += 1;
                if (c == j) for (_ in Nat.range(0, removed)) list.add(2000)
              };
              case _ {
                if (c == i) {
                  for (_ in Nat.range(0, g)) ignore list.removeLast();
                  for (_ in Nat.range(0, g)) list.add(3000)
                }
              }
            };
            c % 2 == 0
          };
          if dedup list.deduplicate(func(_ : Nat, _ : Nat) : Bool = not change()) else list.retain(func _ = change());
          if (ran != (if (pattern == 2) 1 else 2)) Runtime.trap("a change did not run, case " # debug_show (dedup, pattern, g, i, j));
          assertValid(list)
        }
      }
    );

    // The same changes during map, mapEntries and mapResult, on 12
    // elements. These cases do not trap, and the source and the result
    // must be valid.
    test(
      "map functions return a valid List when f changes the source",
      func() {
        for (function in Nat.range(0, 3)) {
          for (pattern in Nat.range(0, 4)) {
            for ((g, i, j) in [(2, 0, 1), (5, 5, 6)].values()) {
              let list = List.tabulate<Nat>(12, func k = k);
              var call = 0;
              var removed = 0;
              func change(x : Nat) : Nat {
                let c = call;
                call += 1;
                switch pattern {
                  case 0 {
                    if (c == i) for (k in Nat.range(0, g)) list.add(1000 + k);
                    if (c == j) for (_ in Nat.range(0, g)) ignore list.removeLast()
                  };
                  case 1 {
                    if (c == i) for (_ in Nat.range(0, g)) if (list.removeLast() != null) removed += 1;
                    if (c == j) for (_ in Nat.range(0, removed)) list.add(2000)
                  };
                  case 2 {
                    if (c == i) {
                      for (_ in Nat.range(0, g)) ignore list.removeLast();
                      for (_ in Nat.range(0, g)) list.add(3000)
                    }
                  };
                  case _ {
                    if (c == i) { removed := list.size(); list.clear() };
                    if (c == j) for (_ in Nat.range(0, removed)) list.add(4000)
                  }
                };
                x + 1
              };
              let result = switch function {
                case 0 list.map<Nat, Nat>(change);
                case 1 list.mapEntries<Nat, Nat>(func(x, _) = change(x));
                case _ switch (list.mapResult<Nat, Nat, ()>(func x = #ok(change(x)))) {
                  case (#ok r) r;
                  case (#err _) Runtime.trap "mapResult returned an error"
                }
              };
              assertValid(result);
              assertValid(list)
            }
          }
        }
      }
    );

    // List.empty() and clear() leave a short index block of length 1.
    // truncate, and retain, which calls it, wrote past its end.
    test(
      "truncate and retain on an empty List",
      func() {
        func emptyLists() : [List.List<Nat>] {
          let cleared = List.tabulate<Nat>(5, func i = i);
          cleared.clear();
          [List.empty(), cleared]
        };
        for (list in emptyLists().values()) {
          list.truncate(0);
          list.truncate(3);
          expectList(list, []);
          list.add(1);
          expectList(list, [1])
        };
        for (list in emptyLists().values()) {
          list.retain(func _ = true);
          expectList(list, []);
          list.add(1);
          expectList(list, [1])
        }
      }
    );

    // removeLast keeps the data block after the last element allocated.
    // fill wrote into it, so elements past the end came back: get returned
    // them, and so did the iterators once the List grew again.
    test(
      "fill leaves the slots after the last element empty",
      func() {
        for (size in sizes.values()) {
          for (removed in [1, 2, 3, 8].values()) {
            let list = List.tabulate<Nat>(size + removed, func i = i);
            for (_ in Nat.range(0, removed)) ignore list.removeLast();
            list.fill(9);
            let context = "fill, size " # size.toText() # " after removing " # removed.toText();
            checkList(context, list, Array.repeat(9, size));
            check(context # ", get past the end", list.get(size), null, optEqual, showOpt);
            list.add(7);
            checkList(context # ", then add", list, Array.repeat(9, size).concat([7]));
            check(context # ", values", list.values().toArray(), Array.repeat(9, size).concat([7]), natsEqual, showNats)
          }
        }
      }
    )
  }
);

// Random sequences of the operations that change a List, each applied to
// a List and to an array model of it. After every step the List must be
// valid and hold exactly the model's elements, and reads at random
// positions must agree. Values are below 8, so deduplicate and the
// searches find repeats.
test(
  "random operation sequences match an array model",
  func() {
    for (seed in Nat64.range(1, 17)) {
      let random = Random(seed);
      let list = List.empty<Nat>();
      var model : [Nat] = [];
      for (step in Nat.range(0, 1_000)) {
        let size = model.size();
        let value = random.below(8);
        let op = random.below(16);
        let name = switch (op) {
          case (0 or 1 or 2) { list.add(value); model := model.concat([value]); "add" };
          case (3 or 4) {
            let last = if (size == 0) null else ?model[size - 1 : Nat];
            check("removeLast", list.removeLast(), last, optEqual, showOpt);
            if (size > 0) model := Array.tabulate(size - 1 : Nat, func i = model[i]);
            "removeLast"
          };
          case 5 {
            if (size > 0) {
              let i = random.below(size);
              list.put(i, value);
              model := Array.tabulate(size, func j = if (j == i) value else model[j])
            };
            "put"
          };
          case 6 {
            // usually drops at most a quarter, so the List also grows long
            let n = if (random.oneIn(4)) random.below(size + 1) else size - random.below(size / 4 + 1) : Nat;
            list.truncate(n);
            model := Array.tabulate(n, func i = model[i]);
            "truncate"
          };
          case 7 {
            let count = random.below(20);
            list.addRepeat(value, count);
            model := model.concat(Array.repeat(value, count));
            "addRepeat"
          };
          case 8 {
            if (random.oneIn(3) and size < 200) {
              list.append(list);
              model := model.concat(model);
              "append to itself"
            } else {
              let other = Array.tabulate(random.below(20), func _ = random.below(8));
              list.append(List.fromArray<Nat>(other));
              model := model.concat(other);
              "append"
            }
          };
          case 9 {
            let added = Array.tabulate(random.below(20), func _ = random.below(8));
            list.addAll(added.values());
            model := model.concat(added);
            "addAll"
          };
          case 10 {
            let mod = 2 + random.below(3);
            list.retain(func x = x % mod != 0);
            model := model.filter(func x = x % mod != 0);
            "retain"
          };
          case 11 {
            list.deduplicate(Nat.equal);
            let kept = List.empty<Nat>();
            for (x in model.values()) if (kept.isEmpty() or kept.at(kept.size() - 1 : Nat) != x) kept.add(x);
            model := kept.toArray();
            "deduplicate"
          };
          case 12 {
            list.reverseInPlace();
            model := model.reverse();
            "reverseInPlace"
          };
          case 13 {
            list.fill(value);
            model := model.map(func _ = value);
            "fill"
          };
          case 14 {
            list.sortInPlace(Nat.compare);
            model := model.sort(Nat.compare);
            "sortInPlace"
          };
          case _ {
            if (random.oneIn(20)) { list.clear(); model := []; "clear" } else {
              list.mapInPlace(func x = (x + 1) % 8);
              model := model.map(func x = (x + 1) % 8);
              "mapInPlace"
            }
          }
        };
        let context = "seed " # seed.toText() # ", step " # step.toText() # " (" # name # ")";
        checkList(context, list, model);

        // reads at random positions, including negative ones and past the end
        let n = model.size();
        let i = random.below(n + 3);
        check(context # ", get", list.get(i), if (i < n) ?model[i] else null, optEqual, showOpt);
        let from : Int = random.below(2 * n + 5) - n - 2;
        let to : Int = random.below(2 * n + 5) - n - 2;
        let context2 = context # ", " # from.toText() # ".." # to.toText();
        let expected = slice(model, from, to);
        check("sliceToArray " # context2, list.sliceToArray(from, to), expected, natsEqual, showNats);
        check("range " # context2, list.range(from, to).toArray(), expected, natsEqual, showNats);
        check("reverseValues " # context, list.reverseValues().toArray(), model.reverse(), natsEqual, showNats);
        check("indexOf " # context, list.indexOf(Nat.equal, value), model.indexOf(Nat.equal, value), optEqual, showOpt);
        check("lastIndexOf " # context, list.lastIndexOf(Nat.equal, value), model.lastIndexOf(Nat.equal, value), optEqual, showOpt);
        if (n > 0) check(context # ", at", list.at(i % n), model[i % n], Nat.equal, Nat.toText);
        check(context # ", first", list.first(), if (n == 0) null else ?model[0], optEqual, showOpt);
        check(context # ", last", list.last(), if (n == 0) null else ?model[n - 1 : Nat], optEqual, showOpt);
        check("values " # context, list.values().toArray(), model, natsEqual, showNats);
        check("enumerate " # context, list.enumerate().toArray(), Array.tabulate(n, func j = (j, model[j])), pairsEqual, showPairs)
      }
    }
  }
)
