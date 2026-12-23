/*
 * Selune CAG-31 Bidirectional Multi-Oracle C Driver (Zero Python).
 *
 * Links three independent system C cryptographic libraries:
 *   1. OpenSSL 3.x libcrypto (secp256k1 + prime256v1, RFC 6979)
 *   2. libgcrypt (secp256k1 + NIST P-256, RFC 6979)
 *   3. Nettle / Hogweed 4.x (native nettle_get_secp_256r1() ecdsa_sign/ecdsa_verify
 *      on P-256; independent Nettle 4.0 SHA-256/HMAC-SHA256 RFC 6979 + GNU GMP
 *      textbook affine ECDSA reference on secp256k1 since Nettle 4.0 upstream
 *      omits secp256k1)
 *
 * Commands:
 *   cag31_c_oracle versions
 *   cag31_c_oracle sign-batch   <openssl|libgcrypt|nettle> <secp256k1|p256> <in.tsv> <out.tsv>
 *   cag31_c_oracle verify-batch <openssl|libgcrypt|nettle> <secp256k1|p256> <in.tsv> <out.json>
 */

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>

#include <openssl/evp.h>
#include <openssl/ec.h>
#include <openssl/bn.h>
#include <openssl/ecdsa.h>
#include <openssl/param_build.h>
#include <openssl/core_names.h>
#include <openssl/err.h>
#include <openssl/opensslv.h>

#include <gcrypt.h>

#include <nettle/ecdsa.h>
#include <nettle/ecc-curve.h>
#include <nettle/sha2.h>
#include <nettle/hmac.h>
#include <nettle/version.h>

#ifdef SF_NETTLE_LENGTH_ARG
#define SF_DIGEST_LENGTH SHA256_DIGEST_SIZE,
#else
#define SF_DIGEST_LENGTH
#endif
#include <gmp.h>

static void hex_encode(const uint8_t *in, size_t len, char *out) {
    static const char H[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[2 * i] = H[(in[i] >> 4) & 0x0f];
        out[2 * i + 1] = H[in[i] & 0x0f];
    }
    out[2 * len] = '\0';
}

static int hex_nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int hex_decode(const char *hex, uint8_t *out, size_t max_len) {
    size_t n = strlen(hex);
    if (n % 2 != 0 || n / 2 > max_len) return -1;
    for (size_t i = 0; i < n / 2; i++) {
        int hi = hex_nibble(hex[2 * i]);
        int lo = hex_nibble(hex[2 * i + 1]);
        if (hi < 0 || lo < 0) return -1;
        out[i] = (uint8_t)((hi << 4) | lo);
    }
    return (int)(n / 2);
}

static void mpz_to_be32(const mpz_t v, uint8_t out[32]) {
    memset(out, 0, 32);
    size_t cnt = (mpz_sizeinbase(v, 2) + 7) / 8;
    if (cnt == 0 || cnt > 32) return;
    size_t written = 0;
    mpz_export(out + (32 - cnt), &written, 1, 1, 1, 0, v);
}

static int encode_der_rs(const uint8_t r[32], const uint8_t s[32], uint8_t *der_out, size_t *der_len) {
    ECDSA_SIG *sig = ECDSA_SIG_new();
    BIGNUM *br = BN_bin2bn(r, 32, NULL);
    BIGNUM *bs = BN_bin2bn(s, 32, NULL);
    if (!sig || !br || !bs) {
        BN_free(br);
        BN_free(bs);
        ECDSA_SIG_free(sig);
        return 0;
    }
    ECDSA_SIG_set0(sig, br, bs);
    unsigned char *der = NULL;
    int len = i2d_ECDSA_SIG(sig, &der);
    ECDSA_SIG_free(sig);
    if (len <= 0 || !der || (size_t)len > *der_len) {
        OPENSSL_free(der);
        return 0;
    }
    memcpy(der_out, der, (size_t)len);
    *der_len = (size_t)len;
    OPENSSL_free(der);
    return 1;
}

static int compute_pub_openssl(
    const char *group_name,
    const uint8_t priv[32],
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65]
) {
    int ok = 0;
    EC_GROUP *grp = EC_GROUP_new_by_curve_name(OBJ_sn2nid(group_name));
    BIGNUM *d = BN_bin2bn(priv, 32, NULL);
    EC_POINT *pub = grp ? EC_POINT_new(grp) : NULL;
    if (!grp || !d || !pub) goto done;
    if (!EC_POINT_mul(grp, pub, d, NULL, NULL, NULL)) goto done;
    if (EC_POINT_point2oct(grp, pub, POINT_CONVERSION_COMPRESSED, pub_comp, 33, NULL) != 33) goto done;
    if (EC_POINT_point2oct(grp, pub, POINT_CONVERSION_UNCOMPRESSED, pub_uncomp, 65, NULL) != 65) goto done;
    ok = 1;
done:
    EC_POINT_free(pub);
    BN_free(d);
    EC_GROUP_free(grp);
    return ok;
}

