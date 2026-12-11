// @testmode wasi

// Sorting and the functions that rely on sorted input, across Array,
// VarArray, Iter and List.
//
// Elements are (key, id) pairs, where id is the position in the input, and
// the comparisons look at the key only. So a result is exactly the stable
// sort of its input iff it is sorted by key, the ids of equal keys are
// ascending, and it holds every input element once. checkStableSort checks
// that without sorting anything itself.
//
// The small sizes are exhaustive, because sortInPlace sorts up to 8
// elements, and the halves of merge sort, with unrolled insertion sorts in
// src/internal/SortHelper.mo, one case per length.

import Array "../src/Array";
import Iter "../src/Iter";
import List "../src/List";
import Nat "../src/Nat";
import Nat64 "../src/Nat64";
import Order "../src/Order";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";
import SortHelper "../src/internal/SortHelper";
import PRNG "../src/internal/PRNG";
import { test; suite } "mo:test";

type E = (Nat, Nat);

/// Random numbers from the library's SFC64 generator, seeded, so that
/// failures reproduce. src/Random.mo cannot be used here: it has async
/// functions, which a wasi test cannot compile.
class Random(seed : Nat64) {
  let generator = PRNG.sfc64a();
  generator.init(seed);
  public func below(bound : Nat) : Nat = (generator.next() % bound.toNat64()).toNat()
};

func byKey(a : E, b : E) : Order.Order = Nat.compare(a.0, b.0);

/// byKey that counts its calls in `calls`.
var calls = 0;
func counted(a : E, b : E) : Order.Order {
  calls += 1;
  Nat.compare(a.0, b.0)
};

func show(xs : [E]) : Text = debug_show xs;

/// `keys` with ids: [(keys[0], 0), (keys[1], 1), ...]
func withIds(keys : [Nat]) : [E] = Array.tabulate(keys.size(), func i = (keys[i], i));

