#include "silverfire.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <thread>
#include <type_traits>
#include <vector>

static_assert(!std::is_copy_constructible_v<sf::Context>, "Context must be non-copyable");
static_assert(!std::is_copy_assignable_v<sf::Context>, "Context must be non-copy-assignable");
static_assert(std::is_move_constructible_v<sf::Context>, "Context must be move-constructible");
static_assert(std::is_move_assignable_v<sf::Context>, "Context must be move-assignable");

static_assert(!std::is_copy_constructible_v<sf::MtPool>, "MtPool must be non-copyable");
static_assert(!std::is_copy_assignable_v<sf::MtPool>, "MtPool must be non-copy-assignable");
static_assert(std::is_move_constructible_v<sf::MtPool>, "MtPool must be move-constructible");
static_assert(std::is_move_assignable_v<sf::MtPool>, "MtPool must be move-assignable");

namespace {

int g_checks = 0;

void check(bool cond, const char *expr, int line) {
  if (!cond) {
    std::cerr << "FAIL test_silverfire_cpp.cpp:" << line << ": " << expr << "\n";
    std::exit(1);
  }
  ++g_checks;
}

#define CHECK(c) check((c), #c, __LINE__)

std::vector<uint8_t> from_hex(const std::string &hex) {
  CHECK((hex.size() % 2U) == 0U);
  std::vector<uint8_t> out;
  out.reserve(hex.size() / 2U);
  auto nib = [](char ch) -> int {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
    return -1;
  };
  for (size_t i = 0; i < hex.size(); i += 2U) {
    int hi = nib(hex[i]);
    int lo = nib(hex[i + 1U]);
    CHECK(hi >= 0 && lo >= 0);
    out.push_back(static_cast<uint8_t>((hi << 4) | lo));
  }
  return out;
}

std::string worker_bin() {
  const char *p = std::getenv("SELUNE_MCW_BIN");
  if (p && p[0] == '/') return std::string(p);
  return "/home/hoskinson/moonbit-agentic-platform/libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe";
}

std::string vectors_path() {
  const char *p = std::getenv("SF_VECTORS_JSON");
  if (p && p[0] != '\0') return std::string(p);
  std::ifstream f1("ffi/conformance/vectors.json");
  if (f1.good()) return "ffi/conformance/vectors.json";
  return "../../ffi/conformance/vectors.json";
}

struct ShaVec {
  std::string id;
  std::vector<uint8_t> msg;
  std::vector<uint8_t> digest;
};

struct EcdsaVec {
  std::string id;
  sf::Profile profile = sf::Profile::Secp256k1Cip49;
  std::vector<uint8_t> pubkey;
  std::vector<uint8_t> digest;
  std::vector<uint8_t> sig;
  sf::VerifyOutcome expected = sf::VerifyOutcome::MalformedInput;
};

std::string json_str(const std::string &obj, const std::string &key) {
  const std::string pat = "\"" + key + "\":";
  size_t p = obj.find(pat);
  CHECK(p != std::string::npos);
  p += pat.size();
  while (p < obj.size() && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) ++p;
  CHECK(p < obj.size() && obj[p] == '"');
  ++p;
  size_t q = obj.find('"', p);
  CHECK(q != std::string::npos);
  return obj.substr(p, q - p);
}

int json_int(const std::string &obj, const std::string &key) {
  const std::string pat = "\"" + key + "\":";
  size_t p = obj.find(pat);
  CHECK(p != std::string::npos);
  p += pat.size();
  while (p < obj.size() && (obj[p] == ' ' || obj[p] == '\t' || obj[p] == '\n' || obj[p] == '\r')) ++p;
  CHECK(p < obj.size());
  return std::stoi(obj.substr(p));
}

void load_corpus(
    const std::string &path,
    std::vector<ShaVec> &sha_out,
    std::vector<EcdsaVec> &ec_out) {
  std::ifstream f(path);
  CHECK(f.good());
  std::ostringstream ss;
  ss << f.rdbuf();
  const std::string doc = ss.str();

  size_t sha_pos = doc.find("\"sha256\":");
  size_t ec_pos = doc.find("\"ecdsa\":");
  CHECK(sha_pos != std::string::npos && ec_pos != std::string::npos && sha_pos < ec_pos);

  size_t cur = sha_pos;
  while (cur < ec_pos) {
    size_t ob = doc.find('{', cur);
    if (ob == std::string::npos || ob >= ec_pos) break;
    size_t cb = doc.find('}', ob);
    CHECK(cb != std::string::npos && cb < ec_pos);
    std::string obj = doc.substr(ob, cb - ob + 1U);
    ShaVec v;
    v.id = json_str(obj, "id");
    v.msg = from_hex(json_str(obj, "message_hex"));
    v.digest = from_hex(json_str(obj, "digest_hex"));
    CHECK(v.digest.size() == 32U);
    sha_out.push_back(std::move(v));
    cur = cb + 1U;
  }

  cur = ec_pos;
  while (cur < doc.size()) {
    size_t ob = doc.find('{', cur);
    if (ob == std::string::npos) break;
    size_t cb = doc.find('}', ob);
    CHECK(cb != std::string::npos);
    std::string obj = doc.substr(ob, cb - ob + 1U);
    EcdsaVec v;
    v.id = json_str(obj, "id");
    v.profile = static_cast<sf::Profile>(static_cast<uint32_t>(json_int(obj, "profile")));
    v.pubkey = from_hex(json_str(obj, "pubkey_hex"));
    v.digest = from_hex(json_str(obj, "digest_hex"));
    v.sig = from_hex(json_str(obj, "signature_hex"));
    v.expected = sf::detail::decode_verify_outcome(
        static_cast<sf_verify_outcome_t>(json_int(obj, "expected_outcome")),
        "corpus");
    ec_out.push_back(std::move(v));
    cur = cb + 1U;
  }
}

}  // namespace