/* =========================================================================
 * Oracle 1: OpenSSL 3.x libcrypto (secp256k1 + prime256v1)
 * ========================================================================= */

static int openssl_sign_case(
    const char *group_name,
    const uint8_t priv[32],
    const uint8_t *msg,
    size_t msg_len,
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    int ok = 0;
    if (!compute_pub_openssl(group_name, priv, pub_comp, pub_uncomp)) return 0;

    BIGNUM *d = BN_bin2bn(priv, 32, NULL);
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params = NULL;
    EVP_PKEY_CTX *kctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    EVP_MD_CTX *mctx = EVP_MD_CTX_new();
    EVP_PKEY_CTX *sctx = NULL;
    uint8_t sig_der[128];
    size_t sig_len = sizeof(sig_der);

    if (!d || !bld || !kctx || !mctx) goto done;
    if (!OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group_name, 0)) goto done;
    if (!OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65)) goto done;
    if (!OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PRIV_KEY, d)) goto done;
    params = OSSL_PARAM_BLD_to_param(bld);
    if (!params) goto done;
    if (EVP_PKEY_fromdata_init(kctx) <= 0) goto done;
    if (EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_KEYPAIR, params) <= 0) goto done;

    if (EVP_DigestSignInit_ex(mctx, &sctx, "SHA256", NULL, NULL, pkey, NULL) <= 0) goto done;
    unsigned int nonce_type = 1; /* RFC 6979 */
    OSSL_PARAM sparams[2];
    sparams[0] = OSSL_PARAM_construct_uint(OSSL_SIGNATURE_PARAM_NONCE_TYPE, &nonce_type);
    sparams[1] = OSSL_PARAM_construct_end();
    if (EVP_PKEY_CTX_set_params(sctx, sparams) <= 0) goto done;
    if (EVP_DigestSign(mctx, sig_der, &sig_len, msg, msg_len) <= 0) goto done;
    if (sig_len > *der_len_out) goto done;
    memcpy(der_out, sig_der, sig_len);
    *der_len_out = sig_len;

    const unsigned char *p = sig_der;
    ECDSA_SIG *esig = d2i_ECDSA_SIG(NULL, &p, (long)sig_len);
    if (!esig) goto done;
    const BIGNUM *r = NULL, *s = NULL;
    ECDSA_SIG_get0(esig, &r, &s);
    BN_bn2binpad(r, r_out, 32);
    BN_bn2binpad(s, s_out, 32);
    ECDSA_SIG_free(esig);
    ok = 1;

done:
    EVP_MD_CTX_free(mctx);
    EVP_PKEY_free(pkey);
    EVP_PKEY_CTX_free(kctx);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    BN_free(d);
    return ok;
}

static int openssl_verify_case(
    const char *group_name,
    const uint8_t pub_uncomp[65],
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t r_in[32],
    const uint8_t s_in[32]
) {
    int ok = 0;
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params = NULL;
    EVP_PKEY_CTX *kctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    EVP_MD_CTX *mctx = EVP_MD_CTX_new();
    uint8_t der[128];
    size_t der_len = sizeof(der);

    if (!bld || !kctx || !mctx) goto done;
    if (!encode_der_rs(r_in, s_in, der, &der_len)) goto done;
    if (!OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group_name, 0)) goto done;
    if (!OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65)) goto done;
    params = OSSL_PARAM_BLD_to_param(bld);
    if (!params) goto done;
    if (EVP_PKEY_fromdata_init(kctx) <= 0) goto done;
    if (EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_PUBLIC_KEY, params) <= 0) goto done;
    if (EVP_DigestVerifyInit_ex(mctx, NULL, "SHA256", NULL, NULL, pkey, NULL) <= 0) goto done;
    ok = (EVP_DigestVerify(mctx, der, der_len, msg, msg_len) == 1) ? 1 : 0;

done:
    EVP_MD_CTX_free(mctx);
    EVP_PKEY_free(pkey);
    EVP_PKEY_CTX_free(kctx);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    return ok;
}

/* =========================================================================
 * Oracle 2: libgcrypt (secp256k1 + NIST P-256, RFC 6979)
 * ========================================================================= */

