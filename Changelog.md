## Next
* `VarArray.sortInPlace`, and the sorts built on it (`VarArray.sort`, `List.sort`, `List.sortInPlace` and `Iter.sort`), keep the sorted or descending runs already in the array, reversing the descending ones and keeping equal elements in their order. From 64 elements on, runs of at least an eighth of the array and at least 32 elements, and from 8,192 elements on runs of at least `size / log2(size)` (a fourteenth to a seventeenth of the array up to 100,000 elements), are kept whole if they start the array or follow another kept run; a run one and a half times as long is kept wherever it is, except for fewer than half that shortest length at its start, which is sorted with the elements before it; equal elements that end a kept descending run stay in it, even if they also begin the run after it; from 17 to 63 elements, a run at the start of at least a quarter of the array and at least 9 elements. The stretches between the runs are sorted, and the pieces merged. At 100,000 elements, a sorted or reversed array takes 90% fewer instructions and no heap, a descending array with ties 79% fewer and no heap, a sorted array with 10 elements appended 79% fewer, one whose first 70% is sorted 46% fewer, four sorted blocks one after another or a sorted array with a random middle tenth 65% fewer, a sorted array with one element changed in the middle 81% fewer, and an array sorted in blocks of a twelfth of it 49% fewer (39% at 10,000 elements). A sorted array of 20 to 32 elements takes 49% fewer instructions and no heap. Random input costs the same within 0.4% from 1,000 elements on, and no more heap; random arrays of 17 to 256 elements take up to 4.5% more instructions for the look for runs (1.9–2.3% from 64 on), and arrays of up to 16 elements at most 1.3% more. The costliest input is still the merge sort's worst case, which now takes up to 11.1% more at 17 elements, 2.8–5.7% more at 64 to 256, 0.3% at 1,000 and the same at 100,000. Inputs whose runs are just too short to keep, such as four sorted blocks of 64 to 100 elements, take up to 24% more than before, but less than a random array of the same size (#588).
* `Iter.sort` collects the elements into an array that doubles its capacity and sorts them in that array, instead of linking a node per element and copying them twice: 11–18% fewer instructions and 70–76% less heap on 1,000 to 100,000 random elements, and 75% fewer instructions and 75% less heap on 100,000 sorted ones. Its iterator lets go of that array when its `next` returns `null`, except an array the elements fill exactly, which has no spare slots and is kept while the iterator exists; the array can be up to twice as large as the number of elements, and has at least 16 slots (#588).
* `Array.sort` returns an array of more than 16 elements that is already sorted as it is, reverses a strictly descending one directly, and keeps runs as `VarArray.sortInPlace` does. At 100,000 elements, a sorted array takes 91% fewer instructions and no heap, a reversed one 90% fewer and 60% less heap, one in descending order with ties 78% fewer and 20% less heap, and a sorted array with 10 random elements appended 73% fewer. Arrays of up to 16 elements take 3–6% fewer instructions, and random arrays of 20 to 32 elements are within 0.9% of before (#588).
* `List.isSorted` calls `compare(previous, next)` and treats `#greater` as out of order, as `Array.isSorted` and `VarArray.isSorted` do. The results only differ for a `compare` that is not antisymmetric (#588).
* Speed up `List` functions that build or rebuild a List, among them `append`, `join`, `flatten`, `fromPure`, `retain`, `deduplicate`, `filter`, `reverse`, `fromIter`, `map` and `tabulate`: at 100,000 elements they take 8–77% fewer instructions. A callback of `retain`, `deduplicate`, `map`, `mapEntries` or `mapResult` that changes the List gets unspecified elements, but the List and the result stay valid unless something traps: `retain` and `deduplicate` now trap with "List changed during retain" or "List changed during deduplicate" when the callback changes the List in a way that could leave it invalid, for example when it changes the size, and the map functions trap with "List shrunk during map" and the like in more cases where `f` removes elements, for example when it clears the List and doesn't refill it to the old size (#584).
* Speed up `List` functions that read all elements or a range of them, among them the iterators, `forEach`, `foldLeft`, `find`, `max`, `toArray`, `sliceToVarArray` and `fill`: at 100,000 elements they take 2–57% fewer instructions, most of them 20–57% (#583).

## 2.7.2
* Fix `List.truncate` and `List.retain`, which trapped on a List created with `List.empty()` or emptied with `clear()`, and `List.fill`, which wrote past the end of a List shrunk with `removeLast`, so that `get` returned elements past the end (#578).
* Fix wrong `List` doc comments, and document Runtime and Space for every `List` function. Among them, `sort` returns a new List: it is not in place, as the doc said. The trap messages of `at`, `reader`, and `forEachInRange` change to name the function, for example "List index out of bounds in at" (#577).
* Fix `List` bugs. `reverseForEachEntry` now passes each element's index, like `forEachEntry`, instead of a counter that started at 0 (wrong since 2.0.0). `list.append(list)` no longer traps, and iterators no longer trap when `next()` is called after the end. `map`, `mapEntries`, and `mapResult` no longer return an invalid List when `f` appends to it. New traps: when the List shrinks while they run, `reverseValues`, which stopped early before, and `reverseEnumerate` trap with "List shrunk during reverse iteration", and the map functions with "List shrunk during map" (#573).
* `pure/List.concat` with an empty second list, and `take`, `split`, and `filter` when they keep the whole list, return the list itself instead of a copy, which saves 40–46% of the instructions in those cases (#569).
* Speed up `pure/Map` and `pure/Set`. With moc 2.2.4, `add` takes 11–14% fewer instructions, `remove` 9–11% fewer, and `pure/Set.contains` 7–8% fewer. Removing an absent key or element, or adding an element already in a `pure/Set`, takes 71–78% fewer (#567).

## 2.7.1
* Speed up `Int.toText` and `Nat.toText`, by up to 97% on large numbers: they convert 18 digits per big-number division instead of one (#570).

## 2.7.0
* Derive `toText` implicit arguments for variants: import the new `Variants` module, plus the new `Unit` module for cases without a payload, and a variant renders the way `debug_show` prints it, for example `#active` or `#banned(3, abuse)`. Add the `toText`, `equal`, and `compare` functions that derivation needs but that were missing: `Blob.toText`, `Order.compare`, `Order.toText`, and `PriorityQueue.equal`, `PriorityQueue.compare`, and `PriorityQueue.toText`, which list elements in priority order (#560).
* Derive `toText`, `equal`, and `compare` implicit arguments for records and tuples of any size whose fields have them, for example to sort an array of records or to use a record as a `Map` key. Import the new `Records` module, or `Tuples`, which gains top-level `toText`, `equal`, and `compare` combiners. Add `Result.toText`. Deprecate `makeToText`, `makeEqual`, and `makeCompare` in `Tuple2`, `Tuple3`, and `Tuple4`: omit the implicit argument to derive it, or pass a function such as `func t = t.toText()`. Fix `Result.equal` and `pure/List.toText`, whose implicit arguments couldn't be omitted because the compiler looked them up as `equalOk` and `f` (#559).

## 2.6.2
* Modernize doc-comment code examples: convert module-function calls to dot notation, strip redundant implicit `compare`/`equal` arguments, and remove unnecessary inline lambda type annotations (#534).
* Replace all uses of the deprecated `.vals()` array/blob iterator method with `.values()` across `src`, `test`, and `bench` (#530).

## 2.6.1
* Remove unnecessary allocations in `List` functions. Raise `List` size limit to `2^61` (#515).
* Fix `Queue` and `pure/Queue` for certain sequences of push + peek (#513).
* Fix: correct List range/slice/get bounds handling (#512).

## 2.6.0
* Add `Base64.decode : Text -> ?Blob`, the inverse of `Base64.encode` (RFC 4648 standard alphabet) (#507).
* Un-deprecate `List.get`, `Map.swap`, `Map.replace`, `Map.take`, `Set.deleteAll`, `Set.insertAll`, and the `Result.Result` type alias. These had no equivalent replacement (e.g. `List.get` returns `?T`, distinct from the trapping `List.at`) (#502).
* Deprecate every `Module.fromX` conversion that has a `Module.toX` counterpart across `Nat`, `NatN`, `Int`, `IntN`, `Float`, `Float32`, `Text`, `Char`, `Blob`, `Array`, `VarArray`, and `Iter` (e.g. `Nat32.fromNat8` → `Nat8.toNat32`, `Int8.fromInt` → `Int.toInt8`, `Float.fromInt` → `Int.toFloat`, `Blob.fromArray` → `Array.toBlob`). The compiler now emits a regular `@deprecated` warning naming the replacement, instead of the caffeine-only `M0235` lint (#501).
* Add `Array.toBlob` and `VarArray.toBlob` so `[Nat8]` and `[var Nat8]` arrays can be converted to `Blob` via dot notation, e.g. `bytes.toBlob()`. Deprecate `Blob.fromArray`, `Blob.fromVarArray`, and `VarArray.fromIter` in favour of the corresponding self-callable forms (`bytes.toBlob()`, `iter.toVarArray()`) (#497).
* Remove wrong `self` parameter from `Principal.fromBlob` (#492). 
  Change `blob.fromBlob()` to `Principal.fromBlob(blob)` if this causes a compile error in your code.

## 2.5.0
* Add `Principal.toActor` — inverse of `fromActor`, casts a Principal to a typed actor reference (#490).
* Adds new `CallerAttributes` module for the new caller attributes IC feature (#491).

## 2.4.0
* Fix `Float32.rem` to use native `%` operator instead of round-tripping through `Float` (#482).
* Flip x/y arg names in `arctan2` functions (#481).
* Add `Float32` module for single-precision (32-bit) floating-point arithmetic (#477).
* Test, benchmark and optimization for `Base64.encode` (#476).
* Update `Base64.encode` doc example (#475).

## 2.3.1
* Fix empty files in 2.3.0 (#473).

## 2.3.0
* Add `Base64` module with `encode : Blob -> Text` (RFC 4648 standard alphabet) (#468).

## 2.2.0
* Make `compare`, `equal`, and `toText` parameters implicit in `Tuples` module (#470).
* Add `fromIter`, `values`, and `clone` to `PriorityQueue` (#467).

## 2.1.0

* Add `Runtime.envVarNames` and `Runtime.envVar` functions (#465).
* Add `contains` to `Array` and `VarArray` (#462).
* Add Caffeine deprecation for `fromVarArray` and `fromArray` (#458).
* **Breaking:** `Int8.fromInt32` no longer takes inappropriate `self` parameter (#456).
  Use `let` (not `func`) bindings to rebind `Prim` functions, reducing call overhead and some allocation.
* Optimise various `fromIntX`, `toIntX` conversions (#455).
* Optimize `VarArray/sortInPlace` (#453).
* Fix error in documentation for `Float.nearest` (#449).

## 2.0.0
* Adds documentation for `WeakReference` module (#444).
* Context dot syntax and implicit `compare` parameters enabled (#441).
  Rename 1st parameters to `self` to enable the context dot syntax.
  Make `compare` parameters implicit to skip them at call sites.
  * **Breaking:** `Text.join`, `Float.format` parameter order swap.
  * Add missing conversion functions like `toArray`, `fromVarArray`, etc.
    * `Set` : `toSet`, `fromArray`, `toArray`, `toPure`
    * `Int` : `toFloat`
    * `List` : `toArray`
    * `Map` : `fromArray`, `fromIter`, `fromPure`, `fromVarArray`, `toArray`, `toMap`
    * `Nat` : `toFloat`, `toInt`
    * `Nat32` : `toChar`
    * `Queue` : `fromVarArray`, `reverseValues`, `toArray`, `toPure`, `toQueue`
    * `Stack` : `fromArray`, `fromVarArray`, `reverseValues`, `toArray`, `toPure`, `toStack`
    * `VarArray` : `toArray`
* Simplify `Random.seedFromState` implementation (#438).
* Add `find` and `findIndex` to `Stack` (#435).
* Add conversions between any two `Int*` types (#433).
* Add conversions between any two `Nat*` types (#431).
* Add conversions between `Nat8` and all other `Nat` types (#430).
* Add `append` to `List` (#427).
* Add `retain` to `List` (#426).
* Add `deduplicate` to `List` (#425).
* Add `reader` function to `List` (#423).
* Optimized `sort` and `sortInPlace` for `VarArray`, `List`, `Array` (#422).
* Simplify `isSorted` logic (#421).
* Add `isSorted` to `Array` and `VarArray` (#414).
* Improve CI for external contributions (#413).
* Add `forEachInRange` to `List` (#411).
* Add `fill` to `List` (#410).
* Add `truncate` to `List` (#409).
* Add `isSorted` to `List` (#408).
* **Breaking:** Rename `sort` to `sortInPlace`, add `sort` (#405).
* Add `isCleanReject` to `Error`, align reject code order with IC interface specification and improve comments (#401).
* internal: updates `matchers` dev-dependency (#394).
* Add `PriorityQueue` (#392).
* Add support for Weak references (#388).
* Clarify difference between `List` and `pure/List` in doc comments (#386).
* Added `tabulate`, `flatten`, `join`, `mapInPlace`, `mapEntries`, `mapResult`, `flatMap`, `nextIndexOf`, `prevIndexOf`, `range`, `sliceToArray`, `sliceToVarArray` to `List` (#350).
* Optimize methods in `List<T>` (#337).

## 1.0.0

* Add `sliceToVarArray()` to `Array` and `VarArray` (#377).
* **Breaking:** Standardize function argument order (#376).
* Add `binarySearch()` to `Array`, `VarArray`, and `List` modules (#375).
* Add example usage documentation to `Types` module (#374).
* Address inconsistent treatment of empty iterators by range functions in `Int` and `Nat` (#369).
* Fix corner cases in `Nat.rangeByInclusive()` (#368).
* **Breaking:** Rename `List.get()` to `List.at()` and `List.getOpt()` to `List.get()` (#367).
* Add `Text.foldLeft()` (#366).
* **Breaking:** Adjust `Int.fromText()` to return `null` instead of `?0` for `"+"` and `"-"` (#365).
* Fix corner case in `sliceToArray()` (#364).
* Add `uniform64()`, `nat64()`, `natRange()`, and `intRange()` to `AsyncRandom` class (#360).
* Make `Nat.toText()` slightly more performant (#358).

## 0.6.0

* Update style guidelines (#353).
* Add `Text.reverse()` (#351).
* Add `fromArray()` and `toArray()` to `Queue` and `pure/Queue` (#349).
* Add `explode()` to `Int16`/`32`/`64`, `Nat16`/`32`/`64`, slicing fixed-length numbers into constituent bytes (#346).
* Fix a typo in the `VarArray` documentation (#338).
* Fix a bug in `List.last()` (#336).
* Perf: Uses the new `Array_tabulateVar` primitive to speed up various function in `VarArray` (#334).
* **Breaking:** Enable persistence of `Random` and `AsyncRandom` state in stable memory (#329).

## 0.5.0

* **Breaking:** Adjust `List` and `pure/List` APIs for consistency (#322).
* Fix: `first()` and `last()` from `List` now return `null` on empty lists instead of trapping (#312).
* Add `reverse()` function to the `pure/Queue` module (#229).
* Add `pure/RealTimeQueue` module - an alternative immutable double-ended queue implementation with worst-case `O(1)` time complexity for all operations but worse amortized performance (#229).
  * Refer to the `Queues.bench.mo` benchmark for comparison with other queue implementations.
* Rename `Map.replaceIfExists()` to `Map.replace()` (#286).
* Add `entriesFrom()` and `reverseEntriesFrom()` to `Map`, `valuesFrom()` and `reverseValuesFrom()` to `Set` and `Text.toText()` (#272).
* Update code examples in doc comments (#224, #282, #303, #315).
* Add `findIndex()` function to modules with `find()` (#321).

## 0.4.0

* Add `isReplicated : () -> Bool` to `InternetComputer` (#213).
* Use `Order` type instead of the inlined variant (#270).
* Fix argument order for `Result.compare()` and `Result.equal()` (#268).
* Add `isEmpty : _ -> Bool` to `Blob` and `Text` (#263).
* Make `pure/List` and `pure/Queue` stack-safe (#252).
* Optimize `Iter.reverse` (#266).
* Fix List growing bug (#251).
* Improve `Iter.mo` with new functions and documentation (#231).
* Adjust `Random` representation to allow persistence in stable memory (#226).
* Fix bug in `Array.enumerate()` and `VarArray.enumerate()` (#233).
* Add `burn : <system>Nat -> Nat` to `Cycles` (#228).
* Fix bug in `Iter.step()`
* Fix bug in `Array.enumerate()` / `VarArray.enumerate()`
* Adjust `Random` representation to allow persistence in stable memory
* Add `Tuples` module

## 0.3.0

* Rename `List.push()` to `pushFront()` and `List.pop()` to `popFront()` (#219).

## 0.2.2

* Add range functions to `Random.crypto()` (#215).
* Add `isRetryPossible : Error -> Bool` to `Error` (#211).

## 0.2.1

* Cleanups in `pure/List` test, fixes and docstrings in `pure/Queue`
* Bump `motoko-matchers` to 1.3.1

## 0.2.0

* Make `replyDeadline` an optional return type

## 0.1.1

* Update readme

## 0.1.0

* Initial release
