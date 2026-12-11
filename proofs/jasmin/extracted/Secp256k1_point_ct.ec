require import AllCore IntDiv CoreMap List Distr.

from Jasmin require import JModel_x86.

import SLH64.

require import
Array4 Array5 Array8 Array11 Array12 WArray32 WArray40 WArray64 WArray88
WArray96.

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
  proc fp_mul_small_lazy (a:W64.t Array4.t, k:int) : W64.t Array4.t = {
    var out:W64.t Array4.t;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var r1:W64.t;
    var r0:W64.t;
    var r2:W64.t;
    var lo:W64.t;
    var r3:W64.t;
    var hi:W64.t;
    var c_const:W64.t;
    var mask:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:W64.t;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    out <- witness;
    m <- (W64.of_int k);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    (r1, r0) <@ mulx_u64 (m, a.[0]);
    (r2, lo) <@ mulx_u64 (m, a.[1]);
    (cf, r1) <- (ADCX_64 r1 lo cf);
    (r3, lo) <@ mulx_u64 (m, a.[2]);
    (cf, r2) <- (ADCX_64 r2 lo cf);
    (hi, lo) <@ mulx_u64 (m, a.[3]);
    (cf, r3) <- (ADCX_64 r3 lo cf);
    ( _4, hi) <- (ADCX_64 hi zero cf);
    c_const <- (W64.of_int 4294968273);
    ( _5, lo) <@ mulx_u64 (c_const, hi);
    ( _6, cf,  _7,  _8,  _9, zero) <- (set0_64);
    (cf, r0) <- (ADCX_64 r0 lo cf);
    (cf, r1) <- (ADCX_64 r1 zero cf);
    (cf, r2) <- (ADCX_64 r2 zero cf);
    (cf, r3) <- (ADCX_64 r3 zero cf);
    mask <- (W64.of_int 0);
    mask <- (cf ? c_const : mask);
    r0 <- (r0 + mask);
    out.[0] <- r0;
    out.[1] <- r1;
    out.[2] <- r2;
    out.[3] <- r3;
    return out;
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
    var  _10:bool;
    var  _11:bool;
    var  _12:bool;
    var  _13:bool;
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
    cf <- aux;
    a.[3] <- aux_0;
    m0 <- (W64.of_int 0);
    m0 <- (cf ? c0 : m0);
    m1 <- (W64.of_int 0);
    m1 <- (cf ? c1 : m1);
    m2 <- (W64.of_int 0);
    m2 <- (cf ? c2 : m2);
    ( _9, cf,  _10,  _11,  _12, zero) <- (set0_64);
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
     _13 <- aux;
    a.[3] <- aux_0;
    a <@ fn_canon (a);
    return a;
  }
  proc rcb_dbl (p:W64.t Array12.t) : W64.t Array12.t = {
    var j:int;
    var sx:W64.t Array4.t;
    var sy:W64.t Array4.t;
    var sz:W64.t Array4.t;
    var a:W64.t Array4.t;
    var st0:W64.t Array4.t;
    var sz3:W64.t Array4.t;
    var st1:W64.t Array4.t;
    var st2:W64.t Array4.t;
    var sx3:W64.t Array4.t;
    var b:W64.t Array4.t;
    var sy3:W64.t Array4.t;
    a <- witness;
    b <- witness;
    st0 <- witness;
    st1 <- witness;
    st2 <- witness;
    sx <- witness;
    sx3 <- witness;
    sy <- witness;
    sy3 <- witness;
    sz <- witness;
    sz3 <- witness;
    j <- 0;
    while ((j < 4)) {
      sx.[j] <- p.[j];
      sy.[j] <- p.[(4 + j)];
      sz.[j] <- p.[(8 + j)];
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
      st0.[j] <- a.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_small_lazy (a, 8);
    j <- 0;
    while ((j < 4)) {
      sz3.[j] <- a.[j];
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
      st1.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sz.[j];
      j <- (j + 1);
    }
    a <@ fp_sqr_lazy (a);
    a <@ fp_mul_small_lazy (a, 21);
    j <- 0;
    while ((j < 4)) {
      st2.[j] <- a.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz3);
    j <- 0;
    while ((j < 4)) {
      sx3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st0.[j];
      b.[j] <- st2.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      sy3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st1.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz3);
    j <- 0;
    while ((j < 4)) {
      sz3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      b.[j] <- st2.[j];
      j <- (j + 1);
    }
    b <@ fp_mul_small_lazy (b, 3);
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st0.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      st0.[j] <- a.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sy3);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- sx3.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      p.[(4 + j)] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sy);
    a <@ fp_mul_s (a, st0);
    a <@ fp_dbl_lazy (a);
    j <- 0;
    while ((j < 4)) {
      p.[j] <- a.[j];
      p.[(8 + j)] <- sz3.[j];
      j <- (j + 1);
    }
    return p;
  }
  proc rcb_add_mixed (p:W64.t Array12.t, q:W64.t Array8.t) : W64.t Array12.t = {
    var j:int;
    var sx1:W64.t Array4.t;
    var sy1:W64.t Array4.t;
    var sz1:W64.t Array4.t;
    var sx2:W64.t Array4.t;
    var sy2:W64.t Array4.t;
    var a:W64.t Array4.t;
    var st0:W64.t Array4.t;
    var st1:W64.t Array4.t;
    var b:W64.t Array4.t;
    var st3:W64.t Array4.t;
    var st4:W64.t Array4.t;
    var sy3:W64.t Array4.t;
    var st2:W64.t Array4.t;
    var sz3:W64.t Array4.t;
    var sx3:W64.t Array4.t;
    a <- witness;
    b <- witness;
    st0 <- witness;
    st1 <- witness;
    st2 <- witness;
    st3 <- witness;
    st4 <- witness;
    sx1 <- witness;
    sx2 <- witness;
    sx3 <- witness;
    sy1 <- witness;
    sy2 <- witness;
    sy3 <- witness;
    sz1 <- witness;
    sz3 <- witness;
    j <- 0;
    while ((j < 4)) {
      sx1.[j] <- p.[j];
      sy1.[j] <- p.[(4 + j)];
      sz1.[j] <- p.[(8 + j)];
      sx2.[j] <- q.[j];
      sy2.[j] <- q.[(4 + j)];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx1.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sx2);
    j <- 0;
    while ((j < 4)) {
      st0.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sy1.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sy2);
    j <- 0;
    while ((j < 4)) {
      st1.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx2.[j];
      b.[j] <- sy2.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      st3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx1.[j];
      b.[j] <- sy1.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    a <@ fp_mul_s (a, st3);
    j <- 0;
    while ((j < 4)) {
      st3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st0.[j];
      b.[j] <- st1.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- a.[j];
      a.[j] <- st3.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      st3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sy2.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz1);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- sy1.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      st4.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sx2.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz1);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- sx1.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    a <@ fp_mul_small_lazy (a, 21);
    j <- 0;
    while ((j < 4)) {
      sy3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st0.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_small_lazy (a, 3);
    j <- 0;
    while ((j < 4)) {
      st0.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sz1.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_small_lazy (a, 21);
    j <- 0;
    while ((j < 4)) {
      st2.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st1.[j];
      b.[j] <- st2.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      sz3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st1.[j];
      b.[j] <- st2.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      st1.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st4.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sy3);
    j <- 0;
    while ((j < 4)) {
      sx3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st3.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, st1);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- sx3.[j];
      j <- (j + 1);
    }
    a <@ fp_sub_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      p.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sy3.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, st0);
    j <- 0;
    while ((j < 4)) {
      sy3.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st1.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, sz3);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- sy3.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      p.[(4 + j)] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- st0.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, st3);
    j <- 0;
    while ((j < 4)) {
      st0.[j] <- a.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      a.[j] <- sz3.[j];
      j <- (j + 1);
    }
    a <@ fp_mul_s (a, st4);
    j <- 0;
    while ((j < 4)) {
      b.[j] <- st0.[j];
      j <- (j + 1);
    }
    a <@ fp_add_lazy (a, b);
    j <- 0;
    while ((j < 4)) {
      p.[(8 + j)] <- a.[j];
      j <- (j + 1);
    }
    return p;
  }
  proc comb_select_row32 (out_xy:W64.t Array8.t, row_ptr:W64.t, idx:W64.t,
                          neg_flag:W64.t) : W64.t Array8.t = {
    var s_neg:W64.t;
    var x0:W64.t;
    var x1:W64.t;
    var x2:W64.t;
    var x3:W64.t;
    var y0:W64.t;
    var y1:W64.t;
    var y2:W64.t;
    var y3:W64.t;
    var i:int;
    var ci:W64.t;
    var zf:bool;
    var t:W64.t;
    var p0:W64.t;
    var p1:W64.t;
    var p2:W64.t;
    var p3:W64.t;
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
    s_neg <- neg_flag;
    x0 <- (W64.of_int 0);
    x1 <- (W64.of_int 0);
    x2 <- (W64.of_int 0);
    x3 <- (W64.of_int 0);
    y0 <- (W64.of_int 0);
    y1 <- (W64.of_int 0);
    y2 <- (W64.of_int 0);
    y3 <- (W64.of_int 0);
    i <- 0;
    while ((i < 32)) {
      ci <- (W64.of_int i);
      ( _0,  _1,  _2,  _3, zf) <- (CMP_64 idx ci);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 0))));
      x0 <- (zf ? t : x0);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 8))));
      x1 <- (zf ? t : x1);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 16))));
      x2 <- (zf ? t : x2);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 24))));
      x3 <- (zf ? t : x3);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 32))));
      y0 <- (zf ? t : y0);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 40))));
      y1 <- (zf ? t : y1);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 48))));
      y2 <- (zf ? t : y2);
      t <-
      (loadW64 Glob.mem
      (W64.to_uint ((row_ptr + (W64.of_int (64 * i))) + (W64.of_int 56))));
      y3 <- (zf ? t : y3);
      i <- (i + 1);
    }
    out_xy.[0] <- x0;
    out_xy.[1] <- x1;
    out_xy.[2] <- x2;
    out_xy.[3] <- x3;
    p0 <- (W64.of_int 18446744069414583343);
    p1 <- (W64.of_int 18446744073709551615);
    p2 <- (W64.of_int 18446744073709551615);
    p3 <- (W64.of_int 18446744073709551615);
    (cf, p0) <- (sbb_64 p0 y0 false);
    (cf, p1) <- (sbb_64 p1 y1 cf);
    (cf, p2) <- (sbb_64 p2 y2 cf);
    ( _4, p3) <- (sbb_64 p3 y3 cf);
    t <- s_neg;
    ( _5,  _6,  _7,  _8, zf) <- (TEST_64 t t);
    y0 <- ((! zf) ? p0 : y0);
    y1 <- ((! zf) ? p1 : y1);
    y2 <- ((! zf) ? p2 : y2);
    y3 <- ((! zf) ? p3 : y3);
    out_xy.[4] <- y0;
    out_xy.[5] <- y1;
    out_xy.[6] <- y2;
    out_xy.[7] <- y3;
    return out_xy;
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
  proc sg59_divsteps (zeta_0:W64.t, f0:W64.t, g0:W64.t, msf:W64.t) : 
  W64.t * W64.t * W64.t * W64.t * W64.t * W64.t = {
    var u:W64.t;
    var v:W64.t;
    var q:W64.t;
    var r:W64.t;
    var f:W64.t;
    var g:W64.t;
    var i:W64.t;
    var cont:bool;
    var mask1:W64.t;
    var mask2:W64.t;
    var t:W64.t;
    var m:W64.t;
    f <- f0;
    g <- g0;
    u <- (W64.of_int 8);
    v <- (W64.of_int 0);
    q <- (W64.of_int 0);
    r <- (W64.of_int 8);
    i <- (W64.of_int 59);
    mask1 <- zeta_0;
    mask1 <- (mask1 `|>>` (W8.of_int 63));
    mask2 <- g;
    mask2 <- (mask2 `&` (W64.of_int 1));
    mask2 <- (- mask2);
    t <- f;
    t <- (t `^` mask1);
    t <- (t - mask1);
    t <- (t `&` mask2);
    g <- (g + t);
    t <- u;
    t <- (t `^` mask1);
    t <- (t - mask1);
    t <- (t `&` mask2);
    q <- (q + t);
    t <- v;
    t <- (t `^` mask1);
    t <- (t - mask1);
    t <- (t `&` mask2);
    r <- (r + t);
    m <- mask1;
    m <- (m `&` mask2);
    zeta_0 <- (zeta_0 `^` m);
    zeta_0 <- (zeta_0 - (W64.of_int 1));
    t <- g;
    t <- (t `&` m);
    f <- (f + t);
    t <- q;
    t <- (t `&` m);
    u <- (u + t);
    t <- r;
    t <- (t `&` m);
    v <- (v + t);
    g <- (g `>>` (W8.of_int 1));
    u <- (u `<<` (W8.of_int 1));
    v <- (v `<<` (W8.of_int 1));
    i <- (i - (W64.of_int 1));
    cont <- ((W64.of_int 0) \ult i);
    while (cont) {
      msf <- (update_msf cont msf);
      mask1 <- zeta_0;
      mask1 <- (mask1 `|>>` (W8.of_int 63));
      mask2 <- g;
      mask2 <- (mask2 `&` (W64.of_int 1));
      mask2 <- (- mask2);
      t <- f;
      t <- (t `^` mask1);
      t <- (t - mask1);
      t <- (t `&` mask2);
      g <- (g + t);
      t <- u;
      t <- (t `^` mask1);
      t <- (t - mask1);
      t <- (t `&` mask2);
      q <- (q + t);
      t <- v;
      t <- (t `^` mask1);
      t <- (t - mask1);
      t <- (t `&` mask2);
      r <- (r + t);
      m <- mask1;
      m <- (m `&` mask2);
      zeta_0 <- (zeta_0 `^` m);
      zeta_0 <- (zeta_0 - (W64.of_int 1));
      t <- g;
      t <- (t `&` m);
      f <- (f + t);
      t <- q;
      t <- (t `&` m);
      u <- (u + t);
      t <- r;
      t <- (t `&` m);
      v <- (v + t);
      g <- (g `>>` (W8.of_int 1));
      u <- (u `<<` (W8.of_int 1));
      v <- (v `<<` (W8.of_int 1));
      i <- (i - (W64.of_int 1));
      cont <- ((W64.of_int 0) \ult i);
    }
    msf <- (update_msf (! cont) msf);
    return (zeta_0, u, v, q, r, msf);
  }
  proc sg62_update_de_one (d:W64.t Array5.t, e:W64.t Array5.t, u:W64.t,
                           v:W64.t, m0:int, m1:int, m2:int, m3:int, m4:int,
                           iNV62:int) : W64.t Array5.t = {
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
    tmp <- (W64.of_int iNV62);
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
    mod_l <- (W64.of_int m0);
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[1];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- (W64.of_int m1);
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[0] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[2];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- (W64.of_int m2);
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[1] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, u, tmp);
    tmp <- e.[3];
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, v, tmp);
    mod_l <- (W64.of_int m3);
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[2] <- tmp;
    (c_hi, c_lo) <@ sg_asr62 (c_hi, c_lo);
    tmp <- d.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, u, tmp);
    tmp <- e.[4];
    (c_hi, c_lo) <@ sg_madd_ss (c_hi, c_lo, v, tmp);
    mod_l <- (W64.of_int m4);
    (c_hi, c_lo) <@ sg_madd_sn (c_hi, c_lo, md, mod_l);
    tmp <- c_lo;
    tmp <- (tmp `&` m62);
    nd.[3] <- tmp;
    ( _0, c_lo) <@ sg_asr62 (c_hi, c_lo);
    nd.[4] <- c_lo;
    return nd;
  }
  proc sg62_update_fg_one (f:W64.t Array5.t, g:W64.t Array5.t, u:W64.t,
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
  proc sg59_inv_generic (x:W64.t Array4.t, msf:W64.t, m0:int, m1:int, m2:int,
                         m3:int, m4:int, iNV62:int) : W64.t Array4.t * W64.t = {
    var out:W64.t Array4.t;
    var m62:W64.t;
    var t0:W64.t;
    var g:W64.t Array5.t;
    var t1:W64.t;
    var f:W64.t Array5.t;
    var d:W64.t Array5.t;
    var e:W64.t Array5.t;
    var zeta_0:W64.t;
    var s_zeta:W64.t;
    var iter:W64.t;
    var s_iter:W64.t;
    var cont:bool;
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
    var j:int;
    var l0:W64.t;
    var l1:W64.t;
    var l2:W64.t;
    var l3:W64.t;
    var l4:W64.t;
    var mask:W64.t;
    var c:W64.t;
    var t2:W64.t;
    var t3:W64.t;
    var t4:W64.t;
    var nmask:W64.t;
    var negv:W64.t;
    d <- witness;
    e <- witness;
    f <- witness;
    g <- witness;
    nd <- witness;
    ne <- witness;
    nf <- witness;
    ng <- witness;
    out <- witness;
    m62 <- (W64.of_int 4611686018427387903);
    t0 <- x.[0];
    t0 <- (t0 `&` m62);
    g.[0] <- t0;
    t0 <- x.[0];
    t0 <- (t0 `>>` (W8.of_int 62));
    t1 <- x.[1];
    t1 <- (t1 `<<` (W8.of_int 2));
    t0 <- (t0 `|` t1);
    t0 <- (t0 `&` m62);
    g.[1] <- t0;
    t0 <- x.[1];
    t0 <- (t0 `>>` (W8.of_int 60));
    t1 <- x.[2];
    t1 <- (t1 `<<` (W8.of_int 4));
    t0 <- (t0 `|` t1);
    t0 <- (t0 `&` m62);
    g.[2] <- t0;
    t0 <- x.[2];
    t0 <- (t0 `>>` (W8.of_int 58));
    t1 <- x.[3];
    t1 <- (t1 `<<` (W8.of_int 6));
    t0 <- (t0 `|` t1);
    t0 <- (t0 `&` m62);
    g.[3] <- t0;
    t0 <- x.[3];
    t0 <- (t0 `>>` (W8.of_int 56));
    g.[4] <- t0;
    f.[0] <- (W64.of_int m0);
    f.[1] <- (W64.of_int m1);
    f.[2] <- (W64.of_int m2);
    f.[3] <- (W64.of_int m3);
    f.[4] <- (W64.of_int m4);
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
    zeta_0 <- (W64.of_int (- 1));
    s_zeta <- zeta_0;
    iter <- (W64.of_int 10);
    s_iter <- iter;
    zeta_0 <- s_zeta;
    t0 <- f.[0];
    t1 <- g.[0];
    (zeta_0, u, v, q, r, msf) <@ sg59_divsteps (zeta_0, t0, t1, msf);
    s_zeta <- zeta_0;
    s_q <- q;
    s_r <- r;
    nd <@ sg62_update_de_one (d, e, u, v, m0, m1, m2, m3, m4, iNV62);
    nf <@ sg62_update_fg_one (f, g, u, v);
    q <- s_q;
    r <- s_r;
    ne <@ sg62_update_de_one (d, e, q, r, m0, m1, m2, m3, m4, iNV62);
    ng <@ sg62_update_fg_one (f, g, q, r);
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
      j <- (j + 1);
    }
    iter <- s_iter;
    iter <- (protect_64 iter msf);
    iter <- (iter - (W64.of_int 1));
    s_iter <- iter;
    cont <- ((W64.of_int 0) \ult iter);
    while (cont) {
      msf <- (update_msf cont msf);
      zeta_0 <- s_zeta;
      t0 <- f.[0];
      t1 <- g.[0];
      (zeta_0, u, v, q, r, msf) <@ sg59_divsteps (zeta_0, t0, t1, msf);
      s_zeta <- zeta_0;
      s_q <- q;
      s_r <- r;
      nd <@ sg62_update_de_one (d, e, u, v, m0, m1, m2, m3, m4, iNV62);
      nf <@ sg62_update_fg_one (f, g, u, v);
      q <- s_q;
      r <- s_r;
      ne <@ sg62_update_de_one (d, e, q, r, m0, m1, m2, m3, m4, iNV62);
      ng <@ sg62_update_fg_one (f, g, q, r);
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
        j <- (j + 1);
      }
      iter <- s_iter;
      iter <- (protect_64 iter msf);
      iter <- (iter - (W64.of_int 1));
      s_iter <- iter;
      cont <- ((W64.of_int 0) \ult iter);
    }
    msf <- (update_msf (! cont) msf);
    l0 <- d.[0];
    l1 <- d.[1];
    l2 <- d.[2];
    l3 <- d.[3];
    l4 <- d.[4];
    m62 <- (W64.of_int 4611686018427387903);
    mask <- l4;
    mask <- (mask `|>>` (W8.of_int 63));
    t0 <- (W64.of_int m0);
    t0 <- (t0 `&` mask);
    c <- l0;
    c <- (c + t0);
    l0 <- c;
    l0 <- (l0 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t1 <- (W64.of_int m1);
    t1 <- (t1 `&` mask);
    c <- (c + l1);
    c <- (c + t1);
    l1 <- c;
    l1 <- (l1 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t2 <- (W64.of_int m2);
    t2 <- (t2 `&` mask);
    c <- (c + l2);
    c <- (c + t2);
    l2 <- c;
    l2 <- (l2 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t3 <- (W64.of_int m3);
    t3 <- (t3 `&` mask);
    c <- (c + l3);
    c <- (c + t3);
    l3 <- c;
    l3 <- (l3 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t4 <- (W64.of_int m4);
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
    t0 <- (W64.of_int m0);
    t0 <- (t0 `&` mask);
    c <- l0;
    c <- (c + t0);
    l0 <- c;
    l0 <- (l0 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t1 <- (W64.of_int m1);
    t1 <- (t1 `&` mask);
    c <- (c + l1);
    c <- (c + t1);
    l1 <- c;
    l1 <- (l1 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t2 <- (W64.of_int m2);
    t2 <- (t2 `&` mask);
    c <- (c + l2);
    c <- (c + t2);
    l2 <- c;
    l2 <- (l2 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t3 <- (W64.of_int m3);
    t3 <- (t3 `&` mask);
    c <- (c + l3);
    c <- (c + t3);
    l3 <- c;
    l3 <- (l3 `&` m62);
    c <- (c `>>` (W8.of_int 62));
    t4 <- (W64.of_int m4);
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
    out.[0] <- t0;
    out.[1] <- t1;
    out.[2] <- t2;
    out.[3] <- t3;
    return (out, msf);
  }
  proc fp_inv_ct_fn (out_p:W64.t Array4.t, in_p:W64.t Array4.t, msf:W64.t) : 
  W64.t Array4.t * W64.t = {
    var j:int;
    var x:W64.t Array4.t;
    x <- witness;
    j <- 0;
    while ((j < 4)) {
      x.[j] <- in_p.[j];
      j <- (j + 1);
    }
    x <@ fp_canon (x);
    (x, msf) <@ sg59_inv_generic (x, msf, 4611686014132419631,
    4611686018427387903, 4611686018427387903, 4611686018427387903, 255,
    2866531139136965327);
    j <- 0;
    while ((j < 4)) {
      out_p.[j] <- x.[j];
      j <- (j + 1);
    }
    return (out_p, msf);
  }
  proc fn_inv_ct_fn (out_p:W64.t Array4.t, in_p:W64.t Array4.t, msf:W64.t) : 
  W64.t Array4.t * W64.t = {
    var j:int;
    var x:W64.t Array4.t;
    x <- witness;
    j <- 0;
    while ((j < 4)) {
      x.[j] <- in_p.[j];
      j <- (j + 1);
    }
    x <@ fn_canon (x);
    (x, msf) <@ sg59_inv_generic (x, msf, 4598842128380346689,
    3079181878673178862, 4611686018427387883, 4611686018427387903, 255,
    3815112494326173377);
    j <- 0;
    while ((j < 4)) {
      out_p.[j] <- x.[j];
      j <- (j + 1);
    }
    return (out_p, msf);
  }
  proc ct_extract_digit_shifted (v:W64.t) : W64.t * W64.t = {
    var idx:W64.t;
    var neg_flag:W64.t;
    var b5:W64.t;
    var t:W64.t;
    var c5:W64.t;
    var neg_mask:W64.t;
    b5 <- v;
    b5 <- (b5 `&` (W64.of_int 1));
    t <- v;
    t <- (t `>>` (W8.of_int 3));
    t <- (t `&` (W64.of_int 2));
    b5 <- (b5 `|` t);
    t <- v;
    t <- (t `>>` (W8.of_int 6));
    t <- (t `&` (W64.of_int 4));
    b5 <- (b5 `|` t);
    t <- v;
    t <- (t `>>` (W8.of_int 9));
    t <- (t `&` (W64.of_int 8));
    b5 <- (b5 `|` t);
    t <- v;
    t <- (t `>>` (W8.of_int 12));
    t <- (t `&` (W64.of_int 16));
    b5 <- (b5 `|` t);
    c5 <- v;
    c5 <- (c5 `>>` (W8.of_int 20));
    c5 <- (c5 `&` (W64.of_int 1));
    neg_flag <- (W64.of_int 1);
    neg_flag <- (neg_flag - c5);
    neg_mask <- neg_flag;
    neg_mask <- (- neg_mask);
    idx <- b5;
    idx <- (idx `^` neg_mask);
    idx <- (idx `&` (W64.of_int 31));
    return (idx, neg_flag);
  }
  proc ct_comb_phase_fn (acc:W64.t Array12.t, w_p:W64.t Array11.t,
                         comb_tbl:W64.t, sh:W64.t, start_blk:W64.t, msf:W64.t) : 
  W64.t Array12.t * W64.t = {
    var s_tbl:W64.t;
    var s_sh:W64.t;
    var blk:W64.t;
    var s_blk:W64.t;
    var cont:bool;
    var v:W64.t;
    var sh64:W64.t;
    var sh8:W8.t;
    var idx:W64.t;
    var neg_flag:W64.t;
    var row_ptr:W64.t;
    var q_buf:W64.t Array8.t;
    var pq:W64.t Array8.t;
    pq <- witness;
    q_buf <- witness;
    s_tbl <- comb_tbl;
    s_sh <- sh;
    blk <- start_blk;
    s_blk <- blk;
    blk <- s_blk;
    blk <- (protect_64 blk msf);
    v <- w_p.[(W64.to_uint blk)];
    sh64 <- s_sh;
    sh64 <- (protect_64 sh64 msf);
    sh8 <- (truncateu8 sh64);
    v <- (v `>>` (sh8 `&` (W8.of_int 63)));
    (idx, neg_flag) <@ ct_extract_digit_shifted (v);
    row_ptr <- blk;
    row_ptr <- (row_ptr `<<` (W8.of_int 11));
    row_ptr <- (row_ptr + s_tbl);
    row_ptr <- (protect_64 row_ptr msf);
    pq <- q_buf;
    pq <@ comb_select_row32 (pq, row_ptr, idx, neg_flag);
    acc <@ rcb_add_mixed (acc, pq);
    q_buf <- pq;
    blk <- s_blk;
    blk <- (protect_64 blk msf);
    blk <- (blk + (W64.of_int 1));
    s_blk <- blk;
    cont <- (blk \ult (W64.of_int 11));
    while (cont) {
      msf <- (update_msf cont msf);
      blk <- s_blk;
      blk <- (protect_64 blk msf);
      v <- w_p.[(W64.to_uint blk)];
      sh64 <- s_sh;
      sh64 <- (protect_64 sh64 msf);
      sh8 <- (truncateu8 sh64);
      v <- (v `>>` (sh8 `&` (W8.of_int 63)));
      (idx, neg_flag) <@ ct_extract_digit_shifted (v);
      row_ptr <- blk;
      row_ptr <- (row_ptr `<<` (W8.of_int 11));
      row_ptr <- (row_ptr + s_tbl);
      row_ptr <- (protect_64 row_ptr msf);
      pq <- q_buf;
      pq <@ comb_select_row32 (pq, row_ptr, idx, neg_flag);
      acc <@ rcb_add_mixed (acc, pq);
      q_buf <- pq;
      blk <- s_blk;
      blk <- (protect_64 blk msf);
      blk <- (blk + (W64.of_int 1));
      s_blk <- blk;
      cont <- (blk \ult (W64.of_int 11));
    }
    msf <- (update_msf (! cont) msf);
    return (acc, msf);
  }
  proc ct_comb_mul_hom (acc:W64.t Array12.t, k_canon:W64.t Array4.t,
                        comb_tbl:W64.t, msf:W64.t) : W64.t Array12.t * W64.t = {
    var s_tbl:W64.t;
    var even_mask:W64.t;
    var n0:W64.t;
    var n1:W64.t;
    var n2:W64.t;
    var n3:W64.t;
    var cf:bool;
    var zero:W64.t;
    var m0:W64.t;
    var m1:W64.t;
    var m2:W64.t;
    var m3:W64.t;
    var m4:W64.t;
    var b0:W64.t;
    var t:W64.t;
    var b1:W64.t;
    var b2:W64.t;
    var b3:W64.t;
    var b4:W64.t;
    var w:W64.t Array11.t;
    var u:W64.t;
    var idx:W64.t;
    var neg_flag:W64.t;
    var row_ptr:W64.t;
    var q_buf:W64.t Array8.t;
    var pq:W64.t Array8.t;
    var j:int;
    var pw:W64.t Array11.t;
    var sh:W64.t;
    var start_blk:W64.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    pq <- witness;
    pw <- witness;
    q_buf <- witness;
    w <- witness;
    s_tbl <- comb_tbl;
    even_mask <- k_canon.[0];
    even_mask <- (even_mask `&` (W64.of_int 1));
    even_mask <- (even_mask - (W64.of_int 1));
    n0 <- (W64.of_int 13822214165235122497);
    n0 <- (n0 `&` even_mask);
    n1 <- (W64.of_int 13451932020343611451);
    n1 <- (n1 `&` even_mask);
    n2 <- (W64.of_int 18446744073709551614);
    n2 <- (n2 `&` even_mask);
    n3 <- (W64.of_int 18446744073709551615);
    n3 <- (n3 `&` even_mask);
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    m0 <- k_canon.[0];
    (cf, m0) <- (ADCX_64 m0 n0 cf);
    m1 <- k_canon.[1];
    (cf, m1) <- (ADCX_64 m1 n1 cf);
    m2 <- k_canon.[2];
    (cf, m2) <- (ADCX_64 m2 n2 cf);
    m3 <- k_canon.[3];
    (cf, m3) <- (ADCX_64 m3 n3 cf);
    m4 <- (W64.of_int 0);
    ( _4, m4) <- (ADCX_64 m4 zero cf);
    b0 <- m0;
    b0 <- (b0 `>>` (W8.of_int 1));
    t <- m1;
    t <- (t `<<` (W8.of_int 63));
    b0 <- (b0 `|` t);
    b1 <- m1;
    b1 <- (b1 `>>` (W8.of_int 1));
    t <- m2;
    t <- (t `<<` (W8.of_int 63));
    b1 <- (b1 `|` t);
    b2 <- m2;
    b2 <- (b2 `>>` (W8.of_int 1));
    t <- m3;
    t <- (t `<<` (W8.of_int 63));
    b2 <- (b2 `|` t);
    b3 <- m3;
    b3 <- (b3 `>>` (W8.of_int 1));
    t <- m4;
    t <- (t `<<` (W8.of_int 63));
    b3 <- (b3 `|` t);
    b4 <- (W64.of_int 128);
    t <- b0;
    t <- (t `&` (W64.of_int 16777215));
    w.[0] <- t;
    t <- b0;
    t <- (t `>>` (W8.of_int 24));
    t <- (t `&` (W64.of_int 16777215));
    w.[1] <- t;
    t <- b0;
    t <- (t `>>` (W8.of_int 48));
    u <- b1;
    u <- (u `<<` (W8.of_int 16));
    t <- (t `|` u);
    t <- (t `&` (W64.of_int 16777215));
    w.[2] <- t;
    t <- b1;
    t <- (t `>>` (W8.of_int 8));
    t <- (t `&` (W64.of_int 16777215));
    w.[3] <- t;
    t <- b1;
    t <- (t `>>` (W8.of_int 32));
    t <- (t `&` (W64.of_int 16777215));
    w.[4] <- t;
    t <- b1;
    t <- (t `>>` (W8.of_int 56));
    u <- b2;
    u <- (u `<<` (W8.of_int 8));
    t <- (t `|` u);
    t <- (t `&` (W64.of_int 16777215));
    w.[5] <- t;
    t <- b2;
    t <- (t `>>` (W8.of_int 16));
    t <- (t `&` (W64.of_int 16777215));
    w.[6] <- t;
    t <- b2;
    t <- (t `>>` (W8.of_int 40));
    t <- (t `&` (W64.of_int 16777215));
    w.[7] <- t;
    t <- b3;
    t <- (t `&` (W64.of_int 16777215));
    w.[8] <- t;
    t <- b3;
    t <- (t `>>` (W8.of_int 24));
    t <- (t `&` (W64.of_int 16777215));
    w.[9] <- t;
    t <- b3;
    t <- (t `>>` (W8.of_int 48));
    u <- b4;
    u <- (u `<<` (W8.of_int 16));
    t <- (t `|` u);
    t <- (t `&` (W64.of_int 16777215));
    w.[10] <- t;
    t <- w.[0];
    t <- (t `>>` (W8.of_int 3));
    (idx, neg_flag) <@ ct_extract_digit_shifted (t);
    row_ptr <- s_tbl;
    row_ptr <- (protect_64 row_ptr msf);
    pq <- q_buf;
    pq <@ comb_select_row32 (pq, row_ptr, idx, neg_flag);
    j <- 0;
    while ((j < 4)) {
      t <- pq.[j];
      acc.[j] <- t;
      t <- pq.[(4 + j)];
      acc.[(4 + j)] <- t;
      j <- (j + 1);
    }
    acc.[8] <- (W64.of_int 1);
    acc.[9] <- (W64.of_int 0);
    acc.[10] <- (W64.of_int 0);
    acc.[11] <- (W64.of_int 0);
    pw <- w;
    row_ptr <- s_tbl;
    row_ptr <- (protect_64 row_ptr msf);
    sh <- (W64.of_int 3);
    start_blk <- (W64.of_int 1);
    (acc, msf) <@ ct_comb_phase_fn (acc, pw, row_ptr, sh, start_blk, msf);
    acc <@ rcb_dbl (acc);
    pw <- w;
    row_ptr <- s_tbl;
    row_ptr <- (protect_64 row_ptr msf);
    sh <- (W64.of_int 2);
    start_blk <- (W64.of_int 0);
    (acc, msf) <@ ct_comb_phase_fn (acc, pw, row_ptr, sh, start_blk, msf);
    acc <@ rcb_dbl (acc);
    pw <- w;
    row_ptr <- s_tbl;
    row_ptr <- (protect_64 row_ptr msf);
    sh <- (W64.of_int 1);
    start_blk <- (W64.of_int 0);
    (acc, msf) <@ ct_comb_phase_fn (acc, pw, row_ptr, sh, start_blk, msf);
    acc <@ rcb_dbl (acc);
    pw <- w;
    row_ptr <- s_tbl;
    row_ptr <- (protect_64 row_ptr msf);
    sh <- (W64.of_int 0);
    start_blk <- (W64.of_int 0);
    (acc, msf) <@ ct_comb_phase_fn (acc, pw, row_ptr, sh, start_blk, msf);
    return (acc, msf);
  }
  proc sfj_k1_scalar_mul_base_ct_x86 (out_xy_p:W64.t, k_p:W64.t,
                                      comb_tbl:W64.t) : W64.t = {
    var is_fin:W64.t;
    var msf:W64.t;
    var s_outp:W64.t;
    var j:int;
    var k_c:W64.t Array4.t;
    var acc_buf:W64.t Array12.t;
    var pacc:W64.t Array12.t;
    var z_c:W64.t Array4.t;
    var z_or:W64.t;
    var t:W64.t;
    var fin_mask:W64.t;
    var s_fin:W64.t;
    var s_fmask:W64.t;
    var s_z:W64.t Array4.t;
    var pz:W64.t Array4.t;
    var s_zinv:W64.t Array4.t;
    var pzinv:W64.t Array4.t;
    var ax:W64.t Array4.t;
    var s_ax:W64.t Array4.t;
    var ay:W64.t Array4.t;
    var s_ay:W64.t Array4.t;
    acc_buf <- witness;
    ax <- witness;
    ay <- witness;
    k_c <- witness;
    pacc <- witness;
    pz <- witness;
    pzinv <- witness;
    s_ax <- witness;
    s_ay <- witness;
    s_z <- witness;
    s_zinv <- witness;
    z_c <- witness;
    msf <- (init_msf);
    out_xy_p <- (protect_64 out_xy_p msf);
    k_p <- (protect_64 k_p msf);
    comb_tbl <- (protect_64 comb_tbl msf);
    s_outp <- out_xy_p;
    j <- 0;
    while ((j < 4)) {
      k_c.[j] <-
      (loadW64 Glob.mem (W64.to_uint (k_p + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    k_c <@ fn_canon (k_c);
    pacc <- acc_buf;
    (pacc, msf) <@ ct_comb_mul_hom (pacc, k_c, comb_tbl, msf);
    j <- 0;
    while ((j < 4)) {
      z_c.[j] <- pacc.[(8 + j)];
      j <- (j + 1);
    }
    z_c <@ fp_canon (z_c);
    z_or <- z_c.[0];
    z_or <- (z_or `|` z_c.[1]);
    z_or <- (z_or `|` z_c.[2]);
    z_or <- (z_or `|` z_c.[3]);
    t <- z_or;
    t <- (- t);
    z_or <- (z_or `|` t);
    is_fin <- z_or;
    is_fin <- (is_fin `>>` (W8.of_int 63));
    fin_mask <- is_fin;
    fin_mask <- (- fin_mask);
    s_fin <- is_fin;
    s_fmask <- fin_mask;
    j <- 0;
    while ((j < 4)) {
      s_z.[j] <- z_c.[j];
      j <- (j + 1);
    }
    pz <- s_z;
    pzinv <- s_zinv;
    (pzinv, msf) <@ fp_inv_ct_fn (pzinv, pz, msf);
    s_zinv <- pzinv;
    j <- 0;
    while ((j < 4)) {
      ax.[j] <- pacc.[j];
      j <- (j + 1);
    }
    ax <@ fp_mul_s (ax, s_zinv);
    ax <@ fp_canon (ax);
    j <- 0;
    while ((j < 4)) {
      s_ax.[j] <- ax.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 4)) {
      ay.[j] <- pacc.[(4 + j)];
      j <- (j + 1);
    }
    ay <@ fp_mul_s (ay, s_zinv);
    ay <@ fp_canon (ay);
    j <- 0;
    while ((j < 4)) {
      s_ay.[j] <- ay.[j];
      j <- (j + 1);
    }
    out_xy_p <- s_outp;
    out_xy_p <- (protect_64 out_xy_p msf);
    fin_mask <- s_fmask;
    j <- 0;
    while ((j < 4)) {
      t <- s_ax.[j];
      t <- (t `&` fin_mask);
      Glob.mem <-
      (storeW64 Glob.mem (W64.to_uint (out_xy_p + (W64.of_int (8 * j)))) t);
      t <- s_ay.[j];
      t <- (t `&` fin_mask);
      Glob.mem <-
      (storeW64 Glob.mem
      (W64.to_uint ((out_xy_p + (W64.of_int 32)) + (W64.of_int (8 * j)))) 
      t);
      j <- (j + 1);
    }
    is_fin <- s_fin;
    return is_fin;
  }
  proc sfj_k1_sign_core_ct_x86 (out_rs_p:W64.t, d_p:W64.t, k_p:W64.t,
                                z_p:W64.t, comb_tbl:W64.t) : W64.t = {
    var status:W64.t;
    var msf:W64.t;
    var s_outp:W64.t;
    var s_kp:W64.t;
    var s_zp:W64.t;
    var s_tbl:W64.t;
    var j:int;
    var d_c:W64.t Array4.t;
    var s_d:W64.t Array4.t;
    var z_c:W64.t Array4.t;
    var s_z:W64.t Array4.t;
    var k_c:W64.t Array4.t;
    var s_k:W64.t Array4.t;
    var acc_buf:W64.t Array12.t;
    var pacc:W64.t Array12.t;
    var rx:W64.t Array4.t;
    var s_zfp:W64.t Array4.t;
    var p_in:W64.t Array4.t;
    var s_zinv:W64.t Array4.t;
    var p_out:W64.t Array4.t;
    var s_r:W64.t Array4.t;
    var s_kinv:W64.t Array4.t;
    var rd:W64.t Array4.t;
    var s_sc:W64.t Array4.t;
    var s_s:W64.t Array4.t;
    var z_or:W64.t;
    var t:W64.t;
    var k_or:W64.t;
    var r_or:W64.t;
    var s_or:W64.t;
    var ok_mask:W64.t;
    acc_buf <- witness;
    d_c <- witness;
    k_c <- witness;
    p_in <- witness;
    p_out <- witness;
    pacc <- witness;
    rd <- witness;
    rx <- witness;
    s_d <- witness;
    s_k <- witness;
    s_kinv <- witness;
    s_r <- witness;
    s_s <- witness;
    s_sc <- witness;
    s_z <- witness;
    s_zfp <- witness;
    s_zinv <- witness;
    z_c <- witness;
    msf <- (init_msf);
    out_rs_p <- (protect_64 out_rs_p msf);
    d_p <- (protect_64 d_p msf);
    k_p <- (protect_64 k_p msf);
    z_p <- (protect_64 z_p msf);
    comb_tbl <- (protect_64 comb_tbl msf);
    s_outp <- out_rs_p;
    s_kp <- k_p;
    s_zp <- z_p;
    s_tbl <- comb_tbl;
    j <- 0;
    while ((j < 4)) {
      d_c.[j] <-
      (loadW64 Glob.mem (W64.to_uint (d_p + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    d_c <@ fn_canon (d_c);
    j <- 0;
    while ((j < 4)) {
      s_d.[j] <- d_c.[j];
      j <- (j + 1);
    }
    z_p <- s_zp;
    z_p <- (protect_64 z_p msf);
    j <- 0;
    while ((j < 4)) {
      z_c.[j] <-
      (loadW64 Glob.mem (W64.to_uint (z_p + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    z_c <@ fn_canon (z_c);
    j <- 0;
    while ((j < 4)) {
      s_z.[j] <- z_c.[j];
      j <- (j + 1);
    }
    k_p <- s_kp;
    k_p <- (protect_64 k_p msf);
    j <- 0;
    while ((j < 4)) {
      k_c.[j] <-
      (loadW64 Glob.mem (W64.to_uint (k_p + (W64.of_int (8 * j)))));
      j <- (j + 1);
    }
    k_c <@ fn_canon (k_c);
    j <- 0;
    while ((j < 4)) {
      s_k.[j] <- k_c.[j];
      j <- (j + 1);
    }
    comb_tbl <- s_tbl;
    comb_tbl <- (protect_64 comb_tbl msf);
    pacc <- acc_buf;
    (pacc, msf) <@ ct_comb_mul_hom (pacc, k_c, comb_tbl, msf);
    j <- 0;
    while ((j < 4)) {
      rx.[j] <- pacc.[(8 + j)];
      j <- (j + 1);
    }
    rx <@ fp_canon (rx);
    j <- 0;
    while ((j < 4)) {
      s_zfp.[j] <- rx.[j];
      j <- (j + 1);
    }
    p_in <- s_zfp;
    p_out <- s_zinv;
    (p_out, msf) <@ fp_inv_ct_fn (p_out, p_in, msf);
    s_zinv <- p_out;
    j <- 0;
    while ((j < 4)) {
      rx.[j] <- pacc.[j];
      j <- (j + 1);
    }
    rx <@ fp_mul_s (rx, s_zinv);
    rx <@ fp_canon (rx);
    rx <@ fn_canon (rx);
    j <- 0;
    while ((j < 4)) {
      s_r.[j] <- rx.[j];
      j <- (j + 1);
    }
    p_in <- s_k;
    p_out <- s_kinv;
    (p_out, msf) <@ fn_inv_ct_fn (p_out, p_in, msf);
    s_kinv <- p_out;
    j <- 0;
    while ((j < 4)) {
      rd.[j] <- s_r.[j];
      j <- (j + 1);
    }
    rd <@ fn_mul_s (rd, s_d);
    j <- 0;
    while ((j < 4)) {
      z_c.[j] <- s_z.[j];
      j <- (j + 1);
    }
    rd <@ fn_add_inner (z_c, rd);
    s_sc <@ fn_mul_s (rd, s_kinv);
    j <- 0;
    while ((j < 4)) {
      s_s.[j] <- s_sc.[j];
      j <- (j + 1);
    }
    z_or <- s_zfp.[0];
    z_or <- (z_or `|` s_zfp.[1]);
    z_or <- (z_or `|` s_zfp.[2]);
    z_or <- (z_or `|` s_zfp.[3]);
    t <- z_or;
    t <- (- t);
    z_or <- (z_or `|` t);
    z_or <- (z_or `|>>` (W8.of_int 63));
    k_or <- s_k.[0];
    k_or <- (k_or `|` s_k.[1]);
    k_or <- (k_or `|` s_k.[2]);
    k_or <- (k_or `|` s_k.[3]);
    t <- k_or;
    t <- (- t);
    k_or <- (k_or `|` t);
    k_or <- (k_or `|>>` (W8.of_int 63));
    r_or <- s_r.[0];
    r_or <- (r_or `|` s_r.[1]);
    r_or <- (r_or `|` s_r.[2]);
    r_or <- (r_or `|` s_r.[3]);
    t <- r_or;
    t <- (- t);
    r_or <- (r_or `|` t);
    r_or <- (r_or `|>>` (W8.of_int 63));
    s_or <- s_s.[0];
    s_or <- (s_or `|` s_s.[1]);
    s_or <- (s_or `|` s_s.[2]);
    s_or <- (s_or `|` s_s.[3]);
    t <- s_or;
    t <- (- t);
    s_or <- (s_or `|` t);
    s_or <- (s_or `|>>` (W8.of_int 63));
    ok_mask <- z_or;
    ok_mask <- (ok_mask `&` k_or);
    ok_mask <- (ok_mask `&` r_or);
    ok_mask <- (ok_mask `&` s_or);
    out_rs_p <- s_outp;
    out_rs_p <- (protect_64 out_rs_p msf);
    j <- 0;
    while ((j < 4)) {
      t <- s_r.[j];
      t <- (t `&` ok_mask);
      Glob.mem <-
      (storeW64 Glob.mem (W64.to_uint (out_rs_p + (W64.of_int (8 * j)))) t);
      t <- s_s.[j];
      t <- (t `&` ok_mask);
      Glob.mem <-
      (storeW64 Glob.mem
      (W64.to_uint ((out_rs_p + (W64.of_int 32)) + (W64.of_int (8 * j)))) 
      t);
      j <- (j + 1);
    }
    t <- ok_mask;
    t <- (t `&` (W64.of_int 2));
    status <- (W64.of_int 2);
    status <- (status - t);
    return status;
  }
}.