static int gcrypt_sign_case(
    const char *gcry_curve,
    const char *ossl_group,
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    if (!compute_pub_openssl(ossl_group, priv, pub_comp, pub_uncomp)) return 0;

    gcry_sexp_t s_key = NULL, s_data = NULL, s_sig = NULL;
    if (gcry_sexp_build(&s_key, NULL, "(private-key (ecc (curve %s) (d %b)))", gcry_curve, 32, priv)) {
        return 0;
    }
    if (gcry_sexp_build(&s_data, NULL, "(data (flags rfc6979) (hash sha256 %b))", 32, digest)) {
        gcry_sexp_release(s_key);
        return 0;
    }
    gcry_error_t err = gcry_pk_sign(&s_sig, s_data, s_key);
    gcry_sexp_release(s_data);
    gcry_sexp_release(s_key);
    if (err) return 0;

    gcry_sexp_t sr = gcry_sexp_find_token(s_sig, "r", 0);
    gcry_sexp_t ss = gcry_sexp_find_token(s_sig, "s", 0);
    gcry_mpi_t mr = sr ? gcry_sexp_nth_mpi(sr, 1, GCRYMPI_FMT_USG) : NULL;
    gcry_mpi_t ms = ss ? gcry_sexp_nth_mpi(ss, 1, GCRYMPI_FMT_USG) : NULL;
    int ok = 0;
    if (mr && ms) {
        memset(r_out, 0, 32);
        memset(s_out, 0, 32);
        size_t rlen = (gcry_mpi_get_nbits(mr) + 7) / 8;
        size_t slen = (gcry_mpi_get_nbits(ms) + 7) / 8;
        size_t nw = 0;
        if (rlen <= 32 && slen <= 32) {
            if (rlen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, r_out + (32 - rlen), rlen, &nw, mr);
            if (slen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, s_out + (32 - slen), slen, &nw, ms);
            ok = encode_der_rs(r_out, s_out, der_out, der_len_out);
        }
    }
    if (mr) gcry_mpi_release(mr);
    if (ms) gcry_mpi_release(ms);
    if (sr) gcry_sexp_release(sr);
    if (ss) gcry_sexp_release(ss);
    gcry_sexp_release(s_sig);
    return ok;
}

static int gcrypt_verify_case(
    const char *gcry_curve,
    const uint8_t pub_uncomp[65],
    const uint8_t digest[32],
    const uint8_t r_in[32],
    const uint8_t s_in[32]
) {
    gcry_sexp_t s_key = NULL, s_data = NULL, s_sig = NULL;
    if (gcry_sexp_build(&s_key, NULL, "(public-key (ecc (curve %s) (q %b)))", gcry_curve, 65, pub_uncomp)) {
        return 0;
    }
    if (gcry_sexp_build(&s_data, NULL, "(data (flags raw) (value %b))", 32, digest)) {
        gcry_sexp_release(s_key);
        return 0;
    }
    if (gcry_sexp_build(&s_sig, NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, r_in, 32, s_in)) {
        gcry_sexp_release(s_data);
        gcry_sexp_release(s_key);
        return 0;
    }
    gcry_error_t err = gcry_pk_verify(s_sig, s_data, s_key);
    gcry_sexp_release(s_sig);
    gcry_sexp_release(s_data);
    gcry_sexp_release(s_key);
    return err == 0 ? 1 : 0;
}

/* =========================================================================
 * Oracle 3a: Nettle / Hogweed 4.0 native P-256 (`nettle_get_secp_256r1`)
 * ========================================================================= */

typedef struct {
    uint8_t seed[32];
    uint64_t counter;
} DetSha256Prng;

static void det_prng_fill(void *ctx_ptr, size_t length, uint8_t *dst) {
    DetSha256Prng *prng = (DetSha256Prng *)ctx_ptr;
    size_t pos = 0;
    while (pos < length) {
        struct sha256_ctx sc;
        uint8_t block[32];
        uint8_t ctr[8];
        for (int i = 0; i < 8; i++) {
            ctr[i] = (uint8_t)((prng->counter >> (56 - 8 * i)) & 0xffU);
        }
        prng->counter++;
        sha256_init(&sc);
        sha256_update(&sc, 32, prng->seed);
        sha256_update(&sc, 8, ctr);
        sha256_digest(&sc, SF_DIGEST_LENGTH block);
        size_t take = (length - pos < 32) ? (length - pos) : 32;
        memcpy(dst + pos, block, take);
        pos += take;
    }
}

static int nettle_sign_p256(
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    const struct ecc_curve *ecc = nettle_get_secp_256r1();
    struct ecc_scalar key;
    struct ecc_point pub;
    struct dsa_signature sig;
    mpz_t md, mx, my;
    mpz_init(md);
    mpz_init(mx);
    mpz_init(my);
    mpz_import(md, 32, 1, 1, 1, 0, priv);

    ecc_scalar_init(&key, ecc);
    ecc_point_init(&pub, ecc);
    int ok = 0;
    if (ecc_scalar_set(&key, md)) {
        ecc_point_mul_g(&pub, &key);
        ecc_point_get(&pub, mx, my);
        pub_uncomp[0] = 0x04;
        mpz_to_be32(mx, pub_uncomp + 1);
        mpz_to_be32(my, pub_uncomp + 33);
        pub_comp[0] = (mpz_tstbit(my, 0) ? 0x03 : 0x02);
        memcpy(pub_comp + 1, pub_uncomp + 1, 32);

        DetSha256Prng prng;
        struct hmac_sha256_ctx hctx;
        hmac_sha256_set_key(&hctx, 32, priv);
        hmac_sha256_update(&hctx, 32, digest);
        hmac_sha256_digest(&hctx, SF_DIGEST_LENGTH prng.seed);
        prng.counter = 1;

        dsa_signature_init(&sig);
        ecdsa_sign(&key, &prng, det_prng_fill, 32, digest, &sig);
        mpz_to_be32(sig.r, r_out);
        mpz_to_be32(sig.s, s_out);
        ok = encode_der_rs(r_out, s_out, der_out, der_len_out);
        dsa_signature_clear(&sig);
    }
    ecc_point_clear(&pub);
    ecc_scalar_clear(&key);
    mpz_clear(md);
    mpz_clear(mx);
    mpz_clear(my);
    return ok;
}

