# Spec Compliance: A server's certificates are a pool of issuers, not an ordered list

**Date**: 2026-12-05
**Status**: 2026-12-06 - the network no longer verifies with mbedTLS: queue 276 (lane boringssl1) moved it to BoringSSL with Chrome's own path builder (pki CertPathBuilder, as net/cert/cert_verify_proc_builtin.cc TryBuildPath runs it), which builds from the pool and backtracks; the patched `x509_crt.c` was retired and the unordered-chain tests now run against `trust.verifyChain`. The takeaway stands.
**Lesson**: Verify a TLS server's chain the way the browsers do. The certificates after its leaf are an unordered pool of candidate issuers, found by issuer name. When a TLS library reads them as a list in issuing order, fix its path builder, not the anchors and not a callback.

**Why**: RFC 8446 4.4.2: "all implementations SHOULD be prepared to handle potentially extraneous certificates and arbitrary orderings from any TLS version, with the exception of the end-entity certificate which MUST be first." Every browser builds from a pool:
- Chrome: net/cert/cert_verify_proc_builtin.cc TryBuildPath over BoringSSL pki/cert_issuer_source_static.cc CertIssuerSourceStatic::SyncGetIssuersOf (a multimap keyed by subject).
- Firefox: NSSCertDBTrustDomain::FindIssuer scans every handshake certificate for a matching subject.
- Safari: trustd's SecPathBuilderInit puts them in a SecMemoryCertificateSource keyed by subject.

mbedTLS 3.6.8, 4.0.0 and development look for an untrusted issuer only AFTER the child in the list (library/x509_crt.c x509_crt_find_parent: `child->next`).

**What Happened**: GitHub #135. www.clarity.ms (Microsoft Clarity, embedded by many pages) sends its leaf, then DigiCert Global Root G2, then the cross-certificate Microsoft TLS RSA Root G2, then the leaf's issuer last. Crane failed every connection to it with curl 60, "The certificate is not correctly signed by the trusted CA" (mbedTLS -0x2700, flags 0x8 NOT_TRUSTED). The leaf found its issuer at the end of the list, and that issuer then had nothing after it.

Chrome 157's net-log showed the input order and the path it built (leaf, issuing CA, cross-certificate, root), with no AIA fetch. `security verify-cert -N -L` (SecTrust with no keychain and no network) built the same path from the local fixtures.

Crane could not fix it on its own side:
- mbedTLS has no hook between parsing the chain and verifying it.
- Its verify callback sees the path it has already built, top-down, one certificate at a time. The first call is the dead end, which cannot reach the earlier entries of the list, and the flags are OR'd into the result after each call.
- The CA callback receives the child as const.
- Re-verifying a reordered copy from a callback would double the verification cost of every handshake.

**Fix**:
1. src/platform/kit/curl/mbedtls/x509_crt.c is upstream's file at the pinned tag with one marked patch, which curl_build.zig compiles in place of upstream's (ruling net2-1). When neither the trusted CAs nor `child->next` holds a parent, x509_crt_find_parent searches the whole presented chain. x509_crt_find_parent_in skips an untrusted candidate already on the path, so two cross-signed CAs end as NOT_TRUSTED, not as a run to MAX_INTERMEDIATE_CA and a fatal error. A chain in issuing order never reaches the new search.
2. Path length, the CA bit, key usage, validity, the profile and Crane's denied-certificate callback still run on the built path. The negative tests pin each one.
3. The file refuses to compile against another release (`#error` on MBEDTLS_VERSION_NUMBER). tests/fetch/net2_unordered_chain_test.zig fails when build.zig.zon's pin is not the file's base revision.
4. Upstream: Mbed-TLS/mbedtls#11121. Drop the copy once a pinned release has the fix.

**Takeaway**: **"Out of order" is a library's notion, not the web's: the browsers build a path from a pool keyed by issuer name. Test path building with the presented order shuffled, a missing issuer, a path-length violation and a cross-signed loop, and fix the builder itself. A carried patch must fail loudly when its base moves.**
