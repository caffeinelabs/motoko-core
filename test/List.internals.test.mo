// @testmode wasi

// Tests of List internals: locate against the layout described below,
// size() and other operations on crafted states up to the maximum size
// 2^61, and the length of the index block as the List grows, shrinks and is
// copied. The public behavior is tested in List.test.mo and
// List.boundaries.test.mo.

import Prim "mo:⛔";
import Nat64 "../src/Nat64";
import Nat "../src/Nat";
import List "../src/List";
import VarArray "../src/VarArray";
import Array "../src/Array";
import Runtime "../src/Runtime";
import { Tuple2 } "../src/Tuples";
import { suite; test; expect } "mo:test";
import { Random; assertValid } "shared/ListHelpers";

// Implementation notes: how a List is laid out
//
// The layout follows the resizable array of Brodnik, Carlsson, Demaine,
// Munro and Sedgewick, "Resizable Arrays in Optimal Time and Space" (1999),
// but it is not the paper's: the paper locates index i through i + 1, while
// this implementation locates i itself. That is why data block 0 is empty
// and index 0 has data block 1 to itself.
//
// The elements are stored in data blocks; `blocks` is the index block that
// holds them.
//
// Data blocks. blocks[0] is always the empty array. Data block b >= 1 has
// room for 2^e elements, where e is the bit length of b / 3:
//
//   data blocks                 elements each   elements before
//   1 to 2                      1               0
//   3 to 5                      2               2
//   6 to 11                     4               8
//   12 to 23                    8               32
//   3 * 2^(e-1) to 3 * 2^e - 1  2^e             2 * 4^(e-1)
//
// So data block b of size 2^e starts at index b * 2^e - 4^e: element i is
// at data block b, position j, where i = b * 2^e - 4^e + j and j < 2^e. A
// List of n elements has O(sqrt(n)) data blocks of O(sqrt(n)) elements
// each, so at most O(sqrt(n)) slots are unused.
//
// blockIndex and elementIndex are the data block and the position in it
// where the next add writes: the location of index size. So:
// - every data block before blockIndex is full;
// - elementIndex is less than the size of data block blockIndex (filling
//   the last slot moves on to the next data block, position 0);
// - blockIndex >= 1, and blockIndex == blocks.size() when the index block
//   is full, so the next add grows it;
// - size() is computed from the two fields alone.
//
// Slots. The slots before the insertion point hold ?element; every other
// slot is null. Data blocks blockIndex and blockIndex + 1 may be allocated
// with empty slots: removeLast keeps one spare data block, so adding and
// removing at a data block boundary does not allocate each time. Every
// data block after them is the empty array.
//
// The index block. Its length is at least blockIndex, and is 1 for
// List.empty() and after clear(), and otherwise 2^k or 3 * 2^k. When it is
// full, add replaces it with the next length on that ladder (2, 3, 4, 6,
// 8, 12, ...); removeLast shrinks it only when blockIndex reaches a length
// on the ladder. The longest index block, 3 * 2^30 (Nat32 arithmetic),
// limits a List to 2^61 elements.
//
// assertValid in shared/ListHelpers.mo checks these invariants.

// locate(i) returns the data block and the position in it of index i;
// applied to a size, it returns the insertion point, where the next add
// writes.
//
// locateReadable derives locate from super blocks, as Brodnik et al. do,
// but of i rather than i + 1.
// Index 0 is alone in data block 1. An index i of bit length s + 1 is in
// super block s, which has 2^floor(s/2) data blocks of 2^ceil(s/2)
// elements. Below the leading 1, the next floor(s/2) bits of i are the
// data block within the super block and the last ceil(s/2) bits are the
// position. The super blocks before s have 2^ceil(s/2) + 2^floor(s/2) - 2
// data blocks, and data blocks 0 and 1 come before them, so the data block
// is 2^ceil(s/2) + 2^floor(s/2) plus the data block bits.
//
// locateOptimal is a verbatim copy of locate in src/List.mo. It computes
// the same with one shift and one xor for the data block. Let
// lz = 2 * lz2 + (lz & 1) be the number of leading zeros of the 64-bit i,
// so s = 63 - lz.
// - lz even: s is odd, ceil(s/2) = 32 - lz2 and floor(s/2) = 31 - lz2.
//   i >> ceil(s/2) = (i << lz2) >> 32 is 2^floor(s/2) (the leading 1) plus
//   the data block bits. Its bit ceil(s/2) is 0, so xor with
//   2^ceil(s/2) = 0x1_0000_0000 >> lz2 adds it.
// - lz odd: s is even, ceil(s/2) = floor(s/2) = 31 - lz2 =: h.
//   i >> h = (i << lz2) >> 31 is 2^h plus the data block bits, and
//   2^h + 2^h is bit h + 1: xor with 3 * 2^h = 0x1_8000_0000 >> lz2 clears
//   bit h and sets bit h + 1.
// In both cases the position is the last ceil(s/2) bits. i = 0 takes the
// even branch with lz2 = 32 and gives (1, 0).

