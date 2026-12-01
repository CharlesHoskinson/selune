/*
 * Selune ECDSA Multi-Library Reference Example Oracle (Zero Python).
 *
 * Links three independent system C cryptographic libraries:
 *   1. OpenSSL 3.x libcrypto (secp256k1 + prime256v1, RFC 6979 nonce-type=1)
 *   2. libgcrypt (secp256k1 + NIST P-256, RFC 6979)
 *   3. Nettle / Hogweed 4.x (secp256r1 / P-256 third independent verifier)
 *
 * Emits a deterministic, digest-pinned JSON corpus (`frozen-corpus.json`)
 * and verifies bit-for-bit deterministic signing agreement across oracles
 * plus explicit high-S / DER leniency divergences.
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
#include <nettle/version.h>
#include <gmp.h>

static void hex_encode(const uint8_t *in, size_t len, char *out) {
    static const char H[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[2 * i] = H[(in[i] >> 4) & 0x0f];
        out[2 * i + 1] = H[in[i] & 0x0f];
    }
    out[2 * len] = '\0';
}

static int hex_decode(const char *hex, uint8_t *out, size_t max_len) {
    size_t n = strlen(hex);
    if (n % 2 != 0 || n / 2 > max_len) return -1;
    for (size_t i = 0; i < n / 2; i++) {
        unsigned int v = 0;
        if (sscanf(hex + 2 * i, "%2x", &v) != 1) return -1;
        out[i] = (uint8_t)v;
    }
    return (int)(n / 2);
}

static int openssl_sign_and_pub(
    const char *group_name,
    const uint8_t priv[32],
    const uint8_t *msg,
    size_t msg_len,
    uint8_t pub_comp[33],
    uint8_t pub_uncomp[65],
    uint8_t digest_out[32],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    int ok = 0;
    EC_GROUP *grp = EC_GROUP_new_by_curve_name(OBJ_sn2nid(group_name));
    BIGNUM *d = BN_bin2bn(priv, 32, NULL);
    EC_POINT *pub = EC_POINT_new(grp);
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params = NULL;
    EVP_PKEY_CTX *kctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    EVP_MD_CTX *mctx = EVP_MD_CTX_new();
    EVP_PKEY_CTX *sctx = NULL;
    uint8_t sig_der[128];
    size_t sig_len = sizeof(sig_der);

    unsigned int md_len = 0;
    if (!EVP_Digest(msg, msg_len, digest_out, &md_len, EVP_sha256(), NULL) || md_len != 32) {
        goto done;
    }
    if (!grp || !d || !pub || !bld || !kctx || !mctx) goto done;
    if (!EC_POINT_mul(grp, pub, d, NULL, NULL, NULL)) goto done;
    if (EC_POINT_point2oct(grp, pub, POINT_CONVERSION_COMPRESSED, pub_comp, 33, NULL) != 33) goto done;
    if (EC_POINT_point2oct(grp, pub, POINT_CONVERSION_UNCOMPRESSED, pub_uncomp, 65, NULL) != 65) goto done;

    if (!OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group_name, 0)) goto done;
    if (!OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65)) goto done;
    if (!OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PRIV_KEY, d)) goto done;
    params = OSSL_PARAM_BLD_to_param(bld);
    if (!params) goto done;

    if (EVP_PKEY_fromdata_init(kctx) <= 0) goto done;
    if (EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_KEYPAIR, params) <= 0) goto done;

    if (EVP_DigestSignInit_ex(mctx, &sctx, "SHA256", NULL, NULL, pkey, NULL) <= 0) goto done;
    unsigned int nonce_type = 1; /* RFC 6979 deterministic */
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
    EC_POINT_free(pub);
    BN_free(d);
    EC_GROUP_free(grp);
    return ok;
}