static int nettle_verify_p256(
    const uint8_t pub_uncomp[65],
    const uint8_t digest[32],
    const uint8_t r_in[32],
    const uint8_t s_in[32]
) {
    struct ecc_point pub;
    struct dsa_signature sig;
    mpz_t x, y;
    mpz_init(x);
    mpz_init(y);
    mpz_import(x, 32, 1, 1, 1, 0, pub_uncomp + 1);
    mpz_import(y, 32, 1, 1, 1, 0, pub_uncomp + 33);
    ecc_point_init(&pub, nettle_get_secp_256r1());
    int ok = 0;
    if (ecc_point_set(&pub, x, y)) {
        dsa_signature_init(&sig);
        mpz_import(sig.r, 32, 1, 1, 1, 0, r_in);
        mpz_import(sig.s, 32, 1, 1, 1, 0, s_in);
        ok = ecdsa_verify(&pub, 32, digest, &sig) ? 1 : 0;
        dsa_signature_clear(&sig);
    }
    ecc_point_clear(&pub);
    mpz_clear(x);
    mpz_clear(y);
    return ok;
}

/* =========================================================================
 * Oracle 3b: Independent Nettle 4.0 SHA-256/HMAC-SHA256 RFC 6979 + GNU GMP
 * textbook affine ECDSA reference for secp256k1 (since Nettle/Hogweed 4.0
 * upstream ships P-256 only and omits secp256k1).
 * ========================================================================= */

typedef struct {
    mpz_t p, n, gx, gy;
    int initialized;
} GmpSecp256k1;

static GmpSecp256k1 G_SECP;

static void gmp_secp_init(void) {
    if (G_SECP.initialized) return;
    mpz_init_set_str(G_SECP.p,  "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f", 16);
    mpz_init_set_str(G_SECP.n,  "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", 16);
    mpz_init_set_str(G_SECP.gx, "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798", 16);
    mpz_init_set_str(G_SECP.gy, "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8", 16);
    G_SECP.initialized = 1;
}

typedef struct {
    mpz_t x, y;
    int inf;
} GmpAffPt;

static void gmp_pt_init(GmpAffPt *pt) {
    mpz_init(pt->x);
    mpz_init(pt->y);
    pt->inf = 1;
}

static void gmp_pt_clear(GmpAffPt *pt) {
    mpz_clear(pt->x);
    mpz_clear(pt->y);
}

static void gmp_pt_set(GmpAffPt *dst, const GmpAffPt *src) {
    mpz_set(dst->x, src->x);
    mpz_set(dst->y, src->y);
    dst->inf = src->inf;
}

static void gmp_secp_add(GmpAffPt *out, const GmpAffPt *a, const GmpAffPt *b) {
    if (a->inf) { gmp_pt_set(out, b); return; }
    if (b->inf) { gmp_pt_set(out, a); return; }

    mpz_t lam, num, den, inv, x3, y3;
    mpz_inits(lam, num, den, inv, x3, y3, NULL);
    if (mpz_cmp(a->x, b->x) == 0) {
        mpz_add(num, a->y, b->y);
        mpz_mod(num, num, G_SECP.p);
        if (mpz_sgn(num) == 0 || mpz_sgn(a->y) == 0) {
            out->inf = 1;
            mpz_clears(lam, num, den, inv, x3, y3, NULL);
            return;
        }
        /* Doubling: lam = 3*x1^2 / (2*y1) mod p (a = 0) */
        mpz_mul(num, a->x, a->x);
        mpz_mul_ui(num, num, 3);
        mpz_mod(num, num, G_SECP.p);
        mpz_mul_ui(den, a->y, 2);
        mpz_mod(den, den, G_SECP.p);
    } else {
        mpz_sub(num, b->y, a->y);
        mpz_mod(num, num, G_SECP.p);
        mpz_sub(den, b->x, a->x);
        mpz_mod(den, den, G_SECP.p);
    }
    if (!mpz_invert(inv, den, G_SECP.p)) {
        out->inf = 1;
        mpz_clears(lam, num, den, inv, x3, y3, NULL);
        return;
    }
    mpz_mul(lam, num, inv);
    mpz_mod(lam, lam, G_SECP.p);
    mpz_mul(x3, lam, lam);
    mpz_sub(x3, x3, a->x);
    mpz_sub(x3, x3, b->x);
    mpz_mod(x3, x3, G_SECP.p);
    mpz_sub(y3, a->x, x3);
    mpz_mul(y3, y3, lam);
    mpz_sub(y3, y3, a->y);
    mpz_mod(y3, y3, G_SECP.p);

    mpz_set(out->x, x3);
    mpz_set(out->y, y3);
    out->inf = 0;
    mpz_clears(lam, num, den, inv, x3, y3, NULL);
}