func locateReadable(index : Nat) : (Nat, Nat) {
  let i = index.toNat64();
  if (i == 0) return (1, 0);
  let s = 63 - Nat64.bitcountLeadingZero(i);
  let up = (s + 1) / 2; // ceil(s/2): the position bits
  let down = s / 2; // floor(s/2): the data block bits
  let position = i & ((1 << up) - 1);
  let blockInSuperBlock = (i >> up) & ((1 << down) - 1);
  (((1 << up) + (1 << down) + blockInSuperBlock).toNat(), position.toNat())
};

// Verbatim copy of the private locate in src/List.mo. KEEP IN SYNC WITH
// src/List.mo, where at, get and put inline the same arithmetic.
func locateOptimal(index : Nat) : (Nat, Nat) {
  let i = index.toNat64();
  let lz = Nat64.bitcountLeadingZero(i);
  let lz2 = lz >> 1;
  if (lz & 1 == 0) {
    ((((i << lz2) >> 32) ^ (0x1_0000_0000 >> lz2)).toNat(), (i & (0xFFFF_FFFF >> lz2)).toNat())
  } else {
    ((((i << lz2) >> 31) ^ (0x1_8000_0000 >> lz2)).toNat(), (i & (0x7FFF_FFFF >> lz2)).toNat())
  }
};

// The size of data block b and the index it starts at, from the layout's
// definition alone: epoch e >= 1 has the 3 * 2^(e-1) data blocks of 2^e
// elements from 3 * 2^(e-1) to 3 * 2^e - 1, and data blocks 1 and 2 hold
// one element each.
func blockSizeAndStart(b : Nat) : (Nat, Nat) {
  var e = 0;
  while (b >= 3 * 2 ** e) e += 1;
  (2 ** e, b * 2 ** e - 4 ** e : Nat)
};

// Indices to check locate and size() on, up to the maximum size 2^61:
// 8 on either side of every 2^k and every 3 * 2^(k-1) (the data block
// boundaries where the layout changes shape), and 100 seeded random
// indices of every bit length.
let samples : [Nat] = do {
  let indices = List.empty<Nat>();
  for (k in Nat.range(1, 62)) {
    for (p in [2 ** k, 3 * 2 ** (k - 1 : Nat)].values()) {
      for (d in Nat.range(0, 8)) {
        if (p + d <= 2 ** 61) indices.add(p + d);
        if (d < p) indices.add(p - d - 1 : Nat)
      }
    }
  };
  let random = Random(61);
  for (bits in Nat.range(1, 62)) {
    for (_ in Nat.range(0, 100)) {
      // two draws, as below() returns at most 31 bits
      let r = random.below(2 ** 31) * 2 ** 31 + random.below(2 ** 31);
      indices.add(2 ** (bits - 1 : Nat) + r % 2 ** (bits - 1 : Nat))
    }
  };
  indices.add(2 ** 61);
  indices.toArray()
};

