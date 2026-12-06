// kit/curl's certificate verifier: Chrome's - BoringSSL's pki path builder,
// run as Chromium 157.0.8103.51 runs it (queue 276 step 4; kit/curl
// trust.zig calls it through the C functions below, from the TLS
// handshake's custom verify callback and from `verifyChain`).
//
// The algorithm and its parameters are reproduced, not copied, from
// Chromium's net/cert/cert_verify_proc_builtin.cc (TryBuildPath,
// kMinRsaModulusLengthBits, kPathBuilderIterationLimit, PathBuilderDelegateImpl's
// SimplePathBuilderDelegate base) and net/cert/x509_util.cc
// (DefaultParseCertificateOptions), at tag 157.0.8103.51: BSD-3-Clause,
// Copyright 2017 and 2012 The Chromium Authors (THIRD_PARTY_NOTICES.md,
// licence C).
// What Chrome adds on top and Crane does not (yet): AIA fetching of a
// missing intermediate (CertIssuerSourceAia), CRLSets and revocation,
// Certificate Transparency, EV policies, the Chrome Root Store's own
// constraints. The trust anchors are the platform's (trust.zig).
//
// Compiled against the C++ standard library the product holds and
// BoringSSL's own headers, as BoringSSL's pki is (boringssl_build.zig).

#include <stddef.h>
#include <stdint.h>
#include <time.h>

#include <memory>
#include <new>
#include <set>
#include <utility>

#include <openssl/pool.h>

#include "pki/cert_errors.h"
#include "pki/cert_issuer_source_static.h"
#include "pki/certificate_policies.h"
#include "pki/common_cert_errors.h"
#include "pki/encode_values.h"
#include "pki/input.h"
#include "pki/parse_certificate.h"
#include "pki/parse_values.h"
#include "pki/parsed_certificate.h"
#include "pki/path_builder.h"
#include "pki/simple_path_builder_delegate.h"
#include "pki/trust_store.h"
#include "pki/trust_store_in_memory.h"

namespace {

// cert_verify_proc_builtin.cc: "The minimum RSA key size for
// SimplePathBuilderDelegate."
constexpr size_t kMinRsaModulusLengthBits = 1024;
// cert_verify_proc_builtin.cc: the bound on path building's attempts.
constexpr uint32_t kPathBuilderIterationLimit = 20;

// x509_util.cc DefaultParseCertificateOptions: serial numbers over 20 bytes
// are common enough to accept.
bssl::ParseCertificateOptions DefaultParseCertificateOptions() {
  bssl::ParseCertificateOptions options;
  options.allow_invalid_serial_numbers = true;
  return options;
}

std::shared_ptr<const bssl::ParsedCertificate> Parse(const uint8_t *der,
                                                     size_t len) {
  bssl::UniquePtr<CRYPTO_BUFFER> buffer(CRYPTO_BUFFER_new(der, len, nullptr));
  if (!buffer) {
    return nullptr;
  }
  bssl::CertErrors errors;
  return bssl::ParsedCertificate::Create(
      std::move(buffer), DefaultParseCertificateOptions(), &errors);
}

// trust.zig's `Verdict`, by value.
enum Verdict : int {
  kTrusted = 0,
  kUntrusted = 1,
  kDenied = 2,
  kMalformed = 3,
};

}  // namespace

// A Browser's trust anchors and the certificates its platform denies:
// Chrome's trust store shape for one network context (an in-memory store of
// anchors, with distrust entries that win, as TrustStoreCollection's do).
// Read-only once built, so one serves every handshake of the Browser on any
// thread, as Chrome's stores serve its verifier's worker threads.
struct crane_trust_store {
  bssl::TrustStoreInMemory store;
};

extern "C" {

crane_trust_store *crane_trust_store_new(void) {
  return new (std::nothrow) crane_trust_store();
}

void crane_trust_store_free(crane_trust_store *store) { delete store; }

// Adds the DER certificate `der` as a trust anchor, or (`distrusted` nonzero)
// as a certificate no path may use (CertificateTrust::ForDistrusted).
// Returns 1, or 0 when it does not parse.
int crane_trust_store_add(crane_trust_store *store, const uint8_t *der,
                          size_t len, int distrusted) {
  std::shared_ptr<const bssl::ParsedCertificate> cert = Parse(der, len);
  if (!cert) {
    return 0;
  }
  if (distrusted) {
    store->store.AddCertificate(std::move(cert),
                                bssl::CertificateTrust::ForDistrusted());
  } else {
    store->store.AddTrustAnchor(std::move(cert));
  }
  return 1;
}

// TryBuildPath: a path from `ders[0]`, the server's certificate, to a trust
// anchor of `store`, through the server's other certificates (an issuer
// source: an unordered pool), for TLS server authentication at `now` (POSIX
// seconds; negative: the current time). A Verdict.
int crane_verify_server_chain(const crane_trust_store *store,
                              const uint8_t *const *ders, const size_t *lens,
                              size_t count, int64_t now) {
  if (store == nullptr || count == 0) {
    return kMalformed;
  }
  std::shared_ptr<const bssl::ParsedCertificate> target =
      Parse(ders[0], lens[0]);
  if (!target) {
    return kMalformed;
  }
  // The server's other certificates; one that does not parse is left out,
  // as Chrome leaves it out of the issuer source.
  bssl::CertIssuerSourceStatic intermediates;
  for (size_t i = 1; i < count; i++) {
    std::shared_ptr<const bssl::ParsedCertificate> cert = Parse(ders[i], lens[i]);
    if (cert) {
      intermediates.AddCert(std::move(cert));
    }
  }
  bssl::der::GeneralizedTime verification_time;
  if (!bssl::der::EncodePosixTimeAsGeneralizedTime(
          now < 0 ? static_cast<int64_t>(time(nullptr)) : now,
          &verification_time)) {
    return kMalformed;
  }
  bssl::SimplePathBuilderDelegate delegate(
      kMinRsaModulusLengthBits,
      bssl::SimplePathBuilderDelegate::DigestPolicy::kStrong);
  // Not an EV verification: any policy will do.
  std::set<bssl::der::Input> user_initial_policy_set = {
      bssl::der::Input(bssl::kAnyPolicyOid)};
  // The store is only read (GetTrust, SyncGetIssuersOf); the builder takes
  // the TrustStore interface, which is not const.
  bssl::CertPathBuilder path_builder(
      target, const_cast<bssl::TrustStoreInMemory *>(&store->store), &delegate,
      verification_time, bssl::KeyPurpose::SERVER_AUTH,
      bssl::InitialExplicitPolicy::kFalse, user_initial_policy_set,
      bssl::InitialPolicyMappingInhibit::kFalse,
      bssl::InitialAnyPolicyInhibit::kFalse);
  path_builder.AddCertIssuerSource(&intermediates);
  path_builder.SetIterationLimit(kPathBuilderIterationLimit);
  bssl::CertPathBuilder::Result result = path_builder.Run();
  if (result.HasValidPath()) {
    return kTrusted;
  }
  const bssl::CertPathBuilderResultPath *best =
      result.GetBestPathPossiblyInvalid();
  if (best != nullptr &&
      best->errors.ContainsError(bssl::cert_errors::kDistrustedByTrustStore)) {
    return kDenied;
  }
  return kUntrusted;
}

}  // extern "C"