static void gmp_secp_mul(GmpAffPt *out, const GmpAffPt *base, const mpz_t k) {
    GmpAffPt acc, addend, tmp;
    gmp_pt_init(&acc);
    gmp_pt_init(&addend);
    gmp_pt_init(&tmp);
    gmp_pt_set(&addend, base);
    size_t nbits = mpz_sizeinbase(k, 2);
    for (size_t i = 0; i < nbits; i++) {
        if (mpz_tstbit(k, i)) {
            gmp_secp_add(&tmp, &acc, &addend);
            gmp_pt_set(&acc, &tmp);
        }
        gmp_secp_add(&tmp, &addend, &addend);
        gmp_pt_set(&addend, &tmp);
    }
    gmp_pt_set(out, &acc);
    gmp_pt_clear(&acc);
    gmp_pt_clear(&addend);
    gmp_pt_clear(&tmp);
}

static int nettle_rfc6979_secp256k1_k(const uint8_t priv[32], const uint8_t digest[32], mpz_t k_out) {
    uint8_t V[32], K[32], h1[32];
    mpz_t mz;
    mpz_init(mz);
    mpz_import(mz, 32, 1, 1, 1, 0, digest);
    mpz_mod(mz, mz, G_SECP.n);
    mpz_to_be32(mz, h1);
    mpz_clear(mz);

    memset(V, 0x01, 32);
    memset(K, 0x00, 32);

    struct hmac_sha256_ctx h;
    uint8_t zero = 0x00, one = 0x01;
    hmac_sha256_set_key(&h, 32, K);
    hmac_sha256_update(&h, 32, V);
    hmac_sha256_update(&h, 1, &zero);
    hmac_sha256_update(&h, 32, priv);
    hmac_sha256_update(&h, 32, h1);
    hmac_sha256_digest(&h, SF_DIGEST_LENGTH K);

    hmac_sha256_set_key(&h, 32, K);
    hmac_sha256_update(&h, 32, V);
    hmac_sha256_digest(&h, SF_DIGEST_LENGTH V);

    hmac_sha256_set_key(&h, 32, K);
    hmac_sha256_update(&h, 32, V);
    hmac_sha256_update(&h, 1, &one);
    hmac_sha256_update(&h, 32, priv);
    hmac_sha256_update(&h, 32, h1);
    hmac_sha256_digest(&h, SF_DIGEST_LENGTH K);

    hmac_sha256_set_key(&h, 32, K);
    hmac_sha256_update(&h, 32, V);
    hmac_sha256_digest(&h, SF_DIGEST_LENGTH V);

    for (int attempt = 0; attempt < 64; attempt++) {
        hmac_sha256_set_key(&h, 32, K);
        hmac_sha256_update(&h, 32, V);
        hmac_sha256_digest(&h, SF_DIGEST_LENGTH V);
        mpz_import(k_out, 32, 1, 1, 1, 0, V);
        if (mpz_sgn(k_out) > 0 && mpz_cmp(k_out, G_SECP.n) < 0) {
            return 1;
        }
        hmac_sha256_set_key(&h, 32, K);
        hmac_sha256_update(&h, 32, V);
        hmac_sha256_update(&h, 1, &zero);
        hmac_sha256_digest(&h, SF_DIGEST_LENGTH K);
        hmac_sha256_set_key(&h, 32, K);
        hmac_sha256_update(&h, 32, V);
        hmac_sha256_digest(&h, SF_DIGEST_LENGTH V);
    }
    return 0;
}

