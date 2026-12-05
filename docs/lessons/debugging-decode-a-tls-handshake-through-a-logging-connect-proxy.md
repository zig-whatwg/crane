# Debugging: Decode a failing TLS handshake through a logging CONNECT proxy, then look the error up in the library's tracker

**Date**: 2026-12-04
**Lesson**: A handshake that fails only against some production hosts is diagnosed fastest by pointing the shipped binary at a small logging CONNECT proxy (`--proxy=http://127.0.0.1:<port>`), which relays each tunnel and decodes the cleartext handshake both ways; read the error's real name from the library's header, then search the library's own tracker for that code before designing anything.

**Why**: Through an HTTP proxy the client still sends the real SNI and the server answers as it answers browsers, but every TLS 1.2 handshake message before ChangeCipherSpec (and a TLS 1.3 ServerHello) crosses the proxy in clear. No packet capture, root, rebuild or debug build is needed, and the nightly that showed the symptom is the binary measured. A TLS library's error code names a cause class, and the issue text may name the wrong one: GitHub #122 said "-0x6600, DECODE_ERROR", but mbedTLS's ssl.h defines -0x6600 as MBEDTLS_ERR_SSL_ILLEGAL_PARAMETER (DECODE_ERROR is -0x7300).

**What Happened**: Lane tls1 had a list of hosts failing with curl error 35 (-0x6600). A 200-line Python proxy (scratch, tmp/) logged 213 connections of the nightly over those pages: every failure was a TLS 1.2 server (Fastly-fronted, ad hosts) whose ServerKeyExchange was signed rsa_pss_rsae_sha256 (0x0804), answered by Crane with alert 47 (illegal_parameter); TLS 1.2 servers signing 0x0401/0x0403 and every TLS 1.3 server succeeded. With the field named, one search of Mbed-TLS/mbedtls issues for the code found #10668 (curl's CI, the same -0x6600 against TLS 1.2 test servers): a check added in 3.6.6/4.1.0 rejected an offered RSA-PSS scheme under TLS 1.2, fixed in 3.6.7. The diagnosis took under an hour and no build. The same proxy run also separated the two certificate failures from the protocol ones (alert 48, curl 60): one host chained to a root /etc/ssl/cert.pem lacks, one sent its chain out of order - neither a missing intermediate.

**Fix**:
1. A CONNECT proxy that relays bytes and parses records (type, version, length) and handshake messages (ClientHello suites and extensions, ServerHello's suite, Certificate sizes, ServerKeyExchange's group and signature scheme, alerts), one log per tunnel.
2. Run the shipped binary through it over the failing pages; tabulate per host: negotiated version, suite, signature scheme, the client's alert.
3. Compare a failing host with a succeeding one that differs in one field - that field is the hypothesis.
4. Look the error code up in the library's header, then in its tracker and changelog for the pinned version and the next releases.
5. Reproduce in a test with a local server shaped like the host (tests/fetch/tls1_tls12_server.zig signs its key exchange with the scheme a test picks), red before the fix, and only then name the cause.

**Takeaway**: **Measure the wire before reading code: a logging proxy shows which handshake field a TLS client rejects, and the library's own tracker usually already has the bug under its real error name.**
