#ifndef SILVERFIRE_HPP
#define SILVERFIRE_HPP

/*
 * Silverfire v1.0 Header-Only C++20 RAII Wrapper.
 *
 * Wraps ffi/c/include/silverfire.h with move-only, non-copyable RAII handles
 * (sf::Context, sf::MtPool), std::span views, and typed sf::VerifyOutcome /
 * sf::Status error handling. Zero MoonBit runtime state in caller process.
 */

#include "silverfire.h"

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <memory>
#include <mutex>
#include <span>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace sf {

enum class Status : int32_t {
  Ok                = SF_OK,
  BadAbi            = SF_ERR_BAD_ABI,
  BadArg            = SF_ERR_BAD_ARG,
  BufferTooSmall    = SF_ERR_BUFFER_TOO_SMALL,
  Closed            = SF_ERR_CLOSED,
  Deadline          = SF_ERR_DEADLINE,
  WorkerFault       = SF_ERR_WORKER_FAULT,
  Unsupported       = SF_ERR_UNSUPPORTED,
  SpawnFailed       = SF_ERR_SPAWN_FAILED,
  HandshakeMismatch = SF_ERR_HANDSHAKE_MISMATCH,
  Cancelled         = SF_ERR_CANCELLED,
  Forked            = SF_ERR_FORKED
};

enum class VerifyOutcome : int32_t {
  Valid            = SF_VERIFY_VALID,
  InvalidSignature = SF_VERIFY_INVALID_SIGNATURE,
  MalformedInput   = SF_VERIFY_MALFORMED_INPUT
};

enum class Profile : uint32_t {
  Secp256k1Cip49      = SF_PROFILE_SECP256K1_CIP49,
  Secp256k1BitcoinDer = SF_PROFILE_SECP256K1_BITCOIN_DER,
  P256Der             = SF_PROFILE_P256_DER
};

inline const char *status_name(Status s) noexcept {
  switch (s) {
    case Status::Ok:                return "SF_OK";
    case Status::BadAbi:            return "SF_ERR_BAD_ABI";
    case Status::BadArg:            return "SF_ERR_BAD_ARG";
    case Status::BufferTooSmall:    return "SF_ERR_BUFFER_TOO_SMALL";
    case Status::Closed:            return "SF_ERR_CLOSED";
    case Status::Deadline:          return "SF_ERR_DEADLINE";
    case Status::WorkerFault:       return "SF_ERR_WORKER_FAULT";
    case Status::Unsupported:       return "SF_ERR_UNSUPPORTED";
    case Status::SpawnFailed:       return "SF_ERR_SPAWN_FAILED";
    case Status::HandshakeMismatch: return "SF_ERR_HANDSHAKE_MISMATCH";
    case Status::Cancelled:         return "SF_ERR_CANCELLED";
    case Status::Forked:            return "SF_ERR_FORKED";
  }
  return "SF_ERR_UNKNOWN";
}

static_assert(sizeof(sf_abi_layout_info_t) == 64U, "sf_abi_layout_info_t ABI size frozen at 64 bytes");
static_assert(offsetof(sf_context_config_t, struct_size) == 0U, "sf_context_config_t.struct_size at offset 0");
static_assert(offsetof(sf_context_config_t, abi_version) == 4U, "sf_context_config_t.abi_version at offset 4");
static_assert(offsetof(sf_build_info_t, struct_size) == 0U, "sf_build_info_t.struct_size at offset 0");
static_assert(offsetof(sf_build_info_t, abi_version) == 4U, "sf_build_info_t.abi_version at offset 4");
static_assert(offsetof(sf_mt_pool_limits_t, struct_size) == 0U, "sf_mt_pool_limits_t.struct_size at offset 0");
static_assert(offsetof(sf_mt_pool_limits_t, abi_version) == 4U, "sf_mt_pool_limits_t.abi_version at offset 4");
static_assert(offsetof(sf_mt_verify_item_t, profile) == 0U, "sf_mt_verify_item_t.profile at offset 0");
static_assert(offsetof(sf_mt_batch_receipt_t, struct_size) == 0U, "sf_mt_batch_receipt_t.struct_size at offset 0");
static_assert(offsetof(sf_mt_batch_receipt_t, abi_version) == 4U, "sf_mt_batch_receipt_t.abi_version at offset 4");

class Error final : public std::runtime_error {
 public:
  Error(Status st, const char *op)
      : std::runtime_error(std::string(op) + ": " + status_name(st)),
        status_(st) {}

  Status status() const noexcept { return status_; }

 private:
  Status status_;
};

