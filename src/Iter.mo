/// Utilities for `Iter` (iterator) values.
///
/// Iterators are a way to represent sequences of values that can be lazily produced.
/// They can be used to:
/// - Iterate over collections.
/// - Represent collections that are too large to fit in memory or that are produced incrementally.
/// - Transform collections without creating intermediate collections.
///
/// Iterators are inherently stateful. Calling `next` "consumes" a value from
/// the Iterator that cannot be put back, so keep that in mind when sharing
/// iterators between consumers.
///
/// ```motoko name=import
/// import Iter "mo:core/Iter";
/// ```
///
///
/// An iterator can be iterated over using a `for` loop:
/// ```motoko
/// let iter = [1, 2, 3].values();
/// for (x in iter) {
///   // do something with x...
/// }
/// ```
///
/// Iterators can be:
/// - created from other collections (e.g. using `values` or `keys` function on a `Map`) or from scratch (e.g. using `empty` or `singleton`).
/// - transformed using `map`, `filter`, `concat`, etc. Which can be used to compose several transformations together without materializing intermediate collections.
/// - consumed using `forEach`, `size`, `toArray`, etc.
/// - combined using `concat`.

import Prim "mo:prim";
import MergeSort "internal/MergeSort";

import Array "Array";
import Order "Order";
import Runtime "Runtime";
import Types "Types";

