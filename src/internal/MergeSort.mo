// The sort behind every sorting function of the library. VarArray.sortInPlace
// and Iter.sort call sortInPlace, and Array.sort calls sortArray;
// VarArray.sort, List.sort and List.sortInPlace go through
// VarArray.sortInPlace.
//
// The sort is stable: elements that compare as equal keep their order. It
// makes O(n log n) comparisons on any input, and n - 1 on a sorted array of
// more than 16 elements.
//
// It is a merge sort. A merge sort splits the array in two halves, sorts
// each half the same way, and then merges the two sorted halves into one:
// it compares the first elements of the two halves, takes the smaller one,
// and repeats. A merge needs room outside the array: the elements of one
// half move to a buffer first. The buffer holds at most half the array, and
// it is the only memory sortInPlace allocates that grows with the array;
// from 64 elements on, when naturalSort keeps a run, it also allocates an
// array that records the pieces: at most 17 slots below 8,192 elements,
// 2 * log2(n) + 1 from 8,192 on, log2(n) being the number of bits of n
// (35 slots at 100,000). sortArray also allocates a mutable copy and the
// result.
//
// What runs depends on the size n of the array:
//
// - n <= 8: an insertion sort, unrolled by hand for every length, in
//   InsertionSort.mo. An insertion sort takes the elements one by one and
//   moves each one back past the larger elements before it.
// - 8 < n <= noScanSize (16): the merge sort alone, Merge.mergeSortInPlace. It
//   splits the array down to leaves of 4 to 8 elements, sorts those by
//   insertion sort, and merges them back up. The terms are defined in the
//   glossary below.
// - n > noScanSize: naturalSort. Real inputs are often partly in order: a
//   sorted array with a few elements appended, two sorted arrays put one
//   after the other, an array sorted the other way round. naturalSort first
//   looks for runs, ranges of the array that are already in order or in
//   reverse order; it reverses the long reverse ones in place, keeping equal
//   elements in their order. It keeps the long runs as they are, sorts the
//   stretches between them with Merge.mergeSortInPlace, and then merges the
//   sorted pieces with Merge.mergeRuns. A sorted array costs n - 1
//   comparisons and no writes, and a random one costs what the merge sort
//   alone costs, plus the few comparisons spent looking for runs. Timsort,
//   the sort of Python and Java, uses the order already present in the same
//   way; this version is simpler and only keeps long runs, of at least an
//   eighth of the array, or n / log2(n) elements on large arrays, where it
//   finds them.
//
// sortArray sorts an immutable array into a new one, the same way, and
// returns an array that is already sorted as it is, without copying it.
//
// Glossary
//
// - range: array[from, to), the elements from index `from` up to, not
//   including, index `to`.
// - non-decreasing: each element is greater than or equal to the one
//   before it; strictly decreasing: each is less than the one before;
//   non-increasing: each is less than or equal to the one before.
// - tie: two neighbours that compare as #equal. A group is a range of
//   equal neighbours that cannot be made longer.
// - run: a range that is non-decreasing or non-increasing, as long as the
//   order lasts. runLength reads one from its first element: equal
//   elements at the start belong to it, and the first two unequal elements
//   set its direction.
// - direction: how a run is ordered, the type Direction: #nonDecreasing,
//   #decreasing (strictly decreasing), or #nonIncreasingTies (non-increasing
//   with at least one tie). A descending run is one of the last two.
// - straighten: put a descending run in non-decreasing order in place. The
//   run is reversed, which also reverses each of its groups; restoreTies
//   reverses every group back, so that equal elements keep their order.
// - look for runs: reading the array for runs, run after run, before
//   sorting; the tests call it the scan. Arrays of up to noScanSize
//   elements skip it.
// - longRun: the shortest run that is kept: max(9, n / 4) below 64
//   elements, max(32, n / 8) from 64 to 8,191, and n / log2(n) from 8,192
//   on, where log2(n) is the number of bits of n; longRunFor computes it.
// - kept run: a run of at least longRun elements that the sort leaves in
//   place, straightened, instead of sorting it. Below 64 elements only the
//   run at the start can be kept.
// - stretch: a range before, between or after the kept runs. A stretch is
//   sorted by the top-down merge sort; a stretch is not a run.
// - piece: a kept run or a stretch. The pieces cover the array in order,
//   and their lengths are recorded in `lengths`, a stretch marked with
//   stretchBit until it is sorted.
// - merge: turning two sorted neighbouring ranges, the low side and the
//   high side after it, into one sorted range, with one of the two, or the
//   result, in the buffer.
// - buffer: memory outside the array that a merge needs, at most half of
//   the array, allocated once per sort.
// - top-down merge sort: Merge.mergeSortInPlace. It splits a range into
//   halves, sorts each half the same way and merges them.
// - leaf: a range of 4 to 8 elements at the bottom of the top-down merge
//   sort, sorted by the insertion sort of InsertionSort.mo.
// - stable: elements that compare as #equal keep their order.
//
// The file reads from the bottom up: helpers come before the functions that
// use them. Three child modules come first, each showing only what the rest
// of the file uses, with its own helpers private:
//
// - Merge: the top-down merge sort and the merges.
// - Runs: finding runs, and putting a descending one in order.
// - Pieces: naturalSort from 64 elements on, around the runs it keeps.
//
// Then come sortSmallArray and naturalSort, and last the two functions the
// library calls, sortInPlace and sortArray.