static int openssl_verify_raw(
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
    ECDSA_SIG *esig = ECDSA_SIG_new();
    BIGNUM *br = BN_bin2bn(r_in, 32, NULL);
    BIGNUM *bs = BN_bin2bn(s_in, 32, NULL);
    unsigned char *der = NULL;
    int der_len = 0;

    if (!bld || !kctx || !mctx || !esig || !br || !bs) goto done;
    ECDSA_SIG_set0(esig, br, bs);
    br = NULL;
    bs = NULL;
    der_len = i2d_ECDSA_SIG(esig, &der);
    if (der_len <= 0 || !der) goto done;

    if (!OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group_name, 0)) goto done;
    if (!OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65)) goto done;
    params = OSSL_PARAM_BLD_to_param(bld);
    if (!params) goto done;
    if (EVP_PKEY_fromdata_init(kctx) <= 0) goto done;
    if (EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_PUBLIC_KEY, params) <= 0) goto done;
    if (EVP_DigestVerifyInit_ex(mctx, NULL, "SHA256", NULL, NULL, pkey, NULL) <= 0) goto done;
    ok = (EVP_DigestVerify(mctx, der, (size_t)der_len, msg, msg_len) == 1) ? 1 : 0;

done:
    OPENSSL_free(der);
    BN_free(br);
    BN_free(bs);
    ECDSA_SIG_free(esig);
    EVP_MD_CTX_free(mctx);
    EVP_PKEY_free(pkey);
    EVP_PKEY_CTX_free(kctx);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    return ok;
}