/// Traps unless `output` is the stable sort of `input` by key.
func checkStableSort(context : Text, input : [E], output : [E]) {
  func fail(why : Text) {
    Runtime.trap(context # ": " # why # "\n  input  " # show(input) # "\n  output " # show(output))
  };
  checkPermutation(context, input, output);
  var i = 1;
  while (i < output.size()) {
    let (k0, id0) = output[i - 1];
    let (k1, id1) = output[i];
    if (k0 > k1) fail("not sorted at " # i.toText());
    if (k0 == k1 and id0 > id1) fail("not stable at " # i.toText());
    i += 1
  }
};

/// Traps unless `output` holds every element of `input` exactly once.
func checkPermutation(context : Text, input : [E], output : [E]) {
  func fail(why : Text) {
    Runtime.trap(context # ": " # why # "\n  input  " # show(input) # "\n  output " # show(output))
  };
  if (output.size() != input.size()) fail("size " # output.size().toText() # " instead of " # input.size().toText());
  let seen = VarArray.repeat(false, input.size());
  for ((key, id) in output.values()) {
    if (id >= input.size() or input[id].0 != key) fail("element " # debug_show (key, id) # " is not in the input");
    if (seen[id]) fail("element " # debug_show (key, id) # " appears twice");
    seen[id] := true
  }
};

/// Every entry point that sorts: each must return the stable sort, and
/// the copying ones must leave their input unchanged. All but Array.sort
/// run VarArray.sortInPlace's sort on the same elements, so they must also
/// make the same number of comparisons.
func checkAllSorts(context : Text, keys : [Nat]) {
  let input = withIds(keys);

  let inPlace = input.toVarArray<E>();
  calls := 0;
  inPlace.sortInPlace(counted);
  let expectedCalls = calls;
  checkStableSort(context # ", VarArray.sortInPlace", input, inPlace.toArray());
  func checkCalls(name : Text) {
    if (calls != expectedCalls) {
      Runtime.trap(context # ", " # name # " made " # calls.toText() # " comparisons, VarArray.sortInPlace " # expectedCalls.toText())
    }
  };

  let source = input.toVarArray<E>();
  calls := 0;
  let sorted = source.sort(counted);
  checkCalls("VarArray.sort");
  checkStableSort(context # ", VarArray.sort", input, sorted.toArray());
  if (source.toArray() != input) Runtime.trap(context # ", VarArray.sort changed its input");

  checkStableSort(context # ", Array.sort", input, input.sort(byKey));
  calls := 0;
  let fromIter = input.values().sort(counted).toArray();
  checkCalls("Iter.sort");
  checkStableSort(context # ", Iter.sort", input, fromIter);

  let list = List.fromArray<E>(input);
  calls := 0;
  let sortedList = list.sort(counted);
  checkCalls("List.sort");
  checkStableSort(context # ", List.sort", input, sortedList.toArray());
  if (list.toArray() != input) Runtime.trap(context # ", List.sort changed its input");
  calls := 0;
  list.sortInPlace(counted);
  checkCalls("List.sortInPlace");
  checkStableSort(context # ", List.sortInPlace", input, list.toArray())
};

/// Calls `f` with every array of `length` keys below `base`.
func forEachWord(length : Nat, base : Nat, f : [Nat] -> ()) {
  let word = VarArray.repeat<Nat>(0, length);
  label l loop {
    f(word.toArray());
    var i = 0;
    while (i < length and word[i] + 1 == base) {
      word[i] := 0;
      i += 1
    };
    if (i == length) break l;
    word[i] += 1
  }
};

/// Calls `f` with every permutation of 0, ..., n - 1 (Heap's algorithm).
func forEachPermutation(n : Nat, f : [Nat] -> ()) {
  let a = VarArray.tabulate<Nat>(n, func i = i);
  let c = VarArray.repeat<Nat>(0, n);
  f(a.toArray());
  var i = 1;
  while (i < n) {
    if (c[i] < i) {
      let j = if (i % 2 == 0) 0 else c[i];
      let t = a[j];
      a[j] := a[i];
      a[i] := t;
      f(a.toArray());
      c[i] += 1;
      i := 1
    } else {
      c[i] := 0;
      i += 1
    }
  }
};

/// Sorts `keys` with the unrolled insertion sorts directly: in place in the
/// middle of an array, and moved from the middle of one array into the
/// middle of another. Elements outside the sorted range must not change.
func checkInsertionSorts(keys : [Nat]) {
  let input = withIds(keys);
  let n = input.size();
  let len = n.toNat32();
  let sentinel : E = (999, 999);

  // in place, at position 2 of an array with two sentinels on each side
  let a = VarArray.tabulate<E>(n + 4, func i = if (i < 2 or i >= n + 2) sentinel else input[i - 2]);
  SortHelper.insertionSortSmall(a, a, byKey, 2 : Nat32, len);
  checkStableSort("insertionSortSmall " # debug_show keys, input, Array.tabulate(n, func i = a[i + 2]));
  if (a[0] != sentinel or a[1] != sentinel or a[n + 2] != sentinel or a[n + 3] != sentinel) {
    Runtime.trap("insertionSortSmall " # debug_show keys # " wrote outside its range")
  };

  // moved from position 1 of `from` to position 3 of `to`
  let from = VarArray.tabulate<E>(n + 2, func i = if (i < 1 or i >= n + 1) sentinel else input[i - 1]);
  let to = VarArray.repeat<E>(sentinel, n + 5);
  SortHelper.insertionSortSmallMove(from, to, byKey, 1 : Nat32, len, 3 : Nat32);
  checkStableSort("insertionSortSmallMove " # debug_show keys, input, Array.tabulate(n, func i = to[i + 3]));
  for (i in Nat.range(0, n + 5)) {
    if ((i < 3 or i >= n + 3) and to[i] != sentinel) Runtime.trap("insertionSortSmallMove " # debug_show keys # " wrote outside its range")
  };
  for (i in Nat.range(0, n + 2)) {
    let expected = if (i < 1 or i >= n + 1) sentinel else input[i - 1];
    if (from[i] != expected) Runtime.trap("insertionSortSmallMove " # debug_show keys # " changed its source")
  }
};

suite(
  "the unrolled insertion sorts",
  func() {
    test(
      "every permutation of up to 8 distinct keys",
      func() {
        for (n in Nat.range(1, 9)) forEachPermutation(n, checkInsertionSorts)
      }
    );
    test(
      "every array of up to 8 keys from 0, 1, 2 (stability)",
      func() {
        for (n in Nat.range(1, 9)) forEachWord(n, 3, checkInsertionSorts)
      }
    )
  }
);

suite(
  "every sort is the stable sort",
  func() {
    test(
      "every permutation of up to 7 distinct keys",
      func() {
        for (n in Nat.range(0, 8)) forEachPermutation(n, func keys = checkAllSorts("permutation", keys))
      }
    );
    test(
      "every array of up to 10 keys from 0, 1, 2",
      func() {
        for (n in Nat.range(0, 11)) forEachWord(n, 3, func keys = checkAllSorts("keys", keys))
      }
    );
    test(
      "every size up to 300 and around powers of two, in several shapes",
      func() {
        let random = Random(7);
        let sizes = Array.tabulate(301, func i = i).concat([511, 512, 513, 1_023, 1_024, 1_025, 4_095, 4_096, 4_097]);
        for (n in sizes.values()) {
          let context = "size " # n.toText();
          checkAllSorts(context # " ascending", Array.tabulate(n, func i = i));
          checkAllSorts(context # " descending", Array.tabulate(n, func i = (n - i : Nat)));
          checkAllSorts(context # " all equal", Array.repeat(5, n));
          checkAllSorts(context # " sawtooth", Array.tabulate(n, func i = i % 7));
          checkAllSorts(context # " two keys", Array.tabulate(n, func _ = random.below(2)));
          checkAllSorts(context # " ten keys", Array.tabulate(n, func _ = random.below(10)));
          checkAllSorts(context # " random", Array.tabulate(n, func _ = random.below(n + 1)));
          // a sorted array with duplicates after some additions, and a
          // descending start that turns
          for (added in [1, 3, 9, n / 4, n / 2, n / 2 + 1].values()) {
            if (added <= n) {
              checkAllSorts(context # " sorted + " # added.toText() # " added", Array.tabulate(n, func i = if (i + added < n) i / 3 else random.below(n / 3 + 1)))
            }
          };
          checkAllSorts(context # " descending, then ascending", Array.tabulate(n, func i = if (i < n / 2) (n - i : Nat) else i));
          // descending with equal neighbours, which a stable sort must keep
          // in their order: ties in pairs, in threes, in groups of random
          // length, after equal keys at the start, and ascending after equal
          // keys at the start
          checkAllSorts(context # " descending with ties in pairs", Array.tabulate(n, func i = (n - i : Nat) / 2));
          checkAllSorts(context # " descending with ties in threes", Array.tabulate(n, func i = (n - i : Nat) / 3));
          let groups = Array.tabulate(n, func _ = random.below(4));
          var key = 4 * n;
          checkAllSorts(context # " descending with random ties", Array.tabulate(n, func i { if (groups[i] == 0) key -= 1; key }));
          checkAllSorts(context # " equal, then descending", Array.tabulate(n, func i = if (i < n / 3) n else (n - i : Nat)));
          checkAllSorts(context # " equal, then ascending", Array.tabulate(n, func i = if (i < n / 3) 0 else i));
          // sorted parts anywhere: sorted blocks of 2, 3 and 7 with keys
          // that tie across blocks, ascending and strictly descending runs of
          // 40 and 100, and a sorted array with a few random keys in the
          // middle
          for (blocks in [2, 3, 7].values()) {
            checkAllSorts(context # " " # blocks.toText() # " sorted blocks", Array.tabulate(n, func i = (i % (n / blocks + 1)) / 2))
          };
          for (run in [40, 100].values()) {
            checkAllSorts(context # " ascending runs of " # run.toText(), Array.tabulate(n, func i = (i % run) / 2));
            checkAllSorts(context # " descending runs of " # run.toText(), Array.tabulate(n, func i = (run - i % run : Nat) + (i / run) % 3));
            checkAllSorts(context # " descending runs with ties of " # run.toText(), Array.tabulate(n, func i = (run - i % run : Nat) / 2 + (i / run) % 3))
          };
          checkAllSorts(context # " sorted with keys inserted in the middle", Array.tabulate(n, func i = if (i % 97 == 50) random.below(n + 1) else i));
          // a sorted or strictly descending prefix of lengths around 9 and
          // n / 8, then random keys that tie with the prefix
          if (n >= 16) for (p in [9, n / 16, (n / 8 - 1 : Nat), n / 8, n / 8 + 1, n / 4, n / 3, (n / 2 - 1 : Nat)].values()) {
            if (p < n) {
              checkAllSorts(context # " ascending prefix of " # p.toText(), Array.tabulate(n, func i = if (i < p) i / 3 else random.below(p / 3 + 1)));
              checkAllSorts(context # " descending prefix of " # p.toText(), Array.tabulate(n, func i = if (i < p) (p - i : Nat) else random.below(p + 2)));
              checkAllSorts(context # " descending prefix with ties of " # p.toText(), Array.tabulate(n, func i = if (i < p) (p - i : Nat) / 2 else random.below(p / 2 + 2)))
            }
          };
          checkAllSorts(context # " descending, then one larger", Array.tabulate(n, func i = if (i + 1 < n) (n - i : Nat) else n + 1))
        }
      }
    )
  }
);

test(
  "an inconsistent compare still returns a permutation of the input",
  func() {
    let random = Random(11);
    func coin(_ : E, _ : E) : Order.Order = switch (random.below(3)) {
      case 0 #less;
      case 1 #equal;
      case _ #greater
    };
    for (n in Nat.range(0, 200)) {
      let input = withIds(Array.tabulate(n, func i = i));
      let a = input.toVarArray<E>();
      a.sortInPlace(coin);
      checkPermutation("VarArray.sortInPlace, size " # n.toText(), input, a.toArray());
      checkPermutation("Array.sort, size " # n.toText(), input, input.sort(coin));
      checkPermutation("VarArray.sort, size " # n.toText(), input, input.toVarArray<E>().sort(coin).toArray());
      checkPermutation("Iter.sort, size " # n.toText(), input, input.values().sort(coin).toArray());
      checkPermutation("List.sort, size " # n.toText(), input, List.fromArray<E>(input).sort(coin).toArray());
      let list = List.fromArray<E>(input);
      list.sortInPlace(coin);
      checkPermutation("List.sortInPlace, size " # n.toText(), input, list.toArray())
    }
  }
);

test(
  "a compare that turns inconsistent partway still returns a permutation",
  func() {
    // Each input is largely in order: the first three quarters ascending,
    // or strictly descending, or a sorted middle half between two
    // scrambled quarters. After `honest` calls the compare answers at
    // random, so the sort meets the inconsistency at a point that depends
    // on `honest`.
    let random = Random(13);
    var honest = 0;
    func late(a : E, b : E) : Order.Order {
      if (honest > 0) {
        honest -= 1;
        return byKey(a, b)
      };
      switch (random.below(3)) {
        case 0 #less;
        case 1 #equal;
        case _ #greater
      }
    };
    func key(shape : Text, n : Nat, i : Nat) : Nat {
      let q = n * 3 / 4;
      switch shape {
        case "ascending" if (i >= q) n + q - i else i;
        case "descending" if (i >= q) n + q - i else n - i;
        case _ if (i < n / 4 or i >= q) (i * 7_919) % n else i
      }
    };
    for (n in Nat.range(17, 200)) {
      for (shape in ["ascending", "descending", "middle run"].values()) {
        let source = withIds(Array.tabulate(n, func i = key(shape, n, i)));
        for (calls in [n / 2, n, 2 * n].values()) {
          let context = ", size " # n.toText() # ", " # shape # ", honest for " # calls.toText();
          honest := calls;
          let a = source.toVarArray<E>();
          a.sortInPlace(late);
          checkPermutation("VarArray.sortInPlace" # context, source, a.toArray());
          honest := calls;
          checkPermutation("Array.sort" # context, source, source.sort(late));
          honest := calls;
          checkPermutation("VarArray.sort" # context, source, source.toVarArray<E>().sort(late).toArray());
          honest := calls;
          checkPermutation("Iter.sort" # context, source, source.values().sort(late).toArray());
          honest := calls;
          checkPermutation("List.sort" # context, source, List.fromArray<E>(source).sort(late).toArray());
          honest := calls;
          let list = List.fromArray<E>(source);
          list.sortInPlace(late);
          checkPermutation("List.sortInPlace" # context, source, list.toArray())
        }
      }
    }
  }
);

suite(
  "isSorted and binarySearch",
  func() {
    test(
      "isSorted agrees across Array, VarArray and List",
      func() {
        for (n in Nat.range(0, 9)) {
          forEachWord(
            n,
            3,
            func keys {
              let expected = do {
                var ok = true;
                for (i in Nat.range(1, n)) if (keys[i - 1] > keys[i]) ok := false;
                ok
              };
              let results = [keys.isSorted(Nat.compare), keys.toVarArray<Nat>().isSorted(Nat.compare), List.fromArray<Nat>(keys).isSorted(Nat.compare)];
              for (r in results.values()) if (r != expected) Runtime.trap("isSorted " # debug_show keys # ": " # debug_show results)
            }
          )
        }
      }
    );
    test(
      "isSorted calls compare with each element and the next one, in that order, in Array and VarArray",
      func() {
        // a compare that is not antisymmetric tells the argument order
        // apart: compare(previous, next) == #less means sorted
        // and recording the pairs shows none is skipped
        let keys = [1, 2, 3];
        let pairs = List.empty<(Nat, Nat)>();
        func alwaysLess(a : Nat, b : Nat) : Order.Order {
          pairs.add((a, b));
          #less
        };
        let sorts : [(Text, () -> Bool)] = [
          ("Array", func() = keys.isSorted(alwaysLess)),
          ("VarArray", func() = keys.toVarArray<Nat>().isSorted(alwaysLess))
        ];
        for ((name, isSorted) in sorts.values()) {
          pairs.clear();
          let result = isSorted();
          if (not result or pairs.toArray() != [(1, 2), (2, 3)]) Runtime.trap(name # ".isSorted with an asymmetric compare: " # debug_show (result, pairs.toArray()))
        }
      }
    );
    test(
      "binarySearch finds each key or where it belongs, in Array, VarArray and List",
      func() {
        let random = Random(3);
        for (n in Nat.range(0, 130)) {
          for (shape in Nat.range(0, 3)) {
            // distinct, with duplicates, all equal
            let keys = Array.tabulate(
              n,
              func i = switch shape {
                case 0 2 * i + 1;
                case 1 2 * (i / 3) + 1;
                case _ 5
              }
            ).sort(Nat.compare);
            let varKeys = keys.toVarArray<Nat>();
            let list = List.fromArray<Nat>(keys);
            let probes = Array.tabulate(10, func _ = random.below(2 * n + 3)).concat([0, 5, 2 * n + 2]);
            for (x in probes.values()) {
              for ((name, result) in [("Array", keys.binarySearch(Nat.compare, x)), ("VarArray", varKeys.binarySearch(Nat.compare, x)), ("List", list.binarySearch(Nat.compare, x))].values()) {
                let ok = switch result {
                  case (#found i) i < n and keys[i] == x;
                  case (#insertionIndex i) {
                    i <= n and (i == 0 or keys[i - 1] < x) and (i == n or keys[i] > x)
                  }
                };
                if (not ok) Runtime.trap(name # ".binarySearch(" # x.toText() # ") in " # debug_show keys # " = " # debug_show result)
              }
            }
          }
        }
      }
    )
  }
);