static int nettle_gmp_sign_secp256k1(
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    gmp_secp_init();
    GmpAffPt G, Q, R;
    gmp_pt_init(&G);
    gmp_pt_init(&Q);
    gmp_pt_init(&R);
    mpz_set(G.x, G_SECP.gx);
    mpz_set(G.y, G_SECP.gy);
    G.inf = 0;

    mpz_t d, k, z, r, s, kinv, tmp;
    mpz_inits(d, k, z, r, s, kinv, tmp, NULL);
    mpz_import(d, 32, 1, 1, 1, 0, priv);
    mpz_import(z, 32, 1, 1, 1, 0, digest);
    mpz_mod(z, z, G_SECP.n);

    gmp_secp_mul(&Q, &G, d);
    int ok = 0;
    if (!Q.inf && nettle_rfc6979_secp256k1_k(priv, digest, k)) {
        pub_uncomp[0] = 0x04;
        mpz_to_be32(Q.x, pub_uncomp + 1);
        mpz_to_be32(Q.y, pub_uncomp + 33);
        pub_comp[0] = mpz_tstbit(Q.y, 0) ? 0x03 : 0x02;
        memcpy(pub_comp + 1, pub_uncomp + 1, 32);

        gmp_secp_mul(&R, &G, k);
        if (!R.inf) {
            mpz_mod(r, R.x, G_SECP.n);
            if (mpz_sgn(r) > 0 && mpz_invert(kinv, k, G_SECP.n)) {
                mpz_mul(tmp, r, d);
                mpz_add(tmp, tmp, z);
                mpz_mul(s, kinv, tmp);
                mpz_mod(s, s, G_SECP.n);
                if (mpz_sgn(s) > 0) {
                    mpz_to_be32(r, r_out);
                    mpz_to_be32(s, s_out);
                    ok = encode_der_rs(r_out, s_out, der_out, der_len_out);
                }
            }
        }
    }

    mpz_clears(d, k, z, r, s, kinv, tmp, NULL);
    gmp_pt_clear(&G);
    gmp_pt_clear(&Q);
    gmp_pt_clear(&R);
    return ok;
}

static int nettle_gmp_verify_secp256k1(
    const uint8_t pub_uncomp[65],
    const uint8_t digest[32],
    const uint8_t r_in[32],
    const uint8_t s_in[32]
) {
    gmp_secp_init();
    if (pub_uncomp[0] != 0x04) return 0;

    GmpAffPt G, Q, P1, P2, R;
    gmp_pt_init(&G);
    gmp_pt_init(&Q);
    gmp_pt_init(&P1);
    gmp_pt_init(&P2);
    gmp_pt_init(&R);
    mpz_set(G.x, G_SECP.gx);
    mpz_set(G.y, G_SECP.gy);
    G.inf = 0;

    mpz_import(Q.x, 32, 1, 1, 1, 0, pub_uncomp + 1);
    mpz_import(Q.y, 32, 1, 1, 1, 0, pub_uncomp + 33);
    Q.inf = 0;

    mpz_t r, s, z, w, u1, u2, lhs, rhs, v;
    mpz_inits(r, s, z, w, u1, u2, lhs, rhs, v, NULL);
    mpz_import(r, 32, 1, 1, 1, 0, r_in);
    mpz_import(s, 32, 1, 1, 1, 0, s_in);
    mpz_import(z, 32, 1, 1, 1, 0, digest);
    mpz_mod(z, z, G_SECP.n);

    int ok = 0;
    /* Validate Q on curve y^2 = x^3 + 7 mod p and 1 <= r,s < n */
    if (mpz_cmp(Q.x, G_SECP.p) < 0 && mpz_cmp(Q.y, G_SECP.p) < 0 &&
        mpz_sgn(r) > 0 && mpz_cmp(r, G_SECP.n) < 0 &&
        mpz_sgn(s) > 0 && mpz_cmp(s, G_SECP.n) < 0) {
        mpz_mul(lhs, Q.y, Q.y);
        mpz_mod(lhs, lhs, G_SECP.p);
        mpz_mul(rhs, Q.x, Q.x);
        mpz_mod(rhs, rhs, G_SECP.p);
        mpz_mul(rhs, rhs, Q.x);
        mpz_add_ui(rhs, rhs, 7);
        mpz_mod(rhs, rhs, G_SECP.p);
        if (mpz_cmp(lhs, rhs) == 0 && mpz_invert(w, s, G_SECP.n)) {
            mpz_mul(u1, z, w);
            mpz_mod(u1, u1, G_SECP.n);
            mpz_mul(u2, r, w);
            mpz_mod(u2, u2, G_SECP.n);
            gmp_secp_mul(&P1, &G, u1);
            gmp_secp_mul(&P2, &Q, u2);
            gmp_secp_add(&R, &P1, &P2);
            if (!R.inf) {
                mpz_mod(v, R.x, G_SECP.n);
                ok = (mpz_cmp(v, r) == 0) ? 1 : 0;
            }
        }
    }

    mpz_clears(r, s, z, w, u1, u2, lhs, rhs, v, NULL);
    gmp_pt_clear(&G);
    gmp_pt_clear(&Q);
    gmp_pt_clear(&P1);
    gmp_pt_clear(&P2);
    gmp_pt_clear(&R);
    return ok;
}

/* =========================================================================
 * Batch Drivers
 * ========================================================================= */

