// @testmode wasi

import Map "../../src/pure/Map";
import Nat "../../src/Nat";
import Iter "../../src/Iter";
import Debug "../../src/Debug";
import Array "../../src/Array";
import Runtime "../../src/Runtime";
import Text "../../src/Text";
import Order "../../src/Order";

import Suite "mo:matchers/Suite";
import T "mo:matchers/Testable";
import M "mo:matchers/Matchers";

let { run; test; suite } = Suite;

let entryTestable = T.tuple2Testable(T.natTestable, T.textTestable);

class MapMatcher(expected : [(Nat, Text)]) : M.Matcher<Map.Map<Nat, Text>> {
  public func describeMismatch(actual : Map.Map<Nat, Text>, _description : M.Description) {
    Debug.print(debug_show (actual.entries().toArray()) # " should be " # debug_show (expected))
  };

  public func matches(actual : Map.Map<Nat, Text>) : Bool {
    actual.entries().toArray() == expected
  }
};

func checkMap(m : Map.Map<Nat, Text>) { m.assertValid(Nat.compare) };

func insert(rbTree : Map.Map<Nat, Text>, key : Nat) : Map.Map<Nat, Text> {
  let updatedTree = rbTree.add(Nat.compare, key, debug_show (key));
  checkMap(updatedTree);
  updatedTree
};

func getAll(rbTree : Map.Map<Nat, Text>, keys : [Nat]) {
  for (key in keys.values()) {
    let value = rbTree.get(Nat.compare, key);
    assert (value == ?debug_show (key))
  }
};

func clear(initialRbMap : Map.Map<Nat, Text>) : Map.Map<Nat, Text> {
  var rbMap = initialRbMap;
  for ((key, value) in initialRbMap.entries()) {
    // stable iteration
    assert (value == debug_show (key));
    let (newMap, result) = rbMap.take(Nat.compare, key);
    rbMap := newMap;
    assert (result == ?debug_show (key));
    checkMap(rbMap)
  };
  rbMap
};

func expectedEntries(keys : [Nat]) : [(Nat, Text)] {
  Array.tabulate(keys.size(), func(index) { (keys[index], debug_show (keys[index])) })
};

func concatenateKeys(key : Nat, value : Text, accum : Text) : Text {
  accum # debug_show (key)
};

func concatenateKeys2(accum : Text, key : Nat, value : Text) : Text {
  accum # debug_show (key)
};

func concatenateValues(key : Nat, value : Text, accum : Text) : Text {
  accum # value
};

func concatenateValues2(accum : Text, key : Nat, value : Text) : Text {
  accum # value
};

func multiplyKeyAndConcat(key : Nat, value : Text) : Text {
  debug_show (key * 2) # value
};

func ifKeyLessThan(threshold : Nat, f : (Nat, Text) -> Text) : (Nat, Text) -> ?Text = func(key, value) {
  if (key < threshold) ?f(key, value) else null
};

/* --------------------------------------- */

var buildTestMap = func() : Map.Map<Nat, Text> {
  Map.empty()
};

run(
  suite(
    "empty",
    [
      test(
        "size",
        buildTestMap().size(),
        M.equals(T.nat(0))
      ),
      test(
        "entries",
        buildTestMap().entries().toArray(),
        M.equals(T.array(entryTestable, []))
      ),
      test(
        "reverseEntries",
        buildTestMap().reverseEntries().toArray(),
        M.equals(T.array(entryTestable, []))
      ),
      test(
        "keys",
        buildTestMap().keys().toArray(),
        M.equals(T.array(T.natTestable, []))
      ),
      test(
        "vals",
        buildTestMap().values().toArray(),
        M.equals(T.array(T.textTestable, []))
      ),
      test(
        "empty from iter",
        Map.fromIter(Iter.empty<(Nat, Text)>(), Nat.compare),
        MapMatcher([])
      ),
      test(
        "get absent",
        buildTestMap().get(Nat.compare, 0),
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "containsKey absent",
        buildTestMap().containsKey(Nat.compare, 0),
        M.equals(T.bool(false))
      ),
      test(
        "maxEntry",
        buildTestMap().maxEntry(),
        M.equals(T.optional(entryTestable, null : ?(Nat, Text)))
      ),
      test(
        "minEntry",
        buildTestMap().minEntry(),
        M.equals(T.optional(entryTestable, null : ?(Nat, Text)))
      ),
      test(
        "take absent",
        buildTestMap().take(Nat.compare, 0).1,
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "replace absent/no value",
        buildTestMap().swap(Nat.compare, 0, "Test").1,
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "replace absent/key appeared",
        buildTestMap().swap(Nat.compare, 0, "Test").0,
        MapMatcher([(0, "Test")])
      ),
      test(
        "empty right fold keys",
        buildTestMap().foldRight("", concatenateKeys),
        M.equals(T.text(""))
      ),
      test(
        "empty left fold keys",
        buildTestMap().foldLeft("", concatenateKeys2),
        M.equals(T.text(""))
      ),
      test(
        "empty right fold values",
        buildTestMap().foldRight("", concatenateValues),
        M.equals(T.text(""))
      ),
      test(
        "empty left fold values",
        buildTestMap().foldLeft("", concatenateValues2),
        M.equals(T.text(""))
      ),
      test(
        "traverse empty map",
        buildTestMap().map(multiplyKeyAndConcat),
        MapMatcher([])
      ),
      test(
        "empty map filter",
        buildTestMap().filterMap(Nat.compare, ifKeyLessThan(0, multiplyKeyAndConcat)),
        MapMatcher([])
      ),
      test(
        "empty all",
        buildTestMap().all(func(k, v) = false),
        M.equals(T.bool(true))
      ),
      test(
        "empty any",
        buildTestMap().any(func(k, v) = true),
        M.equals(T.bool(false))
      ),
      test(
        "empty to text",
        buildTestMap().toText(Nat.toText, func(value) { value }),
        M.equals(T.text("PureMap{}"))
      ),
      test(
        "for each",
        do {
          let map = Map.empty<Nat, Text>();
          map.forEach(
            func(_, _) {
              assert false
            }
          );
          map.size()
        },
        M.equals(T.nat(0))
      ),
      test(
        "filter",
        do {
          let input = Map.empty<Nat, Text>();
          let output = input.filter(
            Nat.compare,
            func(_, _) {
              Runtime.trap("test failed")
            }
          );
          output.size()
        },
        M.equals(T.nat(0))
      ),
      test(
        "compare",
        do {
          let map1 = Map.empty<Nat, Text>();
          let map2 = Map.empty<Nat, Text>();
          assert (map1.compare(map2, Nat.compare, Text.compare) == #equal);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "equal",
        do {
          let map1 = Map.empty<Nat, Text>();
          let map2 = Map.empty<Nat, Text>();
          map1.equal(map2, Nat.compare, Text.equal)
        },
        M.equals(T.bool(true))
      ),

    ]
  )
);

/* --------------------------------------- */

buildTestMap := func() : Map.Map<Nat, Text> {
  insert(Map.empty(), 0)
};

var expected = expectedEntries([0]);

run(
  suite(
    "singleton",
    [
      test(
        "singleton valid",
        do {
          let map = Map.singleton(0, "Zero");
          map.assertValid(Nat.compare);
          map.size()
        },
        M.equals(T.nat(1))
      ),

      test(
        "size",
        buildTestMap().size(),
        M.equals(T.nat(1))
      ),
      test(
        "entries",
        buildTestMap().entries().toArray(),
        M.equals(T.array(entryTestable, expected))
      ),
      test(
        "reverseEntries",
        buildTestMap().reverseEntries().toArray(),
        M.equals(T.array(entryTestable, expected))
      ),
      test(
        "keys",
        buildTestMap().keys().toArray(),
        M.equals(T.array(T.natTestable, [0]))
      ),
      test(
        "values",
        buildTestMap().values().toArray(),
        M.equals(T.array(T.textTestable, ["0"]))
      ),
      test(
        "from iter",
        Map.fromIter(expected.values(), Nat.compare),
        MapMatcher(expected)
      ),
      test(
        "get",
        buildTestMap().get(Nat.compare, 0),
        M.equals(T.optional(T.textTestable, ?"0"))
      ),
      test(
        "containsKey",
        buildTestMap().containsKey(Nat.compare, 0),
        M.equals(T.bool(true))
      ),
      test(
        "maxEntry",
        buildTestMap().maxEntry(),
        M.equals(T.optional(entryTestable, ?(0, "0")))
      ),
      test(
        "minEntry",
        buildTestMap().minEntry(),
        M.equals(T.optional(entryTestable, ?(0, "0")))
      ),
      test(
        "swap function result",
        buildTestMap().swap(Nat.compare, 0, "TEST").1,
        M.equals(T.optional(T.textTestable, ?"0"))
      ),
      test(
        "swap map result",
        do {
          let rbMap = buildTestMap();
          rbMap.swap(Nat.compare, 0, "TEST").0
        },
        MapMatcher([(0, "TEST")])
      ),
      test(
        "take function result",
        buildTestMap().take(Nat.compare, 0).1,
        M.equals(T.optional(T.textTestable, ?"0"))
      ),
      test(
        "take map result",
        do {
          var rbMap = buildTestMap();
          rbMap := rbMap.take(Nat.compare, 0).0;
          checkMap(rbMap);
          rbMap
        },
        MapMatcher([])
      ),
      test(
        "right fold keys",
        buildTestMap().foldRight("", concatenateKeys),
        M.equals(T.text("0"))
      ),
      test(
        "left fold keys",
        buildTestMap().foldLeft("", concatenateKeys2),
        M.equals(T.text("0"))
      ),
      test(
        "right fold values",
        buildTestMap().foldRight("", concatenateValues),
        M.equals(T.text("0"))
      ),
      test(
        "left fold values",
        buildTestMap().foldLeft("", concatenateValues2),
        M.equals(T.text("0"))
      ),
      test(
        "traverse map",
        buildTestMap().map(multiplyKeyAndConcat),
        MapMatcher([(0, "00")])
      ),
      test(
        "filter map/filter all",
        buildTestMap().filterMap(Nat.compare, ifKeyLessThan(0, multiplyKeyAndConcat)),
        MapMatcher([])
      ),
      test(
        "filter map/no filter",
        buildTestMap().filterMap(Nat.compare, ifKeyLessThan(1, multiplyKeyAndConcat)),
        MapMatcher([(0, "00")])
      ),
      test(
        "all",
        buildTestMap().all(func(k, v) = (k == 0)),
        M.equals(T.bool(true))
      ),
      test(
        "any",
        buildTestMap().any(func(k, v) = (k == 0)),
        M.equals(T.bool(true))
      ),
      test(
        "to text",
        buildTestMap().toText(Nat.toText, func(value) { value }),
        M.equals(T.text("PureMap{(0, 0)}"))
      ),
      test(
        "for each",
        do {
          let map = Map.singleton(0, "0");
          map.forEach(
            func(key, value) {
              assert (key == 0);
              assert (value == "0")
            }
          );
          map.size()
        },
        M.equals(T.nat(1))
      ),
      test(
        "filter",
        do {
          let input = Map.singleton(0, "0");
          let output = input.filter(
            Nat.compare,
            func(key, value) {
              assert (key == 0);
              assert (value == "0");
              true
            }
          );
          assert (input.equal(output, Nat.compare, Text.equal));
          output.size()
        },
        M.equals(T.nat(1))
      ),
      test(
        "singleton size",
        Map.singleton(0, "0").size(),
        M.equals(T.nat(1))
      ),
      test(
        "singleton entries",
        Map.singleton(0, "Zero"),
        MapMatcher([(0, "Zero")])
      ),
      test(
        "compare less key",
        do {
          let map1 = Map.singleton(0, "0");
          let map2 = Map.singleton(1, "1");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #less);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare less value",
        do {
          let map1 = Map.singleton(0, "0");
          let map2 = Map.singleton(0, "Zero");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #less);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare equal",
        do {
          let map1 = Map.singleton(0, "0");
          let map2 = Map.singleton(0, "0");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #equal);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare greater key",
        do {
          let map1 = Map.singleton(1, "1");
          let map2 = Map.singleton(0, "0");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #greater);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare greater value",
        do {
          let map1 = Map.singleton(0, "Zero");
          let map2 = Map.singleton(0, "0");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #greater);
          true
        },
        M.equals(T.bool(true))
      )
    ]
  )
);
/* --------------------------------------- */

expected := expectedEntries([0, 1, 2]);

func rebalanceTests(buildTestMap : () -> Map.Map<Nat, Text>) : [Suite.Suite] = [
  test(
    "size",
    buildTestMap().size(),
    M.equals(T.nat(3))
  ),
  test(
    "map match",
    buildTestMap(),
    MapMatcher(expected)
  ),
  test(
    "entries",
    buildTestMap().entries().toArray(),
    M.equals(T.array(entryTestable, expected))
  ),
  test(
    "reverserEntries",
    buildTestMap().reverseEntries().toArray(),
    M.equals(T.array(entryTestable, expected.reverse()))
  ),
  test(
    "keys",
    buildTestMap().keys().toArray(),
    M.equals(T.array(T.natTestable, [0, 1, 2]))
  ),
  test(
    "values",
    buildTestMap().values().toArray(),
    M.equals(T.array(T.textTestable, ["0", "1", "2"]))
  ),
  test(
    "from iter",
    Map.fromIter(expected.values(), Nat.compare),
    MapMatcher(expected)
  ),
  test(
    "get all",
    do {
      let rbMap = buildTestMap();
      getAll(rbMap, [0, 1, 2]);
      rbMap
    },
    MapMatcher(expected)
  ),
  test(
    "containsKey",
    Array.tabulate<Bool>(4, func(k : Nat) = (buildTestMap().containsKey(Nat.compare, k))),
    M.equals(T.array(T.boolTestable, [true, true, true, false]))
  ),
  test(
    "maxEntry",
    buildTestMap().maxEntry(),
    M.equals(T.optional(entryTestable, ?(2, "2")))
  ),
  test(
    "minEntry",
    buildTestMap().minEntry(),
    M.equals(T.optional(entryTestable, ?(0, "0")))
  ),
  test(
    "clear",
    clear(buildTestMap()),
    MapMatcher([])
  ),
  test(
    "right fold keys",
    buildTestMap().foldRight("", concatenateKeys),
    M.equals(T.text("210"))
  ),
  test(
    "left fold keys",
    buildTestMap().foldLeft("", concatenateKeys2),
    M.equals(T.text("012"))
  ),
  test(
    "right fold values",
    buildTestMap().foldRight("", concatenateValues),
    M.equals(T.text("210"))
  ),
  test(
    "left fold values",
    buildTestMap().foldLeft("", concatenateValues2),
    M.equals(T.text("012"))
  ),
  test(
    "traverse map",
    buildTestMap().map(multiplyKeyAndConcat),
    MapMatcher([(0, "00"), (1, "21"), (2, "42")])
  ),
  test(
    "filter map/filter all",
    buildTestMap().filterMap(Nat.compare, ifKeyLessThan(0, multiplyKeyAndConcat)),
    MapMatcher([])
  ),
  test(
    "filter map/filter one",
    buildTestMap().filterMap(Nat.compare, ifKeyLessThan(1, multiplyKeyAndConcat)),
    MapMatcher([(0, "00")])
  ),
  test(
    "filter map/no filter",
    buildTestMap().filterMap(Nat.compare, ifKeyLessThan(3, multiplyKeyAndConcat)),
    MapMatcher([(0, "00"), (1, "21"), (2, "42")])
  ),
  test(
    "all true",
    buildTestMap().all(func(k, v) = (k >= 0)),
    M.equals(T.bool(true))
  ),
  test(
    "all false",
    buildTestMap().all(func(k, v) = (k > 0)),
    M.equals(T.bool(false))
  ),
  test(
    "any true",
    buildTestMap().any(func(k, v) = (k >= 2)),
    M.equals(T.bool(true))
  ),
  test(
    "any false",
    buildTestMap().any(func(k, v) = (k > 2)),
    M.equals(T.bool(false))
  ),
  test(
    "to text",
    buildTestMap().toText(Nat.toText, func(value) { value }),
    M.equals(T.text("PureMap{(0, 0), (1, 1), (2, 2)}"))
  ),
  test(
    "for each",
    do {
      let map = buildTestMap();
      var index = 0;
      map.forEach(
        func(key, value) {
          assert (key == index);
          assert (value == index.toText());
          index += 1
        }
      );
      map.size()
    },
    M.equals(T.nat(3))
  ),
  test(
    "filter",
    do {
      let input = buildTestMap();
      let output = input.filter(
        Nat.compare,
        func(key, value) {
          key % 2 == 0
        }
      );
      for (index in Nat.range(0, input.size())) {
        let present = output.containsKey(Nat.compare, index);
        if (index % 2 == 0) {
          assert (present);
          assert (output.get(Nat.compare, index) == ?index.toText())
        } else {
          assert (not present);
          assert (output.get(Nat.compare, index) == null)
        }
      };
      output.size()
    },
    M.equals(T.nat((3 + 1) / 2))
  )
];

buildTestMap := func() : Map.Map<Nat, Text> {
  var rbMap = Map.empty() : Map.Map<Nat, Text>;
  rbMap := insert(rbMap, 2);
  rbMap := insert(rbMap, 1);
  rbMap := insert(rbMap, 0);
  rbMap
};

run(suite("rebalance left, left", rebalanceTests(buildTestMap)));

/* --------------------------------------- */

buildTestMap := func() : Map.Map<Nat, Text> {
  var rbMap = Map.empty() : Map.Map<Nat, Text>;
  rbMap := insert(rbMap, 2);
  rbMap := insert(rbMap, 0);
  rbMap := insert(rbMap, 1);
  rbMap
};

run(suite("rebalance left, right", rebalanceTests(buildTestMap)));

/* --------------------------------------- */

buildTestMap := func() : Map.Map<Nat, Text> {
  var rbMap = Map.empty() : Map.Map<Nat, Text>;
  rbMap := insert(rbMap, 0);
  rbMap := insert(rbMap, 2);
  rbMap := insert(rbMap, 1);
  rbMap
};

run(suite("rebalance right, left", rebalanceTests(buildTestMap)));

/* --------------------------------------- */

buildTestMap := func() : Map.Map<Nat, Text> {
  var rbMap = Map.empty() : Map.Map<Nat, Text>;
  rbMap := insert(rbMap, 0);
  rbMap := insert(rbMap, 1);
  rbMap := insert(rbMap, 2);
  rbMap
};

run(suite("rebalance right, right", rebalanceTests(buildTestMap)));

/* --------------------------------------- */

run(
  suite(
    "repeated operations",
    [
      test(
        "repeated put",
        do {
          var rbMap = buildTestMap();
          assert (rbMap.get(Nat.compare, 1) == ?"1");
          rbMap := rbMap.add(Nat.compare, 1, "TEST-1");
          rbMap.get(Nat.compare, 1)
        },
        M.equals(T.optional(T.textTestable, ?"TEST-1"))
      ),
      test(
        "repeated swap",
        do {
          let rbMap0 = buildTestMap();
          let (rbMap1, firstResult) = rbMap0.swap(Nat.compare, 1, "TEST-1");
          assert (firstResult == ?"1");
          let (rbMap2, secondResult) = rbMap1.swap(Nat.compare, 1, "1");
          assert (secondResult == ?"TEST-1");
          rbMap2
        },
        MapMatcher(expected)
      ),
      test(
        "repeated take",
        do {
          var rbMap0 = buildTestMap();
          let (rbMap1, result) = rbMap0.take(Nat.compare, 1);
          assert (result == ?"1");
          checkMap(rbMap1);
          rbMap1.take(Nat.compare, 1).1
        },
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "repeated delete",
        do {
          let map = buildTestMap();
          let (map1, result1) = map.delete(Nat.compare, 1);
          assert result1;
          let (map2, result2) = map1.delete(Nat.compare, 1);
          assert not result2;
          map2
        },
        MapMatcher(expectedEntries([0, 2]))
      )
    ]
  )
);

let smallSize = 100;
func smallMap() : Map.Map<Nat, Text> {
  var map = Map.empty<Nat, Text>();
  for (index in Nat.range(0, smallSize)) {
    map := map.add(Nat.compare, index, index.toText())
  };
  map
};

run(
  suite(
    "small map",
    [
      test(
        "size",
        smallMap().size(),
        M.equals(T.nat(smallSize))
      ),
      test(
        "is empty",
        smallMap().isEmpty(),
        M.equals(T.bool(false))
      ),
      test(
        "iterate forward",
        smallMap().entries().toArray(),
        M.equals(
          T.array(
            entryTestable,
            Array.tabulate(smallSize, func(index) { (index, index.toText()) })
          )
        )
      ),
      test(
        "iterate backward",
        smallMap().reverseEntries().toArray(),
        M.equals(T.array(entryTestable, Array.tabulate(smallSize, func(index) { (index, index.toText()) }).reverse()))
      ),
      test(
        "contains present keys",
        do {
          let map = smallMap();
          for (index in Nat.range(0, smallSize)) {
            assert (map.containsKey(Nat.compare, index))
          };
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "contains absent key",
        do {
          let map = smallMap();
          map.containsKey(Nat.compare, smallSize)
        },
        M.equals(T.bool(false))
      ),
      test(
        "get present",
        do {
          let map = smallMap();
          for (index in Nat.range(0, smallSize)) {
            assert (map.get(Nat.compare, index) == ?index.toText())
          };
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "get absent",
        do {
          let map = smallMap();
          map.get(Nat.compare, smallSize)
        },
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "update present",
        do {
          let map = smallMap();
          for (index in Nat.range(0, smallSize)) {
            assert (map.swap(Nat.compare, index, index.toText() # "!").1 == ?index.toText())
          };
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "update absent",
        do {
          let map = smallMap();
          map.swap(Nat.compare, smallSize, smallSize.toText()).1
        },
        M.equals(T.optional(T.textTestable, null : ?Text))
      ),
      test(
        "replace if exists present",
        do {
          let map = smallMap();
          for (index in Nat.range(0, smallSize)) {
            assert (map.replace(Nat.compare, index, index.toText() # "!").1 == ?index.toText())
          };
          map.size()
        },
        M.equals(T.nat(smallSize))
      ),
      test(
        "replace if exists absent",
        do {
          let map0 = smallMap();
          let (map1, ov) = map0.replace(Nat.compare, smallSize, smallSize.toText());
          assert (ov == null);
          map1.size()
        },
        M.equals(T.nat(smallSize))
      ),
      test(
        "delete",
        do {
          var map = smallMap();
          for (index in Nat.range(0, smallSize)) {
            let (map1, changed) = map.delete(Nat.compare, index);
            assert changed;
            map := map1
          };
          map.isEmpty()
        },
        M.equals(T.bool(true))
      ),
      test(
        "equal",
        do {
          let map1 = smallMap();
          let map2 = smallMap();
          map1.equal(map2, Nat.compare, Text.equal)
        },
        M.equals(T.bool(true))
      ),
      test(
        "not equal",
        do {
          let map1 = smallMap();
          let (map2, _) = map1.delete(Nat.compare, smallSize - 1 : Nat);
          map1.equal(map2, Nat.compare, Text.equal)
        },
        M.equals(T.bool(false))
      ),
      test(
        "maximum entry",
        do {
          let map = smallMap();
          map.maxEntry()
        },
        M.equals(T.optional(entryTestable, ?(smallSize - 1 : Nat, Nat.toText(smallSize - 1))))
      ),
      test(
        "minimum entry",
        do {
          let map = smallMap();
          map.minEntry()
        },
        M.equals(T.optional(entryTestable, ?(0, "0")))
      ),
      test(
        "iterate keys",
        smallMap().keys().toArray(),
        M.equals(T.array(T.natTestable, Array.tabulate(smallSize, func(index) { index })))
      ),
      test(
        "iterate values",
        smallMap().values().toArray(),
        M.equals(T.array(T.textTestable, Array.tabulate(smallSize, func(index) { index.toText() })))
      ),
      test(
        "from iterator",
        do {
          let array = Array.tabulate(smallSize, func(index) { (index, index.toText()) });
          let map = Map.fromIter(array.values(), Nat.compare);
          for (index in Nat.range(0, smallSize)) {
            assert (map.get(Nat.compare, index) == ?index.toText())
          };
          assert (map.equal(smallMap(), Nat.compare, Text.equal));
          map.size()
        },
        M.equals(T.nat(smallSize))
      ),
      test(
        "for each",
        do {
          let map = smallMap();
          var index = 0;
          map.forEach(
            func(key, value) {
              assert (key == index);
              assert (value == index.toText());
              index += 1
            }
          );
          map.size()
        },
        M.equals(T.nat(smallSize))
      ),
      test(
        "filter",
        do {
          let input = smallMap();
          let output = input.filter(
            Nat.compare,
            func(key, value) {
              key % 2 == 0
            }
          );
          for (index in Nat.range(0, smallSize)) {
            let present = output.containsKey(Nat.compare, index);
            if (index % 2 == 0) {
              assert (present);
              assert (output.get(Nat.compare, index) == ?index.toText())
            } else {
              assert (not present);
              assert (output.get(Nat.compare, index) == null)
            }
          };
          output.size()
        },
        M.equals(T.nat((smallSize + 1) / 2))
      ),
      test(
        "map",
        do {
          let input = smallMap();
          let output = input.map(
            func(key, value) {
              +key
            }
          );
          for (index in Nat.range(0, smallSize)) {
            assert (output.get(Nat.compare, index) == ?index)
          };
          output.size()
        },
        M.equals(T.nat(smallSize))
      ),
      test(
        "filter map",
        do {
          let input = smallMap();
          let output = input.filterMap(
            Nat.compare,
            func(key, value) {
              if (key % 2 == 0) {
                ?+key
              } else {
                null
              }
            }
          );
          for (index in Nat.range(0, smallSize)) {
            let present = output.containsKey(Nat.compare, index);
            if (index % 2 == 0) {
              assert (present);
              assert (output.get(Nat.compare, index) == ?+index)
            } else {
              assert (not present);
              assert (output.get(Nat.compare, index) == null)
            }
          };
          output.size()
        },
        M.equals(T.nat((smallSize + 1) / 2))
      ),
      test(
        "fold left",
        do {
          let map = smallMap();
          map.foldLeft(
            0,
            func(accumulator, key, value) {
              accumulator + key
            }
          )
        },
        M.equals(T.nat((smallSize * (smallSize - 1)) / 2))
      ),
      test(
        "fold right",
        do {
          let map = smallMap();
          map.foldRight(
            0,
            func(key, value, accumulator) {
              key + accumulator
            }
          )
        },
        M.equals(T.nat((smallSize * (smallSize - 1)) / 2))
      ),
      test(
        "all",
        do {
          let map = smallMap();
          map.all(
            func(key, value) {
              key < smallSize
            }
          )
        },
        M.equals(T.bool(true))
      ),
      test(
        "any",
        do {
          let map = smallMap();
          map.any(
            func(key, value) {
              key == (smallSize - 1 : Nat)
            }
          )
        },
        M.equals(T.bool(true))
      ),
      test(
        "to text",
        do {
          let map = smallMap();
          map.toText(Nat.toText, func(value) { value })
        },
        do {
          var text = "PureMap{";
          for (index in Nat.range(0, smallSize)) {
            if (text != "PureMap{") {
              text #= ", "
            };
            text #= "(" # index.toText() # ", " # index.toText() # ")"
          };
          text #= "}";
          M.equals(T.text(text))
        }
      ),
      test(
        "compare less key",
        do {
          let (map1, result1) = smallMap().delete(Nat.compare, smallSize - 1 : Nat);
          assert result1;
          let map2 = smallMap();
          assert (map1.compare(map2, Nat.compare, Text.compare) == #less);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare less value",
        do {
          let map1 = smallMap();
          let (map2, _) = smallMap().swap(Nat.compare, smallSize - 1 : Nat, "Last");
          assert (map1.compare(map2, Nat.compare, Text.compare) == #less);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare equal",
        do {
          let map1 = smallMap();
          let map2 = smallMap();
          assert (map1.compare(map2, Nat.compare, Text.compare) == #equal);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare greater key",
        do {
          let map1 = smallMap();
          let (map2, result2) = smallMap().delete(Nat.compare, smallSize - 1 : Nat);
          assert result2;
          assert (map1.compare(map2, Nat.compare, Text.compare) == #greater);
          true
        },
        M.equals(T.bool(true))
      ),
      test(
        "compare greater value",
        do {
          let (map1, _) = smallMap().swap(Nat.compare, smallSize - 1 : Nat, "Last");
          let map2 = smallMap();
          assert (map1.compare(map2, Nat.compare, Text.compare) == #greater);
          true
        },
        M.equals(T.bool(true))
      )
    ]
  )
);

run(
  suite(
    "add, update, put",
    [
      test(
        "add disjoint",
        do {
          var map = Map.empty<Nat, Text>();
          map := map.add(Nat.compare, 0, "0");
          map := map.add(Nat.compare, 1, "1");
          map.size()
        },
        M.equals(T.nat(2))
      ),
      test(
        "put existing",
        do {
          var map = Map.empty<Nat, Text>();
          map := map.add(Nat.compare, 0, "0");
          map := map.add(Nat.compare, 0, "Zero");
          map.get(Nat.compare, 0)
        },
        M.equals(T.optional(T.textTestable, ?"Zero"))
      )
    ]
  )
);

// The size of a map built from repeated keys counts each key once.
func sizeMatchesEntries(map : Map.Map<Nat, Text>) : Bool {
  map.size() == map.entries().toArray().size()
};

// Treats every two keys as equal, so a map built with it holds one entry.
func allEqual(_ : Nat, _ : Nat) : Order.Order = #equal;

run(
  suite(
    "repeated keys",
    [
      test(
        "fromIter size counts a repeated key once",
        Map.fromIter([(1, "a"), (1, "b"), (2, "c")].values(), Nat.compare).size(),
        M.equals(T.nat(2))
      ),
      test(
        "fromIter last value wins",
        Map.fromIter([(1, "a"), (2, "c"), (1, "b")].values(), Nat.compare),
        MapMatcher([(1, "b"), (2, "c")])
      ),
      test(
        "fromIter size equals the number of entries",
        do {
          let entries = Array.tabulate(100, func i = (i % 7, debug_show i));
          let map = Map.fromIter(entries.values(), Nat.compare);
          checkMap(map);
          map.size() == 7 and sizeMatchesEntries(map) and map.get(Nat.compare, 0) == ?"98"
        },
        M.equals(T.bool(true))
      ),
      test(
        "toMap last value wins",
        [(1, "a"), (1, "b"), (2, "c"), (2, "d")].values().toMap(Nat.compare),
        MapMatcher([(1, "b"), (2, "d")])
      ),
      test(
        "toMap size equals the number of entries",
        sizeMatchesEntries([(1, "a"), (1, "b"), (2, "c"), (2, "d")].values().toMap(Nat.compare)),
        M.equals(T.bool(true))
      ),
      test(
        "fromIter with a compare that merges keys",
        do {
          let map = Map.fromIter([(1, "a"), (2, "b"), (3, "c")].values(), allEqual);
          map.size() == 1 and sizeMatchesEntries(map)
        },
        M.equals(T.bool(true))
      ),
      test(
        "filter with a compare that merges keys",
        do {
          let map = Map.fromIter([(1, "a"), (2, "b"), (3, "c")].values(), Nat.compare);
          let filtered = map.filter(allEqual, func(_, _) = true);
          filtered.size() == 1 and sizeMatchesEntries(filtered)
        },
        M.equals(T.bool(true))
      ),
      test(
        "filterMap with a compare that merges keys",
        do {
          let map = Map.fromIter([(1, "a"), (2, "b"), (3, "c")].values(), Nat.compare);
          let mapped = map.filterMap(allEqual, func(_, v) = ?v);
          mapped.size() == 1 and sizeMatchesEntries(mapped)
        },
        M.equals(T.bool(true))
      )
    ]
  )
)