struct BuildInfo {
  uint64_t capabilities = 0;
  std::array<uint8_t, 32> build_digest{};
  std::array<uint8_t, 32> table_digest{};
  std::string version;
  std::string target;
  std::string protocol;
};

struct VerifyItem {
  Profile profile = Profile::Secp256k1Cip49;
  std::span<const uint8_t> pubkey{};
  std::span<const uint8_t> input{};
  std::span<const uint8_t> signature{};
};

struct BatchReceipt {
  uint64_t batch_id = 0;
  uint64_t epoch = 0;
  uint32_t workers_used = 0;
  uint32_t chunk_size = 0;
  uint32_t item_count = 0;
  int32_t first_error_slot = -1;
  std::array<uint8_t, 32> canonical_digest{};
};

struct BatchResult {
  std::vector<VerifyOutcome> outcomes;
  BatchReceipt receipt;
};

namespace detail {

inline void throw_if_err(sf_status_t st, const char *op) {
  if (st != SF_OK) {
    throw Error(static_cast<Status>(st), op);
  }
}

inline sf_bytes_view_t to_view(std::span<const uint8_t> sp) noexcept {
  sf_bytes_view_t v;
  v.data = sp.empty() ? nullptr : sp.data();
  v.len = sp.size();
  return v;
}

inline VerifyOutcome decode_verify_outcome(sf_verify_outcome_t raw, const char *op) {
  switch (raw) {
    case SF_VERIFY_VALID:             return VerifyOutcome::Valid;
    case SF_VERIFY_INVALID_SIGNATURE: return VerifyOutcome::InvalidSignature;
    case SF_VERIFY_MALFORMED_INPUT:   return VerifyOutcome::MalformedInput;
    default:
      throw Error(Status::WorkerFault, op);
  }
}

/* Shared lifetime control block keeping sf_context_t alive while any child
 * sf::MtPool still references it (D3-03 / CR-03). */
class ContextControl final {
 public:
  explicit ContextControl(sf_context_t *h) noexcept : handle_(h) {}
  ContextControl(const ContextControl &) = delete;
  ContextControl &operator=(const ContextControl &) = delete;

  ~ContextControl() noexcept {
    sf_context_t *h = nullptr;
    {
      std::lock_guard<std::mutex> lock(mu_);
      h = std::exchange(handle_, nullptr);
    }
    if (h != nullptr) {
      (void)sf_context_close(h);
    }
  }

  sf_context_t *raw_handle() const noexcept {
    std::lock_guard<std::mutex> lock(mu_);
    return handle_;
  }

  Status close() noexcept {
    sf_context_t *h = nullptr;
    {
      std::lock_guard<std::mutex> lock(mu_);
      if (handle_ == nullptr) {
        return Status::Closed;
      }
      h = handle_;
    }
    sf_status_t st = sf_context_close(h);
    if (st == SF_OK || st == SF_ERR_CLOSED) {
      std::lock_guard<std::mutex> lock(mu_);
      if (handle_ == h) {
        handle_ = nullptr;
      }
    }
    return static_cast<Status>(st);
  }

 private:
  mutable std::mutex mu_;
  sf_context_t *handle_ = nullptr;
};

}  // namespace detail

class MtPool;

class Context final {
 public:
  Context() noexcept = default;
  Context(const Context &) = delete;
  Context &operator=(const Context &) = delete;

  Context(Context &&other) noexcept = default;
  Context &operator=(Context &&other) noexcept = default;
  ~Context() noexcept = default;

  static uint32_t abi_version() noexcept { return sf_abi_version(); }

  static Status check_abi_layout() noexcept {
    sf_abi_layout_info_t local = sf_abi_layout_local();
    return static_cast<Status>(sf_abi_layout_check(&local));
  }

  static Context open(
      const std::string &worker_bin_path,
      uint32_t default_deadline_ms = SF_DEFAULT_DEADLINE_MS,
      uint32_t max_frame_bytes = SF_MAX_FRAME_BYTES,
      const std::array<uint8_t, 32> *expected_build_digest = nullptr,
      const std::array<uint8_t, 32> *expected_table_digest = nullptr) {
    if (sf_abi_version() != SF_ABI_VERSION) {
      throw Error(Status::BadAbi, "sf_abi_version");
    }
    sf_abi_layout_info_t local_layout = sf_abi_layout_local();
    detail::throw_if_err(sf_abi_layout_check(&local_layout), "sf_abi_layout_check");

    sf_context_config_t cfg{};
    cfg.struct_size = static_cast<uint32_t>(sizeof(cfg));
    cfg.abi_version = SF_ABI_VERSION;
    cfg.flags = 0U;
    cfg.default_deadline_ms = default_deadline_ms;
    cfg.max_frame_bytes = max_frame_bytes;
    cfg.worker_bin_path = worker_bin_path.c_str();
    if (expected_build_digest != nullptr) {
      std::memcpy(cfg.expected_build_digest, expected_build_digest->data(), 32U);
    }
    if (expected_table_digest != nullptr) {
      std::memcpy(cfg.expected_table_digest, expected_table_digest->data(), 32U);
    }
    sf_context_t *raw = nullptr;
    detail::throw_if_err(sf_context_open(&cfg, &raw), "sf_context_open");
    return Context(std::make_shared<detail::ContextControl>(raw));
  }