int main() {
  const std::string bin = worker_bin();
  const std::string vpath = vectors_path();

  std::vector<ShaVec> sha_vecs;
  std::vector<EcdsaVec> ec_vecs;
  load_corpus(vpath, sha_vecs, ec_vecs);
  CHECK(sha_vecs.size() == 5U);
  CHECK(ec_vecs.size() == 37U);

  /* 1. ABI version, runtime layout check, status_name(Forked), and D3-14 outcome decoder validation */
  CHECK(sf::Context::abi_version() == SF_ABI_VERSION);
  CHECK(sf::Context::check_abi_layout() == sf::Status::Ok);
  CHECK(std::string(sf::status_name(sf::Status::Forked)) == "SF_ERR_FORKED");
  CHECK(sf::detail::decode_verify_outcome(SF_VERIFY_VALID, "t") == sf::VerifyOutcome::Valid);
  CHECK(sf::detail::decode_verify_outcome(SF_VERIFY_INVALID_SIGNATURE, "t") == sf::VerifyOutcome::InvalidSignature);
  CHECK(sf::detail::decode_verify_outcome(SF_VERIFY_MALFORMED_INPUT, "t") == sf::VerifyOutcome::MalformedInput);
  bool caught_unknown_outcome = false;
  try {
    (void)sf::detail::decode_verify_outcome(99, "t");
  } catch (const sf::Error &e) {
    caught_unknown_outcome = (e.status() == sf::Status::WorkerFault);
  }
  CHECK(caught_unknown_outcome);

  /* 2. RAII open, move construction, move assignment, capabilities, build info */
  sf::Context ctx0 = sf::Context::open(bin);
  CHECK(ctx0.is_open());
  sf::Context ctx = std::move(ctx0);
  CHECK(!ctx0.is_open());
  CHECK(ctx.is_open());
  CHECK(ctx0.close() == sf::Status::Closed);

  const uint64_t caps = ctx.capabilities();
  CHECK(caps == (SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL));
  const sf::BuildInfo binfo = ctx.build_info();
  CHECK(binfo.version == "0.3.0");
  CHECK(binfo.protocol == "SFMT-v1-hdr32");

  /* 3. Execute ALL canonical SHA-256 (5) and ECDSA (37) vectors from vectors.json (D3-06) */
  for (const auto &sv : sha_vecs) {
    const auto d = ctx.sha256(sv.msg);
    CHECK(std::equal(d.begin(), d.end(), sv.digest.begin()));
  }
  for (const auto &ev : ec_vecs) {
    const auto got = ctx.ecdsa_verify(ev.profile, ev.pubkey, ev.digest, ev.sig);
    CHECK(got == ev.expected);
    if (ev.profile == sf::Profile::Secp256k1Cip49 &&
        ev.pubkey.size() == 33U && ev.digest.size() == 32U && ev.sig.size() == 64U) {
      std::array<uint8_t, 33> k33{};
      std::array<uint8_t, 32> d32{};
      std::array<uint8_t, 64> s64{};
      std::copy(ev.pubkey.begin(), ev.pubkey.end(), k33.begin());
      std::copy(ev.digest.begin(), ev.digest.end(), d32.begin());
      std::copy(ev.sig.begin(), ev.sig.end(), s64.begin());
      CHECK(ctx.ecdsa_verify_cip49(k33, d32, s64) == ev.expected);
    }
  }

  /* 4. MtPool move semantics + full-corpus batch + W-invariance across W in {1, 2, 4} */
  const auto &mc_msg_bytes = sha_vecs[2].msg;
  const auto mc_dig = ctx.sha256(mc_msg_bytes);
  const auto &k1_pub = ec_vecs[0].pubkey;
  const auto &k1_sig_low = ec_vecs[0].sig;
  const auto &k1_sig_high = ec_vecs[1].sig;
  const auto &k1_off_curve = ec_vecs[12].pubkey;

  std::vector<sf::VerifyItem> all_corpus_items;
  all_corpus_items.reserve(ec_vecs.size());
  for (const auto &ev : ec_vecs) {
    sf::VerifyItem it;
    it.profile = ev.profile;
    it.pubkey = ev.pubkey;
    it.input = ev.digest;
    it.signature = ev.sig;
    all_corpus_items.push_back(it);
  }

  std::vector<sf::VerifyItem> items;
  for (int i = 0; i < 16; ++i) {
    sf::VerifyItem it;
    it.profile = sf::Profile::Secp256k1Cip49;
    it.input = mc_dig;
    if (i % 4 == 0) {
      it.pubkey = k1_pub;
      it.signature = k1_sig_low;
    } else if (i % 4 == 1) {
      it.pubkey = k1_pub;
      it.signature = k1_sig_high;
    } else if (i % 4 == 2) {
      it.pubkey = k1_off_curve;
      it.signature = k1_sig_low;
    } else {
      it.pubkey = k1_pub;
      it.signature = k1_sig_low;
    }
    items.push_back(it);
  }

  std::array<uint8_t, 32> ref_digest{};
  bool have_ref = false;
  for (uint32_t w : {1U, 2U, 4U}) {
    sf::MtPool pool_tmp = sf::MtPool::open(ctx, w, 4U);
    sf::MtPool pool = std::move(pool_tmp);
    CHECK(!pool_tmp.is_open());
    CHECK(pool.is_open());

    const sf::BatchResult full_res = pool.verify_batch(100U + w, all_corpus_items);
    CHECK(full_res.outcomes.size() == ec_vecs.size());
    for (size_t i = 0; i < ec_vecs.size(); ++i) {
      CHECK(full_res.outcomes[i] == ec_vecs[i].expected);
    }

    const sf::BatchResult res = pool.verify_batch(10U + w, items);
    CHECK(res.outcomes.size() == 16U);
    CHECK(res.receipt.first_error_slot == 1);
    for (size_t i = 0; i < 16U; ++i) {
      sf::VerifyOutcome exp = (i % 4 == 1)
                                  ? sf::VerifyOutcome::InvalidSignature
                                  : ((i % 4 == 2) ? sf::VerifyOutcome::MalformedInput
                                                  : sf::VerifyOutcome::Valid);
      CHECK(res.outcomes[i] == exp);
    }
    if (!have_ref) {
      ref_digest = res.receipt.canonical_digest;
      have_ref = true;
    } else {
      CHECK(res.receipt.canonical_digest == ref_digest);
    }
    /* Explicit close + double-close */
    CHECK(pool.close() == sf::Status::Ok);
    CHECK(pool.close() == sf::Status::Closed);
  }

  /* 5. Multi-threaded C++20 std::thread concurrency on shared Context + MtPool */
  {
    sf::MtPool shared_pool = sf::MtPool::open(ctx, 4U, 4U);
    std::atomic<int> failures{0};
    std::vector<std::thread> threads;
    for (int t = 0; t < 4; ++t) {
      threads.emplace_back([&, t]() {
        try {
          for (int k = 0; k < 4; ++k) {
            auto d = ctx.sha256(mc_msg_bytes);
            if (d != mc_dig) failures.fetch_add(1);
            auto br = shared_pool.verify_batch(static_cast<uint64_t>(t * 10 + k + 1), items);
            if (br.receipt.canonical_digest != ref_digest || br.receipt.first_error_slot != 1) {
              failures.fetch_add(1);
            }
          }
        } catch (...) {
          failures.fetch_add(1);
        }
      });
    }
    for (auto &th : threads) th.join();
    CHECK(failures.load() == 0);
    /* Let ~MtPool() close deterministically at scope exit! */
  }

  /* 6. D3-03 / CR-03: MtPool safely outlives lexical Context via shared_ptr lifetime! */
  {
    sf::MtPool surviving_pool;
    {
      sf::Context ephemeral_ctx = sf::Context::open(bin);
      surviving_pool = sf::MtPool::open(ephemeral_ctx, 2U, 4U);
      /* ephemeral_ctx drops out of scope HERE, while surviving_pool stays open! */
    }
    CHECK(surviving_pool.is_open());
    const sf::BatchResult res = surviving_pool.verify_batch(555U, items);
    CHECK(res.outcomes.size() == 16U);
    CHECK(res.receipt.first_error_slot == 1);
    CHECK(res.receipt.canonical_digest == ref_digest);
    /* ~MtPool() closes C pool first, then releases ContextControl to close C context cleanly! */
  }

  /* 7. Spawning-thread exit survival: thread A opens Context + MtPool and exits,
   *    while main thread continues verifying on both without worker death! */
  {
    sf::Context cross_ctx;
    sf::MtPool cross_pool;
    std::thread opener([&]() {
      cross_ctx = sf::Context::open(bin);
      cross_pool = sf::MtPool::open(cross_ctx, 2U, 4U);
    });
    opener.join();
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
    CHECK(cross_ctx.is_open());
    CHECK(cross_pool.is_open());
    CHECK(cross_ctx.sha256(mc_msg_bytes) == mc_dig);
    const sf::BatchResult br = cross_pool.verify_batch(888U, items);
    CHECK(br.outcomes.size() == 16U);
    CHECK(br.receipt.first_error_slot == 1);
    CHECK(br.receipt.canonical_digest == ref_digest);
    CHECK(cross_pool.close() == sf::Status::Ok);
    CHECK(cross_ctx.close() == sf::Status::Ok);
  }

  /* 8. Post-close exception check */
  CHECK(ctx.close() == sf::Status::Ok);
  bool caught_closed = false;
  try {
    (void)ctx.capabilities();
  } catch (const sf::Error &e) {
    caught_closed = (e.status() == sf::Status::Closed);
  }
  CHECK(caught_closed);

  std::cout << "PASS test_silverfire_cpp: 8 suites, " << g_checks
            << " assertions, " << sha_vecs.size() << " SHA-256 KATs, "
            << ec_vecs.size() << " ECDSA vectors OK\n";
  return 0;
}