import Order "../Order";
import Prim "mo:⛔";
import InsertionSort "InsertionSort";

module {
  let nat = Prim.nat32ToNat;

  // Up to this size the sorts do not look for runs. On a random array the
  // look stops after 2 or 3 comparisons that the sort then makes again, and
  // on a small array that is a large share of the cost.
  let noScanSize : Nat32 = 16;

  // sortPieces marks a stretch with the top bit of its length.
  let stretchBit : Nat32 = 0x8000_0000;
  let lengthMask : Nat32 = 0x7fff_ffff;

  // The direction of a run: non-decreasing, strictly decreasing, or
  // non-increasing with equal neighbours somewhere.
  type Direction = { #nonDecreasing; #decreasing; #nonIncreasingTies };

  // longRun for an array of `size` elements, the length of the shortest run
  // that is kept: max(9, size / 4) below 64 elements, max(32, size / 8)
  // from 64 to 8,191, and size / log2(size) from 8,192 on, log2(size) being
  // the number of bits of size (14 to 32).
  //
  // Merging a short run with the rest costs more than sorting it along with
  // its neighbours. Keeping a run of p elements saves about p * log2(size)
  // element moves and costs a merge of the whole array, so it pays from
  // about size / log2(size). Below 8,192 elements that costs random input
  // and runs just too short to keep up to 0.7% more (the look for runs
  // reads more short runs to their end), so an eighth stays there. Below 64
  // elements only the run at the start is kept, and a run of less than a
  // quarter of the array saves less than the merge costs.
  func longRunFor(size : Nat32) : Nat32 {
    if (size < 36) 9
    else if (size < 64) size / 4
    else if (size < 256) 32
    else if (size < 8192) size / 8
    else size / (32 -% Prim.clzNat32(size))
  };

  // The merge sort and its merges. mergeSortWhole and mergeSortInPlace sort
  // a range with the top-down merge sort, and mergeRuns merges two sorted
  // neighbouring ranges. The terms are in the glossary at the top.
  module Merge {
    // The same merge as mergeFromBuffer, with the roles of the array and the
    // buffer swapped, for mergeSortToBuffer. The low side is in
    // array[from, mid), the high side in buffer[offset + (mid - from),
    // offset + size), and the result is written to
    // buffer[offset, offset + size). When the high side runs out, the rest
    // of the low side is copied; when the low side runs out, the rest of the
    // high side is already in place.
    //
    // One merge function taking the source and destination arrays as
    // parameters could replace both, but it costs 0.2-0.3% on random input,
    // so the two are kept.
    func mergeIntoBuffer<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      mid : Nat32,
      size : Nat32,
      offset : Nat32,
    ) {
      debug assert from < mid;
      debug assert mid < from +% size;

      let lowLen : Nat32 = mid -% from;
      let lowEnd : Nat32 = mid; // A local: a Nat32 parameter is masked at every use.
      // `low` and `high` are the next unmerged elements of the two sides, and
      // `pos` is where the next result goes. `pos` stays below `high`, so the
      // result never overwrites a high element before it is read.
      var pos : Nat32 = offset;
      var low : Nat32 = from;
      var high : Nat32 = offset +% lowLen;
      let highEnd : Nat32 = offset +% size;
      var lowElem = array[nat(low)];
      var highElem = buffer[nat(high)];

      label L loop {
        switch (compare(highElem, lowElem)) {
          case (#less) {
            buffer[nat(pos)] := highElem;
            high +%= 1;
            pos +%= 1;

            if (high == highEnd) {
              while (low < lowEnd) {
                buffer[nat(pos)] := array[nat(low)];
                low +%= 1;
                pos +%= 1;
              };

              break L;
            };

            highElem := buffer[nat(high)];
          };
          case _ {
            buffer[nat(pos)] := lowElem;
            low +%= 1;
            pos +%= 1;

            if (low == lowEnd) break L;

            lowElem := array[nat(low)];
          };
        };
      };
    };

    // Merges two sorted sides into array[from, to). The low side is in
    // buffer[0, mid - from), where mergeSortInPlace or mergeRuns moved it, and
    // the high side is in place in array[mid, to). The smaller of the two
    // front elements is written at `pos`, from `from` on; `pos` stays below
    // the next unread element of the high side, so nothing is overwritten
    // before it is read. On equal elements the low one goes first, because it
    // came first in the array, so the merge is stable. When the high side
    // runs out, the rest of the buffer is copied; when the buffer runs out,
    // the rest of the high side is already where it belongs.
    func mergeFromBuffer<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      mid : Nat32,
      to : Nat32,
    ) {
      debug assert from < mid;
      debug assert mid < to;

      let lowLen : Nat32 = mid -% from;
      let highEnd : Nat32 = to; // A local: a Nat32 parameter is masked at every use.
      var pos : Nat32 = from;
      var low : Nat32 = 0; // an index into the buffer
      var high : Nat32 = mid; // an index into the array
      var lowElem = buffer[nat(low)];
      var highElem = array[nat(high)];

      label L loop {
        switch (compare(highElem, lowElem)) {
          case (#less) {
            array[nat(pos)] := highElem;
            high +%= 1;
            pos +%= 1;

            if (high == highEnd) {
              while (low < lowLen) {
                array[nat(pos)] := buffer[nat(low)];
                low +%= 1;
                pos +%= 1;
              };

              break L;
            };

            highElem := array[nat(high)];
          };
          case _ {
            array[nat(pos)] := lowElem;
            low +%= 1;
            pos +%= 1;

            if (low == lowLen) break L;

            lowElem := buffer[nat(low)];
          };
        };
      };
    };

    // Merges the neighbouring sorted ranges array[from, mid), the low side,
    // and array[mid, to), the high side, into one sorted range
    // array[from, to). It is used by naturalSort, whose pieces can have any
    // lengths.
    //
    // If the last element of the low side is not greater than the first
    // element of the high side, the two are already in order and nothing
    // moves. Otherwise the shorter side is copied to the buffer, so the
    // buffer needs only the length of the shorter side:
    // - the low side is shorter: mergeFromBuffer merges from the front,
    //   writing the smallest elements first, from `from` on;
    // - the high side is shorter: the loop below merges from the back,
    //   writing the largest elements first, from `to - 1` down.
    // Either way the writes never overtake the elements of the side still in
    // the array that have not been read yet. On equal elements the low one
    // goes first, so the merge is stable.
    public func mergeRuns<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      mid : Nat32,
      to : Nat32,
    ) {
      debug assert from < mid;
      debug assert mid < to;

      switch (compare(array[nat(mid)], array[nat(mid -% 1)])) {
        case (#less) {};
        case _ return; // Already in order.
      };

      // Locals: a Nat32 parameter is masked at every use.
      let lowStart : Nat32 = from;
      let lowLen : Nat32 = mid -% from;
      let highLen : Nat32 = to -% mid;

      if (lowLen <= highLen) {
        var i : Nat32 = 0;

        while (i < lowLen) {
          buffer[nat(i)] := array[nat(lowStart +% i)];
          i +%= 1;
        };

        mergeFromBuffer(array, buffer, compare, from, mid, to);
        return;
      };

      let highStart : Nat32 = mid;
      var i : Nat32 = 0;

      while (i < highLen) {
        buffer[nat(i)] := array[nat(highStart +% i)];
        i +%= 1;
      };

      // From the back: `low` and `high` are the last elements not merged yet
      // of the low side, still in array[lowStart, highStart), and of the high
      // side, now in buffer[0, highLen). `pos` is where the next largest
      // element goes; it counts down from `to`.
      var low : Nat32 = highStart -% 1;
      var high : Nat32 = highLen -% 1;
      var pos : Nat32 = to;
      var lowElem = array[nat(low)];
      var highElem = buffer[nat(high)];

      label L loop {
        pos -%= 1;

        // On equal elements the high one goes last, so it is written first.
        switch (compare(highElem, lowElem)) {
          case (#less) {
            array[nat(pos)] := lowElem;

            if (low == lowStart) {
              // The low side is used up: the rest of the buffer goes to the
              // front, array[lowStart, lowStart + high].
              loop {
                array[nat(lowStart +% high)] := buffer[nat(high)];

                if (high == 0) break L;

                high -%= 1;
              };
            };

            low -%= 1;
            lowElem := array[nat(low)];
          };
          case _ {
            array[nat(pos)] := highElem;

            // The high side is used up: the rest of the low side is already
            // in place.
            if (high == 0) break L;

            high -%= 1;
            highElem := buffer[nat(high)];
          };
        };
      };
    };

    // Sorts array[from, to), of at least 4 elements, into
    // buffer[offset, offset + (to - from)), leaving array[from, to) free to be
    // overwritten. The lower half is sorted in place in the array, the upper
    // half into the buffer just after where the lower half will go, and
    // mergeIntoBuffer merges the two into buffer[offset, ...).
    func mergeSortToBuffer<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      to : Nat32,
      offset : Nat32,
    ) {
      let size : Nat32 = to -% from;
      debug assert size >= 4;

      if (size <= 8) {
        InsertionSort.insertionSortSmallMove(array, buffer, compare, from, size, offset);
        return;
      };

      let half : Nat32 = size / 2;
      let mid : Nat32 = from +% half;
      mergeSortInPlace(array, buffer, compare, from, mid);
      mergeSortToBuffer(array, buffer, compare, mid, to, offset +% half);
      mergeIntoBuffer(array, buffer, compare, from, mid, size, offset);
    };

    // The merge sort. It sorts array[from, to), of at least 4 elements, back
    // into the same place. Up to 8 elements it is an insertion sort. A longer
    // range is split into a lower half array[from, mid) and an upper half
    // array[mid, to): the upper half is sorted in place, the lower half is
    // sorted into the start of the buffer by mergeSortToBuffer, and
    // mergeFromBuffer merges the two back into array[from, to). The lower
    // half has moved out, so array[from, mid) is free to write to.
    //
    // mergeSortToBuffer does the same with the roles swapped, so the halves
    // are sorted into the array and into the buffer in turn, level by level,
    // and no level copies its result back: each level writes each element
    // once. The buffer needs half the size of the top-level range, because the
    // part of the buffer a call writes to is never used by another call at
    // the same time.
    public func mergeSortInPlace<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      to : Nat32,
    ) {
      let size : Nat32 = to -% from;
      debug assert size >= 4;

      if (size <= 8) {
        InsertionSort.insertionSortSmall(array, array, compare, from, size);
        return;
      };

      let mid : Nat32 = from +% size / 2;
      mergeSortInPlace(array, buffer, compare, mid, to);
      mergeSortToBuffer(array, buffer, compare, from, mid, 0 : Nat32);
      mergeFromBuffer(array, buffer, compare, from, mid, to);
    };

    // Sorts array[0, size), of at least 4 elements, with the merge sort alone.
    public func mergeSortWhole<T>(
      array : [var T],
      size : Nat32,
      compare : (T, T) -> Order.Order,
    ) {
      debug assert size >= 4;

      mergeSortInPlace(array, Prim.Array_init(nat(size / 2), array[0]), compare, 0 : Nat32, size);
    };
  };

  // Runs: finding them, and putting a descending one in non-decreasing
  // order (straighten). Runs, directions, ties and groups are defined in the
  // glossary at the top.
  module Runs {
    // Reverses array[from, to) in place.
    func reverse<T>(array : [var T], from : Nat32, to : Nat32) {
      // Every caller reverses at least 2 elements, so `to - 1` cannot wrap.
      debug assert to -% from >= 2;

      var left : Nat32 = from;
      var right : Nat32 = to -% 1;

      while (left < right) {
        let t = array[nat(left)];
        array[nat(left)] := array[nat(right)];
        array[nat(right)] := t;
        left +%= 1;
        right -%= 1;
      };
    };

    // array[from, to) is non-decreasing, and each group of equal elements in
    // it is in reverse order: a non-increasing run that was reversed. Reverses
    // every group back, so that equal elements are in their original order and
    // the sort stays stable. It costs one more comparison per element, paid
    // only by runs with equal neighbours.
    func restoreTies<T>(
      array : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      to : Nat32,
    ) {
      debug assert from < to;

      var group : Nat32 = from; // the first element of the current group
      var cursor : Nat32 = from +% 1;
      let end : Nat32 = to; // A local: a Nat32 parameter is masked at every use.
      var prev = array[nat(from)];

      while (cursor < end) {
        let next = array[nat(cursor)];

        // In a non-decreasing range, #less ends the group: reverse it if it
        // has more than one element, and start the next one at `cursor`.
        switch (compare(prev, next)) {
          case (#less) {
            if (cursor -% group > 1) reverse(array, group, cursor);

            group := cursor;
          };
          case _ {};
        };

        prev := next;
        cursor +%= 1;
      };

      if (to -% group > 1) reverse(array, group, to);
    };

    // Puts the run array[from, to), found by runLength with direction
    // `direction`, in non-decreasing order, keeping equal elements in their
    // order.
    public func straighten<T>(
      array : [var T],
      compare : (T, T) -> Order.Order,
      from : Nat32,
      to : Nat32,
      direction : Direction,
    ) {
      debug assert from < to;

      switch direction {
        case (#nonDecreasing) {};
        case (#decreasing) reverse(array, from, to);
        case (#nonIncreasingTies) {
          reverse(array, from, to);
          restoreTies(array, compare, from, to);
        };
      };
    };

    // The run at the start of an immutable array of more than noScanSize
    // elements: its length and direction. It is runLength from 0, for `[T]`
    // instead of `[var T]`; keep the two the same. They are not one function,
    // because reading the elements through a function passed in would cost a
    // call per element, the whole cost of sorting a sorted array.
    public func startRun<T>(array : [T], compare : (T, T) -> Order.Order, size : Nat32) : (Nat32, Direction) {
      debug assert size > noScanSize;

      let end : Nat32 = size; // A local: a Nat32 parameter is masked at every use.
      // `cursor` is the next element to read; the run so far is
      // array[0, cursor).
      var cursor : Nat32 = 2;
      var prev = array[1];
      var order = compare(prev, array[0]);

      // Equal elements at the start, until the direction shows.
      label equal while (cursor < end) {
        switch order {
          case (#equal) {};
          case _ break equal;
        };

        let next = array[nat(cursor)];
        order := compare(next, prev);
        cursor +%= 1;
        prev := next;
      };

      switch order {
        case (#less) {
          // More than two elements read: the ones before the last two were
          // equal, so the run already has a tie.
          var ties = cursor > 2;

          label scan while (cursor < end) {
            let next = array[nat(cursor)];

            switch (compare(next, prev)) {
              case (#less) { cursor +%= 1; prev := next };
              case (#equal) { cursor +%= 1; prev := next; ties := true };
              case (#greater) break scan;
            };
          };

          (cursor, if ties #nonIncreasingTies else #decreasing);
        };
        case _ {
          label scan while (cursor < end) {
            let next = array[nat(cursor)];

            switch (compare(next, prev)) {
              case (#less) break scan;
              case _ { cursor +%= 1; prev := next };
            };
          };

          (cursor, #nonDecreasing);
        };
      };
    };

    // Returns the length of the run that starts at `start` and its direction.
    // The run is the longest range that is non-decreasing or non-increasing,
    // whichever the first two unequal elements begin; equal elements before
    // them belong to it either way. An array whose elements are all equal is
    // one non-decreasing run. startRun does the same for an immutable array;
    // keep the two the same.
    //
    // The look for runs is the whole cost of a sorted array, so each step
    // reads only the next element: the one before it is kept in `prev`.
    //
    // Here and elsewhere the result of `compare` is switched on rather than
    // compared with `==`: `==` on a variant calls the compiler's generic
    // equality, which costs more than checking the tag, and the compiler does
    // not inline a helper function that would hide the switch.
    public func runLength<T>(
      array : [var T],
      compare : (T, T) -> Order.Order,
      start : Nat32,
      size : Nat32,
    ) : (Nat32, Direction) {
      debug assert start < size;

      let end : Nat32 = size; // A local: a Nat32 parameter is masked at every use.
      // `cursor` is the next element to read; the run so far is
      // array[start, cursor).
      var cursor : Nat32 = start +% 1;

      if (cursor == end) return (1, #nonDecreasing);

      var prev = array[nat(cursor)];
      var order = compare(prev, array[nat(start)]);
      cursor +%= 1;

      // Equal elements at the start, until the direction shows.
      label equal while (cursor < end) {
        switch order {
          case (#equal) {};
          case _ break equal;
        };

        let next = array[nat(cursor)];
        order := compare(next, prev);
        cursor +%= 1;
        prev := next;
      };

      switch order {
        case (#less) {
          // More than two elements read: the ones before the last two were
          // equal, so the run already has a tie.
          var ties = cursor -% start > 2;

          label scan while (cursor < end) {
            let next = array[nat(cursor)];

            switch (compare(next, prev)) {
              case (#less) { cursor +%= 1; prev := next };
              case (#equal) { cursor +%= 1; prev := next; ties := true };
              case (#greater) break scan;
            };
          };

          (cursor -% start, if ties #nonIncreasingTies else #decreasing);
        };
        case _ {
          label scan while (cursor < end) {
            let next = array[nat(cursor)];

            switch (compare(next, prev)) {
              case (#less) break scan;
              case _ { cursor +%= 1; prev := next };
            };
          };

          (cursor -% start, #nonDecreasing);
        };
      };
    };

    // Copies an immutable array of `size` elements into a new mutable one,
    // putting the run array[0, len) found by startRun in non-decreasing order
    // on the way: a descending run is copied reversed, and then its equal
    // elements are put back in their order (restoreTies). That happens even if
    // naturalSort does not keep the run, so that the sort stays stable.
    public func copyStartRun<T>(
      array : [T],
      compare : (T, T) -> Order.Order,
      size : Nat32,
      len : Nat32,
      direction : Direction,
    ) : [var T] {
      debug assert len > 0 and len <= size;

      let dest = Prim.Array_init(nat(size), array[0]);
      // Locals: a Nat32 parameter is masked at every use.
      let end : Nat32 = size;
      let runEnd : Nat32 = len;
      // The elements copied so far, dest[0, copied); the run first, then the
      // rest in order.
      var copied : Nat32 = 0;

      switch direction {
        case (#nonDecreasing) {};
        case _ {
          let lastOfRun : Nat32 = runEnd -% 1;

          while (copied < runEnd) {
            dest[nat(copied)] := array[nat(lastOfRun -% copied)];
            copied +%= 1;
          };
        };
      };

      switch direction {
        case (#nonIncreasingTies) restoreTies(dest, compare, 0 : Nat32, runEnd);
        case _ {};
      };

      while (copied < end) {
        dest[nat(copied)] := array[nat(copied)];
        copied +%= 1;
      };

      dest;
    };

    // Returns the start and the length of the first run of at least longRun
    // elements from `from` on, put in non-decreasing order, or length 0 if
    // there is none. `firstLen`, if not 0, is the length of the run at `from`,
    // already measured, and `firstDirection` its direction.
    //
    // After a run that is too short, the next one is looked for where it ends,
    // or longRun / 2 elements after it began if that is further. A run is kept
    // from that point on, so a run the look jumps into loses its first elements
    // to the stretch before it: fewer than longRun / 2, which keeps every run
    // of at least 1.5 * longRun, but for one case below. A descending run with
    // ties ends with a group of equal elements that can also begin the next
    // run. After a short one of more than longRun / 2 elements, the look starts
    // at that group, so the next run keeps it, but never before longRun / 2
    // elements after the short run began: the next run then loses fewer than
    // longRun / 2 elements, as after a jump, and the look moves on by at least
    // longRun / 2 elements per short run, so it reads each element a bounded
    // number of times even if `compare` is not consistent. A shorter one is
    // jumped as any short run is, and its group can go to the stretch with the
    // elements jumped. A kept descending run keeps its group, and the run after
    // it starts after it.
    //
    // The case: an ascending run can end with a group of equal elements that
    // also begins a descending run after it. The look does not go back for
    // that group: it stays with the short run before, fewer than longRun
    // elements, so the descending run is kept if it has longRun elements
    // after the group, as one of at least 2 * longRun always does. Going back
    // there too costs a comparison after every short ascending run, up to
    // +0.8% on runs just too short to keep, for an input that is rare.
    //
    // The look stops when fewer than longRun elements are left, since no run
    // there can be kept. longRun <= size, so size - longRun does not wrap.
    public func nextRun<T>(
      array : [var T],
      compare : (T, T) -> Order.Order,
      size : Nat32,
      longRun : Nat32,
      from : Nat32,
      firstLen : Nat32,
      firstDirection : Direction,
    ) : (Nat32, Nat32) {
      debug assert longRun <= size;

      var start : Nat32 = from;
      var len : Nat32 = firstLen;
      var direction : Direction = firstDirection;

      loop {
        if (len >= longRun) {
          straighten(array, compare, start, start +% len, direction);
          return (start, len);
        };

        if (len > longRun / 2) {
          let runStart : Nat32 = start;
          start +%= len;

          switch direction {
            case (#nonIncreasingTies) {
              // The group of equal elements that ends the run can also start
              // the next one, which would otherwise lose it all: look from
              // where the group starts, but not before `limit`. len >
              // longRun / 2, so the last element is at `limit` or after it.
              let limit : Nat32 = runStart +% longRun / 2;
              let last = array[nat(start -% 1)];
              start -%= 1;

              label group while (start > limit) {
                switch (compare(array[nat(start -% 1)], last)) {
                  case (#equal) start -%= 1;
                  case _ break group;
                };
              };
            };
            case _ {};
          };
        } else if (len > 0) start +%= longRun / 2;

        // Fewer than longRun elements left from `start`: no run there can be
        // kept.
        if (start > size -% longRun) return (size, 0);

        let (nextLen, nextDirection) = runLength(array, compare, start, size);
        len := nextLen;
        direction := nextDirection;
      };
    };
  };

  // naturalSort from 64 elements on, where the array is split into kept
  // runs and the stretches between them. Kept runs, stretches and pieces
  // are defined in the glossary at the top.
  module Pieces {
    // Writes the lengths of the pieces into `lengths`, in order, stretches
    // marked with stretchBit, and returns how many there are: the kept runs,
    // the first of which starts at `firstStart` and has `firstLen` elements,
    // and the stretches between them.
    func findPieces<T>(
      array : [var T],
      compare : (T, T) -> Order.Order,
      size : Nat32,
      longRun : Nat32,
      firstStart : Nat32,
      firstLen : Nat32,
      lengths : [var Nat32],
    ) : Nat32 {
      debug assert firstLen >= longRun;

      var start : Nat32 = firstStart;
      var len : Nat32 = firstLen;
      var count : Nat32 = 0;
      var end : Nat32 = 0; // the pieces so far cover array[0, end)

      while (len > 0) {
        if (start > end) {
          lengths[nat(count)] := (start -% end) | stretchBit;
          count +%= 1;
        };

        lengths[nat(count)] := len;
        count +%= 1;
        end := start +% len;
        let (nextStart, nextLen) = Runs.nextRun(array, compare, size, longRun, end, 0 : Nat32, #nonDecreasing);
        start := nextStart;
        len := nextLen;
      };

      if (size > end) {
        lengths[nat(count)] := (size -% end) | stretchBit;
        count +%= 1;
      };

      count;
    };

    // Sorts each stretch whole by the top-down merge sort, insertion sort up
    // to 8 elements, and clears its stretchBit, so that `lengths` holds plain
    // lengths for mergePieces. `buffer` must hold half of the longest stretch.
    func sortStretches<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      lengths : [var Nat32],
      count : Nat32,
    ) {
      let pieceCount : Nat32 = count; // A local: a Nat32 parameter is masked at every use.
      var from : Nat32 = 0;
      var piece : Nat32 = 0;

      while (piece < pieceCount) {
        let entry : Nat32 = lengths[nat(piece)];
        let len : Nat32 = entry & lengthMask;

        // Above lengthMask means stretchBit is set: a stretch to sort.
        if (entry > lengthMask) {
          if (len > 8) {
            Merge.mergeSortInPlace(array, buffer, compare, from, from +% len);
          } else if (len > 1) {
            InsertionSort.insertionSortSmall(array, array, compare, from, len);
          };

          lengths[nat(piece)] := len;
        };

        from +%= len;
        piece +%= 1;
      };
    };

    // Merges neighbouring sorted pieces in pairs, round by round, until one
    // is left. There are at most 2 * log2(size) + 1 pieces (17 below 8,192
    // elements, 35 at 100,000), so at most 6 rounds. A long piece among
    // short ones is merged again in every round; merging the two neighbours
    // with the fewest elements first would save up to 33% there
    // (bench/SortMergeOrder.bench.mo), but it was measured and not taken: a
    // merge costs as much as the keys of its two sides overlap, not their
    // lengths, and on a sorted array with a random middle that order makes
    // 5-10% more comparisons and up to 17% more instructions. Piece i has
    // lengths[i] elements and starts where piece i - 1 ends; `lengths` is
    // overwritten. `buffer` must hold the shorter side of every merge.
    func mergePieces<T>(
      array : [var T],
      buffer : [var T],
      compare : (T, T) -> Order.Order,
      lengths : [var Nat32],
      pieces : Nat32,
    ) {
      debug assert pieces >= 1;

      var count : Nat32 = pieces;

      while (count > 1) {
        var read : Nat32 = 0;
        var written : Nat32 = 0;
        var from : Nat32 = 0;

        while (read < count) {
          var len : Nat32 = lengths[nat(read)];

          if (read +% 1 < count) {
            let mid : Nat32 = from +% len;
            let nextLen : Nat32 = lengths[nat(read +% 1)];

            Merge.mergeRuns(array, buffer, compare, from, mid, mid +% nextLen);

            len +%= nextLen;
          };

          // `written` <= `read`, and lengths[read] and lengths[read + 1] are
          // read already, so this never overwrites a length not read yet.
          lengths[nat(written)] := len;
          from +%= len;
          read +%= 2;
          written +%= 1;
        };

        count := written;
      };
    };

    // naturalSort from 64 elements on, in three steps:
    // 1. findPieces splits the array into kept runs and the stretches between
    //    them, the pieces.
    // 2. sortStretches sorts every stretch.
    // 3. mergePieces merges neighbouring pieces in pairs, round after round,
    //    until one sorted piece is left.
    // A random array has no long run; it is then sorted whole, and nothing is
    // allocated for the pieces. `firstRun` is the length of the run at the
    // start, already measured, and already reversed if it is kept;
    // `firstDirection` is its direction as it is now.
    public func sortPieces<T>(
      array : [var T],
      size : Nat32,
      compare : (T, T) -> Order.Order,
      firstRun : Nat32,
      firstDirection : Direction,
      longRun : Nat32,
    ) {
      debug assert size >= 64;
      debug assert firstRun < size;

      // A stretch is marked with the top bit of its length, so a piece must
      // be shorter than 2^31.
      if (size >= stretchBit) Prim.trap("MergeSort: cannot sort 2^31 or more elements");

      let (firstStart, firstLen) = Runs.nextRun(array, compare, size, longRun, 0 : Nat32, firstRun, firstDirection);

      if (firstLen == 0) {
        Merge.mergeSortWhole(array, size, compare);
        return;
      };

      // Piece i has lengths[i] & lengthMask elements and starts where piece
      // i - 1 ends. A stretch has the top bit of its length set (stretchBit),
      // until sortStretches sorts it; a piece is shorter than 2^31 (checked
      // above), so the bit is free, and one array serves where two would
      // cost a second allocation. Kept runs do not overlap and have at least longRun
      // elements each, so there are at most size / longRun of them, with a
      // stretch before each and one at the end.
      let maxPieces = nat(2 *% (size / longRun) +% 1);
      let lengths = Prim.Array_init<Nat32>(maxPieces, 0);
      let count = findPieces(array, compare, size, longRun, firstStart, firstLen, lengths);

      // One buffer serves both steps. Sorting a stretch needs half of it. A
      // merge needs the shorter side, which never exceeds
      // min(size / 2, size - the longest piece).
      var longest : Nat32 = 0;
      var stretchNeed : Nat32 = 0;
      var piece : Nat32 = 0;

      while (piece < count) {
        let entry : Nat32 = lengths[nat(piece)];
        let len : Nat32 = entry & lengthMask;

        if (len > longest) longest := len;

        // A stretch (stretchBit set) is sorted with half its length in the
        // buffer.
        if (entry > lengthMask and len / 2 > stretchNeed) stretchNeed := len / 2;

        piece +%= 1;
      };

      let mergeNeed : Nat32 = if (size -% longest < size / 2) size -% longest else size / 2;
      let bufferSize : Nat32 = if (stretchNeed > mergeNeed) stretchNeed else mergeNeed;
      let buffer = Prim.Array_init(nat(bufferSize), array[0]);

      sortStretches(array, buffer, compare, lengths, count);
      mergePieces(array, buffer, compare, lengths, count);
    };
  };

  // Sorts an immutable array of 2 to noScanSize elements into a new one, as
  // sortInPlace sorts it, with no look for runs.
  func sortSmallArray<T>(array : [T], size : Nat32, compare : (T, T) -> Order.Order) : [T] {
    debug assert size >= 2 and size <= noScanSize;

    let dest = Prim.Array_init(nat(size), array[0]);
    let end : Nat32 = size; // A local: a Nat32 parameter is masked at every use.
    var i : Nat32 = 0;

    while (i < end) {
      dest[nat(i)] := array[nat(i)];
      i +%= 1;
    };

    if (size <= 8) {
      InsertionSort.insertionSortSmall(dest, dest, compare, 0 : Nat32, size);
    } else {
      Merge.mergeSortWhole(dest, size, compare);
    };

    Prim.Array_tabulate(nat(size), func i = dest[i]);
  };

  // Sorts array[0, size), of more than noScanSize elements, in place, using
  // the runs already in it. `firstRun` is the length of a non-decreasing run
  // known to be at the start, or 0 if none is known.
  //
  // A kept descending run is straightened in place, so the sort stays
  // stable. The terms are in the glossary at the top.
  //
  // Only long runs are kept: at least longRunFor(size) elements, which says
  // how long and why. Below 64 elements only the run at the start is kept,
  // and the rest of the array is then sorted and merged with it.
  //
  // From 64 elements on, sortPieces splits the array into kept runs and the
  // stretches between them, sorts the stretches and merges the pieces.
  func naturalSort<T>(
    array : [var T],
    size : Nat32,
    compare : (T, T) -> Order.Order,
    firstRun : Nat32,
  ) {
    debug assert size > noScanSize;
    debug assert firstRun <= size;

    let longRun = longRunFor(size);

    // The run at the start, checked before anything is allocated.
    let (len, direction) = if (firstRun > 0) {
      (firstRun, #nonDecreasing);
    } else Runs.runLength(array, compare, 0 : Nat32, size);

    if (len < longRun) {
      if (size < 64) {
        Merge.mergeSortWhole(array, size, compare);
        return;
      };
    } else switch direction {
      case (#nonDecreasing) {};
      case _ Runs.straighten(array, compare, 0 : Nat32, len, direction);
    };

    if (len == size) return;

    if (size >= 64) {
      // A kept run is in order now; a short one keeps its direction.
      Pieces.sortPieces(array, size, compare, len, if (len < longRun) direction else #nonDecreasing, longRun);
      return;
    };

    // Below 64 elements only the run at the start is kept: sort the rest and
    // merge the two.
    let rest : Nat32 = size -% len;
    // Sorting the rest needs rest / 2, and the merge the shorter side:
    // min(rest, max(len, rest / 2)).
    let bufferSize : Nat32 = if (len >= rest) rest else if (len > rest / 2) len else rest / 2;
    let buffer = Prim.Array_init(nat(bufferSize), array[0]);

    if (rest > 8) {
      Merge.mergeSortInPlace(array, buffer, compare, len, size);
    } else if (rest > 1) {
      InsertionSort.insertionSortSmall(array, array, compare, len, rest);
    };

    Merge.mergeRuns(array, buffer, compare, 0 : Nat32, len, size);
  };

  // Sorts array[0, size) in place and leaves the rest of the array as it is:
  // insertion sort up to 8 elements, the merge sort alone up to noScanSize,
  // naturalSort above. Iter.sort passes the number of elements it collected
  // into an array that can be larger.
  public func sortInPlace<T>(array : [var T], size : Nat32, compare : (T, T) -> Order.Order) {
    if (size <= 1) return;

    if (size <= 8) {
      InsertionSort.insertionSortSmall(array, array, compare, 0 : Nat32, size);
      return;
    };

    if (size <= noScanSize) {
      Merge.mergeSortWhole(array, size, compare);
      return;
    };

    naturalSort(array, size, compare, 0 : Nat32);
  };

  // Sorts an immutable array into a new one. A sorted array is returned as
  // it is, which is safe because it is immutable, and a strictly descending
  // one is returned reversed; neither needs a mutable copy. Any other array
  // is copied and sorted in place.
  public func sortArray<T>(array : [T], compare : (T, T) -> Order.Order) : [T] {
    let size : Nat32 = Prim.natToNat32(array.size());

    if (size <= 1) return array;

    if (size <= noScanSize) return sortSmallArray(array, size, compare);

    let (len, direction) = Runs.startRun(array, compare, size);

    if (len == size) {
      switch direction {
        case (#nonDecreasing) return array;
        case (#decreasing) {
          let last = nat(size -% 1);
          return Prim.Array_tabulate(nat(size), func i = array[last - i]);
        };
        case (#nonIncreasingTies) {};
      };
    };

    // A descending run with ties that is too short to keep (longRun in
    // naturalSort, from 64 elements on) is copied as it is: reversing it
    // would move its last group of equal elements away from the run that
    // follows, which the group can start. naturalSort would pass such a run
    // on to sortPieces. Below 64 elements such a run is still reversed and
    // its ties restored, then sorted again with the rest: at most 13 wasted
    // comparisons on a rare input, not worth a branch on every sort.
    if (size >= 64) switch direction {
      case (#nonIncreasingTies) {
        let longRun = longRunFor(size);

        if (len < longRun) {
          let dest = Runs.copyStartRun(array, compare, size, 1 : Nat32, #nonDecreasing);
          Pieces.sortPieces(dest, size, compare, len, direction, longRun);
          return Prim.Array_tabulate(nat(size), func i = dest[i]);
        };
      };
      case _ {};
    };

    let dest = Runs.copyStartRun(array, compare, size, len, direction);
    naturalSort(dest, size, compare, len);
    Prim.Array_tabulate(nat(size), func i = dest[i]);
  };
};
