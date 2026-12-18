// @testmode wasi

// Sorting and the functions that rely on sorted input, across Array,
// VarArray, Iter and List. Sort.sizes.test.mo checks stability at every size
// up to 300 and at large sizes, Sort.runs.test.mo around the lengths of runs;
// the checks they share are in shared/SortChecks.mo.
//
// Runs, kept runs, stretches, pieces, ties, leaves and the scan (the look
// for runs) are the terms of the glossary at the top of
// src/internal/MergeSort.mo.
//
// The small sizes are exhaustive, because sortInPlace sorts up to 8
// elements, and the halves of merge sort, with unrolled insertion sorts in
// src/internal/InsertionSort.mo, one case per length.

import Array "../src/Array";
import Iter "../src/Iter";
import List "../src/List";
import Nat "../src/Nat";
import Order "../src/Order";
import Runtime "../src/Runtime";
import VarArray "../src/VarArray";
import InsertionSort "../src/internal/InsertionSort";
import { test; suite } "mo:test";
import { type E; Random; byKey; withIds; log2; runThreshold; Counter; checkStableSort; checkPermutation; checkAllSorts; forEachWord; forEachPermutation } "shared/SortChecks";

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
  InsertionSort.insertionSortSmall(a, a, byKey, 2 : Nat32, len);
  checkStableSort("insertionSortSmall " # debug_show keys, input, Array.tabulate(n, func i = a[i + 2]));
  if (a[0] != sentinel or a[1] != sentinel or a[n + 2] != sentinel or a[n + 3] != sentinel) {
    Runtime.trap("insertionSortSmall " # debug_show keys # " wrote outside its range")
  };

  // moved from position 1 of `from` to position 3 of `to`
  let from = VarArray.tabulate<E>(n + 2, func i = if (i < 1 or i >= n + 1) sentinel else input[i - 1]);
  let to = VarArray.repeat<E>(sentinel, n + 5);
  InsertionSort.insertionSortSmallMove(from, to, byKey, 1 : Nat32, len, 3 : Nat32);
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
    )
  }
);