module {

  /// An iterator that produces values of type `T`. Calling `next` returns
  /// `null` when iteration is finished.
  ///
  /// Iterators are inherently stateful. Calling `next` "consumes" a value from
  /// the Iterator that cannot be put back, so keep that in mind when sharing
  /// iterators between consumers.
  ///
  /// An iterator `i` can be iterated over using
  /// ```motoko
  /// let iter = [1, 2, 3].values();
  /// for (x in iter) {
  ///   // do something with x...
  /// }
  /// ```
  public type Iter<T> = Types.Iter<T>;

  /// Creates an empty iterator.
  ///
  /// ```motoko include=import
  /// for (x in Iter.empty<Nat>())
  ///   assert false; // This loop body will never run
  /// ```
  public func empty<T>() : Iter<T> {
    object {
      public func next() : ?T {
        null
      }
    }
  };

  /// Creates an iterator that produces a single value.
  ///
  /// ```motoko include=import
  /// var sum = 0;
  /// for (x in Iter.singleton(3))
  ///   sum += x;
  /// assert sum == 3;
  /// ```
  public func singleton<T>(value : T) : Iter<T> {
    object {
      var state = ?value;
      public func next() : ?T {
        switch state {
          case null null;
          case some {
            state := null;
            some
          }
        }
      }
    }
  };

  /// Calls a function `f` on every value produced by an iterator and discards
  /// the results. If you're looking to keep these results use `map` instead.
  ///
  /// ```motoko include=import
  /// var sum = 0;
  /// [1, 2, 3].values().forEach(func(x) {
  ///   sum += x;
  /// });
  /// assert sum == 6;
  /// ```
  public func forEach<T>(
    self : Iter<T>,
    f : (T) -> ()
  ) {
    label l loop {
      switch (self.next()) {
        case (?next) {
          f(next)
        };
        case (null) {
          break l
        }
      }
    }
  };

  /// Takes an iterator and returns a new iterator that pairs each element with its index.
  /// The index starts at 0 and increments by 1 for each element.
  ///
  /// ```motoko include=import
  /// let iter = ["A", "B", "C"].values();
  /// let enumerated = iter.enumerate();
  /// let result = enumerated.toArray();
  /// assert result == [(0, "A"), (1, "B"), (2, "C")];
  /// ```
  public func enumerate<T>(self : Iter<T>) : Iter<(Nat, T)> {
    object {
      var i = 0;
      public func next() : ?(Nat, T) {
        switch (self.next()) {
          case (?x) {
            let current = (i, x);
            i += 1;
            ?current
          };
          case null { null }
        }
      }
    }
  };

  /// Creates a new iterator that yields every nth element from the original iterator.
  /// If `interval` is 0, returns an empty iterator. If `interval` is 1, returns the original iterator.
  /// For any other positive interval, returns an iterator that skips `interval - 1` elements after each yielded element.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5, 6].values();
  /// let steppedIter = iter.step(2); // Take every 2nd element
  /// assert ?1 == steppedIter.next();
  /// assert ?3 == steppedIter.next();
  /// assert ?5 == steppedIter.next();
  /// assert null == steppedIter.next();
  /// ```
  public func step<T>(self : Iter<T>, n : Nat) : Iter<T> {
    if (n == 0) {
      empty()
    } else if (n == 1) {
      self
    } else {
      object {
        public func next() : ?T {
          let item = self.next();
          var i = 1;
          while (i < n) {
            ignore self.next();
            i += 1
          };
          item
        }
      }
    }
  };

  /// Consumes an iterator and counts how many elements were produced (discarding them in the process).
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// assert 3 == iter.size();
  /// ```
  public func size<T>(self : Iter<T>) : Nat {
    var len = 0;
    forEach(self, func(x) { len += 1 });
    len
  };

  /// Takes a function and an iterator and returns a new iterator that lazily applies
  /// the function to every element produced by the argument iterator.
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// let mappedIter = iter.map(func(x) = x * 2);
  /// let result = mappedIter.toArray();
  /// assert result == [2, 4, 6];
  /// ```
  public func map<T, R>(self : Iter<T>, f : T -> R) : Iter<R> = object {
    public func next() : ?R {
      switch (self.next()) {
        case (?next) {
          ?f(next)
        };
        case (null) {
          null
        }
      }
    }
  };

  /// Creates a new iterator that only includes elements from the original iterator
  /// for which the predicate function returns true.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5].values();
  /// let evenNumbers = iter.filter(func(x) = x % 2 == 0);
  /// let result = evenNumbers.toArray();
  /// assert result == [2, 4];
  /// ```
  public func filter<T>(self : Iter<T>, f : T -> Bool) : Iter<T> = object {
    public func next() : ?T {
      loop {
        let ?x = self.next() else return null;
        if (f x) return ?x
      };
      null
    }
  };

  /// Creates a new iterator by applying a transformation function to each element
  /// of the original iterator. Elements for which the function returns null are
  /// excluded from the result.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// let evenNumbers = iter.filterMap(func(x) = if (x % 2 == 0) ?x else null);
  /// let result = evenNumbers.toArray();
  /// assert result == [2];
  /// ```
  public func filterMap<T, R>(self : Iter<T>, f : T -> ?R) : Iter<R> = object {
    public func next() : ?R {
      loop {
        let ?x = self.next() else return null;
        switch (f x) {
          case (?r) return ?r;
          case null {} // continue
        }
      }
    }
  };

  /// Flattens an iterator of iterators into a single iterator by concatenating the inner iterators.
  ///
  /// Possible optimization: Use `flatMap` when you need to transform elements before calling `flatten`. Example: use `flatMap(...)` instead of `flatten(map(...))`.
  /// ```motoko include=import
  /// let iter = [[1, 2].values(), [3].values(), [4, 5, 6].values()].values().flatten();
  /// let result = iter.toArray();
  /// assert result == [1, 2, 3, 4, 5, 6];
  /// ```
  public func flatten<T>(self : Iter<Iter<T>>) : Iter<T> = object {
    var current : Iter<T> = empty();
    public func next() : ?T {
      loop {
        switch (current.next()) {
          case (?x) return ?x;
          case null {
            let ?next = self.next() else return null;
            current := next
          }
        }
      }
    }
  };

  /// Transforms every element of an iterator into an iterator and concatenates the results.
  /// ```motoko include=import
  /// let iter = [1, 3, 5].values().flatMap(func(x) = [x, x + 1].values());
  /// let result = iter.toArray();
  /// assert result == [1, 2, 3, 4, 5, 6];
  /// ```
  public func flatMap<T, R>(self : Iter<T>, f : T -> Iter<R>) : Iter<R> = object {
    var current : Iter<R> = empty();
    public func next() : ?R {
      loop {
        switch (current.next()) {
          case (?x) return ?x;
          case null {
            let ?next = self.next() else return null;
            current := f(next)
          }
        }
      }
    }
  };

  /// Returns a new iterator that yields at most, first `n` elements from the original iterator.
  /// After `n` elements have been produced or the original iterator is exhausted,
  /// subsequent calls to `next()` will return `null`.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5].values();
  /// let first3 = iter.take(3);
  /// let result = first3.toArray();
  /// assert result == [1, 2, 3];
  /// ```
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// let first5 = iter.take(5);
  /// let result = first5.toArray();
  /// assert result == [1, 2, 3]; // only 3 elements in the original iterator
  /// ```
  public func take<T>(self : Iter<T>, n : Nat) : Iter<T> = object {
    var remaining = n;
    public func next() : ?T {
      if (remaining == 0) return null;
      remaining -= 1;
      self.next()
    }
  };

  /// Returns a new iterator that yields elements from the original iterator until the predicate function returns false.
  /// The first element for which the predicate returns false is not included in the result.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5, 4, 3, 2, 1].values();
  /// let result = iter.takeWhile(func(x) = x < 4);
  /// let array = result.toArray();
  /// assert array == [1, 2, 3]; // note the difference between `takeWhile` and `filter`
  /// ```
  public func takeWhile<T>(self : Iter<T>, f : T -> Bool) : Iter<T> = object {
    var done = false;
    public func next() : ?T {
      if done return null;
      let ?x = self.next() else return null;
      if (f x) return ?x;
      done := true;
      null
    }
  };

  /// Returns a new iterator that skips the first `n` elements from the original iterator.
  /// If the original iterator has fewer than `n` elements, the result will be an empty iterator.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5].values();
  /// let skipped = iter.drop(3);
  /// let result = skipped.toArray();
  /// assert result == [4, 5];
  /// ```
  public func drop<T>(self : Iter<T>, n : Nat) : Iter<T> = object {
    var remaining = n;
    public func next() : ?T {
      while (remaining > 0) {
        let ?_ = self.next() else return null;
        remaining -= 1
      };
      self.next()
    }
  };

  /// Returns a new iterator that skips elements from the original iterator until the predicate function returns false.
  /// The first element for which the predicate returns false is the first element produced by the new iterator.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4, 5, 4, 3, 2, 1].values();
  /// let result = iter.dropWhile(func(x) = x < 4);
  /// let array = result.toArray();
  /// assert array == [4, 5, 4, 3, 2, 1]; // notice that `takeWhile` and `dropWhile` are complementary
  /// ```
  public func dropWhile<T>(self : Iter<T>, f : T -> Bool) : Iter<T> = object {
    var dropping = true;
    public func next() : ?T {
      while dropping {
        let ?x = self.next() else return null;
        if (not f x) {
          dropping := false;
          return ?x
        }
      };
      self.next()
    }
  };

  /// Zips two iterators into a single iterator that produces pairs of elements.
  /// The resulting iterator will stop producing elements when either of the input iterators is exhausted.
  ///
  /// ```motoko include=import
  /// let iter1 = [1, 2, 3].values();
  /// let iter2 = ["A", "B"].values();
  /// let zipped = iter1.zip(iter2);
  /// let result = zipped.toArray();
  /// assert result == [(1, "A"), (2, "B")]; // note that the third element from iter1 is not included, because iter2 is exhausted
  /// ```
  public func zip<A, B>(self : Iter<A>, other : Iter<B>) : Iter<(A, B)> = object {
    public func next() : ?(A, B) {
      let ?x = self.next() else return null;
      let ?y = other.next() else return null;
      ?(x, y)
    }
  };

  /// Zips three iterators into a single iterator that produces triples of elements.
  /// The resulting iterator will stop producing elements when any of the input iterators is exhausted.
  ///
  /// ```motoko include=import
  /// let iter1 = ["A", "B"].values();
  /// let iter2 = ["1", "2", "3"].values();
  /// let iter3 = ["x", "y", "z", "xd"].values();
  /// let zipped = iter1.zip3(iter2, iter3);
  /// let result = zipped.toArray();
  /// assert result == [("A", "1", "x"), ("B", "2", "y")]; // note that the unmatched elements from iter2 and iter3 are not included
  /// ```
  public func zip3<A, B, C>(self : Iter<A>, other1 : Iter<B>, other2 : Iter<C>) : Iter<(A, B, C)> = object {
    public func next() : ?(A, B, C) {
      let ?x = self.next() else return null;
      let ?y = other1.next() else return null;
      let ?z = other2.next() else return null;
      ?(x, y, z)
    }
  };

  /// Zips two iterators into a single iterator by applying a function to zipped pairs of elements.
  /// The resulting iterator will stop producing elements when either of the input iterators is exhausted.
  ///
  /// ```motoko include=import
  /// let iter1 = ["A", "B"].values();
  /// let iter2 = ["1", "2", "3"].values();
  /// let zipped = iter1.zipWith(iter2, func(a, b) = a # b);
  /// let result = zipped.toArray();
  /// assert result == ["A1", "B2"]; // note that the third element from iter2 is not included, because iter1 is exhausted
  /// ```
  public func zipWith<A, B, R>(self : Iter<A>, other : Iter<B>, f : (A, B) -> R) : Iter<R> = object {
    public func next() : ?R {
      let ?x = self.next() else return null;
      let ?y = other.next() else return null;
      ?f(x, y)
    }
  };

  /// Zips three iterators into a single iterator by applying a function to zipped triples of elements.
  /// The resulting iterator will stop producing elements when any of the input iterators is exhausted.
  ///
  /// ```motoko include=import
  /// let iter1 = ["A", "B"].values();
  /// let iter2 = ["1", "2", "3"].values();
  /// let iter3 = ["x", "y", "z", "xd"].values();
  /// let zipped = iter1.zipWith3(iter2, iter3, func(a, b, c) = a # b # c);
  /// let result = zipped.toArray();
  /// assert result == ["A1x", "B2y"]; // note that the unmatched elements from iter2 and iter3 are not included
  /// ```
  public func zipWith3<A, B, C, R>(self : Iter<A>, other1 : Iter<B>, other2 : Iter<C>, f : (A, B, C) -> R) : Iter<R> = object {
    public func next() : ?R {
      let ?x = self.next() else return null;
      let ?y = other1.next() else return null;
      let ?z = other2.next() else return null;
      ?f(x, y, z)
    }
  };

  /// Checks if a predicate function is true for all elements produced by an iterator.
  /// It stops consuming elements from the original iterator as soon as the predicate returns false.
  ///
  /// ```motoko include=import
  /// assert [1, 2, 3].values().all(func(x) = x < 4);
  /// assert not [1, 2, 3].values().all(func(x) = x < 3);
  /// ```
  public func all<T>(self : Iter<T>, f : T -> Bool) : Bool {
    for (x in self) {
      if (not f x) return false
    };
    true
  };

  /// Checks if a predicate function is true for any element produced by an iterator.
  /// It stops consuming elements from the original iterator as soon as the predicate returns true.
  ///
  /// ```motoko include=import
  /// assert [1, 2, 3].values().any(func(x) = x == 2);
  /// assert not [1, 2, 3].values().any(func(x) = x == 4);
  /// ```
  public func any<T>(self : Iter<T>, f : T -> Bool) : Bool {
    for (x in self) {
      if (f x) return true
    };
    false
  };

  /// Finds the first element produced by an iterator for which a predicate function returns true.
  /// Returns `null` if no such element is found.
  /// It stops consuming elements from the original iterator as soon as the predicate returns true.
  ///
  /// ```motoko include=import
  /// let iter = [1, 2, 3, 4].values();
  /// assert ?2 == iter.find(func(x) = x % 2 == 0);
  /// ```
  public func find<T>(self : Iter<T>, f : T -> Bool) : ?T {
    for (x in self) {
      if (f x) return ?x
    };
    null
  };

  /// Returns the first index in `array` for which `predicate` returns true.
  /// If no element satisfies the predicate, returns null.
  ///
  /// ```motoko include=import
  /// let iter = ['A', 'B', 'C', 'D'].values();
  /// let found = iter.findIndex(func(x) { x == 'C' });
  /// assert found == ?2;
  /// ```
  /// Runtime: O(size)
  ///
  /// Space: O(1)
  ///
  /// *Runtime and space assumes that `predicate` runs in O(1) time and space.
  public func findIndex<T>(self : Iter<T>, predicate : T -> Bool) : ?Nat {
    for ((index, element) in enumerate(self)) {
      if (predicate element) {
        return ?index
      }
    };
    null
  };

  /// Checks if an element is produced by an iterator.
  /// It stops consuming elements from the original iterator as soon as the predicate returns true.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3, 4].values();
  /// assert iter.contains(2);
  /// ```
  public func contains<T>(self : Iter<T>, equal : (implicit : (T, T) -> Bool), value : T) : Bool {
    for (x in self) {
      if (equal(x, value)) return true
    };
    false
  };

  /// Reduces an iterator to a single value by applying a function to each element and an accumulator.
  /// The accumulator is initialized with the `initial` value.
  /// It starts applying the `combine` function starting from the `initial` accumulator value and the first elements produced by the iterator.
  ///
  /// ```motoko include=import
  /// let iter = ["A", "B", "C"].values();
  /// let result = iter.foldLeft("S", func(acc, x) = "(" # acc # x # ")");
  /// assert result == "(((SA)B)C)";
  /// ```
  public func foldLeft<T, R>(self : Iter<T>, initial : R, combine : (R, T) -> R) : R {
    var acc = initial;
    for (x in self) {
      acc := combine(acc, x)
    };
    acc
  };

  /// Reduces an iterator to a single value by applying a function to each element in reverse order and an accumulator.
  /// The accumulator is initialized with the `initial` value and it is first combined with the last element produced by the iterator.
  /// It starts applying the `combine` function starting from the last elements produced by the iterator.
  ///
  /// **Performance note**: Since this function needs to consume the entire iterator to reverse it,
  /// it has to materialize the entire iterator in memory to get to the last element to start applying the `combine` function.
  /// **Use `foldLeft` or `reduce` when possible to avoid the extra memory overhead**.
  ///
  /// ```motoko include=import
  /// let iter = ["A", "B", "C"].values();
  /// let result = iter.foldRight("S", func(x, acc) = "(" # x # acc # ")");
  /// assert result == "(A(B(CS)))";
  /// ```
  public func foldRight<T, R>(self : Iter<T>, initial : R, combine : (T, R) -> R) : R {
    foldLeft(reverse(self), initial, func(acc, x) = combine(x, acc))
  };

  /// Reduces an iterator to a single value by applying a function to each element, starting with the first elements.
  /// The accumulator is initialized with the first element produced by the iterator.
  /// When the iterator is empty, it returns `null`.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3].values();
  /// assert ?6 == iter.reduce(Nat.add);
  /// ```
  public func reduce<T>(self : Iter<T>, combine : (T, T) -> T) : ?T {
    let ?first = self.next() else return null;
    ?foldLeft(self, first, combine)
  };

  /// Produces an iterator containing cumulative results of applying the `combine` operator going left to right, including the `initial` value.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3].values();
  /// let scanned = iter.scanLeft(0, Nat.add);
  /// let result = scanned.toArray();
  /// assert result == [0, 1, 3, 6];
  /// ```
  public func scanLeft<T, R>(self : Iter<T>, initial : R, combine : (R, T) -> R) : Iter<R> = object {
    var acc = initial;
    var isInitial = true;
    public func next() : ?R {
      if (isInitial) {
        isInitial := false;
        return ?acc
      };
      switch (self.next()) {
        case (?x) {
          acc := combine(acc, x);
          ?acc
        };
        case null null
      }
    }
  };

  /// Produces an iterator containing cumulative results of applying the `combine` operator going right to left, including the `initial` value.
  ///
  /// **Performance note**: Since this function needs to consume the entire iterator to reverse it,
  /// it has to materialize the entire iterator in memory to get to the last element to start applying the `combine` function.
  /// **Use `scanLeft` when possible to avoid the extra memory overhead**.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3].values();
  /// let scanned = iter.scanRight(0, Nat.add);
  /// let result = scanned.toArray();
  /// assert result == [0, 3, 5, 6];
  /// ```
  public func scanRight<T, R>(self : Iter<T>, initial : R, combine : (T, R) -> R) : Iter<R> {
    scanLeft(reverse(self), initial, func(x, acc) = combine(acc, x))
  };

  /// Creates an iterator that produces elements using the `step` function starting from the `initial` value.
  /// The `step` function takes the current state and returns the next element and the next state, or `null` if the iteration is finished.
  ///
  /// ```motoko include=import
  /// let iter = Iter.unfold(1, func(x) = if (x <= 3) ?(x, x + 1) else null);
  /// let result = iter.toArray();
  /// assert result == [1, 2, 3];
  /// ```
  public func unfold<T, S>(initial : S, step : S -> ?(T, S)) : Iter<T> = object {
    var state = initial;
    public func next() : ?T {
      let ?(t, next) = step(state) else return null;
      state := next;
      ?t
    }
  };

  // todo: unfold, iterate, cycle, range, rangeStep, rangeStepTo, rangeStepToExclusive

  /// Consumes an iterator and returns the first maximum element produced by the iterator.
  /// If the iterator is empty, it returns `null`.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3].values();
  /// assert ?3 == iter.max();
  /// ```
  public func max<T>(self : Iter<T>, compare : (implicit : (T, T) -> Order.Order)) : ?T {
    reduce(
      self,
      func(a, b) {
        switch (compare(a, b)) {
          case (#less) b;
          case _ a
        }
      }
    )
  };

  /// Consumes an iterator and returns the first minimum element produced by the iterator.
  /// If the iterator is empty, it returns `null`.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let iter = [1, 2, 3].values();
  /// assert ?1 == iter.min();
  /// ```
  public func min<T>(self : Iter<T>, compare : (implicit : (T, T) -> Order.Order)) : ?T {
    reduce(
      self,
      func(a, b) {
        switch (compare(a, b)) {
          case (#greater) b;
          case _ a
        }
      }
    )
  };

  /// Creates an iterator that produces an infinite sequence of `x`.
  /// ```motoko include=import
  /// let iter = Iter.infinite(10);
  /// assert ?10 == iter.next();
  /// assert ?10 == iter.next();
  /// assert ?10 == iter.next();
  /// // ...
  /// ```
  public func infinite<T>(item : T) : Iter<T> = object {
    public func next() : ?T {
      ?item
    }
  };

  /// Takes two iterators and returns a new iterator that produces
  /// elements from the original iterators sequentally.
  /// ```motoko include=import
  /// let iter1 = [1, 2].values();
  /// let iter2 = [5, 6, 7].values();
  /// let concatenatedIter = iter1.concat(iter2);
  /// let result = concatenatedIter.toArray();
  /// assert result == [1, 2, 5, 6, 7];
  /// ```
  public func concat<T>(self : Iter<T>, other : Iter<T>) : Iter<T> {
    var aEnded : Bool = false;
    object {
      public func next() : ?T {
        if (aEnded) {
          return other.next()
        };
        switch (self.next()) {
          case (?x) ?x;
          case (null) {
            aEnded := true;
            other.next()
          }
        }
      }
    }
  };

  /// Creates an iterator that produces the elements of an Array in ascending index order.
  /// @deprecated Use `Array.values` instead.
  public func fromArray<T>(array : [T]) : Iter<T> = array.values();

  /// Like `fromArray` but for Arrays with mutable elements. Captures
  /// the elements of the Array at the time the iterator is created, so
  /// further modifications won't be reflected in the iterator.
  /// @deprecated Use `VarArray.values` instead.
  public func fromVarArray<T>(array : [var T]) : Iter<T> = array.values();

  /// Consumes an iterator and collects its produced elements in an Array.
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// assert [1, 2, 3] == iter.toArray();
  /// ```
  public func toArray<T>(self : Iter<T>) : [T] {
    // TODO: Replace implementation. This is just temporay.
    type Node<T> = { value : T; var next : ?Node<T> };
    var first : ?Node<T> = null;
    var last : ?Node<T> = null;
    var count = 0;

    func add(value : T) {
      let node : Node<T> = { value; var next = null };
      switch (last) {
        case null {
          first := ?node
        };
        case (?previous) {
          previous.next := ?node
        }
      };
      last := ?node;
      count += 1
    };

    for (value in self) {
      add(value)
    };
    if (count == 0) {
      return []
    };
    var current = first;
    Prim.Array_tabulate(
      count,
      func(_) {
        switch (current) {
          case null Runtime.trap("Iter.toArray(): node must not be null");
          case (?node) {
            current := node.next;
            node.value
          }
        }
      }
    )
  };

  /// Like `toArray` but for Arrays with mutable elements.
  public func toVarArray<T>(self : Iter<T>) : [var T] {
    toArray(self).toVarArray()
  };

  /// Sorted iterator.  Will iterate over *all* elements to sort them, necessarily.
  /// Sort is deterministic and stable.
  ///
  /// `compare` must be a total order: the same answer for the same two elements every time,
  /// `compare(b, a)` the opposite of `compare(a, b)`, and transitive, for `#equal` as for
  /// `#less`. Otherwise, for example for a comparison within a tolerance, the result holds
  /// each element exactly once in an unspecified order, and the sort still takes
  /// O(size * log(size)) comparisons.
  ///
  /// ```motoko include=import
  /// import Nat "mo:core/Nat";
  ///
  /// let sorted = [3, 1, 2].values().sort();
  /// assert sorted.toArray() == [1, 2, 3];
  /// ```
  ///
  /// Runtime: O(size * log(size)), where `size` is the number of elements. Elements that come
  /// largely in order are sorted faster: elements that are already sorted, or in descending
  /// order, take O(size), and sorted elements followed by `k` others take
  /// O(size + k * log(k)).
  ///
  /// Space: O(size). Until its `next` returns `null`, the sorted iterator can hold memory
  /// for up to twice `size` elements, and for at least 16 if there are any. After that it holds none, unless
  /// `size` is exactly a power of two from 16 up: then it holds `size` elements for as long
  /// as the iterator exists.
  ///
  /// *Runtime and space assumes that `compare` runs in O(1) time and space.
  public func sort<T>(self : Iter<T>, compare : (implicit : (T, T) -> Order.Order)) : Iter<T> {
    // Collects the elements into a mutable array that doubles its capacity,
    // then sorts the collected elements in place, in that array: fewer
    // instructions and less memory than toVarArray, which links a node per
    // element and then copies twice. The array may be up to twice as large
    // as the number of elements, and has at least 16 slots. A partly filled
    // array is let go when next returns null; an exactly full one, which
    // has no spare slots, is iterated by its own values() and kept for as
    // long as the iterator exists.
    // The counts are Nat32: Nat arithmetic is a call per operation. The
    // capacity doubles with a checked `*`, so it traps before a count could
    // wrap, as MergeSort.sortInPlace, which takes a Nat32 size, would.
    let ?firstValue = self.next() else return empty();
    var buffer = Prim.Array_init(16, firstValue);
    var capacity : Nat32 = 16;
    var count : Nat32 = 1;
    for (value in self) {
      if (count == capacity) {
        let old = buffer;
        capacity := capacity * 2;
        buffer := Prim.Array_init(Prim.nat32ToNat(capacity), firstValue);
        var i : Nat32 = 0;
        while (i < count) {
          buffer[Prim.nat32ToNat(i)] := old[Prim.nat32ToNat(i)];
          i +%= 1
        }
      };
      buffer[Prim.nat32ToNat(count)] := value;
      count +%= 1
    };
    MergeSort.sortInPlace(buffer, count, compare);
    if (count == capacity) buffer.values() else prefixValues(buffer, count)
  };

  // An iterator over the first `size` elements of `array`. It is a separate
  // function, so that Iter.sort pays nothing for it when the elements fill
  // the array. Once the elements are used up, its next returns null and lets
  // go of the array, which can be up to twice as large as they are. Letting go
  // with the last element instead costs a comparison per element: 0.2-1.3%.
  func prefixValues<T>(array : [var T], size : Nat32) : Iter<T> {
    var rest = array;
    var returned : Nat32 = 0; // the elements returned so far
    object {
      public func next() : ?T {
        if (returned == size) {
          if (rest.size() > 0) rest := [var];
          return null
        };
        let value = rest[Prim.nat32ToNat(returned)];
        returned +%= 1;
        ?value
      }
    }
  };

  /// Creates an iterator that produces a given item a specified number of times.
  /// ```motoko include=import
  /// let iter = Iter.repeat(3, 2);
  /// assert ?3 == iter.next();
  /// assert ?3 == iter.next();
  /// assert null == iter.next();
  /// ```
  ///
  /// Runtime: O(1)
  ///
  /// Space: O(1)
  public func repeat<T>(item : T, count : Nat) : Iter<T> = object {
    var remaining = count;
    public func next() : ?T {
      if (remaining == 0) {
        null
      } else {
        remaining -= 1;
        ?item
      }
    }
  };

  /// Creates a new iterator that produces elements from the original iterator in reverse order.
  /// Note: This function needs to consume the entire iterator to reverse it.
  /// ```motoko include=import
  /// let iter = [1, 2, 3].values();
  /// let reversed = iter.reverse();
  /// assert ?3 == reversed.next();
  /// assert ?2 == reversed.next();
  /// assert ?1 == reversed.next();
  /// assert null == reversed.next();
  /// ```
  ///
  /// Runtime: O(n) where n is the number of elements in the iterator
  ///
  /// Space: O(n) where n is the number of elements in the iterator
  public func reverse<T>(self : Iter<T>) : Iter<T> {
    var acc : Types.Pure.List<T> = null;
    for (x in self) {
      acc := ?(x, acc)
    };
    object {
      public func next() : ?T {
        switch acc {
          case null null;
          case (?(h, t)) {
            acc := t;
            ?h
          }
        }
      }
    }
  };

}
