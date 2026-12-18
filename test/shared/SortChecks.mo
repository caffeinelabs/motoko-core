// Checks shared by the sort tests: test/Sort.test.mo, test/Sort.sizes.test.mo
// and test/Sort.runs.test.mo, which are separate files because a wasi test
// never frees what it allocates.
//
// Elements are (key, id) pairs, where id is the position in the input, and
// the comparisons look at the key only. So a result is exactly the stable
// sort of its input iff it is sorted by key, the ids of equal keys are
// ascending, and it holds every input element once. checkStableSort checks
// that without sorting anything itself.

import Array "../../src/Array";
import Iter "../../src/Iter";
import List "../../src/List";
import Nat "../../src/Nat";
import Nat64 "../../src/Nat64";
import Order "../../src/Order";
import Runtime "../../src/Runtime";
import VarArray "../../src/VarArray";
import MergeSort "../../src/internal/MergeSort";
import PRNG "../../src/internal/PRNG";

module {
  public type E = (Nat, Nat);

  /// Random numbers from the library's SFC64 generator, seeded, so that
  /// failures reproduce. src/Random.mo cannot be used here: it has async
  /// functions, which a wasi test cannot compile.
  public class Random(seed : Nat64) {
    let generator = PRNG.sfc64a();
    generator.init(seed);
    public func below(bound : Nat) : Nat = (generator.next() % bound.toNat64()).toNat()
  };

  public func byKey(a : E, b : E) : Order.Order = Nat.compare(a.0, b.0);

  /// byKey that counts its calls in `calls`.
  public class Counter() {
    public var calls = 0;
    public func compare(a : E, b : E) : Order.Order {
      calls += 1;
      Nat.compare(a.0, b.0)
    }
  };

  func show(xs : [E]) : Text = debug_show xs;

  /// `keys` with ids: [(keys[0], 0), (keys[1], 1), ...]
  public func withIds(keys : [Nat]) : [E] = Array.tabulate(keys.size(), func i = (keys[i], i));

  /// The smallest l with 2 ** l >= n.
  public func log2(n : Nat) : Nat {
    var l = 0;
    while (2 ** l < n) l += 1;
    l
  };

  /// Lengths around which a sort that keeps sorted runs may change what it
  /// does with them, for n elements: 9 below 36, n / 4 below 64, 32 below
  /// 256, n / 8 below 8,192, and n / bitlength(n) from there. The same as
  /// longRunFor in src/internal/MergeSort.mo, the shortest run it keeps.
  public func runThreshold(n : Nat) : Nat {
    var bits = 0;
    while (2 ** bits <= n) bits += 1;
    if (n < 36) 9 else if (n < 64) n / 4 else if (n < 256) 32 else if (n < 8_192) n / 8 else n / bits
  };

  /// Traps unless `output` is the stable sort of `input` by key.
  public func checkStableSort(context : Text, input : [E], output : [E]) {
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
  public func checkPermutation(context : Text, input : [E], output : [E]) {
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
  /// make the same number of comparisons: Iter.sort sorts a prefix of a
  /// larger array, and that must not change what the sort does.
  public func checkAllSorts(context : Text, keys : [Nat]) {
    let input = withIds(keys);
    let counter = Counter();

    let inPlace = input.toVarArray<E>();
    inPlace.sortInPlace(counter.compare);
    let expectedCalls = counter.calls;
    checkStableSort(context # ", VarArray.sortInPlace", input, inPlace.toArray());
    func checkCalls(name : Text) {
      if (counter.calls != expectedCalls) {
        Runtime.trap(context # ", " # name # " made " # counter.calls.toText() # " comparisons, VarArray.sortInPlace " # expectedCalls.toText())
      }
    };

    // MergeSort.sortInPlace sorts a prefix, as Iter.sort uses it, and must not
    // touch the rest: comparing an element after it traps, and the check
    // below catches any write there
    let n = input.size();
    let sentinel : E = (0, n);
    let prefix = VarArray.tabulate<E>(n + 3, func i = if (i < n) input[i] else sentinel);
    func guarded(a : E, b : E) : Order.Order {
      if (a.1 >= n or b.1 >= n) Runtime.trap(context # ", MergeSort.sortInPlace compared an element past the prefix");
      counter.compare(a, b)
    };
    counter.calls := 0;
    MergeSort.sortInPlace(prefix, n.toNat32(), guarded);
    checkCalls("MergeSort.sortInPlace of a prefix");
    checkStableSort(context # ", MergeSort.sortInPlace of a prefix", input, Array.tabulate(n, func i = prefix[i]));
    if (prefix[n] != sentinel or prefix[n + 1] != sentinel or prefix[n + 2] != sentinel) {
      Runtime.trap(context # ", MergeSort.sortInPlace wrote past the prefix")
    };

    let source = input.toVarArray<E>();
    counter.calls := 0;
    let sorted = source.sort(counter.compare);
    checkCalls("VarArray.sort");
    checkStableSort(context # ", VarArray.sort", input, sorted.toArray());
    if (source.toArray() != input) Runtime.trap(context # ", VarArray.sort changed its input");

    checkStableSort(context # ", Array.sort", input, input.sort(byKey));
    counter.calls := 0;
    let fromIter = input.values().sort(counter.compare).toArray();
    checkCalls("Iter.sort");
    checkStableSort(context # ", Iter.sort", input, fromIter);

    let list = List.fromArray<E>(input);
    counter.calls := 0;
    let sortedList = list.sort(counter.compare);
    checkCalls("List.sort");
    checkStableSort(context # ", List.sort", input, sortedList.toArray());
    if (list.toArray() != input) Runtime.trap(context # ", List.sort changed its input");
    counter.calls := 0;
    list.sortInPlace(counter.compare);
    checkCalls("List.sortInPlace");
    checkStableSort(context # ", List.sortInPlace", input, list.toArray())
  };

  /// Calls `f` with every array of `length` keys below `base`.
  public func forEachWord(length : Nat, base : Nat, f : [Nat] -> ()) {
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
  public func forEachPermutation(n : Nat, f : [Nat] -> ()) {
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
  }
}