suite(
  "locate",
  func() {
    func show(result : (Nat, Nat)) : Text = debug_show result;

    test(
      "both versions follow the layout for every index below 2^18",
      func() {
        // walk the data blocks in order, counting their sizes
        var index = 0;
        var block = 1;
        var blockSize = 1;
        var blocksLeft = 2; // in the current epoch
        while (index < 2 ** 18) {
          for (position in Nat.range(0, blockSize)) {
            let expected = (block, position);
            if (locateReadable(index) != expected) Runtime.trap("locateReadable(" # index.toText() # "): expected " # show(expected) # ", got " # show(locateReadable(index)));
            if (locateOptimal(index) != expected) Runtime.trap("locateOptimal(" # index.toText() # "): expected " # show(expected) # ", got " # show(locateOptimal(index)));
            index += 1
          };
          block += 1;
          blocksLeft -= 1;
          if (blocksLeft == 0) {
            blockSize *= 2;
            blocksLeft := 3 * blockSize / 2
          }
        }
      }
    );

    test(
      "both versions find the data block that holds the index, up to 2^61",
      func() {
        for (i in samples.values()) {
          for ((name, result) in [("locateReadable", locateReadable(i)), ("locateOptimal", locateOptimal(i))].values()) {
            let (block, position) = result;
            let (size, start) = blockSizeAndStart(block);
            if (block == 0 or position >= size or start + position != i) {
              Runtime.trap(name # "(" # i.toText() # ") = " # show(result) # ", but data block " # block.toText() # " holds " # size.toText() # " elements from index " # start.toText())
            }
          }
        }
      }
    );

    test(
      "one past the end of the 2^32 List and of the maximal 2^61 List",
      func() {
        expect.bool(locateOptimal(2 ** 32) == (131_072, 0)).equal(true);
        expect.bool(locateOptimal(2 ** 61) == (3 * 2 ** 30, 0)).equal(true)
      }
    )
  }
);

// Constructs a List record with crafted internal state and blockCount
// empty data block slots, for the fake tests below. Individual slots can
// be populated through the returned record's blocks field.
func fakeList(blockCount : Nat, blockIndex : Nat, elementIndex : Nat) : List.List<Nat> = {
  var blocks = VarArray.repeat<[var ?Nat]>([var], blockCount);
  var blockIndex = blockIndex;
  var elementIndex = elementIndex
};

// size() derives the size from the insertion point alone. It computes
// d / 3 for d = blockIndex as (d * 0xAAAA_AAAB) >> 33, which is exact only
// for d < 2^32. Crafted insertion points (without data blocks) check it up
// to the maximum size 2^61, whose blockIndex 3 * 2^30 is the largest d
// that occurs.
test(
  "size() of crafted states up to 2^61",
  func() {
    for (size in samples.values()) {
      let (b, e) = locateOptimal(size);
      let got = fakeList(1, b, e).size();
      if (got != size) Runtime.trap("size() of crafted list: expected " # size.toText() # ", got " # got.toText())
    };
    // and the multiply-shift itself on the edge of its stated range
    for (d in [0, 1, 2, 3, 4, 5, 3_221_225_471, 3 * 2 ** 30, 3_221_225_473, 4_294_967_293, 4_294_967_294, 4_294_967_295].values()) {
      let d64 = d.toNat64();
      assert (d64 *% 0xAAAA_AAAB) >> 33 == d64 / 3
    }
  }
);

// A size as large as 2^32 cannot be reached by actually adding elements
// (32 GB of data blocks), so these tests craft the List's internal state
// directly. size() derives the size purely from the (blockIndex,
// elementIndex) insertion position, so the data blocks can remain empty.
// The crafted states follow the pattern of real lists at these sizes,
// checked against reachable sizes: a list of size 2^(2m) has
// blockIndex = 2^(m+1) and elementIndex = 0 (e.g. size 2^24 has
// blockIndex = 8192); the state one element earlier is
// blockIndex = 2^(m+1) - 1, elementIndex = lastBlockSize - 1.
suite(
  "size at 2^32",
  func() {
    test(
      "size 2^32 - 1",
      func() {
        let midBlock = fakeList(0, 131_071, 65_535);
        expect.nat(midBlock.size()).equal(4_294_967_295)
      }
    );
    test(
      "size 2^32 (one-past state (131_072, 0))",
      func() {
        let atBlockBoundary = fakeList(0, 131_072, 0);
        expect.nat(atBlockBoundary.size()).equal(4_294_967_296)
      }
    )
  }
);

// binarySearch on a faked list of size 2^32 (see the size
// tests above for the crafted blockIndex/elementIndex values). A real list
// of this size would need ~32 GB, but binarySearch only reads O(log n)
// slots, so only the data blocks actually hit by the search are
// instantiated, and only as long as needed:
// - phase 1 (epoch scan) probes blocks[3 * 2^(epoch-1)][0]; searching for
//   the maximum it stops at the first probe: blocks[98_304][0]
//   (b = 131_071, epoch = 32 - lz32(b/3) = 16, lessOrEqual = 2^16/2)
// - phase 2 bisects block indices in [98_304, 131_072) reading only
//   slot 0 of each probed block, so those blocks have length 1; every
//   probe compares #less because the target is the maximum
// - phase 3 bisects inside block 131_071; its `right` bound is the
//   block's PHYSICAL size, so this one block must be full-length (65_536)
// The probed slots hold ?0 (any value < target keeps the outcomes #less);
// the target sits in the very last slot. Every slot NOT instantiated
// traps when read (empty block or unwrap of null), so this test also
// asserts the exact probe set of the search.
suite(
  "binarySearch on a faked 2^32 list",
  func() {
    test(
      "finds the last element",
      func() {
        let target = 4_294_967_295; // == the last index; all other probed slots hold 0
        let fake = fakeList(131_072, 131_072, 0);
        let dataBlocks = fake.blocks;

        // phase 1 probe
        dataBlocks[98_304] := [var ?0];

        // phase 2 probes: replicate the bisection index arithmetic,
        // outcome is #less (left := mid) at every step
        var left = 98_304;
        let right = 131_072;
        while (right - left : Nat > 1) {
          let mid = (left + right) / 2;
          dataBlocks[mid] := [var ?0];
          left := mid
        };
        // left is now 131_071, the block holding the last element

        // phase 3 probes inside the (full-length) last block,
        // outcome is #less (left := mid + 1) until the final probe
        let lastBlock = VarArray.repeat<?Nat>(null, 65_536);
        lastBlock[0] := ?0; // probed by phase 2 (its final mid is 131_071)
        var l = 0;
        let r = 65_536;
        label sim while (l != r) {
          let mid = (l + r) / 2;
          if (mid == 65_535) break sim;
          lastBlock[mid] := ?0;
          l := mid + 1
        };
        lastBlock[65_535] := ?target;
        dataBlocks[131_071] := lastBlock;

        let result = fake.binarySearch(Nat.compare, target);
        expect.bool(result == #found(4_294_967_295)).equal(true)
      }
    );
    test(
      "insertion point past the last element",
      func() {
        // Same fake and probe set as above, but every probed slot (including
        // the very last one) holds 0 and we search for 1, which is greater
        // than everything: the search must report insertion index 2^32 --
        // the one-past-the-end index of this list, verifying
        // indexByBlockElement's Nat64 arithmetic at the first value
        // beyond every valid element index.
        let fake = fakeList(131_072, 131_072, 0);
        let dataBlocks = fake.blocks;
        dataBlocks[98_304] := [var ?0];
        var left = 98_304;
        let right = 131_072;
        while (right - left : Nat > 1) {
          let mid = (left + right) / 2;
          dataBlocks[mid] := [var ?0];
          left := mid
        };
        let lastBlock = VarArray.repeat<?Nat>(null, 65_536);
        lastBlock[0] := ?0;
        var l = 0;
        let r = 65_536;
        while (l != r) {
          let mid = (l + r) / 2;
          lastBlock[mid] := ?0;
          l := mid + 1
        };
        dataBlocks[131_071] := lastBlock;

        switch (fake.binarySearch(Nat.compare, 1)) {
          case (#insertionIndex i) expect.nat(i).equal(4_294_967_296);
          case (#found i) expect.nat(i).equal(4_294_967_296) // unreachable; fails informatively
        }
      }
    )
  }
);

// These tests probe the value 2^32 on a fake list of that size:
// locate(2^32) returns the normalized
// one-past-the-end position (131_072, 0), like locate does at every
// smaller data-block boundary (e.g. locate(8) is the start of the next
// block), and all three operations succeed.
// (Constructing a real list of size 2^32 with repeat/tabulate/
// addRepeat has no value-asserting test because a successful
// construction needs ~32 GB of data blocks.)
suite(
  "size-valued arguments at size 2^32",
  func() {
    test(
      "lastIndexOf scans from the very end",
      func() {
        // fake list; only the last slot holds a (matching) element,
        // so the backward scan succeeds on its first probe
        let fake = fakeList(131_072, 131_072, 0);
        let dataBlocks = fake.blocks;
        let lastBlock = VarArray.repeat<?Nat>(null, 65_536);
        lastBlock[65_535] := ?7;
        dataBlocks[131_071] := lastBlock;
        switch (fake.lastIndexOf(Nat.equal, 7)) {
          case (?i) expect.nat(i).equal(4_294_967_295);
          case null expect.nat(0).equal(4_294_967_295) // fails informatively
        }
      }
    );
    test(
      "truncate to the current size 2^32 is a no-op",
      func() {
        let fake = fakeList(131_072, 131_072, 0);
        fake.truncate(4_294_967_296);
        expect.nat(fake.size()).equal(4_294_967_296)
      }
    );
    test(
      "addRepeat of zero elements at size 2^32 is a no-op",
      func() {
        let fake = fakeList(131_072, 131_072, 0);
        fake.addRepeat(7, 0);
        expect.nat(fake.size()).equal(4_294_967_296)
      }
    )
  }
);

// The index block grows and shrinks along a ladder of exactly-full
// lengths (the "rungs" {2^j, 3*2^j}): growth rounds the block index up
// to the next rung and shrinking is checked at rung crossings only.
// These tests drive add/removeLast through the full ladder below 512
// elements and assert the resulting index block lengths.
suite(
  "index block grow/shrink ladder",
  func() {
    test(
      "growing reaches an exactly-full index block at a rung",
      func() {
        let l = List.empty<Nat>();
        var i = 0;
        while (i < 512) {
          l.add(i);
          i += 1
        };
        assert l.size() == 512;
        assert l.blockIndex == 48;
        assert l.elementIndex == 0;
        assert l.blocks.size() == 48; // exactly full at the rung
        assert l.at(0) == 0;
        assert l.at(511) == 511
      }
    );
    test(
      "draining from a rung state shrinks the index block",
      func() {
        let l = List.empty<Nat>();
        var i = 0;
        while (i < 512) {
          l.add(i);
          i += 1
        };
        // the first removeLast runs shrinkIndexBlockIfNeeded at the rung
        // state (48, 0), where newIndexBlockLength rounds up to 64 and the
        // newLength < blocks.size() filter rejects the shrink
        assert l.removeLast() == ?511;
        assert l.size() == 511;
        var expected = 510;
        while (l.size() > 0) {
          assert l.removeLast() == ?expected;
          if (expected > 0) expected -= 1
        };
        assert l.size() == 0;
        assert l.removeLast() == null;
        // the index block shrank on the way down
        assert l.blocks.size() < 48
      }
    );
    test(
      "add/removeLast cycle at a rung boundary",
      func() {
        let l = List.empty<Nat>();
        var i = 0;
        while (i < 512) {
          l.add(i);
          i += 1
        };
        var k = 0;
        while (k < 3) {
          assert l.removeLast() == ?511;
          l.add(511);
          k += 1
        };
        assert l.size() == 512;
        assert l.at(511) == 511
      }
    )
  }
);

suite(
  "index block growth",
  func() {
    test(
      "an empty List has the short index block, an emptied one keeps its index block",
      func() {
        let empty = List.empty<Nat>();
        let emptied = List.singleton<Nat>(0);
        ignore emptied.removeLast();
        expect.nat(empty.blockIndex).equal(1);
        expect.nat(empty.elementIndex).equal(0);
        expect.nat(empty.blocks.size()).equal(1);
        expect.nat(emptied.blockIndex).equal(1);
        expect.nat(emptied.elementIndex).equal(0);
        expect.nat(emptied.blocks.size()).greater(1)
      }
    );

    test(
      "the index block grows at fixed sizes while adding 100_000 elements",
      func() {
        let list = List.empty<Nat>();

        var blockSize = list.blocks.size();
        let sizes = List.empty<(Nat, Nat)>();
        sizes.add((blockSize, 0));

        let expectedSize = 100_000;
        for (i in Nat.range(0, expectedSize)) {
          list.add(i);

          let size = list.blocks.size();
          assert blockSize <= size;
          if (blockSize < size) {
            blockSize := size;
            sizes.add((blockSize, list.size()))
          }
        };
        expect.nat(list.size()).equal(expectedSize);

        // (index block length, List size at which it was reached)
        let expectedBlockResizes = [
          (1, 0),
          (2, 1),
          (3, 2),
          (4, 3),
          (6, 5),
          (8, 9),
          (12, 17),
          (16, 33),
          (24, 65),
          (32, 129),
          (48, 257),
          (64, 513),
          (96, 1_025),
          (128, 2_049),
          (192, 4_097),
          (256, 8_193),
          (384, 16_385),
          (512, 32_769),
          (768, 65_537)
        ];
        expect.array<(Nat, Nat)>(sizes.toArray(), func t = t.toText(), func(a, b) = a.equal(b)).equal(expectedBlockResizes)
      }
    )
  }
);

// The index block length a freshly built List of the same contents has.
// In-place compaction (retain, deduplicate) and copies (clone, map,
// mapEntries, mapResult, flatten) must not keep a longer index block.
func canonicalIndexBlockLength(list : List.List<Nat>) : Nat {
  List.fromArray<Nat>(list.toArray()).blocks.size()
};

// Traps unless `list` has an index block no longer than the canonical one
// (an empty List may have the shorter one of List.empty), then runs
// assertValid. The length is read first because assertValid adds and
// removes an element, which can grow the index block.
func assertCompactAndValid(context : Text, list : List.List<Nat>) {
  let length = list.blocks.size();
  let expected = canonicalIndexBlockLength(list);
  assertValid(list);
  if (length > expected) {
    Prim.trap(context # ": index block length " # length.toText() # ", expected at most " # expected.toText())
  }
};

let sizes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 16, 17, 24, 25, 100];

suite(
  "index block length after compaction and copies",
  func() {
    test(
      "retain",
      func() {
        for (n in sizes.values()) {
          for (mod in Nat.range(1, 4)) {
            let list = List.tabulate<Nat>(n, func i = i);
            list.retain(func x = x % mod == 0);
            assertCompactAndValid("retain mod " # mod.toText() # ", size " # n.toText(), list)
          };
          let list = List.tabulate<Nat>(n, func i = i);
          list.retain(func _ = false);
          assert list.isEmpty();
          assertCompactAndValid("retain none, size " # n.toText(), list)
        }
      }
    );

    test(
      "deduplicate",
      func() {
        for (n in sizes.values()) {
          // runs of length 3: 0, 0, 0, 1, 1, 1, ...
          let list = List.tabulate<Nat>(n, func i = i / 3);
          list.deduplicate(Nat.equal);
          assertCompactAndValid("deduplicate, size " # n.toText(), list);
          assert list.equal(List.tabulate<Nat>((n + 2) / 3, func i = i), Nat.equal)
        }
      }
    );

    test(
      "flatten with empty sublists",
      func() {
        for (n in sizes.values()) {
          // sublist sizes cycle through 0, 1, 2, so every third one is empty
          let sublists = Array.tabulate(n, func i = List.repeat<Nat>(i, i % 3));
          assertCompactAndValid("flatten, size " # n.toText(), List.fromArray<List.List<Nat>>(sublists).flatten());
          let allEmpty = List.fromArray<List.List<Nat>>(Array.tabulate(n, func _ = List.empty<Nat>())).flatten();
          assert allEmpty.isEmpty();
          assertCompactAndValid("flatten all empty, size " # n.toText(), allEmpty)
        }
      }
    );

    // A source shrunk with removeLast keeps spare index block capacity,
    // which the copies must not take over.
    test(
      "clone, map, mapEntries and mapResult of a shrunk List",
      func() {
        for (n in sizes.values()) {
          for (m in Nat.range(0, n + 1)) {
            let list = List.tabulate<Nat>(n, func i = i);
            while (list.size() > m) ignore list.removeLast();
            let context = "size " # n.toText() # " shrunk to " # m.toText();

            assertCompactAndValid("clone, " # context, list.clone());
            assertCompactAndValid("map, " # context, list.map(func(x : Nat) : Nat = x + 1));
            let entries = list.mapEntries<Nat, Nat>(func(x, i) = x + i);
            assertCompactAndValid("mapEntries, " # context, entries);
            assert entries.equal(List.tabulate<Nat>(m, func i = 2 * i), Nat.equal);
            switch (list.mapResult<Nat, Nat, Text>(func x = #ok(x + 1))) {
              case (#ok results) {
                assertCompactAndValid("mapResult, " # context, results);
                assert results.equal(List.tabulate<Nat>(m, func i = i + 1), Nat.equal)
              };
              case (#err _) Prim.trap("mapResult returned #err")
            }
          }
        }
      }
    )
  }
)
