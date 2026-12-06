# Lane boringssl1's verifier fixtures (queue 276 step 4: Chrome's path builder)

TEST-ONLY certificates, made with OpenSSL 3.6.5 on 2026-12-06 and valid for
100 years. No key was kept: nothing else can be issued under these CAs, and no
test serves them (tests/fetch/boringssl1_verifier_test.zig hands them to
kit/curl's verifier, trust.zig `verifyChain`, directly).

| File | Subject | Issuer | Use |
|---|---|---|---|
| root.pem | O=Crane tests, CN=boringssl1 Test Root (RSA 2048, CA) | itself | the trust anchor a test installs |
| untrusted-root.pem | CN=boringssl1 Untrusted Root (CA) | itself | a root no test trusts |
| inter-from-untrusted.pem | CN=boringssl1 Test Inter (CA; the key of inter-from-root) | untrusted-root | a dead end with the right name and key |
| inter-from-root.pem | CN=boringssl1 Test Inter (CA) | root | the leaf's issuer that leads to the anchor |
| leaf.pem | CN=chrome-verify.test, SAN DNS:chrome-verify.test (serverAuth), SHA-256 | Test Inter | backtracking: either intermediate matches its issuer name and key identifier |
| leaf-sha1.pem | the same name, signed by root with SHA-1 (sha1WithRSAEncryption) | root | a SHA-1 signature Chrome refuses |
| leaf-sha256.pem | the same, signed by root with SHA-256 | root | the control |

OpenSSL 3.6's verifier (one issuer per name from the untrusted pool, no
backtracking) refuses leaf.pem when inter-from-untrusted.pem comes first in the
pool - `openssl verify -CAfile root.pem -untrusted <(cat inter-from-untrusted.pem
inter-from-root.pem) leaf.pem`: "unable to get local issuer certificate" - and
accepts it the other way round; it accepts leaf-sha1.pem. Chrome's path builder
(BoringSSL pki CertPathBuilder, as net/cert/cert_verify_proc_builtin.cc
TryBuildPath runs it) backtracks to the second issuer, and its delegate
(SimplePathBuilderDelegate, DigestPolicy::kStrong) refuses SHA-1.

```sh
# ca.ext:   basicConstraints=critical,CA:TRUE; keyUsage=critical,keyCertSign,cRLSign;
#           subjectKeyIdentifier=hash; authorityKeyIdentifier=keyid
# leaf.ext: basicConstraints=critical,CA:FALSE; keyUsage=critical,digitalSignature,keyEncipherment;
#           extendedKeyUsage=serverAuth; subjectAltName=DNS:chrome-verify.test;
#           subjectKeyIdentifier=hash; authorityKeyIdentifier=keyid
D=36500
openssl req -x509 -newkey rsa:2048 -nodes -keyout root.key -out root.pem -days $D -subj "/O=Crane tests/CN=boringssl1 Test Root" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash"
openssl req -x509 -newkey rsa:2048 -nodes -keyout untrusted.key -out untrusted-root.pem -days $D -subj "/O=Crane tests/CN=boringssl1 Untrusted Root" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash"
openssl req -newkey rsa:2048 -nodes -keyout inter.key -out inter.csr -subj "/O=Crane tests/CN=boringssl1 Test Inter"
openssl x509 -req -in inter.csr -CA untrusted-root.pem -CAkey untrusted.key -set_serial 101 -out inter-from-untrusted.pem -days $D -sha256 -extfile ca.ext
openssl x509 -req -in inter.csr -CA root.pem -CAkey root.key -set_serial 102 -out inter-from-root.pem -days $D -sha256 -extfile ca.ext
openssl req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj "/O=Crane tests/CN=chrome-verify.test"
openssl x509 -req -in leaf.csr -CA inter-from-root.pem -CAkey inter.key -set_serial 201 -out leaf.pem -days $D -sha256 -extfile leaf.ext
openssl x509 -req -in leaf.csr -CA root.pem -CAkey root.key -set_serial 202 -out leaf-sha1.pem -days $D -sha1 -extfile leaf.ext
openssl x509 -req -in leaf.csr -CA root.pem -CAkey root.key -set_serial 203 -out leaf-sha256.pem -days $D -sha256 -extfile leaf.ext
```

## The handshake server's certificate (step 6)

| File | Subject | Issuer | Use |
|---|---|---|---|
| server-root.pem | O=Crane tests, CN=boringssl1 Server Root (ECDSA P-256, CA) | itself | the trust anchor the test's Browser adds |
| server-leaf.pem, server-leaf.key | CN=boringssl1.test, SAN DNS:boringssl1.test (ECDSA P-256, serverAuth) | Server Root | tests/fetch/boringssl1_handshake_server.zig's certificate and key |

The leaf's key protects nothing: it exists so the loopback server can sign its
handshake. The root's key was not kept.

```sh
# leaf.ext: basicConstraints=critical,CA:FALSE; keyUsage=critical,digitalSignature;
#           extendedKeyUsage=serverAuth; subjectAltName=DNS:boringssl1.test;
#           subjectKeyIdentifier=hash; authorityKeyIdentifier=keyid
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout server-root.key -out server-root.pem -days 36500 \
  -subj "/O=Crane tests/CN=boringssl1 Server Root" -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash"
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout server-leaf.key -out server-leaf.csr -subj "/O=Crane tests/CN=boringssl1.test"
openssl x509 -req -in server-leaf.csr -CA server-root.pem -CAkey server-root.key -set_serial 301 -out server-leaf.pem -days 36500 -sha256 -extfile leaf.ext
```