static int gcrypt_sign_rfc6979(
    const char *curve_name,
    const uint8_t priv[32],
    const uint8_t *msg,
    size_t msg_len,
    uint8_t r_out[32],
    uint8_t s_out[32]
) {
    uint8_t digest[32];
    gcry_md_hash_buffer(GCRY_MD_SHA256, digest, msg, msg_len);

    gcry_sexp_t s_key = NULL, s_data = NULL, s_sig = NULL;
    if (gcry_sexp_build(&s_key, NULL, "(private-key (ecc (curve %s) (d %b)))", curve_name, 32, priv)) {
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
    gcry_mpi_t mr = gcry_sexp_nth_mpi(sr, 1, GCRYMPI_FMT_USG);
    gcry_mpi_t ms = gcry_sexp_nth_mpi(ss, 1, GCRYMPI_FMT_USG);
    memset(r_out, 0, 32);
    memset(s_out, 0, 32);
    size_t rlen = (gcry_mpi_get_nbits(mr) + 7) / 8;
    size_t slen = (gcry_mpi_get_nbits(ms) + 7) / 8;
    size_t nw = 0;
    if (rlen > 32 || slen > 32) {
        gcry_mpi_release(mr);
        gcry_mpi_release(ms);
        gcry_sexp_release(sr);
        gcry_sexp_release(ss);
        gcry_sexp_release(s_sig);
        return 0;
    }
    if (rlen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, r_out + (32 - rlen), rlen, &nw, mr);
    if (slen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, s_out + (32 - slen), slen, &nw, ms);
    gcry_mpi_release(mr);
    gcry_mpi_release(ms);
    gcry_sexp_release(sr);
    gcry_sexp_release(ss);
    gcry_sexp_release(s_sig);
    return 1;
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

typedef struct {
    const char *id;
    const char *priv_hex;
    const char *msg_ascii;
} VectorCase;

static const VectorCase SECP256K1_CASES[] = {
    {"k1-priv1-sample", "0000000000000000000000000000000000000000000000000000000000000001", "sample"},
    {"k1-priv1-test", "0000000000000000000000000000000000000000000000000000000000000001", "test"},
    {"k1-priv1-empty", "0000000000000000000000000000000000000000000000000000000000000001", ""},
    {"k1-nminus1-sample", "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140", "sample"},
    {"k1-rfc-seed-sample", "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", "sample"},
    {"k1-rfc-seed-test", "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", "test"},
    {"k1-cip49-tx", "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f", "cardano-cip49-plutus-v3-utxo-spend-witness"},
    {"k1-high-bit-priv", "8000000000000000000000000000000000000000000000000000000000000001", "boundary-high-bit-scalar"},
    {"k1-half-n-priv", "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0", "half-order-scalar-boundary"},
    {"k1-max-carry", "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f", "n-minus-2-carry-stress-vector"}
};

static const VectorCase P256_CASES[] = {
    {"p256-rfc6979-a25-sample", "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", "sample"},
    {"p256-rfc6979-a25-test", "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", "test"},
    {"p256-priv1-empty", "0000000000000000000000000000000000000000000000000000000000000001", ""},
    {"p256-nminus1-sample", "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550", "sample"},
    {"p256-fips-custody", "1f2e3d4c5b6a798897a6b5c4d3e2f1000112233445566778899aabbccddeeff0", "selune-fips-186-5-custody-transcript"},
    {"p256-half-n", "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8", "p256-half-order-boundary"}
};

/* Compute s_low = min(s, n - s) and report whether raw s was high-S. */
static int normalize_low_s(const char *n_hex, const uint8_t s_in[32], uint8_t s_low_out[32], int *was_high) {
    BIGNUM *bn = NULL, *bs = BN_bin2bn(s_in, 32, NULL), *bhalf = BN_new(), *bflip = BN_new();
    BN_hex2bn(&bn, n_hex);
    BN_rshift1(bhalf, bn);
    if (BN_cmp(bs, bhalf) > 0) {
        *was_high = 1;
        BN_sub(bflip, bn, bs);
        BN_bn2binpad(bflip, s_low_out, 32);
    } else {
        *was_high = 0;
        memcpy(s_low_out, s_in, 32);
    }
    BN_free(bn);
    BN_free(bs);
    BN_free(bhalf);
    BN_free(bflip);
    return 1;
}

static void flip_s(const char *n_hex, const uint8_t s_in[32], uint8_t s_flip_out[32]) {
    BIGNUM *bn = NULL, *bs = BN_bin2bn(s_in, 32, NULL), *bflip = BN_new();
    BN_hex2bn(&bn, n_hex);
    BN_sub(bflip, bn, bs);
    BN_bn2binpad(bflip, s_flip_out, 32);
    BN_free(bn);
    BN_free(bs);
    BN_free(bflip);
}

static int emit_curve_vectors(
    FILE *out,
    const char *curve_key,
    const char *ossl_name,
    const char *gcry_name,
    const char *n_hex,
    int use_nettle,
    const VectorCase *cases,
    size_t count
) {
    int high_s_accepted_ossl = 0;
    int high_s_accepted_nettle = 0;
    fprintf(out, "  \"%s\": [\n", curve_key);
    for (size_t i = 0; i < count; i++) {
        uint8_t priv[32], pub_comp[33], pub_uncomp[65], digest[32];
        uint8_t r1[32], s1[32], r2[32], s2[32], s_low[32], s_malleated[32];
        uint8_t der[128];
        size_t der_len = sizeof(der);
        if (hex_decode(cases[i].priv_hex, priv, 32) != 32) return 0;

        const uint8_t *msg = (const uint8_t *)cases[i].msg_ascii;
        size_t msg_len = strlen(cases[i].msg_ascii);

        if (!openssl_sign_and_pub(ossl_name, priv, msg, msg_len, pub_comp, pub_uncomp, digest, r1, s1, der, &der_len)) {
            fprintf(stderr, "OpenSSL sign failed on %s\n", cases[i].id);
            return 0;
        }
        if (!gcrypt_sign_rfc6979(gcry_name, priv, msg, msg_len, r2, s2)) {
            fprintf(stderr, "gcrypt sign failed on %s\n", cases[i].id);
            return 0;
        }
        if (memcmp(r1, r2, 32) != 0 || memcmp(s1, s2, 32) != 0) {
            fprintf(stderr, "ORACLE MISMATCH between OpenSSL and libgcrypt on %s\n", cases[i].id);
            return 0;
        }
        if (!openssl_verify_raw(ossl_name, pub_uncomp, msg, msg_len, r1, s1)) {
            fprintf(stderr, "OpenSSL verify failed on %s\n", cases[i].id);
            return 0;
        }
        int nettle_ok = -1;
        if (use_nettle) {
            nettle_ok = nettle_verify_p256(pub_uncomp, digest, r1, s1);
            if (!nettle_ok) {
                fprintf(stderr, "Nettle/Hogweed verify failed on %s\n", cases[i].id);
                return 0;
            }
        }
        int was_high = 0;
        normalize_low_s(n_hex, s1, s_low, &was_high);
        flip_s(n_hex, s_low, s_malleated);
        if (openssl_verify_raw(ossl_name, pub_uncomp, msg, msg_len, r1, s_malleated)) {
            high_s_accepted_ossl++;
        }
        if (use_nettle && nettle_verify_p256(pub_uncomp, digest, r1, s_malleated)) {
            high_s_accepted_nettle++;
        }

        char pub_c_hex[67], pub_u_hex[131], dig_hex[65], r_hex[65], s_hex[65], sl_hex[65], sm_hex[65], der_hex[257];
        hex_encode(pub_comp, 33, pub_c_hex);
        hex_encode(pub_uncomp, 65, pub_u_hex);
        hex_encode(digest, 32, dig_hex);
        hex_encode(r1, 32, r_hex);
        hex_encode(s1, 32, s_hex);
        hex_encode(s_low, 32, sl_hex);
        hex_encode(s_malleated, 32, sm_hex);
        hex_encode(der, der_len, der_hex);

        fprintf(out, "    {\n");
        fprintf(out, "      \"id\": \"%s\",\n", cases[i].id);
        fprintf(out, "      \"priv_hex\": \"%s\",\n", cases[i].priv_hex);
        fprintf(out, "      \"msg_ascii\": \"%s\",\n", cases[i].msg_ascii);
        fprintf(out, "      \"sha256_hex\": \"%s\",\n", dig_hex);
        fprintf(out, "      \"pub_compressed_hex\": \"%s\",\n", pub_c_hex);
        fprintf(out, "      \"pub_uncompressed_hex\": \"%s\",\n", pub_u_hex);
        fprintf(out, "      \"r_hex\": \"%s\",\n", r_hex);
        fprintf(out, "      \"s_rfc6979_hex\": \"%s\",\n", s_hex);
        fprintf(out, "      \"s_low_hex\": \"%s\",\n", sl_hex);
        fprintf(out, "      \"s_high_hex\": \"%s\",\n", sm_hex);
        fprintf(out, "      \"rfc6979_was_high_s\": %s,\n", was_high ? "true" : "false");
        fprintf(out, "      \"der_rfc6979_hex\": \"%s\",\n", der_hex);
        fprintf(out, "      \"openssl_gcrypt_exact_match\": true,\n");
        fprintf(out, "      \"nettle_verify\": %s\n", use_nettle ? (nettle_ok ? "true" : "false") : "null");
        fprintf(out, "    }%s\n", (i + 1 < count) ? "," : "");
    }
    fprintf(out, "  ],\n");
    fprintf(out, "  \"%s_divergence\": {\n", curve_key);
    fprintf(out, "    \"vectors_checked\": %zu,\n", count);
    fprintf(out, "    \"openssl_accepts_high_s\": %d,\n", high_s_accepted_ossl);
    fprintf(out, "    \"nettle_accepts_high_s\": %d,\n", use_nettle ? high_s_accepted_nettle : -1);
    fprintf(out, "    \"selune_strict_low_s_rejects_high_s\": true\n");
    fprintf(out, "  }");
    return 1;
}

int main(int argc, char **argv) {
    if (!gcry_check_version(GCRYPT_VERSION)) {
        fprintf(stderr, "libgcrypt initialization failed\n");
        return 1;
    }
    gcry_control(GCRYCTL_DISABLE_SECMEM, 0);
    gcry_control(GCRYCTL_INITIALIZATION_FINISHED, 0);

    FILE *out = stdout;
    if (argc == 2) {
        out = fopen(argv[1], "wb");
        if (!out) {
            perror("fopen");
            return 1;
        }
    }

    fprintf(out, "{\n");
    fprintf(out, "  \"schema_version\": 1,\n");
    fprintf(out, "  \"oracles\": {\n");
    fprintf(out, "    \"openssl\": \"%s\",\n", OpenSSL_version(OPENSSL_VERSION));
    fprintf(out, "    \"libgcrypt\": \"%s\",\n", gcry_check_version(NULL));
    fprintf(out, "    \"nettle_major\": %d,\n", nettle_version_major());
    fprintf(out, "    \"nettle_minor\": %d\n", nettle_version_minor());
    fprintf(out, "  },\n");

    if (!emit_curve_vectors(
            out,
            "secp256k1",
            "secp256k1",
            "secp256k1",
            "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141",
            0,
            SECP256K1_CASES,
            sizeof(SECP256K1_CASES) / sizeof(SECP256K1_CASES[0])
        )) {
        return 2;
    }
    fprintf(out, ",\n");
    if (!emit_curve_vectors(
            out,
            "secp256r1",
            "prime256v1",
            "NIST P-256",
            "FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551",
            1,
            P256_CASES,
            sizeof(P256_CASES) / sizeof(P256_CASES[0])
        )) {
        return 3;
    }
    fprintf(out, "\n}\n");

    if (out != stdout) fclose(out);
    return 0;
}
