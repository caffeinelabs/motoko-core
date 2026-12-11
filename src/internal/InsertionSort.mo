// Insertion sort of 1 to 8 elements, for MergeSort.mo. It sorts arrays of up
// to 8 elements, and the leaves of the merge sort, of 4 to 8 elements (see
// the glossary at the top of MergeSort.mo).
//
// An insertion sort takes the elements one by one and moves each one back
// past the larger elements before it, so the elements taken so far are
// always sorted. An element moves past another only if it is less, so equal
// elements keep their order and the sort is stable.
//
// Here the sort is unrolled by hand: there is one case per length, and each
// case is a fixed tree of comparisons. The elements are read once into
// local variables t0, t1, ..., moved between those variables, and written
// once to their final place. It makes the same comparisons as a loop would,
// but a loop would read and write the array at every step. Compared with a
// loop, the unrolled code sorts arrays of up to 8 records 20 to 50% faster,
// and 100,000 random records about 4% faster (measured with ic-mops 3.8.0),
// at the cost of about 50 KB of code in a canister that sorts.
//
// test/Sort.test.mo checks every case on every permutation, and on every
// array of keys 0 to 2, up to 8 elements: run it after any change here.

import Runtime "../Runtime";
import Order "../Order";
import Prim "mo:⛔";

