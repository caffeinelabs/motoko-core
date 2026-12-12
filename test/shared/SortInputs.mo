// Inputs for the sort tests of Array and VarArray, chosen so that every
// path of the sort runs: insertion sort up to 8 elements, merge sort alone
// up to 16, a run at the start up to 63, runs anywhere from 64 on (runs
// and the other terms are defined in the glossary of MergeSort.mo). Each
// shape is tried at each size; test/Sort.test.mo checks stability and many
// more shapes across all the sorts.

import Array "../../src/Array";
import VarArray "../../src/VarArray";

module {
  public let sizes : [Nat] = [0, 1, 2, 3, 8, 9, 16, 17, 40, 63, 64, 100, 1_000];

  /// (description, keys) for every size and shape.
  public func inputs() : [(Text, [Nat])] {
    let shapes : [(Text, Nat -> [Nat])] = [
      ("scrambled with duplicates", func n = Array.tabulate(n, func i = (i * 7_919 + 13) % 101)),
      ("sorted", func n = Array.tabulate(n, func i = i / 2)),
      ("strictly descending", func n = Array.tabulate(n, func i = (n - i : Nat))),
      ("descending with ties", func n = Array.tabulate(n, func i = (n - i : Nat) / 2)),
      ("sorted, then 3 smaller appended", func n = Array.tabulate(n, func i = if (i + 3 < n) i + 3 else (n - i : Nat))),
      // block k is [ceil(k * n / 4), ceil((k + 1) * n / 4)), so every block
      // is nonempty from 4 elements on
      ("4 sorted blocks", func n = Array.tabulate(n, func i = (i - (i * 4 / n * n + 3) / 4 : Nat))),
      ("strictly descending, then ascending", func n = Array.tabulate(n, func i = if (i < n / 2) (n - i : Nat) else i))
    ];
    let result : [[(Text, [Nat])]] = Array.tabulate(
      sizes.size(),
      func s = Array.tabulate(
        shapes.size(),
        func k {
          let (name, keys) = shapes[k];
          (name # ", " # debug_show sizes[s] # " elements", keys(sizes[s]))
        }
      )
    );
    result.flatten()
  };

  /// Insertion sort, the reference the sorts are checked against.
  public func referenceSort(keys : [Nat]) : [Nat] {
    let a = keys.toVarArray<Nat>();
    var i = 1;
    while (i < a.size()) {
      let x = a[i];
      var j = i;
      while (j > 0 and a[j - 1] > x) {
        a[j] := a[j - 1];
        j -= 1
      };
      a[j] := x;
      i += 1
    };
    a.toArray()
  }
}