  bool is_open() const noexcept { return ctrl_ != nullptr && ctrl_->raw_handle() != nullptr; }
  sf_context_t *raw_handle() const noexcept { return ctrl_ ? ctrl_->raw_handle() : nullptr; }

  Status close() noexcept {
    if (!ctrl_) {
      return Status::Closed;
    }
    Status st = ctrl_->close();
    if (st == Status::Ok || st == Status::Closed) {
      ctrl_.reset();
    }
    return st;
  }

  uint64_t capabilities() const {
    uint64_t bits = 0;
    detail::throw_if_err(sf_capabilities(require_handle(), &bits), "sf_capabilities");
    return bits;
  }

  BuildInfo build_info() const {
    sf_build_info_t raw{};
    raw.struct_size = static_cast<uint32_t>(sizeof(raw));
    raw.abi_version = SF_ABI_VERSION;
    detail::throw_if_err(sf_get_build_info(require_handle(), &raw), "sf_get_build_info");
    BuildInfo out;
    out.capabilities = raw.capabilities;
    std::memcpy(out.build_digest.data(), raw.build_digest, 32U);
    std::memcpy(out.table_digest.data(), raw.table_digest, 32U);
    out.version = raw.version_str;
    out.target = raw.target_str;
    out.protocol = raw.protocol_str;
    return out;
  }

  std::array<uint8_t, 32> sha256(std::span<const uint8_t> message) const {
    std::array<uint8_t, 32> out{};
    detail::throw_if_err(
        sf_sha256(require_handle(), detail::to_view(message), out.data()),
        "sf_sha256");
    return out;
  }

  VerifyOutcome ecdsa_verify(
      Profile profile,
      std::span<const uint8_t> pubkey,
      std::span<const uint8_t> input,
      std::span<const uint8_t> signature) const {
    sf_verify_outcome_t outcome = SF_VERIFY_MALFORMED_INPUT;
    detail::throw_if_err(
        sf_ecdsa_verify(
            require_handle(),
            static_cast<sf_profile_t>(profile),
            detail::to_view(pubkey),
            detail::to_view(input),
            detail::to_view(signature),
            &outcome),
        "sf_ecdsa_verify");
    return detail::decode_verify_outcome(outcome, "sf_ecdsa_verify");
  }

  VerifyOutcome ecdsa_verify_cip49(
      std::span<const uint8_t, 33> key33,
      std::span<const uint8_t, 32> digest32,
      std::span<const uint8_t, 64> sig64) const {
    sf_verify_outcome_t outcome = SF_VERIFY_MALFORMED_INPUT;
    detail::throw_if_err(
        sf_ecdsa_verify_cip49(
            require_handle(), key33.data(), digest32.data(), sig64.data(), &outcome),
        "sf_ecdsa_verify_cip49");
    return detail::decode_verify_outcome(outcome, "sf_ecdsa_verify_cip49");
  }

 private:
  friend class MtPool;

  explicit Context(std::shared_ptr<detail::ContextControl> ctrl) noexcept
      : ctrl_(std::move(ctrl)) {}

  sf_context_t *require_handle() const {
    sf_context_t *h = raw_handle();
    if (h == nullptr) {
      throw Error(Status::Closed, "sf::Context");
    }
    return h;
  }

  std::shared_ptr<detail::ContextControl> ctrl_;
};

class MtPool final {
 public:
  MtPool() noexcept = default;
  MtPool(const MtPool &) = delete;
  MtPool &operator=(const MtPool &) = delete;

  MtPool(MtPool &&other) noexcept
      : parent_ctx_(std::move(other.parent_ctx_)),
        handle_(std::exchange(other.handle_, nullptr)) {}

  MtPool &operator=(MtPool &&other) noexcept {
    if (this != &other) {
      if (handle_ != nullptr) {
        (void)sf_mt_pool_close(handle_);
        handle_ = nullptr;
      }
      parent_ctx_.reset();
      parent_ctx_ = std::move(other.parent_ctx_);
      handle_ = std::exchange(other.handle_, nullptr);
    }
    return *this;
  }