static int cmd_sign_batch(
    const char *oracle,
    const char *curve,
    const char *in_path,
    const char *out_path
) {
    FILE *fin = fopen(in_path, "r");
    FILE *fout = fopen(out_path, "w");
    if (!fin || !fout) {
        fprintf(stderr, "failed opening %s or %s\n", in_path, out_path);
        if (fin) fclose(fin);
        if (fout) fclose(fout);
        return 1;
    }

    int is_k1 = (strcmp(curve, "secp256k1") == 0);
    int is_p2 = (strcmp(curve, "p256") == 0);
    if (!is_k1 && !is_p2) {
        fprintf(stderr, "unsupported curve: %s\n", curve);
        fclose(fin);
        fclose(fout);
        return 1;
    }
    const char *ossl_grp = is_k1 ? "secp256k1" : "prime256v1";
    const char *gcry_crv = is_k1 ? "secp256k1" : "NIST P-256";

    char line[4096];
    while (fgets(line, sizeof(line), fin)) {
        size_t n = strlen(line);
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) line[--n] = '\0';
        if (n == 0) continue;

        char *c0 = line;
        char *c1 = strchr(c0, '\t');
        if (!c1) return 1;
        *c1++ = '\0';
        char *c2 = strchr(c1, '\t');
        if (!c2) return 1;
        *c2++ = '\0';
        char *c3 = strchr(c2, '\t');
        if (!c3) return 1;
        *c3++ = '\0';

        uint8_t priv[32], msg[512], digest[32];
        if (hex_decode(c1, priv, 32) != 32) return 1;
        int msg_len = hex_decode(c2, msg, sizeof(msg));
        if (msg_len < 0) return 1;
        if (hex_decode(c3, digest, 32) != 32) return 1;

        uint8_t pub_comp[33], pub_uncomp[65], r[32], s[32], der[128];
        size_t der_len = sizeof(der);
        int ok = 0;

        if (strcmp(oracle, "openssl") == 0) {
            ok = openssl_sign_case(ossl_grp, priv, msg, (size_t)msg_len, pub_comp, pub_uncomp, r, s, der, &der_len);
        } else if (strcmp(oracle, "libgcrypt") == 0) {
            ok = gcrypt_sign_case(gcry_crv, ossl_grp, priv, digest, pub_comp, pub_uncomp, r, s, der, &der_len);
        } else if (strcmp(oracle, "nettle") == 0) {
            if (is_p2) {
                ok = nettle_sign_p256(priv, digest, pub_comp, pub_uncomp, r, s, der, &der_len);
            } else {
                ok = nettle_gmp_sign_secp256k1(priv, digest, pub_comp, pub_uncomp, r, s, der, &der_len);
            }
        } else {
            fprintf(stderr, "unknown oracle: %s\n", oracle);
            fclose(fin);
            fclose(fout);
            return 1;
        }
        if (!ok) {
            fprintf(stderr, "sign failed: oracle=%s curve=%s row=%s\n", oracle, curve, c0);
            fclose(fin);
            fclose(fout);
            return 1;
        }

        char pub_c_hex[67], pub_u_hex[131], r_hex[65], s_hex[65], der_hex[257];
        hex_encode(pub_comp, 33, pub_c_hex);
        hex_encode(pub_uncomp, 65, pub_u_hex);
        hex_encode(r, 32, r_hex);
        hex_encode(s, 32, s_hex);
        hex_encode(der, der_len, der_hex);
        fprintf(fout, "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", c0, pub_c_hex, pub_u_hex, c3, r_hex, s_hex, der_hex);
    }
    fclose(fin);
    fclose(fout);
    return 0;
}

