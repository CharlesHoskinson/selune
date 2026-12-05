require import AllCore IntDiv CoreMap List Distr.

from Jasmin require import JModel_x86.

import SLH64.

require import
Array4 Array5 Array6 Array8 Array12 Array28 Array32 Array68 Array132 WArray32
WArray40 WArray48 WArray64 WArray96 WArray224 WArray256 WArray264 WArray544.

module M = {
  proc mulx_u64 (m_rdx:W64.t, x:W64.t) : W64.t * W64.t = {
    var hi:W64.t;
    var lo:W64.t;
    var rdx_val:W64.t;
    rdx_val <- m_rdx;
    (hi, lo) <- (MULX_64 rdx_val x);
    return (hi, lo);
  }
  proc fp_canon (a:W64.t Array4.t) : W64.t Array4.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var c:W64.t;
    var cf:bool;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    t0 <- a.[0];
    t1 <- a.[1];
    t2 <- a.[2];
    t3 <- a.[3];
    c <- (W64.of_int 4294968273);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (cf, t0) <- (ADCX_64 t0 c cf);
    (cf, t1) <- (ADCX_64 t1 zero cf);
    (cf, t2) <- (ADCX_64 t2 zero cf);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    a.[0] <- (cf ? t0 : a.[0]);
    a.[1] <- (cf ? t1 : a.[1]);
    a.[2] <- (cf ? t2 : a.[2]);
    a.[3] <- (cf ? t3 : a.[3]);
    return a;
  }
  proc fp_is_zero (a:W64.t Array4.t) : W64.t = {
    var u0:W64.t;
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var c:W64.t;
    var cf:bool;
    var zero:W64.t;
    var u1:W64.t;
    var u2:W64.t;
    var u3:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    t0 <- a.[0];
    t1 <- a.[1];
    t2 <- a.[2];
    t3 <- a.[3];
    c <- (W64.of_int 4294968273);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (cf, t0) <- (ADCX_64 t0 c cf);
    (cf, t1) <- (ADCX_64 t1 zero cf);
    (cf, t2) <- (ADCX_64 t2 zero cf);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    u0 <- a.[0];
    u0 <- (cf ? t0 : u0);
    u1 <- a.[1];
    u1 <- (cf ? t1 : u1);
    u2 <- a.[2];
    u2 <- (cf ? t2 : u2);
    u3 <- a.[3];
    u3 <- (cf ? t3 : u3);
    u0 <- (u0 `|` u1);
    u2 <- (u2 `|` u3);
    u0 <- (u0 `|` u2);
    return u0;
  }
  proc fp_eq (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t = {
    var diff:W64.t;
    var j:int;
    var ca:W64.t Array4.t;
    var cb:W64.t Array4.t;
    var t:W64.t;
    ca <- witness;
    cb <- witness;
    j <- 0;
    while ((j < 4)) {
      ca.[j] <- a.[j];
      cb.[j] <- b.[j];
      j <- (j + 1);
    }
    ca <@ fp_canon (ca);
    cb <@ fp_canon (cb);
    diff <- ca.[0];
    diff <- (diff `^` cb.[0]);
    t <- ca.[1];
    t <- (t `^` cb.[1]);
    diff <- (diff `|` t);
    t <- ca.[2];
    t <- (t `^` cb.[2]);
    diff <- (diff `|` t);
    t <- ca.[3];
    t <- (t `^` cb.[3]);
    diff <- (diff `|` t);
    return diff;
  }
  proc u256_lt (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t = {
    var res_0:W64.t;
    var t:W64.t;
    var cf:bool;
    var  _0:W64.t;
    var  _1:W64.t;
    var  _2:W64.t;
    var  _3:W64.t;
    t <- a.[0];
    (cf,  _0) <- (sbb_64 t b.[0] false);
    t <- a.[1];
    (cf,  _1) <- (sbb_64 t b.[1] cf);
    t <- a.[2];
    (cf,  _2) <- (sbb_64 t b.[2] cf);
    t <- a.[3];
    (cf,  _3) <- (sbb_64 t b.[3] cf);
    res_0 <- (W64.of_int 0);
    t <- (W64.of_int 1);
    res_0 <- (cf ? t : res_0);
    return res_0;
  }
  proc fp_reduce512_lazy (r:W64.t Array8.t) : W64.t Array4.t = {
    var out:W64.t Array4.t;
    var r0:W64.t;
    var r1:W64.t;
    var r2:W64.t;
    var r3:W64.t;
    var r4:W64.t;
    var r5:W64.t;
    var r6:W64.t;
    var r7:W64.t;
    var m:W64.t;
    var of_0:bool;
    var cf:bool;
    var zero:W64.t;
    var hi:W64.t;
    var lo:W64.t;
    var mask:W64.t;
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
    out <- witness;
    r0 <- r.[0];
    r1 <- r.[1];
    r2 <- r.[2];
    r3 <- r.[3];
    r4 <- r.[4];
    r5 <- r.[5];
    r6 <- r.[6];
    r7 <- r.[7];
    m <- (W64.of_int 4294968273);
    (of_0, cf,  _0,  _1,  _2, zero) <- (set0_64);
    (hi, lo) <@ mulx_u64 (m, r4);
    (cf, r0) <- (ADCX_64 r0 lo cf);
    (of_0, r1) <- (ADOX_64 r1 hi of_0);
    (hi, lo) <@ mulx_u64 (m, r5);
    (cf, r1) <- (ADCX_64 r1 lo cf);
    (of_0, r2) <- (ADOX_64 r2 hi of_0);
    (hi, lo) <@ mulx_u64 (m, r6);
    (cf, r2) <- (ADCX_64 r2 lo cf);
    (of_0, r3) <- (ADOX_64 r3 hi of_0);
    (hi, lo) <@ mulx_u64 (m, r7);
    (cf, r3) <- (ADCX_64 r3 lo cf);
    r4 <- (W64.of_int 0);
    ( _3, r4) <- (ADOX_64 r4 hi of_0);
    ( _4, r4) <- (ADCX_64 r4 zero cf);
    (hi, lo) <@ mulx_u64 (m, r4);
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (cf, r0) <- (ADCX_64 r0 lo cf);
    (cf, r1) <- (ADCX_64 r1 hi cf);
    (cf, r2) <- (ADCX_64 r2 zero cf);
    (cf, r3) <- (ADCX_64 r3 zero cf);
    mask <- (W64.of_int 0);
    mask <- (cf ? m : mask);
    (cf, r0) <- (adc_64 r0 mask false);
    ( _9, r1) <- (adc_64 r1 zero cf);
    out.[0] <- r0;
    out.[1] <- r1;
    out.[2] <- r2;
    out.[3] <- r3;
    return out;
  }
  proc fp_mul_s (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var out:W64.t Array4.t;
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var bj:W64.t;
    var r:W64.t Array8.t;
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
    out <- witness;
    r <- witness;
    a0 <- a.[0];
    a1 <- a.[1];
    a2 <- a.[2];
    a3 <- a.[3];
    m <- a0;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    bj <- b.[0];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[1] <- aux;
    r.[0] <- aux_0;
    bj <- b.[1];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[2] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    bj <- b.[2];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    bj <- b.[3];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- a1;
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] hi of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- a2;
    (of_0, cf,  _10,  _11,  _12, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
     _13 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[6] zero cf);
     _14 <- aux_1;
    r.[6] <- aux;
    m <- a3;
    (of_0, cf,  _15,  _16,  _17, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[7] hi of_0);
     _18 <- aux_1;
    r.[7] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] zero cf);
     _19 <- aux_1;
    r.[7] <- aux;
    out <@ fp_reduce512_lazy (r);
    return out;
  }
  proc fp_sqr_lazy (a:W64.t Array4.t) : W64.t Array4.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var out:W64.t Array4.t;
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var r:W64.t Array8.t;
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
    var  _14:W64.t;
    var  _15:bool;
    var  _16:bool;
    var  _17:bool;
    var  _18:bool;
    var  _19:bool;
    var  _20:bool;
    out <- witness;
    r <- witness;
    a0 <- a.[0];
    a1 <- a.[1];
    a2 <- a.[2];
    a3 <- a.[3];
    m <- a0;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (aux, aux_0) <@ mulx_u64 (m, a1);
    r.[2] <- aux;
    r.[1] <- aux_0;
    (aux, aux_0) <@ mulx_u64 (m, a2);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux, aux_0) <@ mulx_u64 (m, a3);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- a1;
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    (hi, lo) <@ mulx_u64 (m, a2);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    (hi, lo) <@ mulx_u64 (m, a3);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- a2;
    ( _10, cf,  _11,  _12,  _13,  _14) <- (set0_64);
    (hi, lo) <@ mulx_u64 (m, a3);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADCX_64 r.[6] hi cf);
     _15 <- aux_1;
    r.[6] <- aux;
    (of_0, cf,  _16,  _17,  _18, zero) <- (set0_64);
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[1] r.[1] of_0);
    of_0 <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] r.[2] of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] r.[3] of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] r.[4] of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] r.[5] of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] r.[6] of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[7] zero of_0);
     _19 <- aux_1;
    r.[7] <- aux;
    m <- a0;
    (aux, aux_0) <@ mulx_u64 (m, a0);
    hi <- aux;
    r.[0] <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] hi cf);
    cf <- aux_1;
    r.[1] <- aux;
    m <- a1;
    (hi, lo) <@ mulx_u64 (m, a1);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[3] hi cf);
    cf <- aux_1;
    r.[3] <- aux;
    m <- a2;
    (hi, lo) <@ mulx_u64 (m, a2);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] hi cf);
    cf <- aux_1;
    r.[5] <- aux;
    m <- a3;
    (hi, lo) <@ mulx_u64 (m, a3);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] hi cf);
     _20 <- aux_1;
    r.[7] <- aux;
    out <@ fp_reduce512_lazy (r);
    return out;
  }
  proc fp_add_lazy (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux_0:W64.t;
    var aux:bool;
    var c_const:W64.t;
    var cf:bool;
    var mask:W64.t;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:W64.t;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    c_const <- (W64.of_int 4294968273);
    ( _0, cf,  _1,  _2,  _3,  _4) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] b.[0] cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] b.[1] cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] b.[2] cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] b.[3] cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] mask cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] zero cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] zero cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] zero cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    a.[0] <- (a.[0] + mask);
    return a;
  }
  proc fp_sub_lazy (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux_0:W64.t;
    var aux:bool;
    var c_const:W64.t;
    var zero:W64.t;
    var cf:bool;
    var mask:W64.t;
    c_const <- (W64.of_int 4294968273);
    zero <- (W64.of_int 0);
    (aux, aux_0) <- (sbb_64 a.[0] b.[0] false);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[1] b.[1] cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[2] b.[2] cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[3] b.[3] cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    (aux, aux_0) <- (sbb_64 a.[0] mask false);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[1] zero cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[2] zero cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[3] zero cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    a.[0] <- (a.[0] - mask);
    return a;
  }
  proc fp_dbl_lazy (a:W64.t Array4.t) : W64.t Array4.t = {
    var aux_0:W64.t;
    var aux:bool;
    var c_const:W64.t;
    var cf:bool;
    var mask:W64.t;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:W64.t;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    c_const <- (W64.of_int 4294968273);
    ( _0, cf,  _1,  _2,  _3,  _4) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] a.[0] cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] a.[1] cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] a.[2] cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] a.[3] cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] mask cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] zero cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] zero cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] zero cf);
    cf <- aux;
    a.[3] <- aux_0;
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    a.[0] <- (a.[0] + mask);
    return a;
  }
  proc fp_half_lazy (a:W64.t Array4.t) : W64.t Array4.t = {
    var aux_4:W64.t;
    var aux:bool;
    var aux_0:bool;
    var aux_1:bool;
    var aux_2:bool;
    var aux_3:bool;
    var odd:W64.t;
    var m0:W64.t;
    var m1:W64.t;
    var m2:W64.t;
    var m3:W64.t;
    var cf:bool;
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
    var  _19:W64.t;
    var  _20:bool;
    odd <- a.[0];
    odd <- (odd `&` (W64.of_int 1));
    odd <- (- odd);
    (aux, aux_0, aux_1, aux_2, aux_3, aux_4) <-
    (SHRD_64 a.[0] a.[1] (W8.of_int 1));
     _0 <- aux;
     _1 <- aux_0;
     _2 <- aux_1;
     _3 <- aux_2;
     _4 <- aux_3;
    a.[0] <- aux_4;
    (aux, aux_0, aux_1, aux_2, aux_3, aux_4) <-
    (SHRD_64 a.[1] a.[2] (W8.of_int 1));
     _5 <- aux;
     _6 <- aux_0;
     _7 <- aux_1;
     _8 <- aux_2;
     _9 <- aux_3;
    a.[1] <- aux_4;
    (aux, aux_0, aux_1, aux_2, aux_3, aux_4) <-
    (SHRD_64 a.[2] a.[3] (W8.of_int 1));
     _10 <- aux;
     _11 <- aux_0;
     _12 <- aux_1;
     _13 <- aux_2;
     _14 <- aux_3;
    a.[2] <- aux_4;
    a.[3] <- (a.[3] `>>` (W8.of_int 1));
    m0 <- (W64.of_int 18446744071562067480);
    m0 <- (m0 `&` odd);
    m1 <- (W64.of_int 18446744073709551615);
    m1 <- (m1 `&` odd);
    m2 <- m1;
    m3 <- (W64.of_int 9223372036854775807);
    m3 <- (m3 `&` odd);
    ( _15, cf,  _16,  _17,  _18,  _19) <- (set0_64);
    (aux, aux_4) <- (ADCX_64 a.[0] m0 cf);
    cf <- aux;
    a.[0] <- aux_4;
    (aux, aux_4) <- (ADCX_64 a.[1] m1 cf);
    cf <- aux;
    a.[1] <- aux_4;
    (aux, aux_4) <- (ADCX_64 a.[2] m2 cf);
    cf <- aux;
    a.[2] <- aux_4;
    (aux, aux_4) <- (ADCX_64 a.[3] m3 cf);
     _20 <- aux;
    a.[3] <- aux_4;
    return a;
  }
  proc fp_cneg_canon (a:W64.t Array4.t, neg:W64.t) : W64.t Array4.t = {
    var p0:W64.t;
    var p1:W64.t;
    var p2:W64.t;
    var p3:W64.t;
    var cf:bool;
    var zf:bool;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    p0 <- (W64.of_int 18446744069414583343);
    p1 <- (W64.of_int 18446744073709551615);
    p2 <- (W64.of_int 18446744073709551615);
    p3 <- (W64.of_int 18446744073709551615);
    (cf, p0) <- (sbb_64 p0 a.[0] false);
    (cf, p1) <- (sbb_64 p1 a.[1] cf);
    (cf, p2) <- (sbb_64 p2 a.[2] cf);
    ( _0, p3) <- (sbb_64 p3 a.[3] cf);
    ( _1,  _2,  _3,  _4, zf) <- (TEST_64 neg neg);
    a.[0] <- ((! zf) ? p0 : a.[0]);
    a.[1] <- ((! zf) ? p1 : a.[1]);
    a.[2] <- ((! zf) ? p2 : a.[2]);
    a.[3] <- ((! zf) ? p3 : a.[3]);
    return a;
  }
  proc fp_cneg_lazy (a:W64.t Array4.t, neg:W64.t) : W64.t Array4.t = {
    
    a <@ fp_canon (a);
    a <@ fp_cneg_canon (a, neg);
    a <@ fp_canon (a);
    return a;
  }
  proc fp_mul_pub_fn (ap:W64.t Array4.t, bp:W64.t Array4.t) : W64.t Array4.t = {
    var j:int;
    var t:W64.t;
    var sb:W64.t Array4.t;
    var a:W64.t Array4.t;
    a <- witness;
    sb <- witness;
    j <- 0;
    while ((j < 4)) {
      t <- bp.[j];
      sb.[j] <- t;
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- ap.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sb);
    j <- 0;
    while ((j < 4)) {
      ap.[j] <- a.[j];
      j <- (j + 1);
    }
    return ap;
  }
  proc fp_sqr_n_pub (ap:W64.t Array4.t, n:W64.t) : W64.t Array4.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var j:int;
    var a:W64.t Array4.t;
    var s_n:W64.t;
    var sa:W64.t Array4.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var x:W64.t;
    var r:W64.t Array8.t;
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
    var  _14:W64.t;
    var  _15:bool;
    var  _16:bool;
    var  _17:bool;
    var  _18:bool;
    var  _19:bool;
    var  _20:bool;
    a <- witness;
    r <- witness;
    sa <- witness;
    j <- 0;
    while ((j < 4)) {
      a.[j] <- ap.[j];
      j <- (j + 1);
    }
    s_n <- n;
    j <- 0;
    while ((j < 4)) {
      sa.[j] <- a.[j];
      j <- (j + 1);
    }
    m <- sa.[0];
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    x <- sa.[1];
    (aux, aux_0) <@ mulx_u64 (m, x);
    r.[2] <- aux;
    r.[1] <- aux_0;
    x <- sa.[2];
    (aux, aux_0) <@ mulx_u64 (m, x);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    x <- sa.[3];
    (aux, aux_0) <@ mulx_u64 (m, x);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- sa.[1];
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    x <- sa.[2];
    (hi, lo) <@ mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    x <- sa.[3];
    (hi, lo) <@ mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- sa.[2];
    ( _10, cf,  _11,  _12,  _13,  _14) <- (set0_64);
    x <- sa.[3];
    (hi, lo) <@ mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADCX_64 r.[6] hi cf);
     _15 <- aux_1;
    r.[6] <- aux;
    (of_0, cf,  _16,  _17,  _18, zero) <- (set0_64);
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[1] r.[1] of_0);
    of_0 <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] r.[2] of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] r.[3] of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] r.[4] of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] r.[5] of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] r.[6] of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[7] zero of_0);
     _19 <- aux_1;
    r.[7] <- aux;
    m <- sa.[0];
    (aux, aux_0) <@ mulx_u64 (m, m);
    hi <- aux;
    r.[0] <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] hi cf);
    cf <- aux_1;
    r.[1] <- aux;
    m <- sa.[1];
    (hi, lo) <@ mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[3] hi cf);
    cf <- aux_1;
    r.[3] <- aux;
    m <- sa.[2];
    (hi, lo) <@ mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] hi cf);
    cf <- aux_1;
    r.[5] <- aux;
    m <- sa.[3];
    (hi, lo) <@ mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] hi cf);
     _20 <- aux_1;
    r.[7] <- aux;
    a <@ fp_reduce512_lazy (r);
    n <- s_n;
    n <- (n - (W64.of_int 1));
    s_n <- n;
    while (((W64.of_int 0) \ult n)) {
      j <- 0;
      while ((j < 4)) {
        sa.[j] <- a.[j];
        j <- (j + 1);
      }
      m <- sa.[0];
      ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
      x <- sa.[1];
      (aux, aux_0) <@ mulx_u64 (m, x);
      r.[2] <- aux;
      r.[1] <- aux_0;
      x <- sa.[2];
      (aux, aux_0) <@ mulx_u64 (m, x);
      r.[3] <- aux;
      lo <- aux_0;
      (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
      cf <- aux_1;
      r.[2] <- aux;
      x <- sa.[3];
      (aux, aux_0) <@ mulx_u64 (m, x);
      r.[4] <- aux;
      lo <- aux_0;
      (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
      cf <- aux_1;
      r.[3] <- aux;
      (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
       _4 <- aux_1;
      r.[4] <- aux;
      m <- sa.[1];
      (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
      x <- sa.[2];
      (hi, lo) <@ mulx_u64 (m, x);
      (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
      cf <- aux_1;
      r.[3] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
      of_0 <- aux_1;
      r.[4] <- aux;
      x <- sa.[3];
      (hi, lo) <@ mulx_u64 (m, x);
      (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
      cf <- aux_1;
      r.[4] <- aux;
      r.[5] <- (W64.of_int 0);
      (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
       _8 <- aux_1;
      r.[5] <- aux;
      (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
       _9 <- aux_1;
      r.[5] <- aux;
      m <- sa.[2];
      ( _10, cf,  _11,  _12,  _13,  _14) <- (set0_64);
      x <- sa.[3];
      (hi, lo) <@ mulx_u64 (m, x);
      (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
      cf <- aux_1;
      r.[5] <- aux;
      r.[6] <- (W64.of_int 0);
      (aux_1, aux) <- (ADCX_64 r.[6] hi cf);
       _15 <- aux_1;
      r.[6] <- aux;
      (of_0, cf,  _16,  _17,  _18, zero) <- (set0_64);
      r.[7] <- (W64.of_int 0);
      (aux_1, aux) <- (ADOX_64 r.[1] r.[1] of_0);
      of_0 <- aux_1;
      r.[1] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[2] r.[2] of_0);
      of_0 <- aux_1;
      r.[2] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[3] r.[3] of_0);
      of_0 <- aux_1;
      r.[3] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[4] r.[4] of_0);
      of_0 <- aux_1;
      r.[4] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[5] r.[5] of_0);
      of_0 <- aux_1;
      r.[5] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[6] r.[6] of_0);
      of_0 <- aux_1;
      r.[6] <- aux;
      (aux_1, aux) <- (ADOX_64 r.[7] zero of_0);
       _19 <- aux_1;
      r.[7] <- aux;
      m <- sa.[0];
      (aux, aux_0) <@ mulx_u64 (m, m);
      hi <- aux;
      r.[0] <- aux_0;
      (aux_1, aux) <- (ADCX_64 r.[1] hi cf);
      cf <- aux_1;
      r.[1] <- aux;
      m <- sa.[1];
      (hi, lo) <@ mulx_u64 (m, m);
      (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
      cf <- aux_1;
      r.[2] <- aux;
      (aux_1, aux) <- (ADCX_64 r.[3] hi cf);
      cf <- aux_1;
      r.[3] <- aux;
      m <- sa.[2];
      (hi, lo) <@ mulx_u64 (m, m);
      (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
      cf <- aux_1;
      r.[4] <- aux;
      (aux_1, aux) <- (ADCX_64 r.[5] hi cf);
      cf <- aux_1;
      r.[5] <- aux;
      m <- sa.[3];
      (hi, lo) <@ mulx_u64 (m, m);
      (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
      cf <- aux_1;
      r.[6] <- aux;
      (aux_1, aux) <- (ADCX_64 r.[7] hi cf);
       _20 <- aux_1;
      r.[7] <- aux;
      a <@ fp_reduce512_lazy (r);
      n <- s_n;
      n <- (n - (W64.of_int 1));
      s_n <- n;
    }
    j <- 0;
    while ((j < 4)) {
      ap.[j] <- a.[j];
      j <- (j + 1);
    }
    return ap;
  }
  proc fn_canon (a:W64.t Array4.t) : W64.t Array4.t = {
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var c0:W64.t;
    var c1:W64.t;
    var c2:W64.t;
    var cf:bool;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    t0 <- a.[0];
    t1 <- a.[1];
    t2 <- a.[2];
    t3 <- a.[3];
    c0 <- (W64.of_int 4624529908474429119);
    c1 <- (W64.of_int 4994812053365940164);
    c2 <- (W64.of_int 1);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (cf, t0) <- (ADCX_64 t0 c0 cf);
    (cf, t1) <- (ADCX_64 t1 c1 cf);
    (cf, t2) <- (ADCX_64 t2 c2 cf);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    a.[0] <- (cf ? t0 : a.[0]);
    a.[1] <- (cf ? t1 : a.[1]);
    a.[2] <- (cf ? t2 : a.[2]);
    a.[3] <- (cf ? t3 : a.[3]);
    return a;
  }
  proc fn_reduce512 (r:W64.t Array8.t) : W64.t Array4.t = {
    var out:W64.t Array4.t;
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var s_hi:W64.t Array4.t;
    var m:W64.t;
    var of_0:bool;
    var cf:bool;
    var zero:W64.t;
    var hj:W64.t;
    var hi:W64.t;
    var lo:W64.t;
    var t4:W64.t;
    var t5:W64.t;
    var t6:W64.t;
    var h0:W64.t;
    var h1:W64.t;
    var h2:W64.t;
    var u4:W64.t;
    var mask:W64.t;
    var c3:W64.t;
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
    var  _24:bool;
    var  _25:bool;
    var  _26:bool;
    var  _27:bool;
    var  _28:bool;
    var  _29:bool;
    var  _30:bool;
    var  _31:bool;
    var  _32:bool;
    var  _33:bool;
    var  _34:W64.t;
    var  _35:bool;
    var  _36:bool;
    var  _37:bool;
    var  _38:bool;
    var  _39:bool;
    var  _40:bool;
    var  _41:bool;
    var  _42:bool;
    var  _43:bool;
    var  _44:bool;
    var  _45:bool;
    out <- witness;
    s_hi <- witness;
    t0 <- r.[0];
    t1 <- r.[1];
    t2 <- r.[2];
    t3 <- r.[3];
    s_hi.[0] <- r.[4];
    s_hi.[1] <- r.[5];
    s_hi.[2] <- r.[6];
    s_hi.[3] <- r.[7];
    m <- (W64.of_int 4624529908474429119);
    (of_0, cf,  _0,  _1,  _2, zero) <- (set0_64);
    hj <- s_hi.[0];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t0) <- (ADCX_64 t0 lo cf);
    (of_0, t1) <- (ADOX_64 t1 hi of_0);
    hj <- s_hi.[1];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    hj <- s_hi.[2];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    hj <- s_hi.[3];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    t4 <- (W64.of_int 0);
    ( _3, t4) <- (ADOX_64 t4 hi of_0);
    ( _4, t4) <- (ADCX_64 t4 zero cf);
    m <- (W64.of_int 4994812053365940164);
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    hj <- s_hi.[0];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    hj <- s_hi.[1];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    hj <- s_hi.[2];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t3) <- (ADCX_64 t3 lo cf);
    (of_0, t4) <- (ADOX_64 t4 hi of_0);
    hj <- s_hi.[3];
    (hi, lo) <@ mulx_u64 (m, hj);
    (cf, t4) <- (ADCX_64 t4 lo cf);
    t5 <- (W64.of_int 0);
    ( _8, t5) <- (ADOX_64 t5 hi of_0);
    ( _9, t5) <- (ADCX_64 t5 zero cf);
    ( _10, cf,  _11,  _12,  _13, zero) <- (set0_64);
    hj <- s_hi.[0];
    (cf, t2) <- (ADCX_64 t2 hj cf);
    hj <- s_hi.[1];
    (cf, t3) <- (ADCX_64 t3 hj cf);
    hj <- s_hi.[2];
    (cf, t4) <- (ADCX_64 t4 hj cf);
    hj <- s_hi.[3];
    (cf, t5) <- (ADCX_64 t5 hj cf);
    t6 <- (W64.of_int 0);
    ( _14, t6) <- (ADCX_64 t6 zero cf);
    h0 <- t4;
    h1 <- t5;
    h2 <- t6;
    u4 <- (W64.of_int 0);
    m <- (W64.of_int 4624529908474429119);
    (of_0, cf,  _15,  _16,  _17, zero) <- (set0_64);
    (hi, lo) <@ mulx_u64 (m, h0);
    (cf, t0) <- (ADCX_64 t0 lo cf);
    (of_0, t1) <- (ADOX_64 t1 hi of_0);
    (hi, lo) <@ mulx_u64 (m, h1);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    (cf, t2) <- (ADCX_64 t2 zero cf);
    (of_0, t3) <- (ADOX_64 t3 zero of_0);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    ( _18, u4) <- (ADOX_64 u4 zero of_0);
    ( _19, u4) <- (ADCX_64 u4 zero cf);
    m <- (W64.of_int 4994812053365940164);
    (of_0, cf,  _20,  _21,  _22, zero) <- (set0_64);
    (hi, lo) <@ mulx_u64 (m, h0);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    (hi, lo) <@ mulx_u64 (m, h1);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (of_0, t3) <- (ADOX_64 t3 hi of_0);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    ( _23, u4) <- (ADOX_64 u4 zero of_0);
    ( _24, u4) <- (ADCX_64 u4 zero cf);
    ( _25, cf,  _26,  _27,  _28, zero) <- (set0_64);
    (cf, t2) <- (ADCX_64 t2 h0 cf);
    (cf, t3) <- (ADCX_64 t3 h1 cf);
    ( _29, u4) <- (ADCX_64 u4 zero cf);
    mask <- h2;
    mask <- (- mask);
    lo <- (W64.of_int 4624529908474429119);
    lo <- (lo `&` mask);
    hi <- (W64.of_int 4994812053365940164);
    hi <- (hi `&` mask);
    ( _30, cf,  _31,  _32,  _33,  _34) <- (set0_64);
    (cf, t2) <- (ADCX_64 t2 lo cf);
    (cf, t3) <- (ADCX_64 t3 hi cf);
    ( _35, u4) <- (ADCX_64 u4 h2 cf);
    (of_0, cf,  _36,  _37,  _38, zero) <- (set0_64);
    m <- (W64.of_int 4624529908474429119);
    (hi, lo) <@ mulx_u64 (u4, m);
    (cf, t0) <- (ADCX_64 t0 lo cf);
    (of_0, t1) <- (ADOX_64 t1 hi of_0);
    m <- (W64.of_int 4994812053365940164);
    (hi, lo) <@ mulx_u64 (u4, m);
    (cf, t1) <- (ADCX_64 t1 lo cf);
    (of_0, t2) <- (ADOX_64 t2 hi of_0);
    (cf, t2) <- (ADCX_64 t2 u4 cf);
    (of_0, t3) <- (ADOX_64 t3 zero of_0);
    (cf, t3) <- (ADCX_64 t3 zero cf);
    c3 <- (W64.of_int 0);
    ( _39, c3) <- (ADOX_64 c3 zero of_0);
    ( _40, c3) <- (ADCX_64 c3 zero cf);
    mask <- c3;
    mask <- (- mask);
    lo <- (W64.of_int 4624529908474429119);
    lo <- (lo `&` mask);
    hi <- (W64.of_int 4994812053365940164);
    hi <- (hi `&` mask);
    ( _41, cf,  _42,  _43,  _44, zero) <- (set0_64);
    (cf, t0) <- (ADCX_64 t0 lo cf);
    (cf, t1) <- (ADCX_64 t1 hi cf);
    (cf, t2) <- (ADCX_64 t2 c3 cf);
    ( _45, t3) <- (ADCX_64 t3 zero cf);
    out.[0] <- t0;
    out.[1] <- t1;
    out.[2] <- t2;
    out.[3] <- t3;
    out <@ fn_canon (out);
    return out;
  }
  proc fn_mul_s (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var out:W64.t Array4.t;
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var bj:W64.t;
    var r:W64.t Array8.t;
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
    out <- witness;
    r <- witness;
    a0 <- a.[0];
    a1 <- a.[1];
    a2 <- a.[2];
    a3 <- a.[3];
    m <- a0;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    bj <- b.[0];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[1] <- aux;
    r.[0] <- aux_0;
    bj <- b.[1];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[2] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    bj <- b.[2];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    bj <- b.[3];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- a1;
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] hi of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- a2;
    (of_0, cf,  _10,  _11,  _12, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
     _13 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[6] zero cf);
     _14 <- aux_1;
    r.[6] <- aux;
    m <- a3;
    (of_0, cf,  _15,  _16,  _17, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[7] hi of_0);
     _18 <- aux_1;
    r.[7] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] zero cf);
     _19 <- aux_1;
    r.[7] <- aux;
    out <@ fn_reduce512 (r);
    return out;
  }
  proc fn_mul_pub_fn (out_p:W64.t Array4.t, ap:W64.t Array4.t,
                      bp:W64.t Array4.t) : W64.t Array4.t = {
    var j:int;
    var a:W64.t Array4.t;
    var sb:W64.t Array4.t;
    a <- witness;
    sb <- witness;
    j <- 0;
    while ((j < 4)) {
      a.[j] <- ap.[j];
      sb.[j] <- bp.[j];
      j <- (j + 1);
    }
    a <@ fn_mul_s (a, sb);
    j <- 0;
    while ((j < 4)) {
      out_p.[j] <- a.[j];
      j <- (j + 1);
    }
    return out_p;
  }
  proc fn_add_inner (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux_0:W64.t;
    var aux:bool;
    var cf:bool;
    var c0:W64.t;
    var c1:W64.t;
    var c2:W64.t;
    var m0:W64.t;
    var m1:W64.t;
    var m2:W64.t;
    var zero:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:W64.t;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    ( _0, cf,  _1,  _2,  _3,  _4) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] b.[0] cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] b.[1] cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] b.[2] cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] b.[3] cf);
    cf <- aux;
    a.[3] <- aux_0;
    c0 <- (W64.of_int 4624529908474429119);
    c1 <- (W64.of_int 4994812053365940164);
    c2 <- (W64.of_int 1);
    m0 <- (W64.of_int 0);
    m0 <- (cf ? c0 : m0);
    m1 <- (W64.of_int 0);
    m1 <- (cf ? c1 : m1);
    m2 <- (W64.of_int 0);
    m2 <- (cf ? c2 : m2);
    ( _5, cf,  _6,  _7,  _8, zero) <- (set0_64);
    (aux, aux_0) <- (ADCX_64 a.[0] m0 cf);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[1] m1 cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[2] m2 cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (ADCX_64 a.[3] zero cf);
     _9 <- aux;
    a.[3] <- aux_0;
    a <@ fn_canon (a);
    return a;
  }
  proc fn_sub_inner (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t Array4.t = {
    var aux_0:W64.t;
    var aux:bool;
    var zero:W64.t;
    var c0:W64.t;
    var c1:W64.t;
    var c2:W64.t;
    var cf:bool;
    var m0:W64.t;
    var m1:W64.t;
    var m2:W64.t;
    var  _0:bool;
    zero <- (W64.of_int 0);
    c0 <- (W64.of_int 4624529908474429119);
    c1 <- (W64.of_int 4994812053365940164);
    c2 <- (W64.of_int 1);
    (aux, aux_0) <- (sbb_64 a.[0] b.[0] false);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[1] b.[1] cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[2] b.[2] cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[3] b.[3] cf);
    cf <- aux;
    a.[3] <- aux_0;
    m0 <- (W64.of_int 0);
    m0 <- (cf ? c0 : m0);
    m1 <- (W64.of_int 0);
    m1 <- (cf ? c1 : m1);
    m2 <- (W64.of_int 0);
    m2 <- (cf ? c2 : m2);
    (aux, aux_0) <- (sbb_64 a.[0] m0 false);
    cf <- aux;
    a.[0] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[1] m1 cf);
    cf <- aux;
    a.[1] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[2] m2 cf);
    cf <- aux;
    a.[2] <- aux_0;
    (aux, aux_0) <- (sbb_64 a.[3] zero cf);
     _0 <- aux;
    a.[3] <- aux_0;
    a <@ fn_canon (a);
    return a;
  }
  proc sg_madd_sn (acc_hi:W64.t, acc_lo:W64.t, a:W64.t, b:W64.t) : W64.t *
                                                                   W64.t = {
    var hi:W64.t;
    var lo:W64.t;
    var sa:W64.t;
    var corr:W64.t;
    var cf:bool;
    var  _0:bool;
    (hi, lo) <@ mulx_u64 (a, b);
    sa <- a;
    sa <- (sa `|>>` (W8.of_int 63));
    corr <- b;
    corr <- (corr `&` sa);
    hi <- (hi - corr);
    (cf, acc_lo) <- (adc_64 acc_lo lo false);
    ( _0, acc_hi) <- (adc_64 acc_hi hi cf);
    return (acc_hi, acc_lo);
  }
  proc sg_madd_ss (acc_hi:W64.t, acc_lo:W64.t, a:W64.t, b:W64.t) : W64.t *
                                                                   W64.t = {
    var hi:W64.t;
    var lo:W64.t;
    var sa:W64.t;
    var corr:W64.t;
    var sb:W64.t;
    var cf:bool;
    var  _0:bool;
    (hi, lo) <@ mulx_u64 (a, b);
    sa <- a;
    sa <- (sa `|>>` (W8.of_int 63));
    corr <- b;
    corr <- (corr `&` sa);
    hi <- (hi - corr);
    sb <- b;
    sb <- (sb `|>>` (W8.of_int 63));
    corr <- a;
    corr <- (corr `&` sb);
    hi <- (hi - corr);
    (cf, acc_lo) <- (adc_64 acc_lo lo false);
    ( _0, acc_hi) <- (adc_64 acc_hi hi cf);
    return (acc_hi, acc_lo);
  }
  proc sg_asr62 (hi:W64.t, lo:W64.t) : W64.t * W64.t = {
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    ( _0,  _1,  _2,  _3,  _4, lo) <- (SHRD_64 lo hi (W8.of_int 62));
    hi <- (hi `|>>` (W8.of_int 62));
    return (hi, lo);
  }
  proc pub_sg_divsteps_62_var (eta_0:W64.t, f0:W64.t, g0:W64.t) : W64.t *
                                                                  W64.t *
                                                                  W64.t *
                                                                  W64.t *
                                                                  W64.t = {
    var u:W64.t;
    var v:W64.t;
    var q:W64.t;
    var r:W64.t;
    var f:W64.t;
    var g:W64.t;
    var i:W64.t;
    var zeros:W64.t;
    var sh:W8.t;
    var tmp:W64.t;
    var lim:W64.t;
    var m:W64.t;
    var w:W64.t;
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
    i <- (W64.of_int 62);
    while (((W64.of_int 0) \ult i)) {
      if ((g = (W64.of_int 0))) {
        zeros <- i;
      } else {
        ( _0,  _1,  _2,  _3,  _4, zeros) <- (TZCNT_64 g);
        if ((i \ult zeros)) {
          zeros <- i;
        } else {
          
        }
      }
      sh <- (truncateu8 zeros);
      g <- (g `>>` (sh `&` (W8.of_int 63)));
      u <- (u `<<` (sh `&` (W8.of_int 63)));
      v <- (v `<<` (sh `&` (W8.of_int 63)));
      eta_0 <- (eta_0 - zeros);
      i <- (i - zeros);
      if (((W64.of_int 0) \ult i)) {
        if ((eta_0 \slt (W64.of_int 0))) {
          eta_0 <- (- eta_0);
          tmp <- f;
          f <- g;
          tmp <- (- tmp);
          g <- tmp;
          tmp <- u;
          u <- q;
          tmp <- (- tmp);
          q <- tmp;
          tmp <- v;
          v <- r;
          tmp <- (- tmp);
          r <- tmp;
        } else {
          
        }
        lim <- eta_0;
        lim <- (lim + (W64.of_int 1));
        if ((i \ult lim)) {
          lim <- i;
        } else {
          
        }
        if (((W64.of_int 6) \ult lim)) {
          lim <- (W64.of_int 6);
        } else {
          
        }
        tmp <- (W64.of_int 64);
        tmp <- (tmp - lim);
        sh <- (truncateu8 tmp);
        m <- (W64.of_int (- 1));
        m <- (m `>>` (sh `&` (W8.of_int 63)));
        w <- f;
        w <- (w * f);
        w <- (w - (W64.of_int 2));
        w <- (w * f);
        w <- (w * g);
        w <- (w `&` m);
        tmp <- f;
        tmp <- (tmp * w);
        g <- (g + tmp);
        tmp <- u;
        tmp <- (tmp * w);
        q <- (q + tmp);
        tmp <- v;
        tmp <- (tmp * w);
        r <- (r + tmp);
      } else {
        
      }
    }
    return (eta_0, u, v, q, r);
  }
  proc pub_sg62_update_de_one (d:W64.t Array5.t, e:W64.t Array5.t, u:W64.t,
                               v:W64.t, mp:W64.t Array6.t) : W64.t Array5.t = {
    var nd:W64.t Array5.t;
    var sd_m:W64.t;
    var se_m:W64.t;
    var md_init:W64.t;
    var tmp:W64.t;
    var d_delta:W64.t;
    var m62:W64.t;
    var md:W64.t;
    var c_hi:W64.t;
    var c_lo:W64.t;
    var mod_l:W64.t;
    var  _0:W64.t;
    nd <- witness;
    sd_m <- d.[4];
    sd_m <- (sd_m `|>>` (W8.of_int 63));
    se_m <- e.[4];
    se_m <- (se_m `|>>` (W8.of_int 63));
    md_init <- u;
    md_init <- (md_init `&` sd_m);
    tmp <- v;
    tmp <- (tmp `&` se_m);
    md_init <- (md_init + tmp);
    d_delta <- d.[0];
    d_delta <- (d_delta * u);
    tmp <- e.[0];
    tmp <- (tmp * v);
    d_delta <- (d_delta + tmp);
    tmp <- mp.[5];
    d_delta <- (d_delta * tmp);
    d_delta <- (d_delta + md_init);
    m62 <- (W64.of_int 4611686018427387903);
    d_delta <- (d_delta `&` m62);
    md <- md_init;
    md <- (md - d_delta);
    c_hi <- (W64.of_int 0);
    c_lo <- (W64.of_int 0);
    tmp <- d.[0];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[0];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- mp.[0];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- mp.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[0] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- mp.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[1] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- mp.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[2] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, u, tmp);
    tmp <- e.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, v, tmp);
    mod_l <- mp.[4];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[3] <- tmp;
    ( _0, c_lo) <@ sg_asr62 (c_hi, c_lo);
    nd.[4] <- c_lo;
    return nd;
  }
  proc pub_sg62_update_fg_one (f:W64.t Array5.t, g:W64.t Array5.t, u:W64.t,
                               v:W64.t) : W64.t Array5.t = {
    var nf:W64.t Array5.t;
    var m62:W64.t;
    var c_hi:W64.t;
    var c_lo:W64.t;
    var tmp:W64.t;
    var  _0:W64.t;
    nf <- witness;
    m62 <- (W64.of_int 4611686018427387903);
    c_hi <- (W64.of_int 0);
    c_lo <- (W64.of_int 0);
    tmp <- f.[0];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- g.[0];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- f.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- g.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nf.[0] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- f.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- g.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nf.[1] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- f.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- g.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nf.[2] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- f.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, u, tmp);
    tmp <- g.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, v, tmp);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nf.[3] <- tmp;
    ( _0, c_lo) <@ sg_asr62 (c_hi, c_lo);
    nf.[4] <- c_lo;
    return nf;
  }
  proc pub_modinv62_fn (out_p:W64.t Array4.t, in_p:W64.t Array4.t,
                        is_fn:W64.t) : W64.t Array4.t = {
    var j:int;
    var x0:W64.t Array4.t;
    var mp:W64.t Array6.t;
    var x1:W64.t Array4.t;
    var t0:W64.t;
    var t1:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var g_or:W64.t;
    var m62:W64.t;
    var t4:W64.t;
    var g:W64.t Array5.t;
    var l0:W64.t;
    var f:W64.t Array5.t;
    var d:W64.t Array5.t;
    var e:W64.t Array5.t;
    var eta_0:W64.t;
    var s_eta:W64.t;
    var u:W64.t;
    var v:W64.t;
    var q:W64.t;
    var r:W64.t;
    var s_q:W64.t;
    var s_r:W64.t;
    var nd:W64.t Array5.t;
    var nf:W64.t Array5.t;
    var ne:W64.t Array5.t;
    var ng:W64.t Array5.t;
    var l1:W64.t;
    var l2:W64.t;
    var l3:W64.t;
    var l4:W64.t;
    var mask:W64.t;
    var c:W64.t;
    var nmask:W64.t;
    var negv:W64.t;
    d <- witness;
    e <- witness;
    f <- witness;
    g <- witness;
    mp <- witness;
    nd <- witness;
    ne <- witness;
    nf <- witness;
    ng <- witness;
    x0 <- witness;
    x1 <- witness;
    j <- 0;
    while ((j < 4)) {
      x0.[j] <- in_p.[j];
      j <- (j + 1);
    }
    if ((is_fn = (W64.of_int 0))) {
      mp.[0] <- (W64.of_int 4611686014132419631);
      mp.[1] <- (W64.of_int 4611686018427387903);
      mp.[2] <- (W64.of_int 4611686018427387903);
      mp.[3] <- (W64.of_int 4611686018427387903);
      mp.[4] <- (W64.of_int 255);
      mp.[5] <- (W64.of_int 2866531139136965327);
      x1 <@ fp_canon (x0);
      j <- 0;
      while ((j < 4)) {
        out_p.[j] <- x1.[j];
        j <- (j + 1);
      }
    } else {
      mp.[0] <- (W64.of_int 4598842128380346689);
      mp.[1] <- (W64.of_int 3079181878673178862);
      mp.[2] <- (W64.of_int 4611686018427387883);
      mp.[3] <- (W64.of_int 4611686018427387903);
      mp.[4] <- (W64.of_int 255);
      mp.[5] <- (W64.of_int 3815112494326173377);
      x1 <@ fn_canon (x0);
      j <- 0;
      while ((j < 4)) {
        out_p.[j] <- x1.[j];
        j <- (j + 1);
      }
    }
    t0 <- out_p.[0];
    t1 <- out_p.[1];
    t2 <- out_p.[2];
    t3 <- out_p.[3];
    g_or <- t0;
    g_or <- (g_or `|` t1);
    g_or <- (g_or `|` t2);
    g_or <- (g_or `|` t3);
    if ((g_or = (W64.of_int 0))) {
      out_p.[0] <- (W64.of_int 0);
      out_p.[1] <- (W64.of_int 0);
      out_p.[2] <- (W64.of_int 0);
      out_p.[3] <- (W64.of_int 0);
    } else {
      m62 <- (W64.of_int 4611686018427387903);
      t4 <- t0;
      t4 <- (t4 `&` m62);
      g.[0] <- t4;
      t4 <- t0;
      t4 <- (t4 `>>` (W8.of_int 62));
      l0 <- t1;
      l0 <- (l0 `<<` (W8.of_int 2));
      t4 <- (t4 `|` l0);
      t4 <- (t4 `&` m62);
      g.[1] <- t4;
      t4 <- t1;
      t4 <- (t4 `>>` (W8.of_int 60));
      l0 <- t2;
      l0 <- (l0 `<<` (W8.of_int 4));
      t4 <- (t4 `|` l0);
      t4 <- (t4 `&` m62);
      g.[2] <- t4;
      t4 <- t2;
      t4 <- (t4 `>>` (W8.of_int 58));
      l0 <- t3;
      l0 <- (l0 `<<` (W8.of_int 6));
      t4 <- (t4 `|` l0);
      t4 <- (t4 `&` m62);
      g.[3] <- t4;
      t4 <- t3;
      t4 <- (t4 `>>` (W8.of_int 56));
      g.[4] <- t4;
      j <- 0;
      while ((j < 5)) {
        t0 <- mp.[j];
        f.[j] <- t0;
        j <- (j + 1);
      }
      d.[0] <- (W64.of_int 0);
      d.[1] <- (W64.of_int 0);
      d.[2] <- (W64.of_int 0);
      d.[3] <- (W64.of_int 0);
      d.[4] <- (W64.of_int 0);
      e.[0] <- (W64.of_int 1);
      e.[1] <- (W64.of_int 0);
      e.[2] <- (W64.of_int 0);
      e.[3] <- (W64.of_int 0);
      e.[4] <- (W64.of_int 0);
      eta_0 <- (W64.of_int (- 1));
      s_eta <- eta_0;
      while ((g_or <> (W64.of_int 0))) {
        eta_0 <- s_eta;
        t0 <- f.[0];
        t1 <- g.[0];
        (eta_0, u, v, q, r) <@ pub_sg_divsteps_62_var (eta_0, t0, t1);
        s_eta <- eta_0;
        s_q <- q;
        s_r <- r;
        nd <@ pub_sg62_update_de_one (d, e, u, v, mp);
        nf <@ pub_sg62_update_fg_one (f, g, u, v);
        q <- s_q;
        r <- s_r;
        ne <@ pub_sg62_update_de_one (d, e, q, r, mp);
        ng <@ pub_sg62_update_fg_one (f, g, q, r);
        g_or <- (W64.of_int 0);
        j <- 0;
        while ((j < 5)) {
          t0 <- nd.[j];
          d.[j] <- t0;
          t0 <- ne.[j];
          e.[j] <- t0;
          t0 <- nf.[j];
          f.[j] <- t0;
          t0 <- ng.[j];
          g.[j] <- t0;
          g_or <- (g_or `|` t0);
          j <- (j + 1);
        }
      }
      l0 <- d.[0];
      l1 <- d.[1];
      l2 <- d.[2];
      l3 <- d.[3];
      l4 <- d.[4];
      m62 <- (W64.of_int 4611686018427387903);
      mask <- l4;
      mask <- (mask `|>>` (W8.of_int 63));
      t0 <- mp.[0];
      t0 <- (t0 `&` mask);
      c <- l0;
      c <- (c + t0);
      l0 <- c;
      l0 <- (l0 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t1 <- mp.[1];
      t1 <- (t1 `&` mask);
      c <- (c + l1);
      c <- (c + t1);
      l1 <- c;
      l1 <- (l1 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t2 <- mp.[2];
      t2 <- (t2 `&` mask);
      c <- (c + l2);
      c <- (c + t2);
      l2 <- c;
      l2 <- (l2 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t3 <- mp.[3];
      t3 <- (t3 `&` mask);
      c <- (c + l3);
      c <- (c + t3);
      l3 <- c;
      l3 <- (l3 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t4 <- mp.[4];
      t4 <- (t4 `&` mask);
      l4 <- (l4 + c);
      l4 <- (l4 + t4);
      mask <- f.[4];
      mask <- (mask `|>>` (W8.of_int 63));
      nmask <- mask;
      nmask <- (invw nmask);
      c <- (W64.of_int 0);
      c <- (c - l0);
      negv <- c;
      negv <- (negv `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      l0 <- (l0 `&` nmask);
      negv <- (negv `&` mask);
      l0 <- (l0 `|` negv);
      c <- (c - l1);
      negv <- c;
      negv <- (negv `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      l1 <- (l1 `&` nmask);
      negv <- (negv `&` mask);
      l1 <- (l1 `|` negv);
      c <- (c - l2);
      negv <- c;
      negv <- (negv `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      l2 <- (l2 `&` nmask);
      negv <- (negv `&` mask);
      l2 <- (l2 `|` negv);
      c <- (c - l3);
      negv <- c;
      negv <- (negv `&` m62);
      c <- (c `|>>` (W8.of_int 63));
      l3 <- (l3 `&` nmask);
      negv <- (negv `&` mask);
      l3 <- (l3 `|` negv);
      negv <- c;
      negv <- (negv - l4);
      l4 <- (l4 `&` nmask);
      negv <- (negv `&` mask);
      l4 <- (l4 `|` negv);
      mask <- l4;
      mask <- (mask `|>>` (W8.of_int 63));
      t0 <- mp.[0];
      t0 <- (t0 `&` mask);
      c <- l0;
      c <- (c + t0);
      l0 <- c;
      l0 <- (l0 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t1 <- mp.[1];
      t1 <- (t1 `&` mask);
      c <- (c + l1);
      c <- (c + t1);
      l1 <- c;
      l1 <- (l1 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t2 <- mp.[2];
      t2 <- (t2 `&` mask);
      c <- (c + l2);
      c <- (c + t2);
      l2 <- c;
      l2 <- (l2 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t3 <- mp.[3];
      t3 <- (t3 `&` mask);
      c <- (c + l3);
      c <- (c + t3);
      l3 <- c;
      l3 <- (l3 `&` m62);
      c <- (c `>>` (W8.of_int 62));
      t4 <- mp.[4];
      t4 <- (t4 `&` mask);
      l4 <- (l4 + c);
      l4 <- (l4 + t4);
      t0 <- l1;
      t0 <- (t0 `<<` (W8.of_int 62));
      t0 <- (t0 `|` l0);
      t1 <- l1;
      t1 <- (t1 `>>` (W8.of_int 2));
      t4 <- l2;
      t4 <- (t4 `<<` (W8.of_int 60));
      t1 <- (t1 `|` t4);
      t2 <- l2;
      t2 <- (t2 `>>` (W8.of_int 4));
      t4 <- l3;
      t4 <- (t4 `<<` (W8.of_int 58));
      t2 <- (t2 `|` t4);
      t3 <- l3;
      t3 <- (t3 `>>` (W8.of_int 6));
      t4 <- l4;
      t4 <- (t4 `<<` (W8.of_int 56));
      t3 <- (t3 `|` t4);
      out_p.[0] <- t0;
      out_p.[1] <- t1;
      out_p.[2] <- t2;
      out_p.[3] <- t3;
    }
    return out_p;
  }
  proc pub_mul_shift_384 (a:W64.t Array4.t, b:W64.t Array4.t) : W64.t * W64.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var o0:W64.t;
    var o1:W64.t;
    var a0:W64.t;
    var a1:W64.t;
    var a2:W64.t;
    var a3:W64.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var bj:W64.t;
    var r:W64.t Array8.t;
    var lo:W64.t;
    var of_0:bool;
    var hi:W64.t;
    var rnd_0:W64.t;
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
    r <- witness;
    a0 <- a.[0];
    a1 <- a.[1];
    a2 <- a.[2];
    a3 <- a.[3];
    m <- a0;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    bj <- b.[0];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[1] <- aux;
    r.[0] <- aux_0;
    bj <- b.[1];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[2] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    bj <- b.[2];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    bj <- b.[3];
    (aux, aux_0) <@ mulx_u64 (m, bj);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- a1;
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[1] lo cf);
    cf <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] hi of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- a2;
    (of_0, cf,  _10,  _11,  _12, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] hi of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
     _13 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[6] zero cf);
     _14 <- aux_1;
    r.[6] <- aux;
    m <- a3;
    (of_0, cf,  _15,  _16,  _17, zero) <- (set0_64);
    bj <- b.[0];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    bj <- b.[1];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    bj <- b.[2];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] hi of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    bj <- b.[3];
    (hi, lo) <@ mulx_u64 (m, bj);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[7] hi of_0);
     _18 <- aux_1;
    r.[7] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] zero cf);
     _19 <- aux_1;
    r.[7] <- aux;
    rnd_0 <- r.[5];
    rnd_0 <- (rnd_0 `>>` (W8.of_int 63));
    o0 <- r.[6];
    o1 <- r.[7];
    (cf, o0) <- (adc_64 o0 rnd_0 false);
    ( _20, o1) <- (adc_64 o1 zero cf);
    return (o0, o1);
  }
  proc pub_mul_128x128 (a0:W64.t, a1:W64.t, b0:W64.t, b1:W64.t) : W64.t Array4.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var o:W64.t Array4.t;
    var cf:bool;
    var zero:W64.t;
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
    o <- witness;
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (aux, aux_0) <@ mulx_u64 (a0, b0);
    o.[1] <- aux;
    o.[0] <- aux_0;
    (aux, aux_0) <@ mulx_u64 (a0, b1);
    o.[2] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 o.[1] lo cf);
    cf <- aux_1;
    o.[1] <- aux;
    (aux_1, aux) <- (ADCX_64 o.[2] zero cf);
     _4 <- aux_1;
    o.[2] <- aux;
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    (hi, lo) <@ mulx_u64 (a1, b0);
    (aux_1, aux) <- (ADCX_64 o.[1] lo cf);
    cf <- aux_1;
    o.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 o.[2] hi of_0);
    of_0 <- aux_1;
    o.[2] <- aux;
    (hi, lo) <@ mulx_u64 (a1, b1);
    (aux_1, aux) <- (ADCX_64 o.[2] lo cf);
    cf <- aux_1;
    o.[2] <- aux;
    o.[3] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 o.[3] hi of_0);
     _8 <- aux_1;
    o.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 o.[3] zero cf);
     _9 <- aux_1;
    o.[3] <- aux;
    return o;
  }
  proc pub_glv_split_fn (out:W64.t Array6.t, kp:W64.t Array4.t) : W64.t Array6.t = {
    var j:int;
    var k:W64.t Array4.t;
    var sk:W64.t Array4.t;
    var sg:W64.t Array4.t;
    var c0:W64.t;
    var c1:W64.t;
    var b0:W64.t;
    var b1:W64.t;
    var p1:W64.t Array4.t;
    var sp1:W64.t Array4.t;
    var p2:W64.t Array4.t;
    var sp2:W64.t Array4.t;
    var lt:W64.t;
    var slam:W64.t Array4.t;
    var neg2:W64.t;
    var cf:bool;
    var s_neg2:W64.t;
    var sr2:W64.t Array4.t;
    var sr2out:W64.t Array4.t;
    var pr2o:W64.t Array4.t;
    var pr2:W64.t Array4.t;
    var plam:W64.t Array4.t;
    var r2:W64.t Array4.t;
    var r1:W64.t Array4.t;
    var hn:W64.t Array4.t;
    var neg1:W64.t;
    var zero4:W64.t Array4.t;
    var  _0:bool;
    var  _1:bool;
    hn <- witness;
    k <- witness;
    p1 <- witness;
    p2 <- witness;
    plam <- witness;
    pr2 <- witness;
    pr2o <- witness;
    r1 <- witness;
    r2 <- witness;
    sg <- witness;
    sk <- witness;
    slam <- witness;
    sp1 <- witness;
    sp2 <- witness;
    sr2 <- witness;
    sr2out <- witness;
    zero4 <- witness;
    j <- 0;
    while ((j < 4)) {
      k.[j] <- kp.[j];
      sk.[j] <- k.[j];
      j <- (j + 1);
    }
    sg.[0] <- (W64.of_int 16758774485344825393);
    sg.[1] <- (W64.of_int 4443515802769476223);
    sg.[2] <- (W64.of_int 16747920425669159701);
    sg.[3] <- (W64.of_int 3496713202691238861);
    (c0, c1) <@ pub_mul_shift_384 (k, sg);
    b0 <- (W64.of_int 8022177200260244675);
    b1 <- (W64.of_int 16448129721693014056);
    p1 <@ pub_mul_128x128 (c0, c1, b0, b1);
    j <- 0;
    while ((j < 4)) {
      sp1.[j] <- p1.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      k.[j] <- sk.[j];
      j <- (j + 1);
    }
    sg.[0] <- (W64.of_int 1545214808910233457);
    sg.[1] <- (W64.of_int 2455034284347819718);
    sg.[2] <- (W64.of_int 8022177200260244676);
    sg.[3] <- (W64.of_int 16448129721693014056);
    (c0, c1) <@ pub_mul_shift_384 (k, sg);
    b0 <- (W64.of_int 16747920425669159701);
    b1 <- (W64.of_int 3496713202691238861);
    p2 <@ pub_mul_128x128 (c0, c1, b0, b1);
    j <- 0;
    while ((j < 4)) {
      sp2.[j] <- p2.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      p1.[j] <- sp1.[j];
      j <- (j + 1);
    }
    lt <@ u256_lt (p1, p2);
    slam.[0] <- (W64.of_int 16069571880186789234);
    slam.[1] <- (W64.of_int 1310022930574435960);
    slam.[2] <- (W64.of_int 11900229862571533402);
    slam.[3] <- (W64.of_int 6008836872998760672);
    if ((lt <> (W64.of_int 0))) {
      neg2 <- (W64.of_int 1);
      (cf, c0) <- (sbb_64 p2.[0] p1.[0] false);
      ( _1, c1) <- (sbb_64 p2.[1] p1.[1] cf);
      s_neg2 <- neg2;
      out.[3] <- neg2;
      out.[4] <- c0;
      out.[5] <- c1;
      sr2.[0] <- c0;
      sr2.[1] <- c1;
      sr2.[2] <- (W64.of_int 0);
      sr2.[3] <- (W64.of_int 0);
    } else {
      neg2 <- (W64.of_int 0);
      (cf, c0) <- (sbb_64 p1.[0] p2.[0] false);
      ( _0, c1) <- (sbb_64 p1.[1] p2.[1] cf);
      s_neg2 <- neg2;
      out.[3] <- neg2;
      out.[4] <- c0;
      out.[5] <- c1;
      sr2.[0] <- c0;
      sr2.[1] <- c1;
      sr2.[2] <- (W64.of_int 0);
      sr2.[3] <- (W64.of_int 0);
    }
    pr2o <- sr2out;
    pr2 <- sr2;
    plam <- slam;
    pr2o <@ fn_mul_pub_fn (pr2o, pr2, plam);
    sr2out <- pr2o;
    j <- 0;
    while ((j < 4)) {
      k.[j] <- sk.[j];
      r2.[j] <- sr2out.[j];
      j <- (j + 1);
    }
    neg2 <- s_neg2;
    if ((neg2 <> (W64.of_int 0))) {
      r1 <@ fn_add_inner (k, r2);
      j <- 0;
      while ((j < 4)) {
        sp1.[j] <- r1.[j];
        j <- (j + 1);
      }
    } else {
      r1 <@ fn_sub_inner (k, r2);
      j <- 0;
      while ((j < 4)) {
        sp1.[j] <- r1.[j];
        j <- (j + 1);
      }
    }
    hn.[0] <- (W64.of_int 16134479119472337056);
    hn.[1] <- (W64.of_int 6725966010171805725);
    hn.[2] <- (W64.of_int 18446744073709551615);
    hn.[3] <- (W64.of_int 9223372036854775807);
    j <- 0;
    while ((j < 4)) {
      p1.[j] <- sp1.[j];
      j <- (j + 1);
    }
    lt <@ u256_lt (hn, p1);
    if ((lt <> (W64.of_int 0))) {
      neg1 <- (W64.of_int 1);
      zero4.[0] <- (W64.of_int 0);
      zero4.[1] <- (W64.of_int 0);
      zero4.[2] <- (W64.of_int 0);
      zero4.[3] <- (W64.of_int 0);
      p2 <@ fn_sub_inner (zero4, p1);
      out.[0] <- neg1;
      out.[1] <- p2.[0];
      out.[2] <- p2.[1];
    } else {
      neg1 <- (W64.of_int 0);
      out.[0] <- neg1;
      out.[1] <- p1.[0];
      out.[2] <- p1.[1];
    }
    return out;
  }
  proc pub_wnaf_encode_128 (out:W16.t Array132.t, k0:W64.t, k1:W64.t,
                            two_w:W64.t) : W16.t Array132.t * W64.t = {
    var i:W64.t;
    var k2:W64.t;
    var half:W64.t;
    var mask_w:W64.t;
    var zero:W64.t;
    var d_u:W64.t;
    var d16:W16.t;
    var d:W64.t;
    var add_v:W64.t;
    var cf:bool;
    var orv:W64.t;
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
    k2 <- (W64.of_int 0);
    i <- (W64.of_int 0);
    half <- two_w;
    half <- (half `>>` (W8.of_int 1));
    mask_w <- two_w;
    mask_w <- (mask_w - (W64.of_int 1));
    zero <- (W64.of_int 0);
    orv <- k0;
    orv <- (orv `|` k1);
    orv <- (orv `|` k2);
    while ((orv <> (W64.of_int 0))) {
      d_u <- k0;
      d_u <- (d_u `&` (W64.of_int 1));
      if ((d_u <> (W64.of_int 0))) {
        d_u <- k0;
        d_u <- (d_u `&` mask_w);
        if ((half \ule d_u)) {
          d <- d_u;
          d <- (d - two_w);
          d16 <- (truncateu16 d);
          out.[(W64.to_uint i)] <- d16;
          add_v <- d;
          add_v <- (- add_v);
          (cf, k0) <- (adc_64 k0 add_v false);
          (cf, k1) <- (adc_64 k1 zero cf);
          ( _0, k2) <- (adc_64 k2 zero cf);
        } else {
          d16 <- (truncateu16 d_u);
          out.[(W64.to_uint i)] <- d16;
          k0 <- (k0 - d_u);
        }
      } else {
        d16 <- (W16.of_int 0);
        out.[(W64.to_uint i)] <- d16;
      }
      ( _1,  _2,  _3,  _4,  _5, k0) <- (SHRD_64 k0 k1 (W8.of_int 1));
      ( _6,  _7,  _8,  _9,  _10, k1) <- (SHRD_64 k1 k2 (W8.of_int 1));
      k2 <- (k2 `>>` (W8.of_int 1));
      i <- (i + (W64.of_int 1));
      orv <- k0;
      orv <- (orv `|` k1);
      orv <- (orv `|` k2);
    }
    return (out, i);
  }
  proc pub_jac_dbl_body (sx:W64.t Array4.t, sy:W64.t Array4.t,
                         sz:W64.t Array4.t) : W64.t Array4.t *
                                              W64.t Array4.t * W64.t Array4.t = {
    var j:int;
    var a:W64.t Array4.t;
    var b:W64.t Array4.t;
    var sl:W64.t Array4.t;
    var sl2:W64.t Array4.t;
    var ss:W64.t Array4.t;
    var ss2:W64.t Array4.t;
    var st:W64.t Array4.t;
    a <- witness;
    b <- witness;
    sl <- witness;
    sl2 <- witness;
    ss <- witness;
    ss2 <- witness;
    st <- witness;
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx.[j];
      j <- (j + 1);
    }
    a <@ fp_sqr_lazy (a);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- a.[j];
      j <- (j + 1);
    }
    b <@ fp_half_lazy (b);
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      sl.[j] <- a.[j];
      j <- (j + 1);
    }
    a <@ fp_sqr_lazy (a);
    j <- 0;
    while ((j < 4)) {
      sl2.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sy.[j];
      j <- (j + 1);
    }
    a <@ fp_sqr_lazy (a);
    j <- 0;
    while ((j < 4)) {
      ss.[j] <- a.[j];
      j <- (j + 1);
    }
    a <@ fp_sqr_lazy (a);
    j <- 0;
    while ((j < 4)) {
      ss2.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, ss);
    j <- 0;
    while ((j < 4)) {
      st.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sy.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz);
    j <- 0;
    while ((j < 4)) {
      sz.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      b.[j] <- st.[j];
      j <- (j + 1);
    }
    b <@ fp_dbl_lazy (b);
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sl2.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      sx.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      b.[j] <- a.[j];
      a.[j] <- st.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    a <@ fp_mul_s (a, sl);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- ss2.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      sy.[j] <- a.[j];
      j <- (j + 1);
    }
    return (sx, sy, sz);
  }
  proc pub_jac_dbl_n (r:W64.t Array12.t, n:W64.t) : W64.t Array12.t = {
    var j:int;
    var sx:W64.t Array4.t;
    var sy:W64.t Array4.t;
    var sz:W64.t Array4.t;
    var s_n:W64.t;
    sx <- witness;
    sy <- witness;
    sz <- witness;
    j <- 0;
    while ((j < 4)) {
      sx.[j] <- r.[j];
      sy.[j] <- r.[(4 + j)];
      sz.[j] <- r.[(8 + j)];
      j <- (j + 1);
    }
    s_n <- n;
    (sx, sy, sz) <@ pub_jac_dbl_body (sx, sy, sz);
    n <- s_n;
    n <- (n - (W64.of_int 1));
    s_n <- n;
    while (((W64.of_int 0) \ult n)) {
      (sx, sy, sz) <@ pub_jac_dbl_body (sx, sy, sz);
      n <- s_n;
      n <- (n - (W64.of_int 1));
      s_n <- n;
    }
    j <- 0;
    while ((j < 4)) {
      r.[j] <- sx.[j];
      r.[(4 + j)] <- sy.[j];
      r.[(8 + j)] <- sz.[j];
      j <- (j + 1);
    }
    return r;
  }
  proc pub_jac_add_mixed (r:W64.t Array12.t, inf_flags:W64.t,
                          q:W64.t Array8.t, zg:W64.t Array4.t) : W64.t Array12.t *
                                                                 W64.t = {
    var inf:W64.t;
    var j:int;
    var sqx:W64.t Array4.t;
    var sqy:W64.t Array4.t;
    var szg:W64.t Array4.t;
    var zsc:W64.t;
    var sx1:W64.t Array4.t;
    var sy1:W64.t Array4.t;
    var sz1:W64.t Array4.t;
    var saz:W64.t Array4.t;
    var a3:W64.t Array4.t;
    var a1:W64.t Array4.t;
    var saz2:W64.t Array4.t;
    var b1:W64.t Array4.t;
    var sh:W64.t Array4.t;
    var hz:W64.t;
    var srr:W64.t Array4.t;
    var rz:W64.t;
    var a2:W64.t Array4.t;
    var shh:W64.t Array4.t;
    var shhh:W64.t Array4.t;
    var sv:W64.t Array4.t;
    var b2:W64.t Array4.t;
    var stmp:W64.t Array4.t;
    var one:W64.t;
    var a0:W64.t Array4.t;
    a0 <- witness;
    a1 <- witness;
    a2 <- witness;
    a3 <- witness;
    b1 <- witness;
    b2 <- witness;
    saz <- witness;
    saz2 <- witness;
    sh <- witness;
    shh <- witness;
    shhh <- witness;
    sqx <- witness;
    sqy <- witness;
    srr <- witness;
    stmp <- witness;
    sv <- witness;
    sx1 <- witness;
    sy1 <- witness;
    sz1 <- witness;
    szg <- witness;
    j <- 0;
    while ((j < 4)) {
      sqx.[j] <- q.[j];
      sqy.[j] <- q.[(4 + j)];
      szg.[j] <- zg.[j];
      j <- (j + 1);
    }
    inf <- inf_flags;
    inf <- (inf `&` (W64.of_int 1));
    zsc <- inf_flags;
    zsc <- (zsc `&` (W64.of_int 2));
    if ((inf <> (W64.of_int 0))) {
      if ((zsc <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          a0.[j] <- szg.[j];
          j <- (j + 1);
        }
        a0 <@ fp_sqr_lazy (a0);
        j <- 0;
        while ((j < 4)) {
          saz2.[j] <- a0.[j];
          j <- (j + 1);
        }
        a0 <@ fp_mul_s (a0, sqx);
        j <- 0;
        while ((j < 4)) {
          r.[j] <- a0.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          a0.[j] <- saz2.[j];
          j <- (j + 1);
        }
        a0 <@ fp_mul_s (a0, szg);
        a0 <@ fp_mul_s (a0, sqy);
        j <- 0;
        while ((j < 4)) {
          r.[(4 + j)] <- a0.[j];
          j <- (j + 1);
        }
      } else {
        j <- 0;
        while ((j < 4)) {
          r.[j] <- sqx.[j];
          r.[(4 + j)] <- sqy.[j];
          j <- (j + 1);
        }
      }
      r.[8] <- (W64.of_int 1);
      r.[9] <- (W64.of_int 0);
      r.[10] <- (W64.of_int 0);
      r.[11] <- (W64.of_int 0);
      inf <- (W64.of_int 0);
    } else {
      j <- 0;
      while ((j < 4)) {
        sx1.[j] <- r.[j];
        sy1.[j] <- r.[(4 + j)];
        sz1.[j] <- r.[(8 + j)];
        j <- (j + 1);
      }
      if ((zsc <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          a3.[j] <- sz1.[j];
          j <- (j + 1);
        }
        a3 <@ fp_mul_s (a3, szg);
        j <- 0;
        while ((j < 4)) {
          saz.[j] <- a3.[j];
          j <- (j + 1);
        }
      } else {
        j <- 0;
        while ((j < 4)) {
          saz.[j] <- sz1.[j];
          j <- (j + 1);
        }
      }
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- saz.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sqr_lazy (a1);
      j <- 0;
      while ((j < 4)) {
        saz2.[j] <- a1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_mul_s (a1, sqx);
      j <- 0;
      while ((j < 4)) {
        b1.[j] <- sx1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        sh.[j] <- a1.[j];
        j <- (j + 1);
      }
      hz <@ fp_is_zero (a1);
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- saz.[j];
        j <- (j + 1);
      }
      a1 <@ fp_mul_s (a1, saz2);
      a1 <@ fp_mul_s (a1, sqy);
      j <- 0;
      while ((j < 4)) {
        b1.[j] <- sy1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        srr.[j] <- a1.[j];
        j <- (j + 1);
      }
      rz <@ fp_is_zero (a1);
      if ((hz = (W64.of_int 0))) {
        if ((rz = (W64.of_int 0))) {
          one <- (W64.of_int 1);
          r <@ pub_jac_dbl_n (r, one);
        } else {
          r.[0] <- (W64.of_int 0);
          r.[1] <- (W64.of_int 0);
          r.[2] <- (W64.of_int 0);
          r.[3] <- (W64.of_int 0);
          r.[4] <- (W64.of_int 1);
          r.[5] <- (W64.of_int 0);
          r.[6] <- (W64.of_int 0);
          r.[7] <- (W64.of_int 0);
          r.[8] <- (W64.of_int 0);
          r.[9] <- (W64.of_int 0);
          r.[10] <- (W64.of_int 0);
          r.[11] <- (W64.of_int 0);
          inf <- (W64.of_int 1);
        }
      } else {
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- sh.[j];
          j <- (j + 1);
        }
        a2 <@ fp_sqr_lazy (a2);
        j <- 0;
        while ((j < 4)) {
          shh.[j] <- a2.[j];
          j <- (j + 1);
        }
        a2 <@ fp_mul_s (a2, sh);
        j <- 0;
        while ((j < 4)) {
          shhh.[j] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- sx1.[j];
          j <- (j + 1);
        }
        a2 <@ fp_mul_s (a2, shh);
        j <- 0;
        while ((j < 4)) {
          sv.[j] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- sz1.[j];
          j <- (j + 1);
        }
        a2 <@ fp_mul_s (a2, sh);
        j <- 0;
        while ((j < 4)) {
          r.[(8 + j)] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- srr.[j];
          j <- (j + 1);
        }
        a2 <@ fp_sqr_lazy (a2);
        j <- 0;
        while ((j < 4)) {
          b2.[j] <- shhh.[j];
          j <- (j + 1);
        }
        a2 <@ fp_sub_lazy (a2, b2);
        j <- 0;
        while ((j < 4)) {
          b2.[j] <- sv.[j];
          j <- (j + 1);
        }
        b2 <@ fp_dbl_lazy (b2);
        a2 <@ fp_sub_lazy (a2, b2);
        j <- 0;
        while ((j < 4)) {
          r.[j] <- a2.[j];
          stmp.[j] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          b2.[j] <- stmp.[j];
          a2.[j] <- sv.[j];
          j <- (j + 1);
        }
        a2 <@ fp_sub_lazy (a2, b2);
        a2 <@ fp_mul_s (a2, srr);
        j <- 0;
        while ((j < 4)) {
          stmp.[j] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- sy1.[j];
          j <- (j + 1);
        }
        a2 <@ fp_mul_s (a2, shhh);
        j <- 0;
        while ((j < 4)) {
          b2.[j] <- a2.[j];
          a2.[j] <- stmp.[j];
          j <- (j + 1);
        }
        a2 <@ fp_sub_lazy (a2, b2);
        j <- 0;
        while ((j < 4)) {
          r.[(4 + j)] <- a2.[j];
          j <- (j + 1);
        }
      }
    }
    return (r, inf);
  }
  proc pub_coz_fwd_step (coz:W64.t Array28.t, update_d:W64.t) : W64.t Array28.t *
                                                                W64.t = {
    var ok:W64.t;
    var s_upd:W64.t;
    var j:int;
    var spx:W64.t Array4.t;
    var spy:W64.t Array4.t;
    var sdx:W64.t Array4.t;
    var sdy:W64.t Array4.t;
    var a0:W64.t Array4.t;
    var b0:W64.t Array4.t;
    var sh:W64.t Array4.t;
    var hz:W64.t;
    var a1:W64.t Array4.t;
    var b1:W64.t Array4.t;
    var srr:W64.t Array4.t;
    var shh:W64.t Array4.t;
    var pa:W64.t Array4.t;
    var one:W64.t;
    var shhh:W64.t Array4.t;
    var pb:W64.t Array4.t;
    var su1:W64.t Array4.t;
    var ss1:W64.t Array4.t;
    var stmp:W64.t Array4.t;
    var upd:W64.t;
    var a2:W64.t Array4.t;
    var b2:W64.t Array4.t;
    a0 <- witness;
    a1 <- witness;
    a2 <- witness;
    b0 <- witness;
    b1 <- witness;
    b2 <- witness;
    pa <- witness;
    pb <- witness;
    sdx <- witness;
    sdy <- witness;
    sh <- witness;
    shh <- witness;
    shhh <- witness;
    spx <- witness;
    spy <- witness;
    srr <- witness;
    ss1 <- witness;
    stmp <- witness;
    su1 <- witness;
    s_upd <- update_d;
    j <- 0;
    while ((j < 4)) {
      spx.[j] <- coz.[j];
      spy.[j] <- coz.[(4 + j)];
      sdx.[j] <- coz.[(8 + j)];
      sdy.[j] <- coz.[(12 + j)];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a0.[j] <- sdx.[j];
      b0.[j] <- spx.[j];
      j <- (j + 1);
    }
    a0 <@ fp_sub_lazy (a0, b0);
    j <- 0;
    while ((j < 4)) {
      sh.[j] <- a0.[j];
      j <- (j + 1);
    }
    hz <@ fp_is_zero (a0);
    if ((hz = (W64.of_int 0))) {
      ok <- (W64.of_int 0);
    } else {
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- sdy.[j];
        b1.[j] <- spy.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        srr.[j] <- a1.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        shh.[j] <- sh.[j];
        j <- (j + 1);
      }
      pa <- shh;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      shh <- pa;
      j <- 0;
      while ((j < 4)) {
        shhh.[j] <- shh.[j];
        j <- (j + 1);
      }
      pa <- shhh;
      pb <- sh;
      pa <@ fp_mul_pub_fn (pa, pb);
      shhh <- pa;
      j <- 0;
      while ((j < 4)) {
        su1.[j] <- spx.[j];
        j <- (j + 1);
      }
      pa <- su1;
      pb <- shh;
      pa <@ fp_mul_pub_fn (pa, pb);
      su1 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[(20 + j)] <- su1.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        ss1.[j] <- spy.[j];
        j <- (j + 1);
      }
      pa <- ss1;
      pb <- shhh;
      pa <@ fp_mul_pub_fn (pa, pb);
      ss1 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[(24 + j)] <- ss1.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        stmp.[j] <- srr.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- shhh.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        b1.[j] <- su1.[j];
        j <- (j + 1);
      }
      b1 <@ fp_dbl_lazy (b1);
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        spx.[j] <- a1.[j];
        coz.[j] <- a1.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        b1.[j] <- spx.[j];
        a1.[j] <- su1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        stmp.[j] <- a1.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      pb <- srr;
      pa <@ fp_mul_pub_fn (pa, pb);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- ss1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        coz.[(4 + j)] <- a1.[j];
        coz.[(16 + j)] <- sh.[j];
        j <- (j + 1);
      }
      upd <- s_upd;
      if ((upd <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          a2.[j] <- su1.[j];
          b2.[j] <- shhh.[j];
          j <- (j + 1);
        }
        a2 <@ fp_add_lazy (a2, b2);
        j <- 0;
        while ((j < 4)) {
          coz.[(8 + j)] <- a2.[j];
          j <- (j + 1);
        }
        j <- 0;
        while ((j < 4)) {
          stmp.[j] <- sdy.[j];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- shhh;
        pa <@ fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        j <- 0;
        while ((j < 4)) {
          coz.[(12 + j)] <- stmp.[j];
          j <- (j + 1);
        }
      } else {
        
      }
      ok <- (W64.of_int 1);
    }
    return (coz, ok);
  }
  proc pub_build_q_globalz_8 (qtbl:W64.t Array68.t, q0:W64.t Array8.t) : 
  W64.t Array68.t * W64.t = {
    var ok:W64.t;
    var j:int;
    var sqx:W64.t Array4.t;
    var sqy:W64.t Array4.t;
    var a0:W64.t Array4.t;
    var hz:W64.t;
    var szg:W64.t Array4.t;
    var stmp:W64.t Array4.t;
    var pa:W64.t Array4.t;
    var one:W64.t;
    var a1:W64.t Array4.t;
    var b1:W64.t Array4.t;
    var sh:W64.t Array4.t;
    var srr:W64.t Array4.t;
    var sz2:W64.t Array4.t;
    var ss1:W64.t Array4.t;
    var coz:W64.t Array28.t;
    var st6:W64.t Array4.t;
    var pb:W64.t Array4.t;
    var ii:W64.t;
    var s_ii:W64.t;
    var upd:W64.t;
    var pcoz:W64.t Array28.t;
    var idx:W64.t;
    var rzr:W64.t Array32.t;
    var kk:W64.t;
    var s_kk:W64.t;
    var sz3:W64.t Array4.t;
    a0 <- witness;
    a1 <- witness;
    b1 <- witness;
    coz <- witness;
    pa <- witness;
    pb <- witness;
    pcoz <- witness;
    rzr <- witness;
    sh <- witness;
    sqx <- witness;
    sqy <- witness;
    srr <- witness;
    ss1 <- witness;
    st6 <- witness;
    stmp <- witness;
    sz2 <- witness;
    sz3 <- witness;
    szg <- witness;
    j <- 0;
    while ((j < 4)) {
      sqx.[j] <- q0.[j];
      sqy.[j] <- q0.[(4 + j)];
      a0.[j] <- sqy.[j];
      j <- (j + 1);
    }
    hz <@ fp_is_zero (a0);
    if ((hz = (W64.of_int 0))) {
      ok <- (W64.of_int 0);
    } else {
      j <- 0;
      while ((j < 4)) {
        szg.[j] <- sqy.[j];
        stmp.[j] <- sqx.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- stmp.[j];
        j <- (j + 1);
      }
      b1 <@ fp_half_lazy (b1);
      a1 <@ fp_add_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        sh.[j] <- a1.[j];
        srr.[j] <- a1.[j];
        j <- (j + 1);
      }
      pa <- srr;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      srr <- pa;
      j <- 0;
      while ((j < 4)) {
        sz2.[j] <- sqy.[j];
        j <- (j + 1);
      }
      pa <- sz2;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      sz2 <- pa;
      j <- 0;
      while ((j < 4)) {
        ss1.[j] <- sz2.[j];
        j <- (j + 1);
      }
      pa <- ss1;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      ss1 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[(4 + j)] <- ss1.[j];
        st6.[j] <- sqx.[j];
        j <- (j + 1);
      }
      pa <- st6;
      pb <- sz2;
      pa <@ fp_mul_pub_fn (pa, pb);
      st6 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[j] <- st6.[j];
        b1.[j] <- st6.[j];
        a1.[j] <- srr.[j];
        j <- (j + 1);
      }
      b1 <@ fp_dbl_lazy (b1);
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        coz.[(8 + j)] <- a1.[j];
        b1.[j] <- a1.[j];
        a1.[j] <- st6.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        stmp.[j] <- a1.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      pb <- sh;
      pa <@ fp_mul_pub_fn (pa, pb);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- ss1.[j];
        j <- (j + 1);
      }
      a1 <@ fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        coz.[(12 + j)] <- a1.[j];
        j <- (j + 1);
      }
      ii <- (W64.of_int 1);
      s_ii <- ii;
      pcoz <- coz;
      ii <- s_ii;
      if ((ii \ult (W64.of_int 7))) {
        upd <- (W64.of_int 1);
      } else {
        upd <- (W64.of_int 0);
      }
      (pcoz, ok) <@ pub_coz_fwd_step (pcoz, upd);
      coz <- pcoz;
      if ((ok <> (W64.of_int 0))) {
        ii <- s_ii;
        if ((ii = (W64.of_int 1))) {
          j <- 0;
          while ((j < 4)) {
            qtbl.[j] <- coz.[(20 + j)];
            qtbl.[(32 + j)] <- coz.[(24 + j)];
            j <- (j + 1);
          }
        } else {
          
        }
        idx <- ii;
        idx <- (idx `<<` (W8.of_int 2));
        j <- 0;
        while ((j < 4)) {
          qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[j];
          qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
          coz.[(4 + j)];
          rzr.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[(16 + j)];
          j <- (j + 1);
        }
        ii <- (ii + (W64.of_int 1));
        s_ii <- ii;
        if ((ii \ult (W64.of_int 8))) {
          upd <- (W64.of_int 1);
        } else {
          upd <- (W64.of_int 0);
        }
      } else {
        upd <- (W64.of_int 0);
      }
      while ((upd <> (W64.of_int 0))) {
        pcoz <- coz;
        ii <- s_ii;
        if ((ii \ult (W64.of_int 7))) {
          upd <- (W64.of_int 1);
        } else {
          upd <- (W64.of_int 0);
        }
        (pcoz, ok) <@ pub_coz_fwd_step (pcoz, upd);
        coz <- pcoz;
        if ((ok <> (W64.of_int 0))) {
          ii <- s_ii;
          if ((ii = (W64.of_int 1))) {
            j <- 0;
            while ((j < 4)) {
              qtbl.[j] <- coz.[(20 + j)];
              qtbl.[(32 + j)] <- coz.[(24 + j)];
              j <- (j + 1);
            }
          } else {
            
          }
          idx <- ii;
          idx <- (idx `<<` (W8.of_int 2));
          j <- 0;
          while ((j < 4)) {
            qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[j];
            qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
            coz.[(4 + j)];
            rzr.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[(16 + j)];
            j <- (j + 1);
          }
          ii <- (ii + (W64.of_int 1));
          s_ii <- ii;
          if ((ii \ult (W64.of_int 8))) {
            upd <- (W64.of_int 1);
          } else {
            upd <- (W64.of_int 0);
          }
        } else {
          upd <- (W64.of_int 0);
        }
      }
      if ((ok <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          sh.[j] <- rzr.[(28 + j)];
          j <- (j + 1);
        }
        kk <- (W64.of_int 6);
        s_kk <- kk;
        j <- 0;
        while ((j < 4)) {
          sz2.[j] <- sh.[j];
          j <- (j + 1);
        }
        pa <- sz2;
        one <- (W64.of_int 1);
        pa <@ fp_sqr_n_pub (pa, one);
        sz2 <- pa;
        j <- 0;
        while ((j < 4)) {
          sz3.[j] <- sz2.[j];
          j <- (j + 1);
        }
        pa <- sz3;
        pb <- sh;
        pa <@ fp_mul_pub_fn (pa, pb);
        sz3 <- pa;
        kk <- s_kk;
        idx <- kk;
        idx <- (idx `<<` (W8.of_int 2));
        j <- 0;
        while ((j < 4)) {
          stmp.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz2;
        pa <@ fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        kk <- s_kk;
        idx <- kk;
        idx <- (idx `<<` (W8.of_int 2));
        j <- 0;
        while ((j < 4)) {
          qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- stmp.[j];
          stmp.[j] <-
          qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz3;
        pa <@ fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        kk <- s_kk;
        idx <- kk;
        idx <- (idx `<<` (W8.of_int 2));
        j <- 0;
        while ((j < 4)) {
          qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
          stmp.[j];
          j <- (j + 1);
        }
        if (((W64.of_int 1) \ult kk)) {
          j <- 0;
          while ((j < 4)) {
            st6.[j] <- rzr.[(W64.to_uint (idx + (W64.of_int j)))];
            j <- (j + 1);
          }
          pa <- sh;
          pb <- st6;
          pa <@ fp_mul_pub_fn (pa, pb);
          sh <- pa;
        } else {
          
        }
        kk <- s_kk;
        kk <- (kk - (W64.of_int 1));
        s_kk <- kk;
        while (((W64.of_int 0) \ult kk)) {
          j <- 0;
          while ((j < 4)) {
            sz2.[j] <- sh.[j];
            j <- (j + 1);
          }
          pa <- sz2;
          one <- (W64.of_int 1);
          pa <@ fp_sqr_n_pub (pa, one);
          sz2 <- pa;
          j <- 0;
          while ((j < 4)) {
            sz3.[j] <- sz2.[j];
            j <- (j + 1);
          }
          pa <- sz3;
          pb <- sh;
          pa <@ fp_mul_pub_fn (pa, pb);
          sz3 <- pa;
          kk <- s_kk;
          idx <- kk;
          idx <- (idx `<<` (W8.of_int 2));
          j <- 0;
          while ((j < 4)) {
            stmp.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
            j <- (j + 1);
          }
          pa <- stmp;
          pb <- sz2;
          pa <@ fp_mul_pub_fn (pa, pb);
          stmp <- pa;
          kk <- s_kk;
          idx <- kk;
          idx <- (idx `<<` (W8.of_int 2));
          j <- 0;
          while ((j < 4)) {
            qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- stmp.[j];
            stmp.[j] <-
            qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
            j <- (j + 1);
          }
          pa <- stmp;
          pb <- sz3;
          pa <@ fp_mul_pub_fn (pa, pb);
          stmp <- pa;
          kk <- s_kk;
          idx <- kk;
          idx <- (idx `<<` (W8.of_int 2));
          j <- 0;
          while ((j < 4)) {
            qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
            stmp.[j];
            j <- (j + 1);
          }
          if (((W64.of_int 1) \ult kk)) {
            j <- 0;
            while ((j < 4)) {
              st6.[j] <- rzr.[(W64.to_uint (idx + (W64.of_int j)))];
              j <- (j + 1);
            }
            pa <- sh;
            pb <- st6;
            pa <@ fp_mul_pub_fn (pa, pb);
            sh <- pa;
          } else {
            
          }
          kk <- s_kk;
          kk <- (kk - (W64.of_int 1));
          s_kk <- kk;
        }
        j <- 0;
        while ((j < 4)) {
          stmp.[j] <- qtbl.[j];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz2;
        pa <@ fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[j] <- stmp.[j];
          stmp.[j] <- qtbl.[(32 + j)];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz3;
        pa <@ fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[(32 + j)] <- stmp.[j];
          st6.[j] <- rzr.[(4 + j)];
          j <- (j + 1);
        }
        pa <- sh;
        pb <- st6;
        pa <@ fp_mul_pub_fn (pa, pb);
        pb <- szg;
        pa <@ fp_mul_pub_fn (pa, pb);
        sh <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[(64 + j)] <- sh.[j];
          j <- (j + 1);
        }
      } else {
        
      }
    }
    return (qtbl, ok);
  }
  proc pub_point_is_valid_fn (qxy:W64.t Array8.t) : W64.t = {
    var ok:W64.t;
    var p_lim:W64.t Array4.t;
    var j:int;
    var a0:W64.t Array4.t;
    var sqx:W64.t Array4.t;
    var lt1:W64.t;
    var sqy:W64.t Array4.t;
    var lt2:W64.t;
    var pa:W64.t Array4.t;
    var one:W64.t;
    var stmp:W64.t Array4.t;
    var pb:W64.t Array4.t;
    var a1:W64.t Array4.t;
    var b:W64.t Array4.t;
    var seven:W64.t Array4.t;
    var diff:W64.t;
    a0 <- witness;
    a1 <- witness;
    b <- witness;
    p_lim <- witness;
    pa <- witness;
    pb <- witness;
    seven <- witness;
    sqx <- witness;
    sqy <- witness;
    stmp <- witness;
    p_lim.[0] <- (W64.of_int 18446744069414583343);
    p_lim.[1] <- (W64.of_int 18446744073709551615);
    p_lim.[2] <- (W64.of_int 18446744073709551615);
    p_lim.[3] <- (W64.of_int 18446744073709551615);
    j <- 0;
    while ((j < 4)) {
      a0.[j] <- qxy.[j];
      sqx.[j] <- a0.[j];
      j <- (j + 1);
    }
    lt1 <@ u256_lt (a0, p_lim);
    j <- 0;
    while ((j < 4)) {
      a0.[j] <- qxy.[(4 + j)];
      sqy.[j] <- a0.[j];
      j <- (j + 1);
    }
    lt2 <@ u256_lt (a0, p_lim);
    ok <- lt1;
    ok <- (ok `&` lt2);
    if ((ok <> (W64.of_int 0))) {
      pa <- sqy;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      sqy <- pa;
      j <- 0;
      while ((j < 4)) {
        stmp.[j] <- sqx.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      one <- (W64.of_int 1);
      pa <@ fp_sqr_n_pub (pa, one);
      pb <- sqx;
      pa <@ fp_mul_pub_fn (pa, pb);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b.[j] <- sqy.[j];
        j <- (j + 1);
      }
      seven.[0] <- (W64.of_int 7);
      seven.[1] <- (W64.of_int 0);
      seven.[2] <- (W64.of_int 0);
      seven.[3] <- (W64.of_int 0);
      a1 <@ fp_add_lazy (a1, seven);
      diff <@ fp_eq (a1, b);
      if ((diff = (W64.of_int 0))) {
        ok <- (W64.of_int 1);
      } else {
        ok <- (W64.of_int 0);
      }
    } else {
      
    }
    return ok;
  }
  proc pub_verify_linear_comb_fn (res_0:W64.t Array12.t, u1_p:W64.t Array4.t,
                                  u2_p:W64.t Array4.t, q_p:W64.t Array8.t,
                                  g_tbl:W64.t) : W64.t Array12.t * W64.t = {
    var inf:W64.t;
    var s_gtbl:W64.t;
    var j:int;
    var su2_loc:W64.t Array4.t;
    var sq_copy:W64.t Array8.t;
    var glv1:W64.t Array6.t;
    var pglv:W64.t Array6.t;
    var s_neg1:W64.t;
    var s_neg2:W64.t;
    var k0:W64.t;
    var k1:W64.t;
    var tw:W64.t;
    var w1:W16.t Array132.t;
    var pw:W16.t Array132.t;
    var l:W64.t;
    var s_l1:W64.t;
    var w2:W16.t Array132.t;
    var s_l2:W64.t;
    var glv2:W64.t Array6.t;
    var pu_tmp:W64.t Array4.t;
    var s_neg3:W64.t;
    var s_neg4:W64.t;
    var w3:W16.t Array132.t;
    var s_l3:W64.t;
    var w4:W16.t Array132.t;
    var s_l4:W64.t;
    var max_len:W64.t;
    var s_max:W64.t;
    var z16:W16.t;
    var z_global:W64.t Array4.t;
    var s_inf:W64.t;
    var qtbl:W64.t Array68.t;
    var pqtbl:W64.t Array68.t;
    var pq0:W64.t Array8.t;
    var ok:W64.t;
    var sbeta:W64.t Array4.t;
    var idx:W64.t;
    var s_bit:W64.t;
    var aphi:W64.t Array4.t;
    var phiq_x:W64.t Array32.t;
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var gp:W64.t;
    var ag3:W64.t Array4.t;
    var pt_buf:W64.t Array8.t;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var ag4:W64.t Array4.t;
    var aq1:W64.t Array4.t;
    var aq2:W64.t Array4.t;
    var dbls:W64.t;
    var orw:W64.t;
    var azf:W64.t Array4.t;
    var ag1:W64.t Array4.t;
    var ag2:W64.t Array4.t;
    ag1 <- witness;
    ag2 <- witness;
    ag3 <- witness;
    ag4 <- witness;
    aphi <- witness;
    aq1 <- witness;
    aq2 <- witness;
    azf <- witness;
    glv1 <- witness;
    glv2 <- witness;
    pglv <- witness;
    phiq_x <- witness;
    ppt <- witness;
    pq0 <- witness;
    pqtbl <- witness;
    pt_buf <- witness;
    pu_tmp <- witness;
    pw <- witness;
    pzg <- witness;
    qtbl <- witness;
    sbeta <- witness;
    sq_copy <- witness;
    su2_loc <- witness;
    w1 <- witness;
    w2 <- witness;
    w3 <- witness;
    w4 <- witness;
    z_global <- witness;
    s_gtbl <- g_tbl;
    j <- 0;
    while ((j < 4)) {
      su2_loc.[j] <- u2_p.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 8)) {
      sq_copy.[j] <- q_p.[j];
      j <- (j + 1);
    }
    pglv <- glv1;
    pglv <@ pub_glv_split_fn (pglv, u1_p);
    s_neg1 <- pglv.[0];
    s_neg2 <- pglv.[3];
    k0 <- pglv.[1];
    k1 <- pglv.[2];
    tw <- (W64.of_int 8192);
    pw <- w1;
    (pw, l) <@ pub_wnaf_encode_128 (pw, k0, k1, tw);
    w1 <- pw;
    s_l1 <- l;
    k0 <- pglv.[4];
    k1 <- pglv.[5];
    tw <- (W64.of_int 8192);
    pw <- w2;
    (pw, l) <@ pub_wnaf_encode_128 (pw, k0, k1, tw);
    w2 <- pw;
    s_l2 <- l;
    pglv <- glv2;
    pu_tmp <- su2_loc;
    pglv <@ pub_glv_split_fn (pglv, pu_tmp);
    s_neg3 <- pglv.[0];
    s_neg4 <- pglv.[3];
    k0 <- pglv.[1];
    k1 <- pglv.[2];
    tw <- (W64.of_int 32);
    pw <- w3;
    (pw, l) <@ pub_wnaf_encode_128 (pw, k0, k1, tw);
    w3 <- pw;
    s_l3 <- l;
    k0 <- pglv.[4];
    k1 <- pglv.[5];
    tw <- (W64.of_int 32);
    pw <- w4;
    (pw, l) <@ pub_wnaf_encode_128 (pw, k0, k1, tw);
    w4 <- pw;
    s_l4 <- l;
    max_len <- s_l1;
    l <- s_l2;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
      
    }
    l <- s_l3;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
      
    }
    l <- s_l4;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
      
    }
    s_max <- max_len;
    z16 <- (W16.of_int 0);
    l <- s_l1;
    while ((l \ult max_len)) {
      w1.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l2;
    while ((l \ult max_len)) {
      w2.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l3;
    while ((l \ult max_len)) {
      w3.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l4;
    while ((l \ult max_len)) {
      w4.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    z_global.[0] <- (W64.of_int 1);
    z_global.[1] <- (W64.of_int 0);
    z_global.[2] <- (W64.of_int 0);
    z_global.[3] <- (W64.of_int 0);
    res_0.[0] <- (W64.of_int 0);
    res_0.[1] <- (W64.of_int 0);
    res_0.[2] <- (W64.of_int 0);
    res_0.[3] <- (W64.of_int 0);
    res_0.[4] <- (W64.of_int 1);
    res_0.[5] <- (W64.of_int 0);
    res_0.[6] <- (W64.of_int 0);
    res_0.[7] <- (W64.of_int 0);
    res_0.[8] <- (W64.of_int 0);
    res_0.[9] <- (W64.of_int 0);
    res_0.[10] <- (W64.of_int 0);
    res_0.[11] <- (W64.of_int 0);
    inf <- (W64.of_int 1);
    s_inf <- inf;
    if (((W64.of_int 0) \ult max_len)) {
      l <- s_l3;
      l <- (l `|` s_l4);
      if ((l = (W64.of_int 0))) {
        bit <- max_len;
        bit <- (bit - (W64.of_int 1));
        s_bit <- bit;
        bit <- s_bit;
        d <- (sigextu64 w1.[(W64.to_uint bit)]);
        if ((d <> (W64.of_int 0))) {
          eff_neg <- s_neg1;
          if ((d \slt (W64.of_int 0))) {
            eff_neg <- (eff_neg `^` (W64.of_int 1));
            d <- (- d);
          } else {
            
          }
          idx <- d;
          idx <- (idx - (W64.of_int 1));
          idx <- (idx `>>` (W8.of_int 1));
          idx <- (idx `<<` (W8.of_int 6));
          gp <- s_gtbl;
          gp <- (gp + idx);
          j <- 0;
          while ((j < 4)) {
            ag1.[j] <-
            (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
            pt_buf.[j] <- ag1.[j];
            j <- (j + 1);
          }
          j <- 0;
          while ((j < 4)) {
            ag1.[j] <-
            (loadW64 Glob.mem
            (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
            j <- (j + 1);
          }
          ag1 <@ fp_cneg_canon (ag1, eff_neg);
          j <- 0;
          while ((j < 4)) {
            pt_buf.[(4 + j)] <- ag1.[j];
            j <- (j + 1);
          }
          ppt <- pt_buf;
          pzg <- z_global;
          inf <- s_inf;
          (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
          s_inf <- inf;
        } else {
          
        }
        bit <- s_bit;
        d <- (sigextu64 w2.[(W64.to_uint bit)]);
        if ((d <> (W64.of_int 0))) {
          eff_neg <- s_neg2;
          if ((d \slt (W64.of_int 0))) {
            eff_neg <- (eff_neg `^` (W64.of_int 1));
            d <- (- d);
          } else {
            
          }
          idx <- d;
          idx <- (idx - (W64.of_int 1));
          idx <- (idx `>>` (W8.of_int 1));
          gp <- idx;
          gp <- (gp `<<` (W8.of_int 5));
          gp <- (gp + (W64.of_int 131072));
          gp <- (gp + s_gtbl);
          j <- 0;
          while ((j < 4)) {
            ag2.[j] <-
            (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
            pt_buf.[j] <- ag2.[j];
            j <- (j + 1);
          }
          gp <- idx;
          gp <- (gp `<<` (W8.of_int 6));
          gp <- (gp + s_gtbl);
          j <- 0;
          while ((j < 4)) {
            ag2.[j] <-
            (loadW64 Glob.mem
            (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
            j <- (j + 1);
          }
          ag2 <@ fp_cneg_canon (ag2, eff_neg);
          j <- 0;
          while ((j < 4)) {
            pt_buf.[(4 + j)] <- ag2.[j];
            j <- (j + 1);
          }
          ppt <- pt_buf;
          pzg <- z_global;
          inf <- s_inf;
          (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
          s_inf <- inf;
        } else {
          
        }
        bit <- s_bit;
        if (((W64.of_int 0) \ult bit)) {
          dbls <- (W64.of_int 0);
          bit <- (bit - (W64.of_int 1));
          dbls <- (dbls + (W64.of_int 1));
          orw <- (sigextu64 w1.[(W64.to_uint bit)]);
          l <- (sigextu64 w2.[(W64.to_uint bit)]);
          orw <- (orw `|` l);
          if ((orw = (W64.of_int 0))) {
            l <- bit;
          } else {
            l <- (W64.of_int 0);
          }
          while (((W64.of_int 0) \ult l)) {
            bit <- (bit - (W64.of_int 1));
            dbls <- (dbls + (W64.of_int 1));
            orw <- (sigextu64 w1.[(W64.to_uint bit)]);
            l <- (sigextu64 w2.[(W64.to_uint bit)]);
            orw <- (orw `|` l);
            if ((orw = (W64.of_int 0))) {
              l <- bit;
            } else {
              l <- (W64.of_int 0);
            }
          }
          s_bit <- bit;
          inf <- s_inf;
          if ((inf = (W64.of_int 0))) {
            res_0 <@ pub_jac_dbl_n (res_0, dbls);
          } else {
            
          }
          bit <- (W64.of_int 1);
        } else {
          bit <- (W64.of_int 0);
        }
        while ((bit <> (W64.of_int 0))) {
          bit <- s_bit;
          d <- (sigextu64 w1.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg1;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            idx <- (idx `<<` (W8.of_int 6));
            gp <- s_gtbl;
            gp <- (gp + idx);
            j <- 0;
            while ((j < 4)) {
              ag1.[j] <-
              (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
              pt_buf.[j] <- ag1.[j];
              j <- (j + 1);
            }
            j <- 0;
            while ((j < 4)) {
              ag1.[j] <-
              (loadW64 Glob.mem
              (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
              j <- (j + 1);
            }
            ag1 <@ fp_cneg_canon (ag1, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- ag1.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          d <- (sigextu64 w2.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg2;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            gp <- idx;
            gp <- (gp `<<` (W8.of_int 5));
            gp <- (gp + (W64.of_int 131072));
            gp <- (gp + s_gtbl);
            j <- 0;
            while ((j < 4)) {
              ag2.[j] <-
              (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
              pt_buf.[j] <- ag2.[j];
              j <- (j + 1);
            }
            gp <- idx;
            gp <- (gp `<<` (W8.of_int 6));
            gp <- (gp + s_gtbl);
            j <- 0;
            while ((j < 4)) {
              ag2.[j] <-
              (loadW64 Glob.mem
              (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
              j <- (j + 1);
            }
            ag2 <@ fp_cneg_canon (ag2, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- ag2.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          if (((W64.of_int 0) \ult bit)) {
            dbls <- (W64.of_int 0);
            bit <- (bit - (W64.of_int 1));
            dbls <- (dbls + (W64.of_int 1));
            orw <- (sigextu64 w1.[(W64.to_uint bit)]);
            l <- (sigextu64 w2.[(W64.to_uint bit)]);
            orw <- (orw `|` l);
            if ((orw = (W64.of_int 0))) {
              l <- bit;
            } else {
              l <- (W64.of_int 0);
            }
            while (((W64.of_int 0) \ult l)) {
              bit <- (bit - (W64.of_int 1));
              dbls <- (dbls + (W64.of_int 1));
              orw <- (sigextu64 w1.[(W64.to_uint bit)]);
              l <- (sigextu64 w2.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              if ((orw = (W64.of_int 0))) {
                l <- bit;
              } else {
                l <- (W64.of_int 0);
              }
            }
            s_bit <- bit;
            inf <- s_inf;
            if ((inf = (W64.of_int 0))) {
              res_0 <@ pub_jac_dbl_n (res_0, dbls);
            } else {
              
            }
            bit <- (W64.of_int 1);
          } else {
            bit <- (W64.of_int 0);
          }
        }
      } else {
        pqtbl <- qtbl;
        pq0 <- sq_copy;
        (pqtbl, ok) <@ pub_build_q_globalz_8 (pqtbl, pq0);
        qtbl <- pqtbl;
        if ((ok <> (W64.of_int 0))) {
          j <- 0;
          while ((j < 4)) {
            z_global.[j] <- qtbl.[(64 + j)];
            j <- (j + 1);
          }
          l <- s_l4;
          if ((l <> (W64.of_int 0))) {
            sbeta.[0] <- (W64.of_int 13923278643952681454);
            sbeta.[1] <- (W64.of_int 11308619431505398165);
            sbeta.[2] <- (W64.of_int 7954561588662645993);
            sbeta.[3] <- (W64.of_int 8856726876819556112);
            idx <- (W64.of_int 0);
            s_bit <- idx;
            idx <- s_bit;
            j <- 0;
            while ((j < 4)) {
              aphi.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
              j <- (j + 1);
            }
            aphi <@ fp_mul_s (aphi, sbeta);
            idx <- s_bit;
            j <- 0;
            while ((j < 4)) {
              phiq_x.[(W64.to_uint (idx + (W64.of_int j)))] <- aphi.[j];
              j <- (j + 1);
            }
            idx <- (idx + (W64.of_int 4));
            s_bit <- idx;
            while ((idx \ult (W64.of_int 32))) {
              idx <- s_bit;
              j <- 0;
              while ((j < 4)) {
                aphi.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
                j <- (j + 1);
              }
              aphi <@ fp_mul_s (aphi, sbeta);
              idx <- s_bit;
              j <- 0;
              while ((j < 4)) {
                phiq_x.[(W64.to_uint (idx + (W64.of_int j)))] <- aphi.[j];
                j <- (j + 1);
              }
              idx <- (idx + (W64.of_int 4));
              s_bit <- idx;
            }
          } else {
            
          }
          bit <- s_max;
          bit <- (bit - (W64.of_int 1));
          s_bit <- bit;
          bit <- s_bit;
          d <- (sigextu64 w1.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg1;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            idx <- (idx `<<` (W8.of_int 6));
            gp <- s_gtbl;
            gp <- (gp + idx);
            j <- 0;
            while ((j < 4)) {
              ag3.[j] <-
              (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
              pt_buf.[j] <- ag3.[j];
              j <- (j + 1);
            }
            j <- 0;
            while ((j < 4)) {
              ag3.[j] <-
              (loadW64 Glob.mem
              (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
              j <- (j + 1);
            }
            ag3 <@ fp_cneg_canon (ag3, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- ag3.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            inf <- (inf `|` (W64.of_int 2));
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          d <- (sigextu64 w2.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg2;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            gp <- idx;
            gp <- (gp `<<` (W8.of_int 5));
            gp <- (gp + (W64.of_int 131072));
            gp <- (gp + s_gtbl);
            j <- 0;
            while ((j < 4)) {
              ag4.[j] <-
              (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
              pt_buf.[j] <- ag4.[j];
              j <- (j + 1);
            }
            gp <- idx;
            gp <- (gp `<<` (W8.of_int 6));
            gp <- (gp + s_gtbl);
            j <- 0;
            while ((j < 4)) {
              ag4.[j] <-
              (loadW64 Glob.mem
              (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
              j <- (j + 1);
            }
            ag4 <@ fp_cneg_canon (ag4, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- ag4.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            inf <- (inf `|` (W64.of_int 2));
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          d <- (sigextu64 w3.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg3;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            idx <- (idx `<<` (W8.of_int 2));
            j <- 0;
            while ((j < 4)) {
              l <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
              pt_buf.[j] <- l;
              j <- (j + 1);
            }
            j <- 0;
            while ((j < 4)) {
              aq1.[j] <-
              qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
              j <- (j + 1);
            }
            aq1 <@ fp_cneg_lazy (aq1, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- aq1.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          d <- (sigextu64 w4.[(W64.to_uint bit)]);
          if ((d <> (W64.of_int 0))) {
            eff_neg <- s_neg4;
            if ((d \slt (W64.of_int 0))) {
              eff_neg <- (eff_neg `^` (W64.of_int 1));
              d <- (- d);
            } else {
              
            }
            idx <- d;
            idx <- (idx - (W64.of_int 1));
            idx <- (idx `>>` (W8.of_int 1));
            idx <- (idx `<<` (W8.of_int 2));
            j <- 0;
            while ((j < 4)) {
              l <- phiq_x.[(W64.to_uint (idx + (W64.of_int j)))];
              pt_buf.[j] <- l;
              j <- (j + 1);
            }
            j <- 0;
            while ((j < 4)) {
              aq2.[j] <-
              qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
              j <- (j + 1);
            }
            aq2 <@ fp_cneg_lazy (aq2, eff_neg);
            j <- 0;
            while ((j < 4)) {
              pt_buf.[(4 + j)] <- aq2.[j];
              j <- (j + 1);
            }
            ppt <- pt_buf;
            pzg <- z_global;
            inf <- s_inf;
            (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
            s_inf <- inf;
          } else {
            
          }
          bit <- s_bit;
          if (((W64.of_int 0) \ult bit)) {
            dbls <- (W64.of_int 0);
            bit <- (bit - (W64.of_int 1));
            dbls <- (dbls + (W64.of_int 1));
            orw <- (sigextu64 w1.[(W64.to_uint bit)]);
            l <- (sigextu64 w2.[(W64.to_uint bit)]);
            orw <- (orw `|` l);
            l <- (sigextu64 w3.[(W64.to_uint bit)]);
            orw <- (orw `|` l);
            l <- (sigextu64 w4.[(W64.to_uint bit)]);
            orw <- (orw `|` l);
            if ((orw = (W64.of_int 0))) {
              l <- bit;
            } else {
              l <- (W64.of_int 0);
            }
            while (((W64.of_int 0) \ult l)) {
              bit <- (bit - (W64.of_int 1));
              dbls <- (dbls + (W64.of_int 1));
              orw <- (sigextu64 w1.[(W64.to_uint bit)]);
              l <- (sigextu64 w2.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              l <- (sigextu64 w3.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              l <- (sigextu64 w4.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              if ((orw = (W64.of_int 0))) {
                l <- bit;
              } else {
                l <- (W64.of_int 0);
              }
            }
            s_bit <- bit;
            inf <- s_inf;
            if ((inf = (W64.of_int 0))) {
              res_0 <@ pub_jac_dbl_n (res_0, dbls);
            } else {
              
            }
            bit <- (W64.of_int 1);
          } else {
            bit <- (W64.of_int 0);
          }
          while ((bit <> (W64.of_int 0))) {
            bit <- s_bit;
            d <- (sigextu64 w1.[(W64.to_uint bit)]);
            if ((d <> (W64.of_int 0))) {
              eff_neg <- s_neg1;
              if ((d \slt (W64.of_int 0))) {
                eff_neg <- (eff_neg `^` (W64.of_int 1));
                d <- (- d);
              } else {
                
              }
              idx <- d;
              idx <- (idx - (W64.of_int 1));
              idx <- (idx `>>` (W8.of_int 1));
              idx <- (idx `<<` (W8.of_int 6));
              gp <- s_gtbl;
              gp <- (gp + idx);
              j <- 0;
              while ((j < 4)) {
                ag3.[j] <-
                (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
                pt_buf.[j] <- ag3.[j];
                j <- (j + 1);
              }
              j <- 0;
              while ((j < 4)) {
                ag3.[j] <-
                (loadW64 Glob.mem
                (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j))))
                );
                j <- (j + 1);
              }
              ag3 <@ fp_cneg_canon (ag3, eff_neg);
              j <- 0;
              while ((j < 4)) {
                pt_buf.[(4 + j)] <- ag3.[j];
                j <- (j + 1);
              }
              ppt <- pt_buf;
              pzg <- z_global;
              inf <- s_inf;
              inf <- (inf `|` (W64.of_int 2));
              (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
              s_inf <- inf;
            } else {
              
            }
            bit <- s_bit;
            d <- (sigextu64 w2.[(W64.to_uint bit)]);
            if ((d <> (W64.of_int 0))) {
              eff_neg <- s_neg2;
              if ((d \slt (W64.of_int 0))) {
                eff_neg <- (eff_neg `^` (W64.of_int 1));
                d <- (- d);
              } else {
                
              }
              idx <- d;
              idx <- (idx - (W64.of_int 1));
              idx <- (idx `>>` (W8.of_int 1));
              gp <- idx;
              gp <- (gp `<<` (W8.of_int 5));
              gp <- (gp + (W64.of_int 131072));
              gp <- (gp + s_gtbl);
              j <- 0;
              while ((j < 4)) {
                ag4.[j] <-
                (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
                pt_buf.[j] <- ag4.[j];
                j <- (j + 1);
              }
              gp <- idx;
              gp <- (gp `<<` (W8.of_int 6));
              gp <- (gp + s_gtbl);
              j <- 0;
              while ((j < 4)) {
                ag4.[j] <-
                (loadW64 Glob.mem
                (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j))))
                );
                j <- (j + 1);
              }
              ag4 <@ fp_cneg_canon (ag4, eff_neg);
              j <- 0;
              while ((j < 4)) {
                pt_buf.[(4 + j)] <- ag4.[j];
                j <- (j + 1);
              }
              ppt <- pt_buf;
              pzg <- z_global;
              inf <- s_inf;
              inf <- (inf `|` (W64.of_int 2));
              (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
              s_inf <- inf;
            } else {
              
            }
            bit <- s_bit;
            d <- (sigextu64 w3.[(W64.to_uint bit)]);
            if ((d <> (W64.of_int 0))) {
              eff_neg <- s_neg3;
              if ((d \slt (W64.of_int 0))) {
                eff_neg <- (eff_neg `^` (W64.of_int 1));
                d <- (- d);
              } else {
                
              }
              idx <- d;
              idx <- (idx - (W64.of_int 1));
              idx <- (idx `>>` (W8.of_int 1));
              idx <- (idx `<<` (W8.of_int 2));
              j <- 0;
              while ((j < 4)) {
                l <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
                pt_buf.[j] <- l;
                j <- (j + 1);
              }
              j <- 0;
              while ((j < 4)) {
                aq1.[j] <-
                qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j))
                      )];
                j <- (j + 1);
              }
              aq1 <@ fp_cneg_lazy (aq1, eff_neg);
              j <- 0;
              while ((j < 4)) {
                pt_buf.[(4 + j)] <- aq1.[j];
                j <- (j + 1);
              }
              ppt <- pt_buf;
              pzg <- z_global;
              inf <- s_inf;
              (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
              s_inf <- inf;
            } else {
              
            }
            bit <- s_bit;
            d <- (sigextu64 w4.[(W64.to_uint bit)]);
            if ((d <> (W64.of_int 0))) {
              eff_neg <- s_neg4;
              if ((d \slt (W64.of_int 0))) {
                eff_neg <- (eff_neg `^` (W64.of_int 1));
                d <- (- d);
              } else {
                
              }
              idx <- d;
              idx <- (idx - (W64.of_int 1));
              idx <- (idx `>>` (W8.of_int 1));
              idx <- (idx `<<` (W8.of_int 2));
              j <- 0;
              while ((j < 4)) {
                l <- phiq_x.[(W64.to_uint (idx + (W64.of_int j)))];
                pt_buf.[j] <- l;
                j <- (j + 1);
              }
              j <- 0;
              while ((j < 4)) {
                aq2.[j] <-
                qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j))
                      )];
                j <- (j + 1);
              }
              aq2 <@ fp_cneg_lazy (aq2, eff_neg);
              j <- 0;
              while ((j < 4)) {
                pt_buf.[(4 + j)] <- aq2.[j];
                j <- (j + 1);
              }
              ppt <- pt_buf;
              pzg <- z_global;
              inf <- s_inf;
              (res_0, inf) <@ pub_jac_add_mixed (res_0, inf, ppt, pzg);
              s_inf <- inf;
            } else {
              
            }
            bit <- s_bit;
            if (((W64.of_int 0) \ult bit)) {
              dbls <- (W64.of_int 0);
              bit <- (bit - (W64.of_int 1));
              dbls <- (dbls + (W64.of_int 1));
              orw <- (sigextu64 w1.[(W64.to_uint bit)]);
              l <- (sigextu64 w2.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              l <- (sigextu64 w3.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              l <- (sigextu64 w4.[(W64.to_uint bit)]);
              orw <- (orw `|` l);
              if ((orw = (W64.of_int 0))) {
                l <- bit;
              } else {
                l <- (W64.of_int 0);
              }
              while (((W64.of_int 0) \ult l)) {
                bit <- (bit - (W64.of_int 1));
                dbls <- (dbls + (W64.of_int 1));
                orw <- (sigextu64 w1.[(W64.to_uint bit)]);
                l <- (sigextu64 w2.[(W64.to_uint bit)]);
                orw <- (orw `|` l);
                l <- (sigextu64 w3.[(W64.to_uint bit)]);
                orw <- (orw `|` l);
                l <- (sigextu64 w4.[(W64.to_uint bit)]);
                orw <- (orw `|` l);
                if ((orw = (W64.of_int 0))) {
                  l <- bit;
                } else {
                  l <- (W64.of_int 0);
                }
              }
              s_bit <- bit;
              inf <- s_inf;
              if ((inf = (W64.of_int 0))) {
                res_0 <@ pub_jac_dbl_n (res_0, dbls);
              } else {
                
              }
              bit <- (W64.of_int 1);
            } else {
              bit <- (W64.of_int 0);
            }
          }
          inf <- s_inf;
          if ((inf = (W64.of_int 0))) {
            j <- 0;
            while ((j < 4)) {
              azf.[j] <- res_0.[(8 + j)];
              j <- (j + 1);
            }
            azf <@ fp_mul_s (azf, z_global);
            j <- 0;
            while ((j < 4)) {
              res_0.[(8 + j)] <- azf.[j];
              j <- (j + 1);
            }
          } else {
            
          }
        } else {
          
        }
      }
    } else {
      
    }
    inf <- s_inf;
    return (res_0, inf);
  }
  proc sfj_k1_verify_ecdsa_x86 (zp:W64.t, rp:W64.t, sp_0:W64.t, qp:W64.t,
                                g_tbl:W64.t) : W64.t = {
    var aux_0:W64.t;
    var aux:bool;
    var status:W64.t;
    var s_gtbl:W64.t;
    var j:int;
    var sz:W64.t Array4.t;
    var sr:W64.t Array4.t;
    var ss:W64.t Array4.t;
    var sqxy:W64.t Array8.t;
    var s_status:W64.t;
    var n_lim:W64.t Array4.t;
    var orv:W64.t;
    var ar:W64.t Array4.t;
    var lt:W64.t;
    var as_:W64.t Array4.t;
    var pq:W64.t Array8.t;
    var ok:W64.t;
    var av:W64.t Array4.t;
    var p_in:W64.t Array4.t;
    var s_sinv:W64.t Array4.t;
    var p_out:W64.t Array4.t;
    var su1:W64.t Array4.t;
    var pu1:W64.t Array4.t;
    var su2:W64.t Array4.t;
    var pu2:W64.t Array4.t;
    var res_buf:W64.t Array12.t;
    var pres:W64.t Array12.t;
    var inf:W64.t;
    var az:W64.t Array4.t;
    var sz2:W64.t Array4.t;
    var hz:W64.t;
    var stmp:W64.t Array4.t;
    var az2:W64.t Array4.t;
    var b1:W64.t Array4.t;
    var diff:W64.t;
    var pmn:W64.t Array4.t;
    var ar1:W64.t Array4.t;
    var n_lim2:W64.t Array4.t;
    var ar2:W64.t Array4.t;
    var cf:bool;
    var srpn:W64.t Array4.t;
    var b2:W64.t Array4.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:W64.t;
    var  _5:bool;
    ar <- witness;
    ar1 <- witness;
    ar2 <- witness;
    as_ <- witness;
    av <- witness;
    az <- witness;
    az2 <- witness;
    b1 <- witness;
    b2 <- witness;
    n_lim <- witness;
    n_lim2 <- witness;
    p_in <- witness;
    p_out <- witness;
    pmn <- witness;
    pq <- witness;
    pres <- witness;
    pu1 <- witness;
    pu2 <- witness;
    res_buf <- witness;
    s_sinv <- witness;
    sqxy <- witness;
    sr <- witness;
    srpn <- witness;
    ss <- witness;
    stmp <- witness;
    su1 <- witness;
    su2 <- witness;
    sz <- witness;
    sz2 <- witness;
    s_gtbl <- g_tbl;
    j <- 0;
    while ((j < 4)) {
      sz.[j] <- (loadW64 Glob.mem (W64.to_uint (zp + (W64.of_int (8 * j)))));
      sr.[j] <- (loadW64 Glob.mem (W64.to_uint (rp + (W64.of_int (8 * j)))));
      ss.[j] <-
      (loadW64 Glob.mem (W64.to_uint (sp_0 + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 8)) {
      sqxy.[j] <-
      (loadW64 Glob.mem (W64.to_uint (qp + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    s_status <- (W64.of_int 1);
    n_lim.[0] <- (W64.of_int 13822214165235122497);
    n_lim.[1] <- (W64.of_int 13451932020343611451);
    n_lim.[2] <- (W64.of_int 18446744073709551614);
    n_lim.[3] <- (W64.of_int 18446744073709551615);
    orv <- sr.[0];
    orv <- (orv `|` sr.[1]);
    orv <- (orv `|` sr.[2]);
    orv <- (orv `|` sr.[3]);
    j <- 0;
    while ((j < 4)) {
      ar.[j] <- sr.[j];
      j <- (j + 1);
    }
    lt <@ u256_lt (ar, n_lim);
    if ((orv <> (W64.of_int 0))) {
      if ((lt <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          as_.[j] <- ss.[j];
          j <- (j + 1);
        }
        orv <- as_.[0];
        orv <- (orv `|` as_.[1]);
        orv <- (orv `|` as_.[2]);
        orv <- (orv `|` as_.[3]);
        lt <@ u256_lt (as_, n_lim);
        if ((orv <> (W64.of_int 0))) {
          if ((lt <> (W64.of_int 0))) {
            pq <- sqxy;
            ok <@ pub_point_is_valid_fn (pq);
            if ((ok <> (W64.of_int 0))) {
              j <- 0;
              while ((j < 4)) {
                av.[j] <- sz.[j];
                j <- (j + 1);
              }
              av <@ fn_canon (av);
              j <- 0;
              while ((j < 4)) {
                sz.[j] <- av.[j];
                j <- (j + 1);
              }
              p_in <- ss;
              p_out <- s_sinv;
              ok <- (W64.of_int 1);
              p_out <@ pub_modinv62_fn (p_out, p_in, ok);
              s_sinv <- p_out;
              pu1 <- su1;
              p_in <- sz;
              p_out <- s_sinv;
              pu1 <@ fn_mul_pub_fn (pu1, p_in, p_out);
              su1 <- pu1;
              pu2 <- su2;
              p_in <- sr;
              p_out <- s_sinv;
              pu2 <@ fn_mul_pub_fn (pu2, p_in, p_out);
              su2 <- pu2;
              pres <- res_buf;
              pu1 <- su1;
              pu2 <- su2;
              pq <- sqxy;
              g_tbl <- s_gtbl;
              (pres, inf) <@ pub_verify_linear_comb_fn (pres, pu1, pu2, 
              pq, g_tbl);
              if ((inf = (W64.of_int 0))) {
                j <- 0;
                while ((j < 4)) {
                  az.[j] <- pres.[(8 + j)];
                  sz2.[j] <- az.[j];
                  j <- (j + 1);
                }
                hz <@ fp_is_zero (az);
                if ((hz <> (W64.of_int 0))) {
                  p_out <- sz2;
                  ok <- (W64.of_int 1);
                  p_out <@ fp_sqr_n_pub (p_out, ok);
                  sz2 <- p_out;
                  j <- 0;
                  while ((j < 4)) {
                    stmp.[j] <- sz2.[j];
                    j <- (j + 1);
                  }
                  p_out <- stmp;
                  p_in <- sr;
                  p_out <@ fp_mul_pub_fn (p_out, p_in);
                  stmp <- p_out;
                  j <- 0;
                  while ((j < 4)) {
                    az2.[j] <- stmp.[j];
                    b1.[j] <- pres.[j];
                    j <- (j + 1);
                  }
                  diff <@ fp_eq (az2, b1);
                  if ((diff = (W64.of_int 0))) {
                    s_status <- (W64.of_int 0);
                  } else {
                    pmn.[0] <- (W64.of_int 4624529904179460846);
                    pmn.[1] <- (W64.of_int 4994812053365940164);
                    pmn.[2] <- (W64.of_int 1);
                    pmn.[3] <- (W64.of_int 0);
                    j <- 0;
                    while ((j < 4)) {
                      ar1.[j] <- sr.[j];
                      j <- (j + 1);
                    }
                    lt <@ u256_lt (ar1, pmn);
                    if ((lt <> (W64.of_int 0))) {
                      n_lim2.[0] <- (W64.of_int 13822214165235122497);
                      n_lim2.[1] <- (W64.of_int 13451932020343611451);
                      n_lim2.[2] <- (W64.of_int 18446744073709551614);
                      n_lim2.[3] <- (W64.of_int 18446744073709551615);
                      j <- 0;
                      while ((j < 4)) {
                        ar2.[j] <- sr.[j];
                        j <- (j + 1);
                      }
                      ( _0, cf,  _1,  _2,  _3,  _4) <- (set0_64);
                      (aux, aux_0) <- (ADCX_64 ar2.[0] n_lim2.[0] cf);
                      cf <- aux;
                      ar2.[0] <- aux_0;
                      (aux, aux_0) <- (ADCX_64 ar2.[1] n_lim2.[1] cf);
                      cf <- aux;
                      ar2.[1] <- aux_0;
                      (aux, aux_0) <- (ADCX_64 ar2.[2] n_lim2.[2] cf);
                      cf <- aux;
                      ar2.[2] <- aux_0;
                      (aux, aux_0) <- (ADCX_64 ar2.[3] n_lim2.[3] cf);
                       _5 <- aux;
                      ar2.[3] <- aux_0;
                      j <- 0;
                      while ((j < 4)) {
                        srpn.[j] <- ar2.[j];
                        stmp.[j] <- sz2.[j];
                        j <- (j + 1);
                      }
                      p_out <- stmp;
                      p_in <- srpn;
                      p_out <@ fp_mul_pub_fn (p_out, p_in);
                      stmp <- p_out;
                      j <- 0;
                      while ((j < 4)) {
                        ar2.[j] <- stmp.[j];
                        b2.[j] <- pres.[j];
                        j <- (j + 1);
                      }
                      diff <@ fp_eq (ar2, b2);
                      if ((diff = (W64.of_int 0))) {
                        s_status <- (W64.of_int 0);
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
  proc sfj_k1_verify_bip340_x86 (ep:W64.t, rxp:W64.t, sp_0:W64.t, pp:W64.t,
                                 g_tbl:W64.t) : W64.t = {
    var status:W64.t;
    var s_gtbl:W64.t;
    var j:int;
    var se:W64.t Array4.t;
    var srx:W64.t Array4.t;
    var ss:W64.t Array4.t;
    var spxy:W64.t Array8.t;
    var s_status:W64.t;
    var p_lim:W64.t Array4.t;
    var arx:W64.t Array4.t;
    var lt:W64.t;
    var n_lim:W64.t Array4.t;
    var as_:W64.t Array4.t;
    var parity:W64.t;
    var pq:W64.t Array8.t;
    var ok:W64.t;
    var ae:W64.t Array4.t;
    var zero4:W64.t Array4.t;
    var sneg_e:W64.t Array4.t;
    var res_buf:W64.t Array12.t;
    var pres:W64.t Array12.t;
    var pu1:W64.t Array4.t;
    var pu2:W64.t Array4.t;
    var inf:W64.t;
    var az:W64.t Array4.t;
    var sz_fp:W64.t Array4.t;
    var hz:W64.t;
    var stmp:W64.t Array4.t;
    var p_out:W64.t Array4.t;
    var p_in:W64.t Array4.t;
    var az2:W64.t Array4.t;
    var b:W64.t Array4.t;
    var diff:W64.t;
    var sz_inv:W64.t Array4.t;
    var sz2:W64.t Array4.t;
    var ay:W64.t Array4.t;
    ae <- witness;
    arx <- witness;
    as_ <- witness;
    ay <- witness;
    az <- witness;
    az2 <- witness;
    b <- witness;
    n_lim <- witness;
    p_in <- witness;
    p_lim <- witness;
    p_out <- witness;
    pq <- witness;
    pres <- witness;
    pu1 <- witness;
    pu2 <- witness;
    res_buf <- witness;
    se <- witness;
    sneg_e <- witness;
    spxy <- witness;
    srx <- witness;
    ss <- witness;
    stmp <- witness;
    sz2 <- witness;
    sz_fp <- witness;
    sz_inv <- witness;
    zero4 <- witness;
    s_gtbl <- g_tbl;
    j <- 0;
    while ((j < 4)) {
      se.[j] <- (loadW64 Glob.mem (W64.to_uint (ep + (W64.of_int (8 * j)))));
      srx.[j] <-
      (loadW64 Glob.mem (W64.to_uint (rxp + (W64.of_int (8 * j)))));
      ss.[j] <-
      (loadW64 Glob.mem (W64.to_uint (sp_0 + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 8)) {
      spxy.[j] <-
      (loadW64 Glob.mem (W64.to_uint (pp + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    s_status <- (W64.of_int 1);
    p_lim.[0] <- (W64.of_int 18446744069414583343);
    p_lim.[1] <- (W64.of_int 18446744073709551615);
    p_lim.[2] <- (W64.of_int 18446744073709551615);
    p_lim.[3] <- (W64.of_int 18446744073709551615);
    j <- 0;
    while ((j < 4)) {
      arx.[j] <- srx.[j];
      j <- (j + 1);
    }
    lt <@ u256_lt (arx, p_lim);
    if ((lt <> (W64.of_int 0))) {
      n_lim.[0] <- (W64.of_int 13822214165235122497);
      n_lim.[1] <- (W64.of_int 13451932020343611451);
      n_lim.[2] <- (W64.of_int 18446744073709551614);
      n_lim.[3] <- (W64.of_int 18446744073709551615);
      j <- 0;
      while ((j < 4)) {
        as_.[j] <- ss.[j];
        j <- (j + 1);
      }
      lt <@ u256_lt (as_, n_lim);
      parity <- spxy.[4];
      parity <- (parity `&` (W64.of_int 1));
      if ((lt <> (W64.of_int 0))) {
        if ((parity = (W64.of_int 0))) {
          pq <- spxy;
          ok <@ pub_point_is_valid_fn (pq);
          if ((ok <> (W64.of_int 0))) {
            j <- 0;
            while ((j < 4)) {
              ae.[j] <- se.[j];
              j <- (j + 1);
            }
            ae <@ fn_canon (ae);
            zero4.[0] <- (W64.of_int 0);
            zero4.[1] <- (W64.of_int 0);
            zero4.[2] <- (W64.of_int 0);
            zero4.[3] <- (W64.of_int 0);
            ae <@ fn_sub_inner (zero4, ae);
            j <- 0;
            while ((j < 4)) {
              sneg_e.[j] <- ae.[j];
              j <- (j + 1);
            }
            pres <- res_buf;
            pu1 <- ss;
            pu2 <- sneg_e;
            pq <- spxy;
            g_tbl <- s_gtbl;
            (pres, inf) <@ pub_verify_linear_comb_fn (pres, pu1, pu2, 
            pq, g_tbl);
            if ((inf = (W64.of_int 0))) {
              j <- 0;
              while ((j < 4)) {
                az.[j] <- pres.[(8 + j)];
                sz_fp.[j] <- az.[j];
                j <- (j + 1);
              }
              hz <@ fp_is_zero (az);
              if ((hz <> (W64.of_int 0))) {
                j <- 0;
                while ((j < 4)) {
                  stmp.[j] <- sz_fp.[j];
                  j <- (j + 1);
                }
                p_out <- stmp;
                ok <- (W64.of_int 1);
                p_out <@ fp_sqr_n_pub (p_out, ok);
                p_in <- srx;
                p_out <@ fp_mul_pub_fn (p_out, p_in);
                stmp <- p_out;
                j <- 0;
                while ((j < 4)) {
                  az2.[j] <- stmp.[j];
                  b.[j] <- pres.[j];
                  j <- (j + 1);
                }
                diff <@ fp_eq (az2, b);
                if ((diff = (W64.of_int 0))) {
                  p_in <- sz_fp;
                  p_out <- sz_inv;
                  ok <- (W64.of_int 0);
                  p_out <@ pub_modinv62_fn (p_out, p_in, ok);
                  sz_inv <- p_out;
                  j <- 0;
                  while ((j < 4)) {
                    sz2.[j] <- sz_inv.[j];
                    j <- (j + 1);
                  }
                  p_out <- sz2;
                  ok <- (W64.of_int 1);
                  p_out <@ fp_sqr_n_pub (p_out, ok);
                  p_in <- sz_inv;
                  p_out <@ fp_mul_pub_fn (p_out, p_in);
                  sz2 <- p_out;
                  j <- 0;
                  while ((j < 4)) {
                    stmp.[j] <- pres.[(4 + j)];
                    j <- (j + 1);
                  }
                  p_out <- stmp;
                  p_in <- sz2;
                  p_out <@ fp_mul_pub_fn (p_out, p_in);
                  stmp <- p_out;
                  j <- 0;
                  while ((j < 4)) {
                    ay.[j] <- stmp.[j];
                    j <- (j + 1);
                  }
                  ay <@ fp_canon (ay);
                  parity <- ay.[0];
                  parity <- (parity `&` (W64.of_int 1));
                  if ((parity = (W64.of_int 0))) {
                    s_status <- (W64.of_int 0);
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
    } else {
      
    }
    status <- s_status;
    return status;
  }
  proc sfj_k1_pub_decompress_x86 (outp:W64.t, xp:W64.t, y_odd:W64.t) : W64.t = {
    var status:W64.t;
    var s_outp:W64.t;
    var s_yodd:W64.t;
    var j:int;
    var x_in:W64.t Array4.t;
    var s_x:W64.t Array4.t;
    var p_lim:W64.t Array4.t;
    var lt:W64.t;
    var s_cur:W64.t Array4.t;
    var pcur:W64.t Array4.t;
    var n:W64.t;
    var s_mul:W64.t Array4.t;
    var pmul:W64.t Array4.t;
    var a:W64.t Array4.t;
    var seven:W64.t Array4.t;
    var s_rhs:W64.t Array4.t;
    var s_v2:W64.t Array4.t;
    var s_v3:W64.t Array4.t;
    var s_tmp:W64.t Array4.t;
    var s_v22:W64.t Array4.t;
    var s_v44:W64.t Array4.t;
    var b:W64.t Array4.t;
    var diff:W64.t;
    var y_out:W64.t Array4.t;
    var parity:W64.t;
    a <- witness;
    b <- witness;
    p_lim <- witness;
    pcur <- witness;
    pmul <- witness;
    s_cur <- witness;
    s_mul <- witness;
    s_rhs <- witness;
    s_tmp <- witness;
    s_v2 <- witness;
    s_v22 <- witness;
    s_v3 <- witness;
    s_v44 <- witness;
    s_x <- witness;
    seven <- witness;
    x_in <- witness;
    y_out <- witness;
    s_outp <- outp;
    s_yodd <- y_odd;
    j <- 0;
    while ((j < 4)) {
      x_in.[j] <-
      (loadW64 Glob.mem (W64.to_uint (xp + (W64.of_int (8 * j)))));
      s_x.[j] <- x_in.[j];
      j <- (j + 1);
    }
    p_lim.[0] <- (W64.of_int 18446744069414583343);
    p_lim.[1] <- (W64.of_int 18446744073709551615);
    p_lim.[2] <- (W64.of_int 18446744073709551615);
    p_lim.[3] <- (W64.of_int 18446744073709551615);
    lt <@ u256_lt (x_in, p_lim);
    if ((lt = (W64.of_int 0))) {
      j <- 0;
      while ((j < 8)) {
        Glob.mem <-
        (storeW64 Glob.mem (W64.to_uint (outp + (W64.of_int (8 * j))))
        (W64.of_int 0));
        j <- (j + 1);
      }
      status <- (W64.of_int 1);
    } else {
      j <- 0;
      while ((j < 4)) {
        s_cur.[j] <- s_x.[j];
        j <- (j + 1);
      }
      pcur <- s_cur;
      n <- (W64.of_int 1);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_x.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        a.[j] <- pcur.[j];
        j <- (j + 1);
      }
      seven.[0] <- (W64.of_int 7);
      seven.[1] <- (W64.of_int 0);
      seven.[2] <- (W64.of_int 0);
      seven.[3] <- (W64.of_int 0);
      a <@ fp_add_lazy (a, seven);
      a <@ fp_canon (a);
      j <- 0;
      while ((j < 4)) {
        s_rhs.[j] <- a.[j];
        pcur.[j] <- a.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 1);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_rhs.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_v2.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 1);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_rhs.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_v3.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 3);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v3.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 3);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v3.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 2);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v2.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_tmp.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 11);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_tmp.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_v22.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 22);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v22.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_v44.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 44);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v44.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      j <- 0;
      while ((j < 4)) {
        s_tmp.[j] <- pcur.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 88);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_tmp.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 44);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v44.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 3);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v3.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 23);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v22.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 6);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        s_mul.[j] <- s_v2.[j];
        j <- (j + 1);
      }
      pmul <- s_mul;
      pcur <@ fp_mul_pub_fn (pcur, pmul);
      n <- (W64.of_int 2);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        a.[j] <- pcur.[j];
        j <- (j + 1);
      }
      a <@ fp_canon (a);
      j <- 0;
      while ((j < 4)) {
        s_tmp.[j] <- a.[j];
        pcur.[j] <- a.[j];
        j <- (j + 1);
      }
      n <- (W64.of_int 1);
      pcur <@ fp_sqr_n_pub (pcur, n);
      j <- 0;
      while ((j < 4)) {
        a.[j] <- pcur.[j];
        b.[j] <- s_rhs.[j];
        j <- (j + 1);
      }
      diff <@ fp_eq (a, b);
      outp <- s_outp;
      if ((diff <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 8)) {
          Glob.mem <-
          (storeW64 Glob.mem (W64.to_uint (outp + (W64.of_int (8 * j))))
          (W64.of_int 0));
          j <- (j + 1);
        }
        status <- (W64.of_int 1);
      } else {
        j <- 0;
        while ((j < 4)) {
          y_out.[j] <- s_tmp.[j];
          j <- (j + 1);
        }
        parity <- y_out.[0];
        parity <- (parity `^` s_yodd);
        parity <- (parity `&` (W64.of_int 1));
        y_out <@ fp_cneg_canon (y_out, parity);
        j <- 0;
        while ((j < 4)) {
          n <- s_x.[j];
          Glob.mem <-
          (storeW64 Glob.mem (W64.to_uint (outp + (W64.of_int (8 * j)))) n);
          Glob.mem <-
          (storeW64 Glob.mem
          (W64.to_uint ((outp + (W64.of_int 32)) + (W64.of_int (8 * j))))
          y_out.[j]);
          j <- (j + 1);
        }
        status <- (W64.of_int 0);
      }
    }
    return status;
  }
}.