  ~MtPool() noexcept {
    if (handle_ != nullptr) {
      (void)sf_mt_pool_close(handle_);
      handle_ = nullptr;
    }
    parent_ctx_.reset();
  }

  static MtPool open(
      const Context &ctx,
      uint32_t workers,
      uint32_t chunk_size = SF_DEFAULT_CHUNK_SIZE,
      uint32_t deadline_ms = 0U) {
    std::shared_ptr<detail::ContextControl> parent = ctx.ctrl_;
    sf_context_t *ctx_raw = parent ? parent->raw_handle() : nullptr;
    if (ctx_raw == nullptr) {
      throw Error(Status::Closed, "sf_mt_pool_open");
    }
    sf_mt_pool_limits_t lim{};
    lim.struct_size = static_cast<uint32_t>(sizeof(lim));
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = workers;
    lim.chunk_size = chunk_size;
    lim.deadline_ms = deadline_ms;
    lim.flags = 0U;
    sf_mt_pool_t *raw = nullptr;
    detail::throw_if_err(sf_mt_pool_open(ctx_raw, &lim, &raw), "sf_mt_pool_open");
    return MtPool(std::move(parent), raw);
  }

  bool is_open() const noexcept { return handle_ != nullptr; }
  sf_mt_pool_t *raw_handle() const noexcept { return handle_; }

  BatchResult verify_batch(uint64_t batch_id, std::span<const VerifyItem> items) const {
    sf_mt_pool_t *h = require_handle();
    std::vector<sf_mt_verify_item_t> c_items(items.size());
    for (size_t i = 0; i < items.size(); ++i) {
      c_items[i].profile = static_cast<sf_profile_t>(items[i].profile);
      c_items[i].reserved0 = 0U;
      c_items[i].pubkey = detail::to_view(items[i].pubkey);
      c_items[i].input = detail::to_view(items[i].input);
      c_items[i].signature = detail::to_view(items[i].signature);
    }

    std::vector<sf_verify_outcome_t> c_outcomes(items.size(), SF_VERIFY_MALFORMED_INPUT);
    sf_mt_batch_receipt_t c_rcpt{};
    c_rcpt.struct_size = static_cast<uint32_t>(sizeof(c_rcpt));
    c_rcpt.abi_version = SF_ABI_VERSION;

    detail::throw_if_err(
        sf_mt_verify_batch(
            h,
            batch_id,
            c_items.empty() ? nullptr : c_items.data(),
            c_items.size(),
            c_outcomes.empty() ? nullptr : c_outcomes.data(),
            c_outcomes.size(),
            &c_rcpt),
        "sf_mt_verify_batch");

    BatchResult res;
    res.outcomes.reserve(c_outcomes.size());
    for (sf_verify_outcome_t o : c_outcomes) {
      res.outcomes.push_back(detail::decode_verify_outcome(o, "sf_mt_verify_batch"));
    }
    res.receipt.batch_id = c_rcpt.batch_id;
    res.receipt.epoch = c_rcpt.epoch;
    res.receipt.workers_used = c_rcpt.workers_used;
    res.receipt.chunk_size = c_rcpt.chunk_size;
    res.receipt.item_count = c_rcpt.item_count;
    res.receipt.first_error_slot = c_rcpt.first_error_slot;
    std::memcpy(res.receipt.canonical_digest.data(), c_rcpt.canonical_digest, 32U);
    return res;
  }

  Status cancel(uint64_t batch_id) const noexcept {
    if (handle_ == nullptr) return Status::Closed;
    return static_cast<Status>(sf_mt_pool_cancel(handle_, batch_id));
  }

  Status close() noexcept {
    if (handle_ == nullptr) return Status::Closed;
    sf_status_t st = sf_mt_pool_close(handle_);
    if (st == SF_OK || st == SF_ERR_CLOSED) {
      handle_ = nullptr;
      parent_ctx_.reset();
    }
    return static_cast<Status>(st);
  }

 private:
  MtPool(std::shared_ptr<detail::ContextControl> parent, sf_mt_pool_t *h) noexcept
      : parent_ctx_(std::move(parent)), handle_(h) {}

  sf_mt_pool_t *require_handle() const {
    if (handle_ == nullptr) {
      throw Error(Status::Closed, "sf::MtPool");
    }
    return handle_;
  }

  std::shared_ptr<detail::ContextControl> parent_ctx_;
  sf_mt_pool_t *handle_ = nullptr;
};

}  // namespace sf

#endif /* SILVERFIRE_HPP */