module {
  let nat = Prim.nat32ToNat;

  // Sorts buffer[newFrom, newFrom + len) into dest[newFrom, newFrom + len),
  // the same positions of `dest`. Pass the same array as `buffer` and `dest`
  // to sort in place. `len` must be 1 to 8.
  public func insertionSortSmall<T>(buffer : [var T], dest : [var T], compare : (T, T) -> Order.Order, newFrom : Nat32, len : Nat32) {
    debug assert len > 0;
    // A local: a Nat32 parameter is masked at every use.
    let from : Nat32 = newFrom;
    switch (len) {
      case (1) {
        let index0 = nat(from);
        dest[index0] := buffer[index0]
      };
      case (2) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let t0 = buffer[index0];
        let t1 = buffer[index1];
        switch (compare(t1, t0)) {
          case (#less) {
            dest[index0] := t1;
            dest[index1] := t0
          };
          case (_) {
            dest[index0] := t0;
            dest[index1] := t1
          }
        }
      };
      case (3) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        let t2 = buffer[index2];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };

        switch (compare(t2, t1)) {
          case (#less) {
            switch (compare(t2, t0)) {
              case (#less) {
                dest[index0] := t2;
                dest[index1] := t0;
                dest[index2] := t1
              };
              case (_) {
                dest[index0] := t0;
                dest[index1] := t2;
                dest[index2] := t1
              }
            }
          };
          case (_) {
            dest[index0] := t0;
            dest[index1] := t1;
            dest[index2] := t2
          }
        }
      };
      case (4) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        let index3 = nat(from +% 3);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        var t2 = buffer[index2];
        var t3 = buffer[index3];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };

        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };

        switch (compare(t3, t2)) {
          case (#less) {
            tv := t3;
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };

        dest[index0] := t0;
        dest[index1] := t1;
        dest[index2] := t2;
        dest[index3] := t3
      };
      case (5) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        let index3 = nat(from +% 3);
        let index4 = nat(from +% 4);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        var t2 = buffer[index2];
        var t3 = buffer[index3];
        var t4 = buffer[index4];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };

        dest[index0] := t0;
        dest[index1] := t1;
        dest[index2] := t2;
        dest[index3] := t3;
        dest[index4] := t4
      };
      case (6) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        let index3 = nat(from +% 3);
        let index4 = nat(from +% 4);
        let index5 = nat(from +% 5);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        var t2 = buffer[index2];
        var t3 = buffer[index3];
        var t4 = buffer[index4];
        var t5 = buffer[index5];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };

        dest[index0] := t0;
        dest[index1] := t1;
        dest[index2] := t2;
        dest[index3] := t3;
        dest[index4] := t4;
        dest[index5] := t5
      };
      case (7) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        let index3 = nat(from +% 3);
        let index4 = nat(from +% 4);
        let index5 = nat(from +% 5);
        let index6 = nat(from +% 6);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        var t2 = buffer[index2];
        var t3 = buffer[index3];
        var t4 = buffer[index4];
        var t5 = buffer[index5];
        var t6 = buffer[index6];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };
        tv := t6;
        switch (compare(tv, t5)) {
          case (#less) {
            t6 := t5;
            switch (compare(tv, t4)) {
              case (#less) {
                t5 := t4;
                switch (compare(tv, t3)) {
                  case (#less) {
                    t4 := t3;
                    switch (compare(tv, t2)) {
                      case (#less) {
                        t3 := t2;
                        switch (compare(tv, t1)) {
                          case (#less) {
                            t2 := t1;
                            switch (compare(tv, t0)) {
                              case (#less) { t1 := t0; t0 := tv };
                              case (_) { t1 := tv }
                            }
                          };
                          case (_) { t2 := tv }
                        }
                      };
                      case (_) { t3 := tv }
                    }
                  };
                  case (_) { t4 := tv }
                }
              };
              case (_) { t5 := tv }
            }
          };
          case (_) {}
        };

        dest[index0] := t0;
        dest[index1] := t1;
        dest[index2] := t2;
        dest[index3] := t3;
        dest[index4] := t4;
        dest[index5] := t5;
        dest[index6] := t6
      };
      case (8) {
        let index0 = nat(from);
        let index1 = nat(from +% 1);
        let index2 = nat(from +% 2);
        let index3 = nat(from +% 3);
        let index4 = nat(from +% 4);
        let index5 = nat(from +% 5);
        let index6 = nat(from +% 6);
        let index7 = nat(from +% 7);
        var t0 = buffer[index0];
        var t1 = buffer[index1];
        var t2 = buffer[index2];
        var t3 = buffer[index3];
        var t4 = buffer[index4];
        var t5 = buffer[index5];
        var t6 = buffer[index6];
        var t7 = buffer[index7];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };
        tv := t6;
        switch (compare(tv, t5)) {
          case (#less) {
            t6 := t5;
            switch (compare(tv, t4)) {
              case (#less) {
                t5 := t4;
                switch (compare(tv, t3)) {
                  case (#less) {
                    t4 := t3;
                    switch (compare(tv, t2)) {
                      case (#less) {
                        t3 := t2;
                        switch (compare(tv, t1)) {
                          case (#less) {
                            t2 := t1;
                            switch (compare(tv, t0)) {
                              case (#less) { t1 := t0; t0 := tv };
                              case (_) { t1 := tv }
                            }
                          };
                          case (_) { t2 := tv }
                        }
                      };
                      case (_) { t3 := tv }
                    }
                  };
                  case (_) { t4 := tv }
                }
              };
              case (_) { t5 := tv }
            }
          };
          case (_) {}
        };
        tv := t7;
        switch (compare(tv, t6)) {
          case (#less) {
            t7 := t6;
            switch (compare(tv, t5)) {
              case (#less) {
                t6 := t5;
                switch (compare(tv, t4)) {
                  case (#less) {
                    t5 := t4;
                    switch (compare(tv, t3)) {
                      case (#less) {
                        t4 := t3;
                        switch (compare(tv, t2)) {
                          case (#less) {
                            t3 := t2;
                            switch (compare(tv, t1)) {
                              case (#less) {
                                t2 := t1;
                                switch (compare(tv, t0)) {
                                  case (#less) { t1 := t0; t0 := tv };
                                  case (_) { t1 := tv }
                                }
                              };
                              case (_) { t2 := tv }
                            }
                          };
                          case (_) { t3 := tv }
                        }
                      };
                      case (_) { t4 := tv }
                    }
                  };
                  case (_) { t5 := tv }
                }
              };
              case (_) { t6 := tv }
            }
          };
          case (_) {}
        };

        dest[index0] := t0;
        dest[index1] := t1;
        dest[index2] := t2;
        dest[index3] := t3;
        dest[index4] := t4;
        dest[index5] := t5;
        dest[index6] := t6;
        dest[index7] := t7
      };
      case (_) Runtime.trap("insertionSortSmall for len > 8 is not implemented.")
    }
  };

  // Sorts buffer[newFrom, newFrom + len) into dest[offset, offset + len),
  // for mergeSortRec when its result goes to the buffer. `buffer` is only
  // read. `len` must be 1 to 8.
  public func insertionSortSmallMove<T>(buffer : [var T], dest : [var T], compare : (T, T) -> Order.Order, newFrom : Nat32, len : Nat32, offset : Nat32) {
    debug assert len > 0;
    // Locals: a Nat32 parameter is masked at every use.
    let from : Nat32 = newFrom;
    let to : Nat32 = offset;
    switch (len) {
      case (1) {
        dest[nat(to)] := buffer[nat(from)]
      };
      case (2) {
        let t0 = buffer[nat(from)];
        let t1 = buffer[nat(from +% 1)];
        switch (compare(t1, t0)) {
          case (#less) {
            dest[nat(to)] := t1;
            dest[nat(to +% 1)] := t0
          };
          case (_) {
            dest[nat(to)] := t0;
            dest[nat(to +% 1)] := t1
          }
        }
      };
      case (3) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        let t2 = buffer[nat(from +% 2)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };

        switch (compare(t2, t1)) {
          case (#less) {
            switch (compare(t2, t0)) {
              case (#less) {
                dest[nat(to)] := t2;
                dest[nat(to +% 1)] := t0;
                dest[nat(to +% 2)] := t1
              };
              case (_) {
                dest[nat(to)] := t0;
                dest[nat(to +% 1)] := t2;
                dest[nat(to +% 2)] := t1
              }
            }
          };
          case (_) {
            dest[nat(to)] := t0;
            dest[nat(to +% 1)] := t1;
            dest[nat(to +% 2)] := t2
          }
        }
      };
      case (4) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        var t2 = buffer[nat(from +% 2)];
        var t3 = buffer[nat(from +% 3)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };

        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };

        switch (compare(t3, t2)) {
          case (#less) {
            tv := t3;
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };

        dest[nat(to)] := t0;
        dest[nat(to +% 1)] := t1;
        dest[nat(to +% 2)] := t2;
        dest[nat(to +% 3)] := t3
      };
      case (5) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        var t2 = buffer[nat(from +% 2)];
        var t3 = buffer[nat(from +% 3)];
        var t4 = buffer[nat(from +% 4)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };

        dest[nat(to)] := t0;
        dest[nat(to +% 1)] := t1;
        dest[nat(to +% 2)] := t2;
        dest[nat(to +% 3)] := t3;
        dest[nat(to +% 4)] := t4
      };
      case (6) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        var t2 = buffer[nat(from +% 2)];
        var t3 = buffer[nat(from +% 3)];
        var t4 = buffer[nat(from +% 4)];
        var t5 = buffer[nat(from +% 5)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };

        dest[nat(to)] := t0;
        dest[nat(to +% 1)] := t1;
        dest[nat(to +% 2)] := t2;
        dest[nat(to +% 3)] := t3;
        dest[nat(to +% 4)] := t4;
        dest[nat(to +% 5)] := t5
      };
      case (7) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        var t2 = buffer[nat(from +% 2)];
        var t3 = buffer[nat(from +% 3)];
        var t4 = buffer[nat(from +% 4)];
        var t5 = buffer[nat(from +% 5)];
        var t6 = buffer[nat(from +% 6)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };
        tv := t6;
        switch (compare(tv, t5)) {
          case (#less) {
            t6 := t5;
            switch (compare(tv, t4)) {
              case (#less) {
                t5 := t4;
                switch (compare(tv, t3)) {
                  case (#less) {
                    t4 := t3;
                    switch (compare(tv, t2)) {
                      case (#less) {
                        t3 := t2;
                        switch (compare(tv, t1)) {
                          case (#less) {
                            t2 := t1;
                            switch (compare(tv, t0)) {
                              case (#less) { t1 := t0; t0 := tv };
                              case (_) { t1 := tv }
                            }
                          };
                          case (_) { t2 := tv }
                        }
                      };
                      case (_) { t3 := tv }
                    }
                  };
                  case (_) { t4 := tv }
                }
              };
              case (_) { t5 := tv }
            }
          };
          case (_) {}
        };

        dest[nat(to)] := t0;
        dest[nat(to +% 1)] := t1;
        dest[nat(to +% 2)] := t2;
        dest[nat(to +% 3)] := t3;
        dest[nat(to +% 4)] := t4;
        dest[nat(to +% 5)] := t5;
        dest[nat(to +% 6)] := t6
      };
      case (8) {
        var t0 = buffer[nat(from)];
        var t1 = buffer[nat(from +% 1)];
        var t2 = buffer[nat(from +% 2)];
        var t3 = buffer[nat(from +% 3)];
        var t4 = buffer[nat(from +% 4)];
        var t5 = buffer[nat(from +% 5)];
        var t6 = buffer[nat(from +% 6)];
        var t7 = buffer[nat(from +% 7)];

        switch (compare(t1, t0)) {
          case (#less) {
            let v = t1;
            t1 := t0;
            t0 := v
          };
          case (_) {}
        };
        var tv = t2;
        switch (compare(tv, t1)) {
          case (#less) {
            t2 := t1;
            switch (compare(tv, t0)) {
              case (#less) { t1 := t0; t0 := tv };
              case (_) { t1 := tv }
            }
          };
          case (_) {}
        };
        tv := t3;
        switch (compare(tv, t2)) {
          case (#less) {
            t3 := t2;
            switch (compare(tv, t1)) {
              case (#less) {
                t2 := t1;
                switch (compare(tv, t0)) {
                  case (#less) { t1 := t0; t0 := tv };
                  case (_) { t1 := tv }
                }
              };
              case (_) { t2 := tv }
            }
          };
          case (_) {}
        };
        tv := t4;
        switch (compare(tv, t3)) {
          case (#less) {
            t4 := t3;
            switch (compare(tv, t2)) {
              case (#less) {
                t3 := t2;
                switch (compare(tv, t1)) {
                  case (#less) {
                    t2 := t1;
                    switch (compare(tv, t0)) {
                      case (#less) { t1 := t0; t0 := tv };
                      case (_) { t1 := tv }
                    }
                  };
                  case (_) { t2 := tv }
                }
              };
              case (_) { t3 := tv }
            }
          };
          case (_) {}
        };
        tv := t5;
        switch (compare(tv, t4)) {
          case (#less) {
            t5 := t4;
            switch (compare(tv, t3)) {
              case (#less) {
                t4 := t3;
                switch (compare(tv, t2)) {
                  case (#less) {
                    t3 := t2;
                    switch (compare(tv, t1)) {
                      case (#less) {
                        t2 := t1;
                        switch (compare(tv, t0)) {
                          case (#less) { t1 := t0; t0 := tv };
                          case (_) { t1 := tv }
                        }
                      };
                      case (_) { t2 := tv }
                    }
                  };
                  case (_) { t3 := tv }
                }
              };
              case (_) { t4 := tv }
            }
          };
          case (_) {}
        };
        tv := t6;
        switch (compare(tv, t5)) {
          case (#less) {
            t6 := t5;
            switch (compare(tv, t4)) {
              case (#less) {
                t5 := t4;
                switch (compare(tv, t3)) {
                  case (#less) {
                    t4 := t3;
                    switch (compare(tv, t2)) {
                      case (#less) {
                        t3 := t2;
                        switch (compare(tv, t1)) {
                          case (#less) {
                            t2 := t1;
                            switch (compare(tv, t0)) {
                              case (#less) { t1 := t0; t0 := tv };
                              case (_) { t1 := tv }
                            }
                          };
                          case (_) { t2 := tv }
                        }
                      };
                      case (_) { t3 := tv }
                    }
                  };
                  case (_) { t4 := tv }
                }
              };
              case (_) { t5 := tv }
            }
          };
          case (_) {}
        };
        tv := t7;
        switch (compare(tv, t6)) {
          case (#less) {
            t7 := t6;
            switch (compare(tv, t5)) {
              case (#less) {
                t6 := t5;
                switch (compare(tv, t4)) {
                  case (#less) {
                    t5 := t4;
                    switch (compare(tv, t3)) {
                      case (#less) {
                        t4 := t3;
                        switch (compare(tv, t2)) {
                          case (#less) {
                            t3 := t2;
                            switch (compare(tv, t1)) {
                              case (#less) {
                                t2 := t1;
                                switch (compare(tv, t0)) {
                                  case (#less) { t1 := t0; t0 := tv };
                                  case (_) { t1 := tv }
                                }
                              };
                              case (_) { t2 := tv }
                            }
                          };
                          case (_) { t3 := tv }
                        }
                      };
                      case (_) { t4 := tv }
                    }
                  };
                  case (_) { t5 := tv }
                }
              };
              case (_) { t6 := tv }
            }
          };
          case (_) {}
        };

        dest[nat(to)] := t0;
        dest[nat(to +% 1)] := t1;
        dest[nat(to +% 2)] := t2;
        dest[nat(to +% 3)] := t3;
        dest[nat(to +% 4)] := t4;
        dest[nat(to +% 5)] := t5;
        dest[nat(to +% 6)] := t6;
        dest[nat(to +% 7)] := t7
      };
      case (_) Runtime.trap("insertionSortSmallMove for len > 8 is not implemented.")
    }
  }
}