// The sorts must use the order already in their input: these tests count
// comparisons. checkAllSorts already checks that Iter.sort, VarArray.sort
// and the List sorts make as many as VarArray.sortInPlace, so only
// VarArray.sortInPlace and Array.sort are counted here.
suite(
  "comparisons",
  func() {
    func count(sort : ((E, E) -> Order.Order) -> ()) : Nat {
      let counter = Counter();
      sort(counter.compare);
      counter.calls
    };
    func inPlace(keys : [Nat]) : Nat {
      let a = withIds(keys).toVarArray<E>();
      count(func c = a.sortInPlace(c))
    };
    func array(keys : [Nat]) : Nat {
      let a = withIds(keys);
      count(func c = ignore a.sort(c))
    };

    test(
      "a sorted, all-equal or strictly descending array of more than 16 elements costs n - 1",
      func() {
        let sizes = Array.tabulate(284, func i = i + 17).concat([511, 512, 513, 1_000, 4_096]);
        for (n in sizes.values()) {
          for ((shape, keys) in [("sorted", Array.tabulate(n, func i = i / 2)), ("all equal", Array.repeat(5, n)), ("strictly descending", Array.tabulate(n, func i = (n - i : Nat)))].values()) {
            for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
              if (result != (n - 1 : Nat)) Runtime.trap(name # ", " # shape # ", size " # n.toText() # ": " # result.toText() # " comparisons")
            }
          }
        }
      }
    );

    test(
      "a descending array with ties of more than 16 elements costs 2 * (n - 1)",
      func() {
        // n - 1 to find the run, n - 1 to put the ties back in order
        let sizes = Array.tabulate(284, func i = i + 17).concat([511, 512, 513, 1_000, 4_096]);
        for (n in sizes.values()) {
          for ((shape, keys) in [("ties in pairs", Array.tabulate(n, func i = (n - i : Nat) / 2)), ("equal, then strictly descending", Array.tabulate(n, func i = if (i < 3) n else (n - i : Nat)))].values()) {
            for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
              if (result != 2 * (n - 1 : Nat)) Runtime.trap(name # ", " # shape # ", size " # n.toText() # ": " # result.toText() # " comparisons")
            }
          }
        }
      }
    );

    test(
      "at 64 elements, two runs of exactly 32 are kept",
      func() {
        // 32 is the shortest run kept at 64 elements: n - 1 comparisons to
        // find the runs and at most n to merge them, where a merge sort of
        // the whole array takes more
        let n = 64;
        let keys = Array.tabulate(n, func i = (i + n / 2) % n);
        for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
          if (result > (2 * n - 1 : Nat)) Runtime.trap(name # ", two runs of 32: " # result.toText() # " comparisons")
        }
      }
    );

    test(
      "from 8,192 elements on, runs of n / log2(n) are kept",
      func() {
        // Sorted blocks of exactly n / log2(n) elements, the shortest run
        // kept from 8,192 elements on, where log2(n) is the number of bits
        // of n (14 at 8,192, 17 at 100,000): a longer shortest run would
        // keep none of them. Every block is kept, and the last few elements
        // are sorted alone:
        // n - 1 comparisons to find the runs, at most k * (log2(k) + 1) for
        // the k left over, and at most n per round of merges. A merge sort
        // of the whole array takes more.
        for (n in [8_192, 16_383, 100_000].values()) {
          let block = runThreshold(n);
          let keys = Array.tabulate(n, func i = i % block);
          let k = n % block;
          let p = n / block + (if (k > 0) 1 else 0);
          let bound = (n - 1 : Nat) + k * (log2(k) + 1) + n * log2(p);
          for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
            if (result > bound) Runtime.trap(name # ", blocks of n / log2(n), size " # n.toText() # ": " # result.toText() # " comparisons, more than " # bound.toText())
          }
        }
      }
    );

    test(
      "a run that begins with the equal elements ending a descending run is kept",
      func() {
        // [100], 30 zeros, 1 to 18, 15 zeros: the descending run [100, 0,
        // ..., 0] is too short to keep, and its 30 zeros also start the run
        // of 48 up to 18. The run is kept: one stretch of 16, the run and
        // the 15 zeros, within n - 1 + k * (log2(k) + 1) + n * log2(3)
        // comparisons. If the zeros stayed with the descending run, the run
        // would have 18 elements and the array would be sorted whole.
        let n = 64;
        let keys = Array.tabulate(n, func i = if (i == 0) 100 else if (i <= 30) 0 else if (i <= 48) (i - 30 : Nat) else 0);
        let bound = (n - 1 : Nat) + 16 * (log2(16) + 1) + n * log2(3);
        for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
          if (result > bound) Runtime.trap(name # ": " # result.toText() # " comparisons, more than " # bound.toText())
        }
      }
    );

    test(
      "long runs are kept: the comparisons stay within the scan, the sort of the rest and the merges",
      func() {
        // With k elements outside the kept runs and p pieces in all, the
        // sort makes at most n - 1 comparisons to find the runs, at most
        // k * (log2(k) + 1) to sort the rest, and at most n per round of
        // merges, of which there are log2(p). A random array of 1,000
        // elements takes about 9,100, of 4,096 about 45,800.
        let random = Random(5);
        for (n in [1_000, 4_096].values()) {
          let m = n / 8;
          // (shape, keys, k, p)
          let shapes : [(Text, [Nat], Nat, Nat)] = [
            ("sorted + 10 appended", Array.tabulate(n, func i = if (i + 10 < n) i else random.below(n)), 10, 2),
            ("sorted, 1 changed in the middle", Array.tabulate(n, func i = if (i == n / 2) random.below(n) else i), 1, 3),
            ("4 sorted blocks", Array.tabulate(n, func i = i % (n / 4)), 0, 4),
            ("strictly descending, then ascending", Array.tabulate(n, func i = if (i < n / 2) (n - i : Nat) else i), 0, 2),
            ("3/4 sorted, then random", Array.tabulate(n, func i = if (i < n * 3 / 4) i else random.below(n)), n / 4, 2),
            // the scan jumps into the run and sorts fewer than m / 2 of
            // its elements with the random ones
            ("random 1/8, then sorted", Array.tabulate(n, func i = if (i < m) random.below(n) else i), m + m / 2, 2)
          ];
          for ((shape, keys, k, p) in shapes.values()) {
            let bound = (n - 1 : Nat) + k * (log2(k) + 1) + n * log2(p);
            for ((name, result) in [("VarArray.sortInPlace", inPlace(keys)), ("Array.sort", array(keys))].values()) {
              if (result > bound) Runtime.trap(name # ", " # shape # ", size " # n.toText() # ": " # result.toText() # " comparisons, more than " # bound.toText())
            }
          }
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

test(
  "a compare that is not a total order costs at most 2 * n * log2(n) comparisons",
  func() {
    // Random and constant answers, cycles of answers and blocks of lengths
    // around runThreshold(n), a compare that depends only on the elements
    // but is not transitive, and the usual mistakes in comparing keys. The
    // order of the result is unspecified then, but every sort must return
    // each element once, within O(n log n) comparisons. VarArray.sort and
    // the List sorts run VarArray.sortInPlace's sort.
    type Compare = (E, E) -> Order.Order;

    let random = Random(17);
    func answers(less : Nat, equal : Nat, greater : Nat) : Compare = func(_, _) {
      let r = random.below(less + equal + greater);
      if (r < less) #less else if (r < less + equal) #equal else #greater
    };
    // `first`, m times #equal, the other of #less and #greater, m times
    // #equal, and again.
    func cyclic(m : Nat, first : Order.Order) : Compare {
      var k = 0;
      func(_, _) {
        let answer = if (k == 0) first else if (k == m + 1) (if (first == #less) #greater else #less) else #equal;
        k := (k + 1) % (2 * m + 2);
        answer
      }
    };
    // By position, the id: neighbours form blocks of b elements, each
    // strictly descending with a tie at its end, and the blocks ascend.
    // Any two elements that are not neighbours are equal.
    func blocks(b : Nat) : Compare = func(x, y) {
      if (x.1 == y.1 + 1) {
        let j = x.1 % b;
        if (j == 0) #greater else if (j + 1 == b) #equal else #less
      } else if (y.1 == x.1 + 1) {
        let j = y.1 % b;
        if (j == 0) #less else if (j + 1 == b) #equal else #greater
      } else #equal
    };

    // (name, compare for n elements and runThreshold(n), whether it looks at keys)
    let cases : [(Text, (Nat, Nat) -> Compare, Bool)] = [
      ("random answers", func(_, _) = answers(1, 1, 1), false),
      ("random, mostly #equal", func(_, _) = answers(1, 8, 1), false),
      ("random, mostly #less", func(_, _) = answers(8, 1, 1), false),
      ("random, mostly #greater", func(_, _) = answers(1, 1, 8), false),
      ("always #less", func(_, _) = func(_, _) = #less, false),
      ("always #equal", func(_, _) = func(_, _) = #equal, false),
      ("always #greater", func(_, _) = func(_, _) = #greater, false),
      ("cyclic, m = threshold - 3", func(_, r) = cyclic(r - 3 : Nat, #less), false),
      ("cyclic, m = 3 * threshold / 4", func(_, r) = cyclic(3 * r / 4, #less), false),
      ("cyclic, m = threshold / 2", func(_, r) = cyclic(r / 2, #less), false),
      ("cyclic, m = 7", func(_, _) = cyclic(7, #less), false),
      ("cyclic from #greater, m = threshold - 3", func(_, r) = cyclic(r - 3 : Nat, #greater), false),
      ("blocks of threshold - 1", func(_, r) = blocks(r - 1 : Nat), false),
      ("blocks of 3 * threshold / 4", func(_, r) = blocks(3 * r / 4), false),
      ("blocks of threshold / 2 + 1", func(_, r) = blocks(r / 2 + 1), false),
      ("never #equal: #less if <=", func(_, _) = func(a, b) = if (a.0 <= b.0) #less else #greater, true),
      ("equal if within 2", func(_, _) = func(a, b) = if (a.0 + 2 >= b.0 and b.0 + 2 >= a.0) #equal else Nat.compare(a.0, b.0), true),
      ("key 0 equal to every key", func(_, _) = func(a, b) = if (a.0 == 0 or b.0 == 0) #equal else Nat.compare(a.0, b.0), true),
      ("key 0 greater than every key, both ways", func(_, _) = func(a, b) = if (a.0 == 0 or b.0 == 0) #greater else Nat.compare(a.0, b.0), true),
      (
        "rock-paper-scissors on key % 3",
        func(_, _) = func(a, b) {
          let (x, y) = (a.0 % 3, b.0 % 3);
          if (x == y) Nat.compare(a.0, b.0) else if ((x + 1) % 3 == y) #less else #greater
        },
        true
      )
    ];
    let sorts : [(Text, ([E], Compare) -> [E])] = [
      ("VarArray.sortInPlace", func(input, compare) { let a = input.toVarArray<E>(); a.sortInPlace(compare); a.toArray() }),
      ("Array.sort", func(input, compare) = input.sort(compare)),
      ("Iter.sort", func(input, compare) = input.values().sort(compare).toArray())
    ];

    for (n in [17, 40, 63, 64, 65, 100, 255, 256, 1_000, 4_096, 10_000].values()) {
      let threshold = runThreshold(n);
      let bound = 2 * n * log2(n);
      let shapes : [(Text, [Nat])] = [
        ("random", Array.tabulate(n, func _ = random.below(n))),
        ("sorted", Array.tabulate(n, func i = i)),
        ("descending", Array.tabulate(n, func i = (n - i : Nat))),
        ("few keys", Array.tabulate(n, func _ = random.below(n / 8 + 2))),
        ("sorted, a tenth changed", Array.tabulate(n, func i = if (random.below(10) == 0) random.below(n) else i))
      ];
      for ((name, make, keyed) in cases.values()) {
        for ((shape, keys) in (if (keyed) shapes else [shapes[1]]).values()) {
          let input = withIds(keys);
          for ((sortName, sort) in sorts.values()) {
            let context = sortName # ", " # name # ", " # shape # ", size " # n.toText();
            let compare = make(n, threshold);
            var count = 0;
            func limited(a : E, b : E) : Order.Order {
              count += 1;
              if (count > bound) Runtime.trap(context # ": more than " # bound.toText() # " comparisons");
              compare(a, b)
            };
            checkPermutation(context, input, sort(input, limited))
          }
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
      "isSorted calls compare with each element and the next one, in that order, everywhere",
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
          ("VarArray", func() = keys.toVarArray<Nat>().isSorted(alwaysLess)),
          ("List", func() = List.fromArray<Nat>(keys).isSorted(alwaysLess))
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