static int cmd_verify_batch(
    const char *oracle,
    const char *curve,
    const char *in_path,
    const char *out_path
) {
    FILE *fin = fopen(in_path, "r");
    FILE *fout = fopen(out_path, "w");
    if (!fin || !fout) {
        fprintf(stderr, "failed opening %s or %s\n", in_path, out_path);
        if (fin) fclose(fin);
        if (fout) fclose(fout);
        return 1;
    }

    int is_k1 = (strcmp(curve, "secp256k1") == 0);
    int is_p2 = (strcmp(curve, "p256") == 0);
    if (!is_k1 && !is_p2) {
        fprintf(stderr, "unsupported curve: %s\n", curve);
        fclose(fin);
        fclose(fout);
        return 1;
    }
    const char *ossl_grp = is_k1 ? "secp256k1" : "prime256v1";
    const char *gcry_crv = is_k1 ? "secp256k1" : "NIST P-256";

    int total = 0, valid_passed = 0, mismatches = 0, tamper_checks = 0, tamper_kills = 0;
    char line[4096];
    while (fgets(line, sizeof(line), fin)) {
        size_t n = strlen(line);
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) line[--n] = '\0';
        if (n == 0) continue;

        /* Columns: idx pub_comp pub_uncomp digest r s der msg */
        char *cols[8];
        char *p = line;
        for (int i = 0; i < 8; i++) {
            cols[i] = p;
            if (i < 7) {
                char *tab = strchr(p, '\t');
                if (!tab) return 1;
                *tab = '\0';
                p = tab + 1;
            }
        }

        uint8_t pub_uncomp[65], digest[32], r[32], s[32], msg[512];
        if (hex_decode(cols[2], pub_uncomp, 65) != 65) return 1;
        if (hex_decode(cols[3], digest, 32) != 32) return 1;
        if (hex_decode(cols[4], r, 32) != 32) return 1;
        if (hex_decode(cols[5], s, 32) != 32) return 1;
        int msg_len = hex_decode(cols[7], msg, sizeof(msg));
        if (msg_len < 0) return 1;

        int v_ok = 0;
        if (strcmp(oracle, "openssl") == 0) {
            v_ok = openssl_verify_case(ossl_grp, pub_uncomp, msg, (size_t)msg_len, r, s);
        } else if (strcmp(oracle, "libgcrypt") == 0) {
            v_ok = gcrypt_verify_case(gcry_crv, pub_uncomp, digest, r, s);
        } else if (strcmp(oracle, "nettle") == 0) {
            if (is_p2) {
                v_ok = nettle_verify_p256(pub_uncomp, digest, r, s);
            } else {
                v_ok = nettle_gmp_verify_secp256k1(pub_uncomp, digest, r, s);
            }
        } else {
            fclose(fin);
            fclose(fout);
            return 1;
        }
        if (v_ok) valid_passed++;
        else mismatches++;

        /* Tamper bit-flip rejection check (rotate r / s / digest-or-msg) */
        uint8_t bad_r[32], bad_s[32], bad_dig[32], bad_msg[512];
        memcpy(bad_r, r, 32);
        memcpy(bad_s, s, 32);
        memcpy(bad_dig, digest, 32);
        memcpy(bad_msg, msg, (size_t)msg_len);
        int bad_msg_len = msg_len;
        int mode = total % 3;
        if (mode == 0) {
            bad_r[total % 32] ^= (uint8_t)(1U << (total % 8));
        } else if (mode == 1) {
            bad_s[total % 32] ^= (uint8_t)(1U << (total % 8));
        } else {
            bad_dig[total % 32] ^= (uint8_t)(1U << (total % 8));
            if (bad_msg_len > 0) {
                bad_msg[total % bad_msg_len] ^= 0x01;
            } else {
                bad_msg[0] = 0x01;
                bad_msg_len = 1;
            }
        }
        int bad_ok = 0;
        if (strcmp(oracle, "openssl") == 0) {
            bad_ok = openssl_verify_case(ossl_grp, pub_uncomp, bad_msg, (size_t)bad_msg_len, bad_r, bad_s);
        } else if (strcmp(oracle, "libgcrypt") == 0) {
            bad_ok = gcrypt_verify_case(gcry_crv, pub_uncomp, bad_dig, bad_r, bad_s);
        } else if (strcmp(oracle, "nettle") == 0) {
            if (is_p2) {
                bad_ok = nettle_verify_p256(pub_uncomp, bad_dig, bad_r, bad_s);
            } else {
                bad_ok = nettle_gmp_verify_secp256k1(pub_uncomp, bad_dig, bad_r, bad_s);
            }
        }
        tamper_checks++;
        if (!bad_ok) tamper_kills++;
        total++;
    }

    fprintf(
        fout,
        "{\n"
        "  \"oracle\": \"%s\",\n"
        "  \"curve\": \"%s\",\n"
        "  \"total\": %d,\n"
        "  \"valid_passed\": %d,\n"
        "  \"mismatches\": %d,\n"
        "  \"tamper_checks\": %d,\n"
        "  \"tamper_kills\": %d\n"
        "}\n",
        oracle, curve, total, valid_passed, mismatches, tamper_checks, tamper_kills
    );
    fclose(fin);
    fclose(fout);
    return 0;
}

int main(int argc, char **argv) {
    if (!gcry_check_version(GCRYPT_VERSION)) {
        fprintf(stderr, "libgcrypt init failed\n");
        return 1;
    }
    gcry_control(GCRYCTL_DISABLE_SECMEM, 0);
    gcry_control(GCRYCTL_INITIALIZATION_FINISHED, 0);

    if (argc == 2 && strcmp(argv[1], "versions") == 0) {
        printf(
            "{\n"
            "  \"openssl\": \"%s\",\n"
            "  \"libgcrypt\": \"%s\",\n"
            "  \"nettle_hogweed\": \"Nettle %d.%d\",\n"
            "  \"gmp\": \"%s\"\n"
            "}\n",
            OpenSSL_version(OPENSSL_VERSION),
            gcry_check_version(NULL),
            nettle_version_major(),
            nettle_version_minor(),
            gmp_version
        );
        return 0;
    }
    if (argc == 6 && strcmp(argv[1], "sign-batch") == 0) {
        return cmd_sign_batch(argv[2], argv[3], argv[4], argv[5]);
    }
    if (argc == 6 && strcmp(argv[1], "verify-batch") == 0) {
        return cmd_verify_batch(argv[2], argv[3], argv[4], argv[5]);
    }
    fprintf(stderr, "usage: %s versions | sign-batch|verify-batch <oracle> <curve> <in.tsv> <out>\n", argv[0]);
    return 1;
}
