require import AllCore IntDiv CoreMap List Distr.

from Jasmin require import JModel_x86.

import SLH64.

require import
Array4 Array5 Array8 Array12 Array96 Array257 WArray32 WArray40 WArray64
WArray96 WArray514 WArray768.

module M = {
  proc mulx_u64 (a:W64.t, b:W64.t) : W64.t * W64.t = {
    var hi:W64.t;
    var lo:W64.t;
    var rdx_op:W64.t;
    rdx_op <- a;
    (hi, lo) <- (MULX_64 rdx_op b);
    return (hi, lo);
  }
  proc mac_s128 (acc_hi:W64.t, acc_lo:W64.t, a:W64.t, b:W64.t) : W64.t *
                                                                 W64.t = {
    var x:W64.t;
    var ph:W64.t;
    var pl:W64.t;
    var cf:bool;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    x <- a;
    ( _0,  _1,  _2,  _3,  _4, ph, pl) <- (IMUL_64 x b);
    (cf, acc_lo) <- (adc_64 acc_lo pl false);
    ( _5, acc_hi) <- (adc_64 acc_hi ph cf);
    return (acc_hi, acc_lo);
  }
  proc asr62_s128 (acc_hi:W64.t, acc_lo:W64.t) : W64.t * W64.t = {
    var t:W64.t;
    acc_lo <- (acc_lo `>>` (W8.of_int 62));
    t <- acc_hi;
    t <- (t `<<` (W8.of_int 2));
    acc_lo <- (acc_lo `|` t);
    acc_hi <- (acc_hi `|>>` (W8.of_int 62));
    return (acc_hi, acc_lo);
  }
  proc u256_load_be (base:W64.t, off:int) : W64.t * W64.t * W64.t * W64.t = {
    var w0:W64.t;
    var w1:W64.t;
    var w2:W64.t;
    var w3:W64.t;
    w0 <-
    (loadW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 24))));
    w0 <- (BSWAP_64 w0);
    w1 <-
    (loadW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 16))));
    w1 <- (BSWAP_64 w1);
    w2 <-
    (loadW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 8))));
    w2 <- (BSWAP_64 w2);
    w3 <-
    (loadW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 0))));
    w3 <- (BSWAP_64 w3);
    return (w0, w1, w2, w3);
  }
  proc u256_store_be (base:W64.t, off:int, a0:W64.t, a1:W64.t, a2:W64.t,
                      a3:W64.t) : unit = {
    var t:W64.t;
    t <- (BSWAP_64 a3);
    Glob.mem <-
    (storeW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 0))) t);
    t <- (BSWAP_64 a2);
    Glob.mem <-
    (storeW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 8))) t);
    t <- (BSWAP_64 a1);
    Glob.mem <-
    (storeW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 16))) t);
    t <- (BSWAP_64 a0);
    Glob.mem <-
    (storeW64 Glob.mem
    (W64.to_uint ((base + (W64.of_int off)) + (W64.of_int 24))) t);
    return ();
  }
  proc u256_is_zero (a0:W64.t, a1:W64.t, a2:W64.t, a3:W64.t) : W64.t = {
    var t:W64.t;
    t <- a0;
    t <- (t `|` a1);
    t <- (t `|` a2);
    t <- (t `|` a3);
    return t;
  }
  proc u256_lt_p (a0:W64.t, a1:W64.t, a2:W64.t, a3:W64.t) : W64.t = {
    var m:W64.t;
    var k:W64.t;
    var cf:bool;
    var  _0:W64.t;
    var  _1:W64.t;
    var  _2:W64.t;
    var  _3:W64.t;
    var  _4:bool;
    k <- (W64.of_int 18446744073709551615);
    (cf,  _0) <- (sbb_64 a0 k false);
    k <- (W64.of_int 4294967295);
    (cf,  _1) <- (sbb_64 a1 k cf);
    k <- (W64.of_int 0);
    (cf,  _2) <- (sbb_64 a2 k cf);
    k <- (W64.of_int 18446744069414584321);
    (cf,  _3) <- (sbb_64 a3 k cf);
    m <- (W64.of_int 0);
    ( _4, m) <- (sbb_64 m m cf);
    return m;
  }
  proc u256_lt_n (a0:W64.t, a1:W64.t, a2:W64.t, a3:W64.t) : W64.t = {
    var m:W64.t;
    var k:W64.t;
    var cf:bool;
    var  _0:W64.t;
    var  _1:W64.t;
    var  _2:W64.t;
    var  _3:W64.t;
    var  _4:bool;
    k <- (W64.of_int 17562291160714782033);
    (cf,  _0) <- (sbb_64 a0 k false);
    k <- (W64.of_int 13611842547513532036);
    (cf,  _1) <- (sbb_64 a1 k cf);
    k <- (W64.of_int 18446744073709551615);
    (cf,  _2) <- (sbb_64 a2 k cf);
    k <- (W64.of_int 18446744069414584320);
    (cf,  _3) <- (sbb_64 a3 k cf);
    m <- (W64.of_int 0);
    ( _4, m) <- (sbb_64 m m cf);
    return m;
  }
  proc fp_sub_p_if_ge (u0:W64.t, u1:W64.t, u2:W64.t, u3:W64.t, c4:W64.t) : 
  W64.t * W64.t * W64.t * W64.t = {
    var d0:W64.t;
    var d1:W64.t;
    var d2:W64.t;
    var d3:W64.t;
    var d4:W64.t;
    var k:W64.t;
    var cf:bool;
    var  _0:W64.t;
    d0 <- u0;
    d1 <- u1;
    d2 <- u2;
    d3 <- u3;
    d4 <- c4;
    k <- (W64.of_int 18446744073709551615);
    (cf, d0) <- (sbb_64 d0 k false);
    k <- (W64.of_int 4294967295);
    (cf, d1) <- (sbb_64 d1 k cf);
    k <- (W64.of_int 0);
    (cf, d2) <- (sbb_64 d2 k cf);
    k <- (W64.of_int 18446744069414584321);
    (cf, d3) <- (sbb_64 d3 k cf);
    k <- (W64.of_int 0);
    (cf,  _0) <- (sbb_64 d4 k cf);
    d0 <- (cf ? u0 : d0);
    d1 <- (cf ? u1 : d1);
    d2 <- (cf ? u2 : d2);
    d3 <- (cf ? u3 : d3);
    return (d0, d1, d2, d3);
  }
  proc fp_red_step (r0:W64.t, r1:W64.t, r2:W64.t, r3:W64.t, p3:W64.t) : 
  W64.t * W64.t * W64.t * W64.t = {
    var p3_hi:W64.t;
    var m:W64.t;
    var lo32:W64.t;
    var hi32:W64.t;
    var p3_lo:W64.t;
    var cf:bool;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    m <- r0;
    lo32 <- m;
    lo32 <- (lo32 `<<` (W8.of_int 32));
    hi32 <- m;
    hi32 <- (hi32 `>>` (W8.of_int 32));
    (p3_hi, p3_lo) <@ mulx_u64 (m, p3);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (cf, r1) <- (ADCX_64 r1 lo32 cf);
    (cf, r2) <- (ADCX_64 r2 hi32 cf);
    (cf, r3) <- (ADCX_64 r3 p3_lo cf);
    ( _4, p3_hi) <- (ADCX_64 p3_hi zero cf);
    return (r1, r2, r3, p3_hi);
  }
  proc fp_mont_reduce512 (t0:W64.t, t1:W64.t, t2:W64.t, t3:W64.t, t4:W64.t,
                          t5:W64.t, t6:W64.t, t7:W64.t) : W64.t * W64.t *
                                                          W64.t * W64.t = {
    var thi:W64.t Array4.t;
    var p3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var c4:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    thi <- witness;
    thi.[0] <- t4;
    thi.[1] <- t5;
    thi.[2] <- t6;
    thi.[3] <- t7;
    p3 <- (W64.of_int 18446744069414584321);
    (t0, t1, t2, t3) <@ fp_red_step (t0, t1, t2, t3, p3);
    (t0, t1, t2, t3) <@ fp_red_step (t0, t1, t2, t3, p3);
    (t0, t1, t2, t3) <@ fp_red_step (t0, t1, t2, t3, p3);
    (t0, t1, t2, t3) <@ fp_red_step (t0, t1, t2, t3, p3);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    t4 <- thi.[0];
    (cf, t0) <- (ADCX_64 t0 t4 cf);
    t5 <- thi.[1];
    (cf, t1) <- (ADCX_64 t1 t5 cf);
    t6 <- thi.[2];
    (cf, t2) <- (ADCX_64 t2 t6 cf);
    t7 <- thi.[3];
    (cf, t3) <- (ADCX_64 t3 t7 cf);
    ( _4, c4) <- (ADCX_64 c4 zero cf);
    (t0, t1, t2, t3) <@ fp_sub_p_if_ge (t0, t1, t2, t3, c4);
    return (t0, t1, t2, t3);
  }
  proc sqr_4x4_stack (sa:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t *
                                           W64.t * W64.t * W64.t * W64.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var t5:W64.t;
    var t6:W64.t;
    var t7:W64.t;
    var cf:bool;
    var zero:W64.t;
    var m:W64.t;
    var lo:W64.t;
    var of_0:bool;
    var hi:W64.t;
    var st0:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    var  _10:bool;
    var  _11:bool;
    var  _12:bool;
    var  _13:bool;
    var  _14:bool;
    var  _15:bool;
    var  _16:bool;
    var  _17:bool;
    var  _18:bool;
    var  _19:bool;
    var  _20:bool;
    var  _21:bool;
    var  _22:bool;
    var  _23:bool;
    var  _24:W64.t;
    var  _25:bool;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    m <- sa.[0];
    lo <- sa.[1];
    (t2, t1) <@ mulx_u64 (m, lo);
    lo <- sa.[2];
    (t3, lo) <@ mulx_u64 (m, lo);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    lo <- sa.[3];
    (t4, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    ( _4, t4) <- (ADCX_64 t4 zero cf);
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    m <- sa.[1];
    lo <- sa.[2];
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (of_0, t4) <- (ADOX_64 t4 hi of_0);
    lo <- sa.[3];
    (t5, lo) <@ mulx_u64 (m, lo);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    ( _8, t5) <- (ADOX_64 t5 zero of_0);
    ( _9, t5) <- (ADCX_64 t5 zero cf);
    ( _10, cf,  _11,  _12,  _13, zero) <- (set0_64);
    m <- sa.[2];
    lo <- sa.[3];
    (t6, lo) <@ mulx_u64 (m, lo);
    (cf, t5) <- (ADCX_64 t5 lo cf);
    ( _14, t6) <- (ADCX_64 t6 zero cf);
    ( _15, cf,  _16,  _17,  _18, zero) <- (set0_64);
    t7 <- (W64.of_int 0);
    (cf, t1) <- (ADCX_64 t1 t1 cf);
    (cf, t2) <- (ADCX_64 t2 t2 cf);
    (cf, t3) <- (ADCX_64 t3 t3 cf);
    (cf, t4) <- (ADCX_64 t4 t4 cf);
    (cf, t5) <- (ADCX_64 t5 t5 cf);
    (cf, t6) <- (ADCX_64 t6 t6 cf);
    ( _19, t7) <- (ADCX_64 t7 zero cf);
    ( _20, cf,  _21,  _22,  _23,  _24) <- (set0_64);
    m <- sa.[0];
    (hi, lo) <@ mulx_u64 (m, m);
    st0 <- lo;
    (cf, t1) <- (ADCX_64 t1 hi cf);
    m <- sa.[1];
    (hi, lo) <@ mulx_u64 (m, m);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (cf, t3) <- (ADCX_64 t3 hi cf);
    m <- sa.[2];
    (hi, lo) <@ mulx_u64 (m, m);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    (cf, t5) <- (ADCX_64 t5 hi cf);
    m <- sa.[3];
    (hi, lo) <@ mulx_u64 (m, m);
    (cf, t6) <- (ADCX_64 t6 lo cf);
    ( _25, t7) <- (ADCX_64 t7 hi cf);
    t0 <- st0;
    return (t0, t1, t2, t3, t4, t5, t6, t7);
  }
  proc fp_cios_row (t0:W64.t, t1:W64.t, t2:W64.t, t3:W64.t, t4:W64.t,
                    la:W64.t Array4.t, m:W64.t) : W64.t * W64.t * W64.t *
                                                  W64.t * W64.t = {
    var of_0:bool;
    var cf:bool;
    var zero:W64.t;
    var lo:W64.t;
    var hi:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    (of_0, cf,  _0,  _1,  _2, zero) <- (set0_64);
    lo <- la.[0];
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t0) <- (ADCX_64 t0 lo cf);
    (of_0, t1) <- (ADOX_64 t1 hi of_0);
    lo <- la.[1];
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    lo <- la.[2];
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    lo <- la.[3];
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    ( _3, t4) <- (ADOX_64 t4 hi of_0);
    ( _4, t4) <- (ADCX_64 t4 zero cf);
    m <- t0;
    lo <- m;
    lo <- (lo `<<` (W8.of_int 32));
    hi <- m;
    hi <- (hi `>>` (W8.of_int 32));
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (cf, t2) <- (ADCX_64 t2 hi cf);
    lo <- (W64.of_int 18446744069414584321);
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (cf, t4) <- (ADCX_64 t4 hi cf);
    t0 <- (W64.of_int 0);
    ( _9, t0) <- (ADCX_64 t0 zero cf);
    return (t1, t2, t3, t4, t0);
  }
  proc fp_mul_m (la:W64.t Array4.t, lb:W64.t Array4.t) : W64.t * W64.t *
                                                         W64.t * W64.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var m:W64.t;
    var lo:W64.t;
    var t4:W64.t;
    var hi:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    m <- lb.[0];
    lo <- la.[0];
    (t1, t0) <@ mulx_u64 (m, lo);
    lo <- la.[1];
    (t2, lo) <@ mulx_u64 (m, lo);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    lo <- la.[2];
    (t3, lo) <@ mulx_u64 (m, lo);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    lo <- la.[3];
    (t4, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    ( _4, t4) <- (ADCX_64 t4 zero cf);
    m <- t0;
    lo <- m;
    lo <- (lo `<<` (W8.of_int 32));
    hi <- m;
    hi <- (hi `>>` (W8.of_int 32));
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (cf, t2) <- (ADCX_64 t2 hi cf);
    lo <- (W64.of_int 18446744069414584321);
    (hi, lo) <@ mulx_u64 (m, lo);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (cf, t4) <- (ADCX_64 t4 hi cf);
    t0 <- (W64.of_int 0);
    ( _9, t0) <- (ADCX_64 t0 zero cf);
    m <- lb.[1];
    (t0, t1, t2, t3, t4) <@ fp_cios_row (t1, t2, t3, t4, t0, la, m);
    m <- lb.[2];
    (t0, t1, t2, t3, t4) <@ fp_cios_row (t0, t1, t2, t3, t4, la, m);
    m <- lb.[3];
    (t0, t1, t2, t3, t4) <@ fp_cios_row (t0, t1, t2, t3, t4, la, m);
    (t0, t1, t2, t3) <@ fp_sub_p_if_ge (t0, t1, t2, t3, t4);
    return (t0, t1, t2, t3);
  }
  proc fp_sqr_m (la:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var t5:W64.t;
    var t6:W64.t;
    var t7:W64.t;
    (t0, t1, t2, t3, t4, t5, t6, t7) <@ sqr_4x4_stack (la);
    (t0, t1, t2, t3) <@ fp_mont_reduce512 (t0, t1, t2, t3, t4, t5, t6, t7);
    return (t0, t1, t2, t3);
  }
  proc fp_add_m (sa:W64.t Array4.t, sb:W64.t Array4.t) : W64.t * W64.t *
                                                         W64.t * W64.t = {
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var b0:W64.t;
    var b1:W64.t;
    var b2:W64.t;
    var b3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var c4:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    a0 <- sa.[0];
    a1 <- sa.[1];
    a2 <- sa.[2];
    a3 <- sa.[3];
    b0 <- sb.[0];
    b1 <- sb.[1];
    b2 <- sb.[2];
    b3 <- sb.[3];
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    (cf, a0) <- (ADCX_64 a0 b0 cf);
    (cf, a1) <- (ADCX_64 a1 b1 cf);
    (cf, a2) <- (ADCX_64 a2 b2 cf);
    (cf, a3) <- (ADCX_64 a3 b3 cf);
    ( _4, c4) <- (ADCX_64 c4 zero cf);
    (a0, a1, a2, a3) <@ fp_sub_p_if_ge (a0, a1, a2, a3, c4);
    return (a0, a1, a2, a3);
  }
  proc fp_mul2_m (sa:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t = {
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var c4:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    a0 <- sa.[0];
    a1 <- sa.[1];
    a2 <- sa.[2];
    a3 <- sa.[3];
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    (cf, a0) <- (ADCX_64 a0 a0 cf);
    (cf, a1) <- (ADCX_64 a1 a1 cf);
    (cf, a2) <- (ADCX_64 a2 a2 cf);
    (cf, a3) <- (ADCX_64 a3 a3 cf);
    ( _4, c4) <- (ADCX_64 c4 zero cf);
    (a0, a1, a2, a3) <@ fp_sub_p_if_ge (a0, a1, a2, a3, c4);
    return (a0, a1, a2, a3);
  }
  proc fp_mul3_m (sa:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t = {
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var c4:W64.t;
    var b0:W64.t;
    var b1:W64.t;
    var b2:W64.t;
    var b3:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    a0 <- sa.[0];
    a1 <- sa.[1];
    a2 <- sa.[2];
    a3 <- sa.[3];
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    (cf, a0) <- (ADCX_64 a0 a0 cf);
    (cf, a1) <- (ADCX_64 a1 a1 cf);
    (cf, a2) <- (ADCX_64 a2 a2 cf);
    (cf, a3) <- (ADCX_64 a3 a3 cf);
    ( _4, c4) <- (ADCX_64 c4 zero cf);
    (a0, a1, a2, a3) <@ fp_sub_p_if_ge (a0, a1, a2, a3, c4);
    b0 <- sa.[0];
    b1 <- sa.[1];
    b2 <- sa.[2];
    b3 <- sa.[3];
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    (cf, a0) <- (ADCX_64 a0 b0 cf);
    (cf, a1) <- (ADCX_64 a1 b1 cf);
    (cf, a2) <- (ADCX_64 a2 b2 cf);
    (cf, a3) <- (ADCX_64 a3 b3 cf);
    ( _9, c4) <- (ADCX_64 c4 zero cf);
    (a0, a1, a2, a3) <@ fp_sub_p_if_ge (a0, a1, a2, a3, c4);
    return (a0, a1, a2, a3);
  }
  proc fp_sub_m (sa:W64.t Array4.t, sb:W64.t Array4.t) : W64.t * W64.t *
                                                         W64.t * W64.t = {
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var b0:W64.t;
    var b1:W64.t;
    var b2:W64.t;
    var b3:W64.t;
    var cf:bool;
    var m:W64.t;
    var p0:W64.t;
    var p1:W64.t;
    var p2:W64.t;
    var p3:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:W64.t;
    var  _6:bool;
    a0 <- sa.[0];
    a1 <- sa.[1];
    a2 <- sa.[2];
    a3 <- sa.[3];
    b0 <- sb.[0];
    b1 <- sb.[1];
    b2 <- sb.[2];
    b3 <- sb.[3];
    (cf, a0) <- (sbb_64 a0 b0 false);
    (cf, a1) <- (sbb_64 a1 b1 cf);
    (cf, a2) <- (sbb_64 a2 b2 cf);
    (cf, a3) <- (sbb_64 a3 b3 cf);
    m <- (W64.of_int 0);
    ( _0, m) <- (sbb_64 m m cf);
    p0 <- (W64.of_int 18446744073709551615);
    p0 <- (p0 `&` m);
    p1 <- (W64.of_int 4294967295);
    p1 <- (p1 `&` m);
    p2 <- (W64.of_int 0);
    p2 <- (p2 `&` m);
    p3 <- (W64.of_int 18446744069414584321);
    p3 <- (p3 `&` m);
    ( _1, cf,  _2,  _3,  _4,  _5) <- (set0_64);
    (cf, a0) <- (ADCX_64 a0 p0 cf);
    (cf, a1) <- (ADCX_64 a1 p1 cf);
    (cf, a2) <- (ADCX_64 a2 p2 cf);
    ( _6, a3) <- (ADCX_64 a3 p3 cf);
    return (a0, a1, a2, a3);
  }
  proc fp_neg_regs (a0:W64.t, a1:W64.t, a2:W64.t, a3:W64.t) : W64.t * W64.t *
                                                              W64.t * W64.t = {
    var d0:W64.t;
    var d1:W64.t;
    var d2:W64.t;
    var d3:W64.t;
    var nz:W64.t;
    var mask:W64.t;
    var cf:bool;
    var  _0:bool;
    nz <- a0;
    nz <- (nz `|` a1);
    nz <- (nz `|` a2);
    nz <- (nz `|` a3);
    mask <- (W64.of_int 0);
    mask <- (mask - nz);
    mask <- (mask `|` nz);
    mask <- (mask `|>>` (W8.of_int 63));
    d0 <- (W64.of_int 18446744073709551615);
    (cf, d0) <- (sbb_64 d0 a0 false);
    d1 <- (W64.of_int 4294967295);
    (cf, d1) <- (sbb_64 d1 a1 cf);
    d2 <- (W64.of_int 0);
    (cf, d2) <- (sbb_64 d2 a2 cf);
    d3 <- (W64.of_int 18446744069414584321);
    ( _0, d3) <- (sbb_64 d3 a3 cf);
    d0 <- (d0 `&` mask);
    d1 <- (d1 `&` mask);
    d2 <- (d2 `&` mask);
    d3 <- (d3 `&` mask);
    return (d0, d1, d2, d3);
  }
  proc fp_to_mont_m (sa:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t = {
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var sr2:W64.t Array4.t;
    sr2 <- witness;
    r0 <- (W64.of_int 3);
    sr2.[0] <- r0;
    r1 <- (W64.of_int 18446744056529682431);
    sr2.[1] <- r1;
    r2 <- (W64.of_int 18446744073709551614);
    sr2.[2] <- r2;
    r3 <- (W64.of_int 21474836477);
    sr2.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul_m (sa, sr2);
    return (r0, r1, r2, r3);
  }
  proc fp_from_mont_m (sa:W64.t Array4.t) : W64.t * W64.t * W64.t * W64.t = {
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var p3:W64.t;
    var z:W64.t;
    r0 <- sa.[0];
    r1 <- sa.[1];
    r2 <- sa.[2];
    r3 <- sa.[3];
    p3 <- (W64.of_int 18446744069414584321);
    (r0, r1, r2, r3) <@ fp_red_step (r0, r1, r2, r3, p3);
    (r0, r1, r2, r3) <@ fp_red_step (r0, r1, r2, r3, p3);
    (r0, r1, r2, r3) <@ fp_red_step (r0, r1, r2, r3, p3);
    (r0, r1, r2, r3) <@ fp_red_step (r0, r1, r2, r3, p3);
    z <- (W64.of_int 0);
    (r0, r1, r2, r3) <@ fp_sub_p_if_ge (r0, r1, r2, r3, z);
    return (r0, r1, r2, r3);
  }
  proc fn_sub_n_if_ge (u0:W64.t, u1:W64.t, u2:W64.t, u3:W64.t, c4:W64.t) : 
  W64.t * W64.t * W64.t * W64.t = {
    var d0:W64.t;
    var d1:W64.t;
    var d2:W64.t;
    var d3:W64.t;
    var d4:W64.t;
    var k:W64.t;
    var cf:bool;
    var  _0:W64.t;
    d0 <- u0;
    d1 <- u1;
    d2 <- u2;
    d3 <- u3;
    d4 <- c4;
    k <- (W64.of_int 17562291160714782033);
    (cf, d0) <- (sbb_64 d0 k false);
    k <- (W64.of_int 13611842547513532036);
    (cf, d1) <- (sbb_64 d1 k cf);
    k <- (W64.of_int 18446744073709551615);
    (cf, d2) <- (sbb_64 d2 k cf);
    k <- (W64.of_int 18446744069414584320);
    (cf, d3) <- (sbb_64 d3 k cf);
    k <- (W64.of_int 0);
    (cf,  _0) <- (sbb_64 d4 k cf);
    d0 <- (cf ? u0 : d0);
    d1 <- (cf ? u1 : d1);
    d2 <- (cf ? u2 : d2);
    d3 <- (cf ? u3 : d3);
    return (d0, d1, d2, d3);
  }
  proc mul_4x4_stack (sa:W64.t Array4.t, sb:W64.t Array4.t) : W64.t * W64.t *
                                                              W64.t * W64.t *
                                                              W64.t * W64.t *
                                                              W64.t * W64.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var t5:W64.t;
    var t6:W64.t;
    var t7:W64.t;
    var cf:bool;
    var zero:W64.t;
    var m:W64.t;
    var b_i:W64.t;
    var lo:W64.t;
    var of_0:bool;
    var hi:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    var  _10:bool;
    var  _11:bool;
    var  _12:bool;
    var  _13:bool;
    var  _14:bool;
    var  _15:bool;
    var  _16:bool;
    var  _17:bool;
    var  _18:bool;
    var  _19:bool;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    m <- sa.[0];
    b_i <- sb.[0];
    (t1, t0) <@ mulx_u64 (m, b_i);
    b_i <- sb.[1];
    (t2, lo) <@ mulx_u64 (m, b_i);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    b_i <- sb.[2];
    (t3, lo) <@ mulx_u64 (m, b_i);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    b_i <- sb.[3];
    (t4, lo) <@ mulx_u64 (m, b_i);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    ( _4, t4) <- (ADCX_64 t4 zero cf);
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    m <- sa.[1];
    b_i <- sb.[0];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    b_i <- sb.[1];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    b_i <- sb.[2];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (of_0, t4) <- (ADOX_64 t4 hi of_0);
    b_i <- sb.[3];
    (t5, lo) <@ mulx_u64 (m, b_i);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    ( _8, t5) <- (ADOX_64 t5 zero of_0);
    ( _9, t5) <- (ADCX_64 t5 zero cf);
    (of_0, cf,  _10,  _11,  _12, zero) <- (set0_64);
    m <- sa.[2];
    b_i <- sb.[0];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    b_i <- sb.[1];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (of_0, t4) <- (ADOX_64 t4 hi of_0);
    b_i <- sb.[2];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    (of_0, t5) <- (ADOX_64 t5 hi of_0);
    b_i <- sb.[3];
    (t6, lo) <@ mulx_u64 (m, b_i);
    (cf, t5) <- (ADCX_64 t5 lo cf);
    ( _13, t6) <- (ADOX_64 t6 zero of_0);
    ( _14, t6) <- (ADCX_64 t6 zero cf);
    (of_0, cf,  _15,  _16,  _17, zero) <- (set0_64);
    m <- sa.[3];
    b_i <- sb.[0];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (of_0, t4) <- (ADOX_64 t4 hi of_0);
    b_i <- sb.[1];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    (of_0, t5) <- (ADOX_64 t5 hi of_0);
    b_i <- sb.[2];
    (hi, lo) <@ mulx_u64 (m, b_i);
    (cf, t5) <- (ADCX_64 t5 lo cf);
    (of_0, t6) <- (ADOX_64 t6 hi of_0);
    b_i <- sb.[3];
    (t7, lo) <@ mulx_u64 (m, b_i);
    (cf, t6) <- (ADCX_64 t6 lo cf);
    ( _18, t7) <- (ADOX_64 t7 zero of_0);
    ( _19, t7) <- (ADCX_64 t7 zero cf);
    return (t0, t1, t2, t3, t4, t5, t6, t7);
  }
  proc fn_red_step (r0:W64.t, r1:W64.t, r2:W64.t, r3:W64.t) : W64.t * W64.t *
                                                              W64.t * W64.t = {
    var r4:W64.t;
    var k:W64.t;
    var m:W64.t;
    var of_0:bool;
    var cf:bool;
    var zero:W64.t;
    var hi:W64.t;
    var lo:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:W64.t;
    var  _4:bool;
    var  _5:bool;
    k <- (W64.of_int 14758798090332847183);
    m <- r0;
    m <- (m * k);
    (of_0, cf,  _0,  _1,  _2, zero) <- (set0_64);
    r4 <- (W64.of_int 0);
    k <- (W64.of_int 17562291160714782033);
    (hi, lo) <@ mulx_u64 (m, k);
    (cf,  _3) <- (ADCX_64 r0 lo cf);
    (of_0, r1) <- (ADOX_64 r1 hi of_0);
    k <- (W64.of_int 13611842547513532036);
    (hi, lo) <@ mulx_u64 (m, k);
    (cf, r1) <- (ADCX_64 r1 lo cf);
    (of_0, r2) <- (ADOX_64 r2 hi of_0);
    k <- (W64.of_int 18446744073709551615);
    (hi, lo) <@ mulx_u64 (m, k);
    (cf, r2) <- (ADCX_64 r2 lo cf);
    (of_0, r3) <- (ADOX_64 r3 hi of_0);
    k <- (W64.of_int 18446744069414584320);
    (hi, lo) <@ mulx_u64 (m, k);
    (cf, r3) <- (ADCX_64 r3 lo cf);
    ( _4, r4) <- (ADOX_64 r4 hi of_0);
    ( _5, r4) <- (ADCX_64 r4 zero cf);
    return (r1, r2, r3, r4);
  }
  proc fn_mont_reduce512 (t0:W64.t, t1:W64.t, t2:W64.t, t3:W64.t, t4:W64.t,
                          t5:W64.t, t6:W64.t, t7:W64.t) : W64.t * W64.t *
                                                          W64.t * W64.t = {
    var thi:W64.t Array4.t;
    var cf:bool;
    var zero:W64.t;
    var c4:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    thi <- witness;
    thi.[0] <- t4;
    thi.[1] <- t5;
    thi.[2] <- t6;
    thi.[3] <- t7;
    (t0, t1, t2, t3) <@ fn_red_step (t0, t1, t2, t3);
    (t0, t1, t2, t3) <@ fn_red_step (t0, t1, t2, t3);
    (t0, t1, t2, t3) <@ fn_red_step (t0, t1, t2, t3);
    (t0, t1, t2, t3) <@ fn_red_step (t0, t1, t2, t3);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    c4 <- (W64.of_int 0);
    t4 <- thi.[0];
    (cf, t0) <- (ADCX_64 t0 t4 cf);
    t5 <- thi.[1];
    (cf, t1) <- (ADCX_64 t1 t5 cf);
    t6 <- thi.[2];
    (cf, t2) <- (ADCX_64 t2 t6 cf);
    t7 <- thi.[3];
    (cf, t3) <- (ADCX_64 t3 t7 cf);
    ( _4, c4) <- (ADCX_64 c4 zero cf);
    (t0, t1, t2, t3) <@ fn_sub_n_if_ge (t0, t1, t2, t3, c4);
    return (t0, t1, t2, t3);
  }
  proc fn_mul_m (sa:W64.t Array4.t, sb:W64.t Array4.t) : W64.t * W64.t *
                                                         W64.t * W64.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var t5:W64.t;
    var t6:W64.t;
    var t7:W64.t;
    var smid:W64.t Array4.t;
    var sr2:W64.t Array4.t;
    smid <- witness;
    sr2 <- witness;
    (t0, t1, t2, t3, t4, t5, t6, t7) <@ mul_4x4_stack (sa, sb);
    (t0, t1, t2, t3) <@ fn_mont_reduce512 (t0, t1, t2, t3, t4, t5, t6, t7);
    smid.[0] <- t0;
    smid.[1] <- t1;
    smid.[2] <- t2;
    smid.[3] <- t3;
    t0 <- (W64.of_int 9449762124159643298);
    sr2.[0] <- t0;
    t1 <- (W64.of_int 5087230966250696614);
    sr2.[1] <- t1;
    t2 <- (W64.of_int 2901921493521525849);
    sr2.[2] <- t2;
    t3 <- (W64.of_int 7413256579398063648);
    sr2.[3] <- t3;
    (t0, t1, t2, t3, t4, t5, t6, t7) <@ mul_4x4_stack (smid, sr2);
    (t0, t1, t2, t3) <@ fn_mont_reduce512 (t0, t1, t2, t3, t4, t5, t6, t7);
    return (t0, t1, t2, t3);
  }
  proc sg62_divsteps_var (zeta_0:W64.t, f0:W64.t, g0:W64.t) : W64.t * W64.t *
                                                              W64.t * W64.t *
                                                              W64.t = {
    var u:W64.t;
    var v:W64.t;
    var q:W64.t;
    var r:W64.t;
    var f:W64.t;
    var g:W64.t;
    var rem:W64.t;
    var tz:W64.t;
    var sh:W8.t;
    var tmp:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    f <- f0;
    g <- g0;
    u <- (W64.of_int 1);
    v <- (W64.of_int 0);
    q <- (W64.of_int 0);
    r <- (W64.of_int 1);
    rem <- (W64.of_int 62);
    while (((W64.of_int 0) \ult rem)) {
      if ((g = (W64.of_int 0))) {
        tz <- rem;
      } else {
        ( _0,  _1,  _2,  _3,  _4, tz) <- (TZCNT_64 g);
        if ((rem \ult tz)) {
          tz <- rem;
        } else {
          
        }
      }
      if (((W64.of_int 0) \ult tz)) {
        zeta_0 <- (zeta_0 - tz);
        sh <- (truncateu8 tz);
        g <- (g `>>` (sh `&` (W8.of_int 63)));
        u <- (u `<<` (sh `&` (W8.of_int 63)));
        v <- (v `<<` (sh `&` (W8.of_int 63)));
        rem <- (rem - tz);
      } else {
        
      }
      if (((W64.of_int 0) \ult rem)) {
        if ((zeta_0 \slt (W64.of_int 0))) {
          zeta_0 <- (- zeta_0);
          zeta_0 <- (zeta_0 - (W64.of_int 2));
          tmp <- f;
          f <- g;
          g <- (g - tmp);
          g <- (g `>>` (W8.of_int 1));
          tmp <- u;
          u <- q;
          u <- (u `<<` (W8.of_int 1));
          q <- (q - tmp);
          tmp <- v;
          v <- r;
          v <- (v `<<` (W8.of_int 1));
          r <- (r - tmp);
        } else {
          zeta_0 <- (zeta_0 - (W64.of_int 1));
          g <- (g + f);
          g <- (g `>>` (W8.of_int 1));
          q <- (q + u);
          u <- (u `<<` (W8.of_int 1));
          r <- (r + v);
          v <- (v `<<` (W8.of_int 1));
        }
        rem <- (rem - (W64.of_int 1));
      } else {
        
      }
    }
    return (zeta_0, u, v, q, r);
  }
  proc sg62_lin2 (sx:W64.t Array5.t, sy:W64.t Array5.t, c0:W64.t, c1:W64.t) : 
  W64.t Array5.t = {
    var res_0:W64.t Array5.t;
    var m62:W64.t;
    var hi:W64.t;
    var lo:W64.t;
    var a:W64.t;
    var b:W64.t;
    var  _0:W64.t;
    res_0 <- witness;
    m62 <- (W64.of_int 4611686018427387903);
    hi <- (W64.of_int 0);
    lo <- (W64.of_int 0);
    a <- sx.[0];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[0];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[1];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[1];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    a <- lo;
    a <- (a `&` m62);
    res_0.[0] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[2];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[2];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    a <- lo;
    a <- (a `&` m62);
    res_0.[1] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[3];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[3];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    a <- lo;
    a <- (a `&` m62);
    res_0.[2] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[4];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[4];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    a <- lo;
    a <- (a `&` m62);
    res_0.[3] <- a;
    ( _0, lo) <@ asr62_s128 (hi, lo);
    res_0.[4] <- lo;
    return res_0;
  }
  proc sg62_lin3_mod (sx:W64.t Array5.t, sy:W64.t Array5.t,
                      smod:W64.t Array5.t, c0:W64.t, c1:W64.t, cm:W64.t) : 
  W64.t Array5.t = {
    var res_0:W64.t Array5.t;
    var m62:W64.t;
    var hi:W64.t;
    var lo:W64.t;
    var a:W64.t;
    var b:W64.t;
    var k:W64.t;
    var  _0:W64.t;
    res_0 <- witness;
    m62 <- (W64.of_int 4611686018427387903);
    hi <- (W64.of_int 0);
    lo <- (W64.of_int 0);
    a <- sx.[0];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[0];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    k <- smod.[0];
    (hi, lo) <@ mac_s128 (hi, lo, cm, k);
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[1];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[1];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    k <- smod.[1];
    (hi, lo) <@ mac_s128 (hi, lo, cm, k);
    a <- lo;
    a <- (a `&` m62);
    res_0.[0] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[2];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[2];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    k <- smod.[2];
    (hi, lo) <@ mac_s128 (hi, lo, cm, k);
    a <- lo;
    a <- (a `&` m62);
    res_0.[1] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[3];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[3];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    k <- smod.[3];
    (hi, lo) <@ mac_s128 (hi, lo, cm, k);
    a <- lo;
    a <- (a `&` m62);
    res_0.[2] <- a;
    (hi, lo) <@ asr62_s128 (hi, lo);
    a <- sx.[4];
    (hi, lo) <@ mac_s128 (hi, lo, c0, a);
    b <- sy.[4];
    (hi, lo) <@ mac_s128 (hi, lo, c1, b);
    k <- smod.[4];
    (hi, lo) <@ mac_s128 (hi, lo, cm, k);
    a <- lo;
    a <- (a `&` m62);
    res_0.[3] <- a;
    ( _0, lo) <@ asr62_s128 (hi, lo);
    res_0.[4] <- lo;
    return res_0;
  }
  proc sg62_calc_m (c0:W64.t, c1:W64.t, d0:W64.t, e0:W64.t, sd_m:W64.t,
                    se_m:W64.t, inv62:W64.t) : W64.t = {
    var m_init:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var m62:W64.t;
    var delta_0:W64.t;
    t1 <- c0;
    t1 <- (t1 `&` sd_m);
    t2 <- c1;
    t2 <- (t2 `&` se_m);
    m_init <- t1;
    m_init <- (m_init + t2);
    t1 <- c0;
    t1 <- (t1 * d0);
    t2 <- c1;
    t2 <- (t2 * e0);
    t1 <- (t1 + t2);
    t1 <- (t1 * inv62);
    t1 <- (t1 + m_init);
    m62 <- (W64.of_int 4611686018427387903);
    delta_0 <- t1;
    delta_0 <- (delta_0 `&` m62);
    m_init <- (m_init - delta_0);
    return m_init;
  }
  proc safegcd62_modinv_pub (out_p:W64.t Array4.t, sx:W64.t Array4.t,
                             pmod:W64.t Array5.t, m_inv62:W64.t) : W64.t Array4.t = {
    var s_inv62:W64.t;
    var t1:W64.t;
    var smod:W64.t Array5.t;
    var sf:W64.t Array5.t;
    var x0:W64.t;
    var x1:W64.t;
    var x2:W64.t;
    var x3:W64.t;
    var g_nz:W64.t;
    var m62:W64.t;
    var sg:W64.t Array5.t;
    var t2:W64.t;
    var sd:W64.t Array5.t;
    var se:W64.t Array5.t;
    var s_zeta:W64.t;
    var batch:W64.t;
    var s_batch:W64.t;
    var zeta_0:W64.t;
    var u:W64.t;
    var v:W64.t;
    var q:W64.t;
    var r:W64.t;
    var s_u:W64.t;
    var s_v:W64.t;
    var s_q:W64.t;
    var s_r:W64.t;
    var snf:W64.t Array5.t;
    var sng:W64.t Array5.t;
    var sd_m:W64.t;
    var se_m:W64.t;
    var inv62:W64.t;
    var md:W64.t;
    var snd:W64.t Array5.t;
    var me:W64.t;
    var sne:W64.t Array5.t;
    var d0:W64.t;
    var d1:W64.t;
    var d2:W64.t;
    var d3:W64.t;
    var d4:W64.t;
    var m1:W64.t;
    var k:W64.t;
    var c:W64.t;
    var fm:W64.t;
    var nfm:W64.t;
    var ng0:W64.t;
    var ng1:W64.t;
    var ng2:W64.t;
    var ng3:W64.t;
    var ng4:W64.t;
    sd <- witness;
    se <- witness;
    sf <- witness;
    sg <- witness;
    smod <- witness;
    snd <- witness;
    sne <- witness;
    snf <- witness;
    sng <- witness;
    s_inv62 <- m_inv62;
    t1 <- pmod.[0];
    smod.[0] <- t1;
    sf.[0] <- t1;
    t1 <- pmod.[1];
    smod.[1] <- t1;
    sf.[1] <- t1;
    t1 <- pmod.[2];
    smod.[2] <- t1;
    sf.[2] <- t1;
    t1 <- pmod.[3];
    smod.[3] <- t1;
    sf.[3] <- t1;
    t1 <- pmod.[4];
    smod.[4] <- t1;
    sf.[4] <- t1;
    x0 <- sx.[0];
    x1 <- sx.[1];
    x2 <- sx.[2];
    x3 <- sx.[3];
    g_nz <- x0;
    g_nz <- (g_nz `|` x1);
    g_nz <- (g_nz `|` x2);
    g_nz <- (g_nz `|` x3);
    if ((g_nz = (W64.of_int 0))) {
      t1 <- (W64.of_int 0);
      out_p.[0] <- t1;
      out_p.[1] <- t1;
      out_p.[2] <- t1;
      out_p.[3] <- t1;
    } else {
      m62 <- (W64.of_int 4611686018427387903);
      t1 <- x0;
      t1 <- (t1 `&` m62);
      sg.[0] <- t1;
      t1 <- x0;
      t1 <- (t1 `>>` (W8.of_int 62));
      t2 <- x1;
      t2 <- (t2 `<<` (W8.of_int 2));
      t1 <- (t1 `|` t2);
      t1 <- (t1 `&` m62);
      sg.[1] <- t1;
      t1 <- x1;
      t1 <- (t1 `>>` (W8.of_int 60));
      t2 <- x2;
      t2 <- (t2 `<<` (W8.of_int 4));
      t1 <- (t1 `|` t2);
      t1 <- (t1 `&` m62);
      sg.[2] <- t1;
      t1 <- x2;
      t1 <- (t1 `>>` (W8.of_int 58));
      t2 <- x3;
      t2 <- (t2 `<<` (W8.of_int 6));
      t1 <- (t1 `|` t2);
      t1 <- (t1 `&` m62);
      sg.[3] <- t1;
      t1 <- x3;
      t1 <- (t1 `>>` (W8.of_int 56));
      sg.[4] <- t1;
      t1 <- (W64.of_int 0);
      sd.[0] <- t1;
      sd.[1] <- t1;
      sd.[2] <- t1;
      sd.[3] <- t1;
      sd.[4] <- t1;
      se.[1] <- t1;
      se.[2] <- t1;
      se.[3] <- t1;
      se.[4] <- t1;
      t1 <- (W64.of_int 1);
      se.[0] <- t1;
      t1 <- (W64.of_int (- 1));
      s_zeta <- t1;
      batch <- (W64.of_int 10);
      s_batch <- batch;
      while (((W64.of_int 0) \ult batch)) {
        zeta_0 <- s_zeta;
        t1 <- sf.[0];
        t2 <- sg.[0];
        (zeta_0, u, v, q, r) <@ sg62_divsteps_var (zeta_0, t1, t2);
        s_zeta <- zeta_0;
        s_u <- u;
        s_v <- v;
        s_q <- q;
        s_r <- r;
        u <- s_u;
        v <- s_v;
        snf <@ sg62_lin2 (sf, sg, u, v);
        q <- s_q;
        r <- s_r;
        sng <@ sg62_lin2 (sf, sg, q, r);
        sd_m <- sd.[4];
        sd_m <- (sd_m `|>>` (W8.of_int 63));
        se_m <- se.[4];
        se_m <- (se_m `|>>` (W8.of_int 63));
        t1 <- sd.[0];
        t2 <- se.[0];
        u <- s_u;
        v <- s_v;
        inv62 <- s_inv62;
        md <@ sg62_calc_m (u, v, t1, t2, sd_m, se_m, inv62);
        snd <@ sg62_lin3_mod (sd, se, smod, u, v, md);
        g_nz <- sng.[0];
        t1 <- sng.[1];
        g_nz <- (g_nz `|` t1);
        t1 <- sng.[2];
        g_nz <- (g_nz `|` t1);
        t1 <- sng.[3];
        g_nz <- (g_nz `|` t1);
        t1 <- sng.[4];
        g_nz <- (g_nz `|` t1);
        if ((g_nz = (W64.of_int 0))) {
          t1 <- snd.[0];
          sd.[0] <- t1;
          t1 <- snd.[1];
          sd.[1] <- t1;
          t1 <- snd.[2];
          sd.[2] <- t1;
          t1 <- snd.[3];
          sd.[3] <- t1;
          t1 <- snd.[4];
          sd.[4] <- t1;
          t1 <- snf.[0];
          sf.[0] <- t1;
          t1 <- snf.[1];
          sf.[1] <- t1;
          t1 <- snf.[2];
          sf.[2] <- t1;
          t1 <- snf.[3];
          sf.[3] <- t1;
          t1 <- snf.[4];
          sf.[4] <- t1;
          batch <- (W64.of_int 0);
          s_batch <- batch;
        } else {
          sd_m <- sd.[4];
          sd_m <- (sd_m `|>>` (W8.of_int 63));
          se_m <- se.[4];
          se_m <- (se_m `|>>` (W8.of_int 63));
          t1 <- sd.[0];
          t2 <- se.[0];
          q <- s_q;
          r <- s_r;
          inv62 <- s_inv62;
          me <@ sg62_calc_m (q, r, t1, t2, sd_m, se_m, inv62);
          sne <@ sg62_lin3_mod (sd, se, smod, q, r, me);
          t1 <- snd.[0];
          sd.[0] <- t1;
          t1 <- snd.[1];
          sd.[1] <- t1;
          t1 <- snd.[2];
          sd.[2] <- t1;
          t1 <- snd.[3];
          sd.[3] <- t1;
          t1 <- snd.[4];
          sd.[4] <- t1;
          t1 <- sne.[0];
          se.[0] <- t1;
          t1 <- sne.[1];
          se.[1] <- t1;
          t1 <- sne.[2];
          se.[2] <- t1;
          t1 <- sne.[3];
          se.[3] <- t1;
          t1 <- sne.[4];
          se.[4] <- t1;
          t1 <- snf.[0];
          sf.[0] <- t1;
          t1 <- snf.[1];
          sf.[1] <- t1;
          t1 <- snf.[2];
          sf.[2] <- t1;
          t1 <- snf.[3];
          sf.[3] <- t1;
          t1 <- snf.[4];
          sf.[4] <- t1;
          t1 <- sng.[0];
          sg.[0] <- t1;
          t1 <- sng.[1];
          sg.[1] <- t1;
          t1 <- sng.[2];
          sg.[2] <- t1;
          t1 <- sng.[3];
          sg.[3] <- t1;
          t1 <- sng.[4];
          sg.[4] <- t1;
          batch <- s_batch;
          batch <- (batch - (W64.of_int 1));
          s_batch <- batch;
        }
      }
      d0 <- sd.[0];
      d1 <- sd.[1];
      d2 <- sd.[2];
      d3 <- sd.[3];
      d4 <- sd.[4];
      m62 <- (W64.of_int 4611686018427387903);
      m1 <- d4;
      m1 <- (m1 `|>>` (W8.of_int 63));
      k <- smod.[0];
      k <- (k `&` m1);
      c <- d0;
      c <- (c + k);
      d0 <- c;
      d0 <- (d0 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[1];
      k <- (k `&` m1);
      c <- (c + d1);
      c <- (c + k);
      d1 <- c;
      d1 <- (d1 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[2];
      k <- (k `&` m1);
      c <- (c + d2);
      c <- (c + k);
      d2 <- c;
      d2 <- (d2 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[3];
      k <- (k `&` m1);
      c <- (c + d3);
      c <- (c + k);
      d3 <- c;
      d3 <- (d3 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[4];
      k <- (k `&` m1);
      d4 <- (d4 + c);
      d4 <- (d4 + k);
      fm <- sf.[4];
      fm <- (fm `|>>` (W8.of_int 63));
      nfm <- fm;
      nfm <- (invw nfm);
      c <- (W64.of_int 0);
      c <- (c - d0);
      ng0 <- c;
      ng0 <- (ng0 `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      c <- (c - d1);
      ng1 <- c;
      ng1 <- (ng1 `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      c <- (c - d2);
      ng2 <- c;
      ng2 <- (ng2 `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      c <- (c - d3);
      ng3 <- c;
      ng3 <- (ng3 `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      ng4 <- c;
      ng4 <- (ng4 - d4);
      d0 <- (d0 `&` nfm);
      ng0 <- (ng0 `&` fm);
      d0 <- (d0 `|` ng0);
      d1 <- (d1 `&` nfm);
      ng1 <- (ng1 `&` fm);
      d1 <- (d1 `|` ng1);
      d2 <- (d2 `&` nfm);
      ng2 <- (ng2 `&` fm);
      d2 <- (d2 `|` ng2);
      d3 <- (d3 `&` nfm);
      ng3 <- (ng3 `&` fm);
      d3 <- (d3 `|` ng3);
      d4 <- (d4 `&` nfm);
      ng4 <- (ng4 `&` fm);
      d4 <- (d4 `|` ng4);
      m1 <- d4;
      m1 <- (m1 `|>>` (W8.of_int 63));
      k <- smod.[0];
      k <- (k `&` m1);
      c <- d0;
      c <- (c + k);
      d0 <- c;
      d0 <- (d0 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[1];
      k <- (k `&` m1);
      c <- (c + d1);
      c <- (c + k);
      d1 <- c;
      d1 <- (d1 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[2];
      k <- (k `&` m1);
      c <- (c + d2);
      c <- (c + k);
      d2 <- c;
      d2 <- (d2 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[3];
      k <- (k `&` m1);
      c <- (c + d3);
      c <- (c + k);
      d3 <- c;
      d3 <- (d3 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      k <- smod.[4];
      k <- (k `&` m1);
      d4 <- (d4 + c);
      d4 <- (d4 + k);
      t1 <- d1;
      t1 <- (t1 `<<` (W8.of_int 62));
      x0 <- d0;
      x0 <- (x0 `|` t1);
      t1 <- d1;
      t1 <- (t1 `>>` (W8.of_int 2));
      t2 <- d2;
      t2 <- (t2 `<<` (W8.of_int 60));
      x1 <- t1;
      x1 <- (x1 `|` t2);
      t1 <- d2;
      t1 <- (t1 `>>` (W8.of_int 4));
      t2 <- d3;
      t2 <- (t2 `<<` (W8.of_int 58));
      x2 <- t1;
      x2 <- (x2 `|` t2);
      t1 <- d3;
      t1 <- (t1 `>>` (W8.of_int 6));
      t2 <- d4;
      t2 <- (t2 `<<` (W8.of_int 56));
      x3 <- t1;
      x3 <- (x3 `|` t2);
      out_p.[0] <- x0;
      out_p.[1] <- x1;
      out_p.[2] <- x2;
      out_p.[3] <- x3;
    }
    return out_p;
  }
  proc p256_jac_dbl_pub (p:W64.t Array12.t) : W64.t Array12.t = {
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var nz:W64.t;
    var lz:W64.t Array4.t;
    var lx:W64.t Array4.t;
    var ly:W64.t Array4.t;
    var delta_0:W64.t Array4.t;
    var gamma:W64.t Array4.t;
    var beta_0:W64.t Array4.t;
    var t1:W64.t Array4.t;
    var t2:W64.t Array4.t;
    var alpha:W64.t Array4.t;
    var b4:W64.t Array4.t;
    var b8:W64.t Array4.t;
    var x3:W64.t Array4.t;
    var g2:W64.t Array4.t;
    alpha <- witness;
    b4 <- witness;
    b8 <- witness;
    beta_0 <- witness;
    delta_0 <- witness;
    g2 <- witness;
    gamma <- witness;
    lx <- witness;
    ly <- witness;
    lz <- witness;
    t1 <- witness;
    t2 <- witness;
    x3 <- witness;
    r0 <- p.[8];
    r1 <- p.[9];
    r2 <- p.[10];
    r3 <- p.[11];
    nz <@ u256_is_zero (r0, r1, r2, r3);
    if ((nz <> (W64.of_int 0))) {
      lz.[0] <- r0;
      lz.[1] <- r1;
      lz.[2] <- r2;
      lz.[3] <- r3;
      r0 <- p.[0];
      r1 <- p.[1];
      r2 <- p.[2];
      r3 <- p.[3];
      lx.[0] <- r0;
      lx.[1] <- r1;
      lx.[2] <- r2;
      lx.[3] <- r3;
      r0 <- p.[4];
      r1 <- p.[5];
      r2 <- p.[6];
      r3 <- p.[7];
      ly.[0] <- r0;
      ly.[1] <- r1;
      ly.[2] <- r2;
      ly.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (lz);
      delta_0.[0] <- r0;
      delta_0.[1] <- r1;
      delta_0.[2] <- r2;
      delta_0.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (ly);
      gamma.[0] <- r0;
      gamma.[1] <- r1;
      gamma.[2] <- r2;
      gamma.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (lx, gamma);
      beta_0.[0] <- r0;
      beta_0.[1] <- r1;
      beta_0.[2] <- r2;
      beta_0.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (lx, delta_0);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_add_m (lx, delta_0);
      t2.[0] <- r0;
      t2.[1] <- r1;
      t2.[2] <- r2;
      t2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (t1, t2);
      alpha.[0] <- r0;
      alpha.[1] <- r1;
      alpha.[2] <- r2;
      alpha.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul3_m (alpha);
      alpha.[0] <- r0;
      alpha.[1] <- r1;
      alpha.[2] <- r2;
      alpha.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (beta_0);
      b4.[0] <- r0;
      b4.[1] <- r1;
      b4.[2] <- r2;
      b4.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (b4);
      b4.[0] <- r0;
      b4.[1] <- r1;
      b4.[2] <- r2;
      b4.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (b4);
      b8.[0] <- r0;
      b8.[1] <- r1;
      b8.[2] <- r2;
      b8.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_add_m (ly, lz);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (t1);
      t2.[0] <- r0;
      t2.[1] <- r1;
      t2.[2] <- r2;
      t2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (t2, gamma);
      t2.[0] <- r0;
      t2.[1] <- r1;
      t2.[2] <- r2;
      t2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (t2, delta_0);
      p.[8] <- r0;
      p.[9] <- r1;
      p.[10] <- r2;
      p.[11] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (alpha);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (t1, b8);
      x3.[0] <- r0;
      x3.[1] <- r1;
      x3.[2] <- r2;
      x3.[3] <- r3;
      p.[0] <- r0;
      p.[1] <- r1;
      p.[2] <- r2;
      p.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (b4, x3);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (alpha, t1);
      t2.[0] <- r0;
      t2.[1] <- r1;
      t2.[2] <- r2;
      t2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (gamma);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (t2, g2);
      p.[4] <- r0;
      p.[5] <- r1;
      p.[6] <- r2;
      p.[7] <- r3;
    } else {
      
    }
    return p;
  }
  proc p256_jac_madd_pub (p:W64.t Array12.t, q:W64.t Array8.t) : W64.t Array12.t *
                                                                 W64.t = {
    var need_dbl:W64.t;
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var nz:W64.t;
    var lz:W64.t Array4.t;
    var lx:W64.t Array4.t;
    var ly:W64.t Array4.t;
    var qx:W64.t Array4.t;
    var qy:W64.t Array4.t;
    var z1z1:W64.t Array4.t;
    var u2:W64.t Array4.t;
    var s2:W64.t Array4.t;
    var h:W64.t Array4.t;
    var rr:W64.t Array4.t;
    var hh:W64.t Array4.t;
    var si:W64.t Array4.t;
    var sj:W64.t Array4.t;
    var sr:W64.t Array4.t;
    var sv:W64.t Array4.t;
    var t1:W64.t Array4.t;
    var t2:W64.t Array4.t;
    var x3:W64.t Array4.t;
    h <- witness;
    hh <- witness;
    lx <- witness;
    ly <- witness;
    lz <- witness;
    qx <- witness;
    qy <- witness;
    rr <- witness;
    s2 <- witness;
    si <- witness;
    sj <- witness;
    sr <- witness;
    sv <- witness;
    t1 <- witness;
    t2 <- witness;
    u2 <- witness;
    x3 <- witness;
    z1z1 <- witness;
    need_dbl <- (W64.of_int 0);
    r0 <- p.[8];
    r1 <- p.[9];
    r2 <- p.[10];
    r3 <- p.[11];
    nz <@ u256_is_zero (r0, r1, r2, r3);
    if ((nz = (W64.of_int 0))) {
      r0 <- q.[0];
      r1 <- q.[1];
      r2 <- q.[2];
      r3 <- q.[3];
      p.[0] <- r0;
      p.[1] <- r1;
      p.[2] <- r2;
      p.[3] <- r3;
      r0 <- q.[4];
      r1 <- q.[5];
      r2 <- q.[6];
      r3 <- q.[7];
      p.[4] <- r0;
      p.[5] <- r1;
      p.[6] <- r2;
      p.[7] <- r3;
      r0 <- (W64.of_int 1);
      p.[8] <- r0;
      r1 <- (W64.of_int 18446744069414584320);
      p.[9] <- r1;
      r2 <- (W64.of_int 18446744073709551615);
      p.[10] <- r2;
      r3 <- (W64.of_int 4294967294);
      p.[11] <- r3;
    } else {
      lz.[0] <- r0;
      lz.[1] <- r1;
      lz.[2] <- r2;
      lz.[3] <- r3;
      r0 <- p.[0];
      r1 <- p.[1];
      r2 <- p.[2];
      r3 <- p.[3];
      lx.[0] <- r0;
      lx.[1] <- r1;
      lx.[2] <- r2;
      lx.[3] <- r3;
      r0 <- p.[4];
      r1 <- p.[5];
      r2 <- p.[6];
      r3 <- p.[7];
      ly.[0] <- r0;
      ly.[1] <- r1;
      ly.[2] <- r2;
      ly.[3] <- r3;
      r0 <- q.[0];
      r1 <- q.[1];
      r2 <- q.[2];
      r3 <- q.[3];
      qx.[0] <- r0;
      qx.[1] <- r1;
      qx.[2] <- r2;
      qx.[3] <- r3;
      r0 <- q.[4];
      r1 <- q.[5];
      r2 <- q.[6];
      r3 <- q.[7];
      qy.[0] <- r0;
      qy.[1] <- r1;
      qy.[2] <- r2;
      qy.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (lz);
      z1z1.[0] <- r0;
      z1z1.[1] <- r1;
      z1z1.[2] <- r2;
      z1z1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (qx, z1z1);
      u2.[0] <- r0;
      u2.[1] <- r1;
      u2.[2] <- r2;
      u2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (qy, lz);
      s2.[0] <- r0;
      s2.[1] <- r1;
      s2.[2] <- r2;
      s2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (s2, z1z1);
      s2.[0] <- r0;
      s2.[1] <- r1;
      s2.[2] <- r2;
      s2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (u2, lx);
      h.[0] <- r0;
      h.[1] <- r1;
      h.[2] <- r2;
      h.[3] <- r3;
      nz <@ u256_is_zero (r0, r1, r2, r3);
      (r0, r1, r2, r3) <@ fp_sub_m (s2, ly);
      rr.[0] <- r0;
      rr.[1] <- r1;
      rr.[2] <- r2;
      rr.[3] <- r3;
      if ((nz = (W64.of_int 0))) {
        nz <@ u256_is_zero (r0, r1, r2, r3);
        if ((nz = (W64.of_int 0))) {
          need_dbl <- (W64.of_int 1);
        } else {
          r0 <- (W64.of_int 0);
          p.[0] <- r0;
          p.[1] <- r0;
          p.[2] <- r0;
          p.[3] <- r0;
          p.[4] <- r0;
          p.[5] <- r0;
          p.[6] <- r0;
          p.[7] <- r0;
          p.[8] <- r0;
          p.[9] <- r0;
          p.[10] <- r0;
          p.[11] <- r0;
        }
      } else {
        (r0, r1, r2, r3) <@ fp_sqr_m (h);
        hh.[0] <- r0;
        hh.[1] <- r1;
        hh.[2] <- r2;
        hh.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul2_m (hh);
        si.[0] <- r0;
        si.[1] <- r1;
        si.[2] <- r2;
        si.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul2_m (si);
        si.[0] <- r0;
        si.[1] <- r1;
        si.[2] <- r2;
        si.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul_m (h, si);
        sj.[0] <- r0;
        sj.[1] <- r1;
        sj.[2] <- r2;
        sj.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul2_m (rr);
        sr.[0] <- r0;
        sr.[1] <- r1;
        sr.[2] <- r2;
        sr.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul_m (lx, si);
        sv.[0] <- r0;
        sv.[1] <- r1;
        sv.[2] <- r2;
        sv.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sqr_m (sr);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (t1, sj);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul2_m (sv);
        t2.[0] <- r0;
        t2.[1] <- r1;
        t2.[2] <- r2;
        t2.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (t1, t2);
        x3.[0] <- r0;
        x3.[1] <- r1;
        x3.[2] <- r2;
        x3.[3] <- r3;
        p.[0] <- r0;
        p.[1] <- r1;
        p.[2] <- r2;
        p.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (sv, x3);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul_m (sr, t1);
        t2.[0] <- r0;
        t2.[1] <- r1;
        t2.[2] <- r2;
        t2.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul_m (ly, sj);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul2_m (t1);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (t2, t1);
        p.[4] <- r0;
        p.[5] <- r1;
        p.[6] <- r2;
        p.[7] <- r3;
        (r0, r1, r2, r3) <@ fp_add_m (lz, h);
        t1.[0] <- r0;
        t1.[1] <- r1;
        t1.[2] <- r2;
        t1.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sqr_m (t1);
        t2.[0] <- r0;
        t2.[1] <- r1;
        t2.[2] <- r2;
        t2.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (t2, z1z1);
        t2.[0] <- r0;
        t2.[1] <- r1;
        t2.[2] <- r2;
        t2.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_sub_m (t2, hh);
        p.[8] <- r0;
        p.[9] <- r1;
        p.[10] <- r2;
        p.[11] <- r3;
      }
    }
    return (p, need_dbl);
  }
  proc p256_q_coz_fwd (qbuf:W64.t Array96.t, q_aff:W64.t Array8.t) : 
  W64.t Array96.t * W64.t = {
    var ok:W64.t;
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var qx:W64.t Array4.t;
    var qy:W64.t Array4.t;
    var srm:W64.t Array4.t;
    var gamma:W64.t Array4.t;
    var beta_0:W64.t Array4.t;
    var x2:W64.t Array4.t;
    var alpha:W64.t Array4.t;
    var zd:W64.t Array4.t;
    var s_ok:W64.t;
    var nz:W64.t;
    var b4:W64.t Array4.t;
    var b8:W64.t Array4.t;
    var t1:W64.t Array4.t;
    var xd:W64.t Array4.t;
    var g2:W64.t Array4.t;
    var yd:W64.t Array4.t;
    var zd2:W64.t Array4.t;
    var zd3:W64.t Array4.t;
    var xp:W64.t Array4.t;
    var yp:W64.t Array4.t;
    var z_acc:W64.t Array4.t;
    var idx:W64.t;
    var s_idx:W64.t;
    var h:W64.t Array4.t;
    var base4:W64.t;
    var sr:W64.t Array4.t;
    var hh:W64.t Array4.t;
    var ud:W64.t Array4.t;
    var up:W64.t Array4.t;
    var hhh:W64.t Array4.t;
    var sd:W64.t Array4.t;
    var t2:W64.t Array4.t;
    var xn:W64.t Array4.t;
    var yn:W64.t Array4.t;
    var base8:W64.t;
    alpha <- witness;
    b4 <- witness;
    b8 <- witness;
    beta_0 <- witness;
    g2 <- witness;
    gamma <- witness;
    h <- witness;
    hh <- witness;
    hhh <- witness;
    qx <- witness;
    qy <- witness;
    sd <- witness;
    sr <- witness;
    srm <- witness;
    t1 <- witness;
    t2 <- witness;
    ud <- witness;
    up <- witness;
    x2 <- witness;
    xd <- witness;
    xn <- witness;
    xp <- witness;
    yd <- witness;
    yn <- witness;
    yp <- witness;
    z_acc <- witness;
    zd <- witness;
    zd2 <- witness;
    zd3 <- witness;
    r0 <- q_aff.[0];
    r1 <- q_aff.[1];
    r2 <- q_aff.[2];
    r3 <- q_aff.[3];
    qx.[0] <- r0;
    qx.[1] <- r1;
    qx.[2] <- r2;
    qx.[3] <- r3;
    qbuf.[0] <- r0;
    qbuf.[1] <- r1;
    qbuf.[2] <- r2;
    qbuf.[3] <- r3;
    r0 <- q_aff.[4];
    r1 <- q_aff.[5];
    r2 <- q_aff.[6];
    r3 <- q_aff.[7];
    qy.[0] <- r0;
    qy.[1] <- r1;
    qy.[2] <- r2;
    qy.[3] <- r3;
    qbuf.[4] <- r0;
    qbuf.[5] <- r1;
    qbuf.[6] <- r2;
    qbuf.[7] <- r3;
    r0 <- (W64.of_int 1);
    srm.[0] <- r0;
    r1 <- (W64.of_int 18446744069414584320);
    srm.[1] <- r1;
    r2 <- (W64.of_int 18446744073709551615);
    srm.[2] <- r2;
    r3 <- (W64.of_int 4294967294);
    srm.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_sqr_m (qy);
    gamma.[0] <- r0;
    gamma.[1] <- r1;
    gamma.[2] <- r2;
    gamma.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul_m (qx, gamma);
    beta_0.[0] <- r0;
    beta_0.[1] <- r1;
    beta_0.[2] <- r2;
    beta_0.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_sqr_m (qx);
    x2.[0] <- r0;
    x2.[1] <- r1;
    x2.[2] <- r2;
    x2.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_sub_m (x2, srm);
    alpha.[0] <- r0;
    alpha.[1] <- r1;
    alpha.[2] <- r2;
    alpha.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul3_m (alpha);
    alpha.[0] <- r0;
    alpha.[1] <- r1;
    alpha.[2] <- r2;
    alpha.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul2_m (qy);
    zd.[0] <- r0;
    zd.[1] <- r1;
    zd.[2] <- r2;
    zd.[3] <- r3;
    ok <- (W64.of_int 0);
    s_ok <- ok;
    nz <@ u256_is_zero (r0, r1, r2, r3);
    if ((nz <> (W64.of_int 0))) {
      (r0, r1, r2, r3) <@ fp_mul2_m (beta_0);
      b4.[0] <- r0;
      b4.[1] <- r1;
      b4.[2] <- r2;
      b4.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (b4);
      b4.[0] <- r0;
      b4.[1] <- r1;
      b4.[2] <- r2;
      b4.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (b4);
      b8.[0] <- r0;
      b8.[1] <- r1;
      b8.[2] <- r2;
      b8.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (alpha);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (t1, b8);
      xd.[0] <- r0;
      xd.[1] <- r1;
      xd.[2] <- r2;
      xd.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (gamma);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul2_m (g2);
      g2.[0] <- r0;
      g2.[1] <- r1;
      g2.[2] <- r2;
      g2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (b4, xd);
      t1.[0] <- r0;
      t1.[1] <- r1;
      t1.[2] <- r2;
      t1.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (alpha, t1);
      yd.[0] <- r0;
      yd.[1] <- r1;
      yd.[2] <- r2;
      yd.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sub_m (yd, g2);
      yd.[0] <- r0;
      yd.[1] <- r1;
      yd.[2] <- r2;
      yd.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_sqr_m (zd);
      zd2.[0] <- r0;
      zd2.[1] <- r1;
      zd2.[2] <- r2;
      zd2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (zd2, zd);
      zd3.[0] <- r0;
      zd3.[1] <- r1;
      zd3.[2] <- r2;
      zd3.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (qx, zd2);
      xp.[0] <- r0;
      xp.[1] <- r1;
      xp.[2] <- r2;
      xp.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (qy, zd3);
      yp.[0] <- r0;
      yp.[1] <- r1;
      yp.[2] <- r2;
      yp.[3] <- r3;
      r0 <- zd.[0];
      r1 <- zd.[1];
      r2 <- zd.[2];
      r3 <- zd.[3];
      z_acc.[0] <- r0;
      z_acc.[1] <- r1;
      z_acc.[2] <- r2;
      z_acc.[3] <- r3;
      ok <- (W64.of_int 1);
      s_ok <- ok;
      idx <- (W64.of_int 1);
      s_idx <- idx;
      while ((idx \ult (W64.of_int 8))) {
        (r0, r1, r2, r3) <@ fp_sub_m (xp, xd);
        h.[0] <- r0;
        h.[1] <- r1;
        h.[2] <- r2;
        h.[3] <- r3;
        nz <@ u256_is_zero (r0, r1, r2, r3);
        if ((nz = (W64.of_int 0))) {
          ok <- (W64.of_int 0);
          s_ok <- ok;
          idx <- (W64.of_int 8);
          s_idx <- idx;
        } else {
          base4 <- s_idx;
          base4 <- (base4 - (W64.of_int 1));
          base4 <- (base4 `<<` (W8.of_int 2));
          base4 <- (base4 + (W64.of_int 64));
          qbuf.[(W64.to_uint base4)] <- r0;
          base4 <- (base4 + (W64.of_int 1));
          qbuf.[(W64.to_uint base4)] <- r1;
          base4 <- (base4 + (W64.of_int 1));
          qbuf.[(W64.to_uint base4)] <- r2;
          base4 <- (base4 + (W64.of_int 1));
          qbuf.[(W64.to_uint base4)] <- r3;
          (r0, r1, r2, r3) <@ fp_sub_m (yp, yd);
          sr.[0] <- r0;
          sr.[1] <- r1;
          sr.[2] <- r2;
          sr.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sqr_m (h);
          hh.[0] <- r0;
          hh.[1] <- r1;
          hh.[2] <- r2;
          hh.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_mul_m (xd, hh);
          ud.[0] <- r0;
          ud.[1] <- r1;
          ud.[2] <- r2;
          ud.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_mul_m (xp, hh);
          up.[0] <- r0;
          up.[1] <- r1;
          up.[2] <- r2;
          up.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sub_m (up, ud);
          hhh.[0] <- r0;
          hhh.[1] <- r1;
          hhh.[2] <- r2;
          hhh.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_mul_m (yd, hhh);
          sd.[0] <- r0;
          sd.[1] <- r1;
          sd.[2] <- r2;
          sd.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sqr_m (sr);
          t1.[0] <- r0;
          t1.[1] <- r1;
          t1.[2] <- r2;
          t1.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_add_m (ud, up);
          t2.[0] <- r0;
          t2.[1] <- r1;
          t2.[2] <- r2;
          t2.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sub_m (t1, t2);
          xn.[0] <- r0;
          xn.[1] <- r1;
          xn.[2] <- r2;
          xn.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sub_m (ud, xn);
          t1.[0] <- r0;
          t1.[1] <- r1;
          t1.[2] <- r2;
          t1.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_mul_m (sr, t1);
          t2.[0] <- r0;
          t2.[1] <- r1;
          t2.[2] <- r2;
          t2.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_sub_m (t2, sd);
          yn.[0] <- r0;
          yn.[1] <- r1;
          yn.[2] <- r2;
          yn.[3] <- r3;
          base8 <- s_idx;
          base8 <- (base8 `<<` (W8.of_int 3));
          r0 <- xn.[0];
          qbuf.[(W64.to_uint base8)] <- r0;
          base8 <- (base8 + (W64.of_int 1));
          r1 <- xn.[1];
          qbuf.[(W64.to_uint base8)] <- r1;
          base8 <- (base8 + (W64.of_int 1));
          r2 <- xn.[2];
          qbuf.[(W64.to_uint base8)] <- r2;
          base8 <- (base8 + (W64.of_int 1));
          r3 <- xn.[3];
          qbuf.[(W64.to_uint base8)] <- r3;
          base8 <- (base8 + (W64.of_int 1));
          r0 <- yn.[0];
          qbuf.[(W64.to_uint base8)] <- r0;
          base8 <- (base8 + (W64.of_int 1));
          r1 <- yn.[1];
          qbuf.[(W64.to_uint base8)] <- r1;
          base8 <- (base8 + (W64.of_int 1));
          r2 <- yn.[2];
          qbuf.[(W64.to_uint base8)] <- r2;
          base8 <- (base8 + (W64.of_int 1));
          r3 <- yn.[3];
          qbuf.[(W64.to_uint base8)] <- r3;
          r0 <- ud.[0];
          xd.[0] <- r0;
          r1 <- ud.[1];
          xd.[1] <- r1;
          r2 <- ud.[2];
          xd.[2] <- r2;
          r3 <- ud.[3];
          xd.[3] <- r3;
          r0 <- sd.[0];
          yd.[0] <- r0;
          r1 <- sd.[1];
          yd.[1] <- r1;
          r2 <- sd.[2];
          yd.[2] <- r2;
          r3 <- sd.[3];
          yd.[3] <- r3;
          r0 <- xn.[0];
          xp.[0] <- r0;
          r1 <- xn.[1];
          xp.[1] <- r1;
          r2 <- xn.[2];
          xp.[2] <- r2;
          r3 <- xn.[3];
          xp.[3] <- r3;
          r0 <- yn.[0];
          yp.[0] <- r0;
          r1 <- yn.[1];
          yp.[1] <- r1;
          r2 <- yn.[2];
          yp.[2] <- r2;
          r3 <- yn.[3];
          yp.[3] <- r3;
          (r0, r1, r2, r3) <@ fp_mul_m (z_acc, h);
          z_acc.[0] <- r0;
          z_acc.[1] <- r1;
          z_acc.[2] <- r2;
          z_acc.[3] <- r3;
          idx <- s_idx;
          idx <- (idx + (W64.of_int 1));
          s_idx <- idx;
        }
      }
      r0 <- z_acc.[0];
      r1 <- z_acc.[1];
      r2 <- z_acc.[2];
      r3 <- z_acc.[3];
      qbuf.[92] <- r0;
      qbuf.[93] <- r1;
      qbuf.[94] <- r2;
      qbuf.[95] <- r3;
      nz <@ u256_is_zero (r0, r1, r2, r3);
      if ((nz = (W64.of_int 0))) {
        ok <- (W64.of_int 0);
        s_ok <- ok;
      } else {
        
      }
    } else {
      
    }
    ok <- s_ok;
    return (qbuf, ok);
  }
  proc p256_q_coz_bwd (qbuf:W64.t Array96.t) : W64.t Array96.t = {
    var r0:W64.t;
    var z_inv:W64.t Array4.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var idx:W64.t;
    var s_idx:W64.t;
    var inv2:W64.t Array4.t;
    var inv3:W64.t Array4.t;
    var base8:W64.t;
    var qx:W64.t Array4.t;
    var qy:W64.t Array4.t;
    var base4:W64.t;
    var sh:W64.t Array4.t;
    inv2 <- witness;
    inv3 <- witness;
    qx <- witness;
    qy <- witness;
    sh <- witness;
    z_inv <- witness;
    r0 <- qbuf.[92];
    z_inv.[0] <- r0;
    r1 <- qbuf.[93];
    z_inv.[1] <- r1;
    r2 <- qbuf.[94];
    z_inv.[2] <- r2;
    r3 <- qbuf.[95];
    z_inv.[3] <- r3;
    idx <- (W64.of_int 7);
    s_idx <- idx;
    while (((W64.of_int 1) \ule idx)) {
      (r0, r1, r2, r3) <@ fp_sqr_m (z_inv);
      inv2.[0] <- r0;
      inv2.[1] <- r1;
      inv2.[2] <- r2;
      inv2.[3] <- r3;
      (r0, r1, r2, r3) <@ fp_mul_m (inv2, z_inv);
      inv3.[0] <- r0;
      inv3.[1] <- r1;
      inv3.[2] <- r2;
      inv3.[3] <- r3;
      base8 <- s_idx;
      base8 <- (base8 `<<` (W8.of_int 3));
      r0 <- qbuf.[(W64.to_uint base8)];
      qx.[0] <- r0;
      base8 <- (base8 + (W64.of_int 1));
      r1 <- qbuf.[(W64.to_uint base8)];
      qx.[1] <- r1;
      base8 <- (base8 + (W64.of_int 1));
      r2 <- qbuf.[(W64.to_uint base8)];
      qx.[2] <- r2;
      base8 <- (base8 + (W64.of_int 1));
      r3 <- qbuf.[(W64.to_uint base8)];
      qx.[3] <- r3;
      base8 <- (base8 + (W64.of_int 1));
      r0 <- qbuf.[(W64.to_uint base8)];
      qy.[0] <- r0;
      base8 <- (base8 + (W64.of_int 1));
      r1 <- qbuf.[(W64.to_uint base8)];
      qy.[1] <- r1;
      base8 <- (base8 + (W64.of_int 1));
      r2 <- qbuf.[(W64.to_uint base8)];
      qy.[2] <- r2;
      base8 <- (base8 + (W64.of_int 1));
      r3 <- qbuf.[(W64.to_uint base8)];
      qy.[3] <- r3;
      base8 <- s_idx;
      base8 <- (base8 `<<` (W8.of_int 3));
      (r0, r1, r2, r3) <@ fp_mul_m (qx, inv2);
      qbuf.[(W64.to_uint base8)] <- r0;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r1;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r2;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r3;
      base8 <- (base8 + (W64.of_int 1));
      (r0, r1, r2, r3) <@ fp_mul_m (qy, inv3);
      qbuf.[(W64.to_uint base8)] <- r0;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r1;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r2;
      base8 <- (base8 + (W64.of_int 1));
      qbuf.[(W64.to_uint base8)] <- r3;
      idx <- s_idx;
      if (((W64.of_int 1) \ult idx)) {
        base4 <- idx;
        base4 <- (base4 - (W64.of_int 1));
        base4 <- (base4 `<<` (W8.of_int 2));
        base4 <- (base4 + (W64.of_int 64));
        r0 <- qbuf.[(W64.to_uint base4)];
        sh.[0] <- r0;
        base4 <- (base4 + (W64.of_int 1));
        r1 <- qbuf.[(W64.to_uint base4)];
        sh.[1] <- r1;
        base4 <- (base4 + (W64.of_int 1));
        r2 <- qbuf.[(W64.to_uint base4)];
        sh.[2] <- r2;
        base4 <- (base4 + (W64.of_int 1));
        r3 <- qbuf.[(W64.to_uint base4)];
        sh.[3] <- r3;
        (r0, r1, r2, r3) <@ fp_mul_m (z_inv, sh);
        z_inv.[0] <- r0;
        z_inv.[1] <- r1;
        z_inv.[2] <- r2;
        z_inv.[3] <- r3;
      } else {
        
      }
      idx <- s_idx;
      idx <- (idx - (W64.of_int 1));
      s_idx <- idx;
    }
    return qbuf;
  }
  proc p256_wnaf_encode_pub (out:W16.t Array257.t, su:W64.t Array4.t, w:W64.t) : 
  W16.t Array257.t * W64.t = {
    var top:W64.t;
    var i:W64.t;
    var tmp:W64.t;
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var sh:W8.t;
    var modw:W64.t;
    var mask:W64.t;
    var half:W64.t;
    var nz:W64.t;
    var d:W64.t;
    var add:W64.t;
    var cf:bool;
    var  _0:bool;
    i <- (W64.of_int 0);
    tmp <- (W64.of_int 0);
    while ((i \ult (W64.of_int 257))) {
      out.[(W64.to_uint i)] <- (truncateu16 tmp);
      i <- (i + (W64.of_int 1));
    }
    t0 <- su.[0];
    t1 <- su.[1];
    t2 <- su.[2];
    t3 <- su.[3];
    t4 <- (W64.of_int 0);
    sh <- (truncateu8 w);
    modw <- (W64.of_int 1);
    modw <- (modw `<<` (sh `&` (W8.of_int 63)));
    mask <- modw;
    mask <- (mask - (W64.of_int 1));
    half <- modw;
    half <- (half `>>` (W8.of_int 1));
    top <- (W64.of_int 0);
    i <- (W64.of_int 0);
    nz <- t0;
    nz <- (nz `|` t1);
    nz <- (nz `|` t2);
    nz <- (nz `|` t3);
    nz <- (nz `|` t4);
    while ((nz <> (W64.of_int 0))) {
      tmp <- t0;
      tmp <- (tmp `&` (W64.of_int 1));
      if ((tmp <> (W64.of_int 0))) {
        d <- t0;
        d <- (d `&` mask);
        if ((half \ule d)) {
          add <- modw;
          add <- (add - d);
          d <- (d - modw);
          (cf, t0) <- (adc_64 t0 add false);
          tmp <- (W64.of_int 0);
          (cf, t1) <- (adc_64 t1 tmp cf);
          (cf, t2) <- (adc_64 t2 tmp cf);
          (cf, t3) <- (adc_64 t3 tmp cf);
          ( _0, t4) <- (adc_64 t4 tmp cf);
        } else {
          t0 <- (t0 - d);
        }
        out.[(W64.to_uint i)] <- (truncateu16 d);
        top <- i;
      } else {
        
      }
      t0 <- (t0 `>>` (W8.of_int 1));
      tmp <- t1;
      tmp <- (tmp `<<` (W8.of_int 63));
      t0 <- (t0 `|` tmp);
      t1 <- (t1 `>>` (W8.of_int 1));
      tmp <- t2;
      tmp <- (tmp `<<` (W8.of_int 63));
      t1 <- (t1 `|` tmp);
      t2 <- (t2 `>>` (W8.of_int 1));
      tmp <- t3;
      tmp <- (tmp `<<` (W8.of_int 63));
      t2 <- (t2 `|` tmp);
      t3 <- (t3 `>>` (W8.of_int 1));
      tmp <- t4;
      tmp <- (tmp `<<` (W8.of_int 63));
      t3 <- (t3 `|` tmp);
      t4 <- (t4 `>>` (W8.of_int 1));
      i <- (i + (W64.of_int 1));
      nz <- t0;
      nz <- (nz `|` t1);
      nz <- (nz `|` t2);
      nz <- (nz `|` t3);
      nz <- (nz `|` t4);
    }
    return (out, top);
  }
  proc fp_sqr_n_pub (sa:W64.t Array4.t, cnt:W64.t) : W64.t Array4.t = {
    var r0:W64.t;
    var lx:W64.t Array4.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    lx <- witness;
    r0 <- sa.[0];
    lx.[0] <- r0;
    r1 <- sa.[1];
    lx.[1] <- r1;
    r2 <- sa.[2];
    lx.[2] <- r2;
    r3 <- sa.[3];
    lx.[3] <- r3;
    while (((W64.of_int 0) \ult cnt)) {
      (r0, r1, r2, r3) <@ fp_sqr_m (lx);
      lx.[0] <- r0;
      lx.[1] <- r1;
      lx.[2] <- r2;
      lx.[3] <- r3;
      cnt <- (cnt - (W64.of_int 1));
    }
    r0 <- lx.[0];
    sa.[0] <- r0;
    r1 <- lx.[1];
    sa.[1] <- r1;
    r2 <- lx.[2];
    sa.[2] <- r2;
    r3 <- lx.[3];
    sa.[3] <- r3;
    return sa;
  }
  proc fp_mul_cold_pub (sa:W64.t Array4.t, sb:W64.t Array4.t) : W64.t Array4.t = {
    var r0:W64.t;
    var la:W64.t Array4.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var lb:W64.t Array4.t;
    la <- witness;
    lb <- witness;
    r0 <- sa.[0];
    la.[0] <- r0;
    r1 <- sa.[1];
    la.[1] <- r1;
    r2 <- sa.[2];
    la.[2] <- r2;
    r3 <- sa.[3];
    la.[3] <- r3;
    r0 <- sb.[0];
    lb.[0] <- r0;
    r1 <- sb.[1];
    lb.[1] <- r1;
    r2 <- sb.[2];
    lb.[2] <- r2;
    r3 <- sb.[3];
    lb.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul_m (la, lb);
    sa.[0] <- r0;
    sa.[1] <- r1;
    sa.[2] <- r2;
    sa.[3] <- r3;
    return sa;
  }
  proc fp_to_mont_cold_pub (out_p:W64.t Array4.t, sa:W64.t Array4.t) : 
  W64.t Array4.t = {
    var r0:W64.t;
    var la:W64.t Array4.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    la <- witness;
    r0 <- sa.[0];
    la.[0] <- r0;
    r1 <- sa.[1];
    la.[1] <- r1;
    r2 <- sa.[2];
    la.[2] <- r2;
    r3 <- sa.[3];
    la.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_to_mont_m (la);
    out_p.[0] <- r0;
    out_p.[1] <- r1;
    out_p.[2] <- r2;
    out_p.[3] <- r3;
    return out_p;
  }
  proc p256_curve_rhs_pub (out_rhs:W64.t Array4.t, sx_m:W64.t Array4.t) : 
  W64.t Array4.t = {
    var r0:W64.t;
    var lx:W64.t Array4.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var ltmp:W64.t Array4.t;
    var lrhs:W64.t Array4.t;
    var sbm:W64.t Array4.t;
    lrhs <- witness;
    ltmp <- witness;
    lx <- witness;
    sbm <- witness;
    r0 <- sx_m.[0];
    lx.[0] <- r0;
    r1 <- sx_m.[1];
    lx.[1] <- r1;
    r2 <- sx_m.[2];
    lx.[2] <- r2;
    r3 <- sx_m.[3];
    lx.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_sqr_m (lx);
    ltmp.[0] <- r0;
    ltmp.[1] <- r1;
    ltmp.[2] <- r2;
    ltmp.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul_m (ltmp, lx);
    lrhs.[0] <- r0;
    lrhs.[1] <- r1;
    lrhs.[2] <- r2;
    lrhs.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_mul3_m (lx);
    ltmp.[0] <- r0;
    ltmp.[1] <- r1;
    ltmp.[2] <- r2;
    ltmp.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_sub_m (lrhs, ltmp);
    lrhs.[0] <- r0;
    lrhs.[1] <- r1;
    lrhs.[2] <- r2;
    lrhs.[3] <- r3;
    r0 <- (W64.of_int 15608596021259845087);
    sbm.[0] <- r0;
    r1 <- (W64.of_int 12461466548982526096);
    sbm.[1] <- r1;
    r2 <- (W64.of_int 16546823903870267094);
    sbm.[2] <- r2;
    r3 <- (W64.of_int 15866188208926050356);
    sbm.[3] <- r3;
    (r0, r1, r2, r3) <@ fp_add_m (lrhs, sbm);
    out_rhs.[0] <- r0;
    out_rhs.[1] <- r1;
    out_rhs.[2] <- r2;
    out_rhs.[3] <- r3;
    return out_rhs;
  }
  proc sfj_p256_verify_x86 (inp:W64.t, g_pub_table:W64.t) : W64.t = {
    var status:W64.t;
    var s_status:W64.t;
    var s_inp:W64.t;
    var s_gtbl:W64.t;
    var abi:W32.t;
    var suite:W32.t;
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var sr:W64.t Array4.t;
    var nz:W64.t;
    var lt_ok:W64.t;
    var ok:W64.t;
    var ss:W64.t Array4.t;
    var sqx:W64.t Array4.t;
    var sqy:W64.t Array4.t;
    var qxm:W64.t Array4.t;
    var q_aff:W64.t Array8.t;
    var qym:W64.t Array4.t;
    var slhs:W64.t Array4.t;
    var t:W64.t;
    var srhs:W64.t Array4.t;
    var sz:W64.t Array4.t;
    var smod:W64.t Array5.t;
    var inv62:W64.t;
    var sw:W64.t Array4.t;
    var su1:W64.t Array4.t;
    var su2:W64.t Array4.t;
    var qbuf:W64.t Array96.t;
    var sz_acc:W64.t Array4.t;
    var sz_std:W64.t Array4.t;
    var sz_inv_std:W64.t Array4.t;
    var stmp:W64.t Array4.t;
    var wnaf_g:W16.t Array257.t;
    var top_g:W64.t;
    var s_top:W64.t;
    var wnaf_q:W16.t Array257.t;
    var top_q:W64.t;
    var acc:W64.t Array12.t;
    var bit:W64.t;
    var s_bit:W64.t;
    var d:W64.t;
    var idx:W64.t;
    var pt:W64.t Array8.t;
    var need_dbl:W64.t;
    var base8:W64.t;
    var sz2:W64.t Array4.t;
    var sr_m:W64.t Array4.t;
    var cf:bool;
    var srn:W64.t Array4.t;
    var  _0:W64.t;
    var  _1:W64.t;
    var  _2:bool;
    acc <- witness;
    pt <- witness;
    q_aff <- witness;
    qbuf <- witness;
    qxm <- witness;
    qym <- witness;
    slhs <- witness;
    smod <- witness;
    sqx <- witness;
    sqy <- witness;
    sr <- witness;
    sr_m <- witness;
    srhs <- witness;
    srn <- witness;
    ss <- witness;
    stmp <- witness;
    su1 <- witness;
    su2 <- witness;
    sw <- witness;
    sz <- witness;
    sz2 <- witness;
    sz_acc <- witness;
    sz_inv_std <- witness;
    sz_std <- witness;
    wnaf_g <- witness;
    wnaf_q <- witness;
    status <- (W64.of_int 3);
    s_status <- status;
    if ((inp <> (W64.of_int 0))) {
      if ((g_pub_table <> (W64.of_int 0))) {
        s_inp <- inp;
        s_gtbl <- g_pub_table;
        abi <- (loadW32 Glob.mem (W64.to_uint (inp + (W64.of_int 0))));
        suite <- (loadW32 Glob.mem (W64.to_uint (inp + (W64.of_int 4))));
        if ((abi = (W32.of_int 1))) {
          if ((suite = (W32.of_int 2))) {
            status <- (W64.of_int 1);
            s_status <- status;
            (r0, r1, r2, r3) <@ u256_load_be (inp, 104);
            sr.[0] <- r0;
            sr.[1] <- r1;
            sr.[2] <- r2;
            sr.[3] <- r3;
            nz <@ u256_is_zero (r0, r1, r2, r3);
            lt_ok <@ u256_lt_n (r0, r1, r2, r3);
            ok <- (W64.of_int 0);
            if ((nz <> (W64.of_int 0))) {
              if ((lt_ok <> (W64.of_int 0))) {
                (r0, r1, r2, r3) <@ u256_load_be (inp, 136);
                ss.[0] <- r0;
                ss.[1] <- r1;
                ss.[2] <- r2;
                ss.[3] <- r3;
                nz <@ u256_is_zero (r0, r1, r2, r3);
                lt_ok <@ u256_lt_n (r0, r1, r2, r3);
                if ((nz <> (W64.of_int 0))) {
                  if ((lt_ok <> (W64.of_int 0))) {
                    (r0, r1, r2, r3) <@ u256_load_be (inp, 40);
                    sqx.[0] <- r0;
                    sqx.[1] <- r1;
                    sqx.[2] <- r2;
                    sqx.[3] <- r3;
                    lt_ok <@ u256_lt_p (r0, r1, r2, r3);
                    if ((lt_ok <> (W64.of_int 0))) {
                      (r0, r1, r2, r3) <@ u256_load_be (inp, 72);
                      sqy.[0] <- r0;
                      sqy.[1] <- r1;
                      sqy.[2] <- r2;
                      sqy.[3] <- r3;
                      lt_ok <@ u256_lt_p (r0, r1, r2, r3);
                      if ((lt_ok <> (W64.of_int 0))) {
                        ok <- (W64.of_int 1);
                      } else {
                        
                      }
                    } else {
                      
                    }
                  } else {
                    
                  }
                } else {
                  
                }
              } else {
                
              }
            } else {
              
            }
            if ((ok <> (W64.of_int 0))) {
              qxm <@ fp_to_mont_cold_pub (qxm, sqx);
              r0 <- qxm.[0];
              r1 <- qxm.[1];
              r2 <- qxm.[2];
              r3 <- qxm.[3];
              q_aff.[0] <- r0;
              q_aff.[1] <- r1;
              q_aff.[2] <- r2;
              q_aff.[3] <- r3;
              qym <@ fp_to_mont_cold_pub (qym, sqy);
              r0 <- qym.[0];
              r1 <- qym.[1];
              r2 <- qym.[2];
              r3 <- qym.[3];
              q_aff.[4] <- r0;
              q_aff.[5] <- r1;
              q_aff.[6] <- r2;
              q_aff.[7] <- r3;
              slhs.[0] <- r0;
              slhs.[1] <- r1;
              slhs.[2] <- r2;
              slhs.[3] <- r3;
              t <- (W64.of_int 1);
              slhs <@ fp_sqr_n_pub (slhs, t);
              srhs <@ p256_curve_rhs_pub (srhs, qxm);
              t <- slhs.[0];
              t <- (t `^` srhs.[0]);
              nz <- slhs.[1];
              nz <- (nz `^` srhs.[1]);
              t <- (t `|` nz);
              nz <- slhs.[2];
              nz <- (nz `^` srhs.[2]);
              t <- (t `|` nz);
              nz <- slhs.[3];
              nz <- (nz `^` srhs.[3]);
              t <- (t `|` nz);
              if ((t <> (W64.of_int 0))) {
                ok <- (W64.of_int 0);
              } else {
                
              }
            } else {
              
            }
            if ((ok <> (W64.of_int 0))) {
              inp <- s_inp;
              (r0, r1, r2, r3) <@ u256_load_be (inp, 8);
              t <- (W64.of_int 0);
              (r0, r1, r2, r3) <@ fn_sub_n_if_ge (r0, r1, r2, r3, t);
              sz.[0] <- r0;
              sz.[1] <- r1;
              sz.[2] <- r2;
              sz.[3] <- r3;
              t <- (W64.of_int 3727233105432618321);
              smod.[0] <- t;
              t <- (W64.of_int 3718823987352861203);
              smod.[1] <- t;
              t <- (W64.of_int 4611686018427387899);
              smod.[2] <- t;
              t <- (W64.of_int 4611685743549481023);
              smod.[3] <- t;
              t <- (W64.of_int 255);
              smod.[4] <- t;
              inv62 <- (W64.of_int 3687945983376704433);
              sw <@ safegcd62_modinv_pub (sw, ss, smod, inv62);
              (r0, r1, r2, r3) <@ fn_mul_m (sz, sw);
              su1.[0] <- r0;
              su1.[1] <- r1;
              su1.[2] <- r2;
              su1.[3] <- r3;
              (r0, r1, r2, r3) <@ fn_mul_m (sr, sw);
              su2.[0] <- r0;
              su2.[1] <- r1;
              su2.[2] <- r2;
              su2.[3] <- r3;
              (qbuf, ok) <@ p256_q_coz_fwd (qbuf, q_aff);
              if ((ok <> (W64.of_int 0))) {
                r0 <- qbuf.[92];
                sz_acc.[0] <- r0;
                r1 <- qbuf.[93];
                sz_acc.[1] <- r1;
                r2 <- qbuf.[94];
                sz_acc.[2] <- r2;
                r3 <- qbuf.[95];
                sz_acc.[3] <- r3;
                (r0, r1, r2, r3) <@ fp_from_mont_m (sz_acc);
                sz_std.[0] <- r0;
                sz_std.[1] <- r1;
                sz_std.[2] <- r2;
                sz_std.[3] <- r3;
                t <- (W64.of_int 4611686018427387903);
                smod.[0] <- t;
                t <- (W64.of_int 17179869183);
                smod.[1] <- t;
                t <- (W64.of_int 0);
                smod.[2] <- t;
                t <- (W64.of_int 4611685743549481024);
                smod.[3] <- t;
                t <- (W64.of_int 255);
                smod.[4] <- t;
                inv62 <- (W64.of_int 4611686018427387903);
                sz_inv_std <@ safegcd62_modinv_pub (sz_inv_std, sz_std, 
                smod, inv62);
                stmp <@ fp_to_mont_cold_pub (stmp, sz_inv_std);
                r0 <- stmp.[0];
                r1 <- stmp.[1];
                r2 <- stmp.[2];
                r3 <- stmp.[3];
                qbuf.[92] <- r0;
                qbuf.[93] <- r1;
                qbuf.[94] <- r2;
                qbuf.[95] <- r3;
                qbuf <@ p256_q_coz_bwd (qbuf);
                t <- (W64.of_int 13);
                (wnaf_g, top_g) <@ p256_wnaf_encode_pub (wnaf_g, su1, t);
                s_top <- top_g;
                t <- (W64.of_int 5);
                (wnaf_q, top_q) <@ p256_wnaf_encode_pub (wnaf_q, su2, t);
                top_g <- s_top;
                if ((top_g \ult top_q)) {
                  top_g <- top_q;
                } else {
                  
                }
                t <- (W64.of_int 0);
                acc.[0] <- t;
                acc.[1] <- t;
                acc.[2] <- t;
                acc.[3] <- t;
                acc.[4] <- t;
                acc.[5] <- t;
                acc.[6] <- t;
                acc.[7] <- t;
                acc.[8] <- t;
                acc.[9] <- t;
                acc.[10] <- t;
                acc.[11] <- t;
                bit <- top_g;
                s_bit <- bit;
                while (((W64.of_int 0) \sle bit)) {
                  acc <@ p256_jac_dbl_pub (acc);
                  bit <- s_bit;
                  d <- (sigextu64 wnaf_g.[(W64.to_uint bit)]);
                  if ((d <> (W64.of_int 0))) {
                    if (((W64.of_int 0) \slt d)) {
                      idx <- d;
                      idx <- (idx - (W64.of_int 1));
                      idx <- (idx `>>` (W8.of_int 1));
                      idx <- (idx `<<` (W8.of_int 6));
                      t <- s_gtbl;
                      t <- (t + idx);
                      r0 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 0))));
                      pt.[0] <- r0;
                      r1 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 8))));
                      pt.[1] <- r1;
                      r2 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 16))));
                      pt.[2] <- r2;
                      r3 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 24))));
                      pt.[3] <- r3;
                      r0 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 32))));
                      pt.[4] <- r0;
                      r1 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 40))));
                      pt.[5] <- r1;
                      r2 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 48))));
                      pt.[6] <- r2;
                      r3 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 56))));
                      pt.[7] <- r3;
                    } else {
                      idx <- (- d);
                      idx <- (idx - (W64.of_int 1));
                      idx <- (idx `>>` (W8.of_int 1));
                      idx <- (idx `<<` (W8.of_int 6));
                      t <- s_gtbl;
                      t <- (t + idx);
                      r0 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 0))));
                      pt.[0] <- r0;
                      r1 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 8))));
                      pt.[1] <- r1;
                      r2 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 16))));
                      pt.[2] <- r2;
                      r3 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 24))));
                      pt.[3] <- r3;
                      r0 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 32))));
                      r1 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 40))));
                      r2 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 48))));
                      r3 <-
                      (loadW64 Glob.mem (W64.to_uint (t + (W64.of_int 56))));
                      (r0, r1, r2, r3) <@ fp_neg_regs (r0, r1, r2, r3);
                      pt.[4] <- r0;
                      pt.[5] <- r1;
                      pt.[6] <- r2;
                      pt.[7] <- r3;
                    }
                    (acc, need_dbl) <@ p256_jac_madd_pub (acc, pt);
                    if ((need_dbl <> (W64.of_int 0))) {
                      acc <@ p256_jac_dbl_pub (acc);
                    } else {
                      
                    }
                  } else {
                    
                  }
                  bit <- s_bit;
                  d <- (sigextu64 wnaf_q.[(W64.to_uint bit)]);
                  if ((d <> (W64.of_int 0))) {
                    if (((W64.of_int 0) \slt d)) {
                      idx <- d;
                      idx <- (idx - (W64.of_int 1));
                      idx <- (idx `>>` (W8.of_int 1));
                      base8 <- idx;
                      base8 <- (base8 `<<` (W8.of_int 3));
                      r0 <- qbuf.[(W64.to_uint base8)];
                      pt.[0] <- r0;
                      base8 <- (base8 + (W64.of_int 1));
                      r1 <- qbuf.[(W64.to_uint base8)];
                      pt.[1] <- r1;
                      base8 <- (base8 + (W64.of_int 1));
                      r2 <- qbuf.[(W64.to_uint base8)];
                      pt.[2] <- r2;
                      base8 <- (base8 + (W64.of_int 1));
                      r3 <- qbuf.[(W64.to_uint base8)];
                      pt.[3] <- r3;
                      base8 <- (base8 + (W64.of_int 1));
                      r0 <- qbuf.[(W64.to_uint base8)];
                      pt.[4] <- r0;
                      base8 <- (base8 + (W64.of_int 1));
                      r1 <- qbuf.[(W64.to_uint base8)];
                      pt.[5] <- r1;
                      base8 <- (base8 + (W64.of_int 1));
                      r2 <- qbuf.[(W64.to_uint base8)];
                      pt.[6] <- r2;
                      base8 <- (base8 + (W64.of_int 1));
                      r3 <- qbuf.[(W64.to_uint base8)];
                      pt.[7] <- r3;
                    } else {
                      idx <- (- d);
                      idx <- (idx - (W64.of_int 1));
                      idx <- (idx `>>` (W8.of_int 1));
                      base8 <- idx;
                      base8 <- (base8 `<<` (W8.of_int 3));
                      r0 <- qbuf.[(W64.to_uint base8)];
                      pt.[0] <- r0;
                      base8 <- (base8 + (W64.of_int 1));
                      r1 <- qbuf.[(W64.to_uint base8)];
                      pt.[1] <- r1;
                      base8 <- (base8 + (W64.of_int 1));
                      r2 <- qbuf.[(W64.to_uint base8)];
                      pt.[2] <- r2;
                      base8 <- (base8 + (W64.of_int 1));
                      r3 <- qbuf.[(W64.to_uint base8)];
                      pt.[3] <- r3;
                      base8 <- (base8 + (W64.of_int 1));
                      r0 <- qbuf.[(W64.to_uint base8)];
                      base8 <- (base8 + (W64.of_int 1));
                      r1 <- qbuf.[(W64.to_uint base8)];
                      base8 <- (base8 + (W64.of_int 1));
                      r2 <- qbuf.[(W64.to_uint base8)];
                      base8 <- (base8 + (W64.of_int 1));
                      r3 <- qbuf.[(W64.to_uint base8)];
                      (r0, r1, r2, r3) <@ fp_neg_regs (r0, r1, r2, r3);
                      pt.[4] <- r0;
                      pt.[5] <- r1;
                      pt.[6] <- r2;
                      pt.[7] <- r3;
                    }
                    (acc, need_dbl) <@ p256_jac_madd_pub (acc, pt);
                    if ((need_dbl <> (W64.of_int 0))) {
                      acc <@ p256_jac_dbl_pub (acc);
                    } else {
                      
                    }
                  } else {
                    
                  }
                  bit <- s_bit;
                  bit <- (bit - (W64.of_int 1));
                  s_bit <- bit;
                }
                r0 <- acc.[8];
                r1 <- acc.[9];
                r2 <- acc.[10];
                r3 <- acc.[11];
                nz <@ u256_is_zero (r0, r1, r2, r3);
                if ((nz <> (W64.of_int 0))) {
                  sz2.[0] <- r0;
                  sz2.[1] <- r1;
                  sz2.[2] <- r2;
                  sz2.[3] <- r3;
                  t <- (W64.of_int 1);
                  sz2 <@ fp_sqr_n_pub (sz2, t);
                  sr_m <@ fp_to_mont_cold_pub (sr_m, sr);
                  sr_m <@ fp_mul_cold_pub (sr_m, sz2);
                  t <- acc.[0];
                  t <- (t `^` sr_m.[0]);
                  nz <- acc.[1];
                  nz <- (nz `^` sr_m.[1]);
                  t <- (t `|` nz);
                  nz <- acc.[2];
                  nz <- (nz `^` sr_m.[2]);
                  t <- (t `|` nz);
                  nz <- acc.[3];
                  nz <- (nz `^` sr_m.[3]);
                  t <- (t `|` nz);
                  if ((t = (W64.of_int 0))) {
                    status <- (W64.of_int 0);
                    s_status <- status;
                  } else {
                    r0 <- sr.[0];
                    r1 <- sr.[1];
                    r2 <- sr.[2];
                    r3 <- sr.[3];
                    t <- r2;
                    t <- (t `|` r3);
                    if ((t = (W64.of_int 0))) {
                      t <- (W64.of_int 884452912994769582);
                      nz <- r0;
                      (cf,  _0) <- (sbb_64 nz t false);
                      t <- (W64.of_int 4834901530490986875);
                      nz <- r1;
                      (cf,  _1) <- (sbb_64 nz t cf);
                      if (cf) {
                        t <- (W64.of_int 17562291160714782033);
                        (cf, r0) <- (adc_64 r0 t false);
                        t <- (W64.of_int 13611842547513532036);
                        (cf, r1) <- (adc_64 r1 t cf);
                        t <- (W64.of_int 18446744073709551615);
                        (cf, r2) <- (adc_64 r2 t cf);
                        t <- (W64.of_int 18446744069414584320);
                        ( _2, r3) <- (adc_64 r3 t cf);
                        srn.[0] <- r0;
                        srn.[1] <- r1;
                        srn.[2] <- r2;
                        srn.[3] <- r3;
                        sr_m <@ fp_to_mont_cold_pub (sr_m, srn);
                        sr_m <@ fp_mul_cold_pub (sr_m, sz2);
                        t <- acc.[0];
                        t <- (t `^` sr_m.[0]);
                        nz <- acc.[1];
                        nz <- (nz `^` sr_m.[1]);
                        t <- (t `|` nz);
                        nz <- acc.[2];
                        nz <- (nz `^` sr_m.[2]);
                        t <- (t `|` nz);
                        nz <- acc.[3];
                        nz <- (nz `^` sr_m.[3]);
                        t <- (t `|` nz);
                        if ((t = (W64.of_int 0))) {
                          status <- (W64.of_int 0);
                          s_status <- status;
                        } else {
                          
                        }
                      } else {
                        
                      }
                    } else {
                      
                    }
                  }
                } else {
                  
                }
              } else {
                
              }
            } else {
              
            }
          } else {
            
          }
        } else {
          
        }
      } else {
        
      }
    } else {
      
    }
    status <- s_status;
    return status;
  }
  proc sfj_p256_pub_decompress_x86 (out_xy_be:W64.t, comp33:W64.t) : W64.t = {
    var status:W64.t;
    var s_status:W64.t;
    var s_out:W64.t;
    var prefix:W8.t;
    var t:W64.t;
    var s_parity:W64.t;
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var sx:W64.t Array4.t;
    var lt_ok:W64.t;
    var sxm:W64.t Array4.t;
    var srhs:W64.t Array4.t;
    var st1:W64.t Array4.t;
    var cnt:W64.t;
    var st2:W64.t Array4.t;
    var st3:W64.t Array4.t;
    var st4:W64.t Array4.t;
    var sy:W64.t Array4.t;
    var sy2:W64.t Array4.t;
    var nz:W64.t;
    srhs <- witness;
    st1 <- witness;
    st2 <- witness;
    st3 <- witness;
    st4 <- witness;
    sx <- witness;
    sxm <- witness;
    sy <- witness;
    sy2 <- witness;
    status <- (W64.of_int 3);
    s_status <- status;
    if ((out_xy_be <> (W64.of_int 0))) {
      if ((comp33 <> (W64.of_int 0))) {
        status <- (W64.of_int 1);
        s_status <- status;
        s_out <- out_xy_be;
        prefix <- (loadW8 Glob.mem (W64.to_uint (comp33 + (W64.of_int 0))));
        t <- (zeroextu64 prefix);
        t <- (t - (W64.of_int 2));
        if ((t \ule (W64.of_int 1))) {
          s_parity <- t;
          (r0, r1, r2, r3) <@ u256_load_be (comp33, 1);
          sx.[0] <- r0;
          sx.[1] <- r1;
          sx.[2] <- r2;
          sx.[3] <- r3;
          lt_ok <@ u256_lt_p (r0, r1, r2, r3);
          if ((lt_ok <> (W64.of_int 0))) {
            sxm <@ fp_to_mont_cold_pub (sxm, sx);
            srhs <@ p256_curve_rhs_pub (srhs, sxm);
            r0 <- srhs.[0];
            r1 <- srhs.[1];
            r2 <- srhs.[2];
            r3 <- srhs.[3];
            st1.[0] <- r0;
            st1.[1] <- r1;
            st1.[2] <- r2;
            st1.[3] <- r3;
            cnt <- (W64.of_int 1);
            st1 <@ fp_sqr_n_pub (st1, cnt);
            st1 <@ fp_mul_cold_pub (st1, srhs);
            r0 <- st1.[0];
            r1 <- st1.[1];
            r2 <- st1.[2];
            r3 <- st1.[3];
            st2.[0] <- r0;
            st2.[1] <- r1;
            st2.[2] <- r2;
            st2.[3] <- r3;
            cnt <- (W64.of_int 2);
            st2 <@ fp_sqr_n_pub (st2, cnt);
            st2 <@ fp_mul_cold_pub (st2, st1);
            r0 <- st2.[0];
            r1 <- st2.[1];
            r2 <- st2.[2];
            r3 <- st2.[3];
            st3.[0] <- r0;
            st3.[1] <- r1;
            st3.[2] <- r2;
            st3.[3] <- r3;
            cnt <- (W64.of_int 4);
            st3 <@ fp_sqr_n_pub (st3, cnt);
            st3 <@ fp_mul_cold_pub (st3, st2);
            r0 <- st3.[0];
            r1 <- st3.[1];
            r2 <- st3.[2];
            r3 <- st3.[3];
            st4.[0] <- r0;
            st4.[1] <- r1;
            st4.[2] <- r2;
            st4.[3] <- r3;
            cnt <- (W64.of_int 8);
            st4 <@ fp_sqr_n_pub (st4, cnt);
            st4 <@ fp_mul_cold_pub (st4, st3);
            r0 <- st4.[0];
            r1 <- st4.[1];
            r2 <- st4.[2];
            r3 <- st4.[3];
            sy.[0] <- r0;
            sy.[1] <- r1;
            sy.[2] <- r2;
            sy.[3] <- r3;
            cnt <- (W64.of_int 16);
            sy <@ fp_sqr_n_pub (sy, cnt);
            sy <@ fp_mul_cold_pub (sy, st4);
            cnt <- (W64.of_int 32);
            sy <@ fp_sqr_n_pub (sy, cnt);
            sy <@ fp_mul_cold_pub (sy, srhs);
            cnt <- (W64.of_int 96);
            sy <@ fp_sqr_n_pub (sy, cnt);
            sy <@ fp_mul_cold_pub (sy, srhs);
            cnt <- (W64.of_int 94);
            sy <@ fp_sqr_n_pub (sy, cnt);
            r0 <- sy.[0];
            r1 <- sy.[1];
            r2 <- sy.[2];
            r3 <- sy.[3];
            sy2.[0] <- r0;
            sy2.[1] <- r1;
            sy2.[2] <- r2;
            sy2.[3] <- r3;
            cnt <- (W64.of_int 1);
            sy2 <@ fp_sqr_n_pub (sy2, cnt);
            t <- sy2.[0];
            t <- (t `^` srhs.[0]);
            nz <- sy2.[1];
            nz <- (nz `^` srhs.[1]);
            t <- (t `|` nz);
            nz <- sy2.[2];
            nz <- (nz `^` srhs.[2]);
            t <- (t `|` nz);
            nz <- sy2.[3];
            nz <- (nz `^` srhs.[3]);
            t <- (t `|` nz);
            if ((t = (W64.of_int 0))) {
              (r0, r1, r2, r3) <@ fp_from_mont_m (sy);
              sy.[0] <- r0;
              sy.[1] <- r1;
              sy.[2] <- r2;
              sy.[3] <- r3;
              t <- r0;
              t <- (t `&` (W64.of_int 1));
              nz <- s_parity;
              if ((t <> nz)) {
                r0 <- sy.[0];
                r1 <- sy.[1];
                r2 <- sy.[2];
                r3 <- sy.[3];
                (r0, r1, r2, r3) <@ fp_neg_regs (r0, r1, r2, r3);
                sy.[0] <- r0;
                sy.[1] <- r1;
                sy.[2] <- r2;
                sy.[3] <- r3;
              } else {
                
              }
              t <- s_out;
              r0 <- sy.[0];
              r1 <- sy.[1];
              r2 <- sy.[2];
              r3 <- sy.[3];
              u256_store_be (t, 32, r0, r1, r2, r3);
              r0 <- sx.[0];
              r1 <- sx.[1];
              r2 <- sx.[2];
              r3 <- sx.[3];
              u256_store_be (t, 0, r0, r1, r2, r3);
              status <- (W64.of_int 0);
              s_status <- status;
            } else {
              
            }
          } else {
            
          }
        } else {
          
        }
      } else {
        
      }
    } else {
      
    }
    status <- s_status;
    return status;
  }
}.
