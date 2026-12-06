# Lane net2's TLS fixtures (GitHub #135: a chain sent out of order)

TEST-ONLY certificates and keys, made with OpenSSL 3.6.5 on 2026-12-05 and valid
for 100 years. The keys protect nothing: they exist so a test's loopback TLS
server (tests/fetch/tls1_tls12_server.zig) can sign its key exchange. No CA's
key was kept, so nothing else can be issued under these CAs.

The shape is the one www.clarity.ms presents (2026-12-05): its leaf, then the
root it chains to (DigiCert Global Root G2), then a cross-certificate (Microsoft
TLS RSA Root G2, issued by that root), then the leaf's issuer (Microsoft TLS G2
RSA CA OCSP 10, issued by the cross-certificate) - each issuer AFTER the
certificate that names it, except the last.

| File | Subject | Issuer | Use |
|---|---|---|---|
| root.pem | O=Crane tests, CN=net2 Test Root (RSA 2048, CA) | itself | the trust anchor a test installs |
| cross.pem | CN=net2 Test Cross Root (CA) | root | the cross-certificate |
| cross-pathlen0.pem | CN=net2 Test Cross Root (CA, pathlen 0; cross's key) | root | a cross-certificate whose path length forbids the issuing CA below it |
| issuing.pem | CN=net2 Test Issuing CA (CA, pathlen 0) | cross | the leaf's issuer |
| leaf.pem, leaf.key | CN=tls1.test, SAN DNS:tls1.test (serverAuth) | issuing | the server's certificate |
| loop-a.pem | CN=net2 Loop A (CA) | loop-b | a pair of CAs that issued each other |
| loop-b.pem | CN=net2 Loop B (CA) | loop-a | |
| loop-leaf.pem, loop-leaf.key | CN=tls1.test, SAN DNS:tls1.test | loop-a | a leaf whose only path is the loop |

OpenSSL's verifier (an unordered pool of untrusted certificates) agrees with
the tests: `openssl verify -CAfile root.pem -untrusted <(cat root.pem cross.pem
issuing.pem) leaf.pem` is OK; with cross-pathlen0.pem it fails "path length
constraint exceeded"; the loop leaf fails "unable to get local issuer
certificate".

```sh
# ca.ext:  basicConstraints=critical,CA:TRUE; keyUsage=critical,keyCertSign,cRLSign;
#          subjectKeyIdentifier=hash; authorityKeyIdentifier=keyid
# ca0.ext: the same with basicConstraints=critical,CA:TRUE,pathlen:0
# leaf.ext: basicConstraints=critical,CA:FALSE; keyUsage=critical,digitalSignature,keyEncipherment;
#           extendedKeyUsage=serverAuth; subjectAltName=DNS:tls1.test;
#           subjectKeyIdentifier=hash; authorityKeyIdentifier=keyid
D=36500
openssl req -x509 -newkey rsa:2048 -nodes -keyout root.key -out root.pem -days $D -subj "/O=Crane tests/CN=net2 Test Root" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -newkey rsa:2048 -nodes -keyout cross.key -out cross.csr -subj "/O=Crane tests/CN=net2 Test Cross Root"
openssl x509 -req -in cross.csr -CA root.pem -CAkey root.key -CAcreateserial -out cross.pem -days $D -sha256 -extfile ca.ext
openssl x509 -req -in cross.csr -CA root.pem -CAkey root.key -CAcreateserial -out cross-pathlen0.pem -days $D -sha256 -extfile ca0.ext
openssl req -newkey rsa:2048 -nodes -keyout issuing.key -out issuing.csr -subj "/O=Crane tests/CN=net2 Test Issuing CA"
openssl x509 -req -in issuing.csr -CA cross.pem -CAkey cross.key -CAcreateserial -out issuing.pem -days $D -sha256 -extfile ca0.ext
openssl req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj "/O=Crane tests/CN=tls1.test"
openssl x509 -req -in leaf.csr -CA issuing.pem -CAkey issuing.key -CAcreateserial -out leaf.pem -days $D -sha256 -extfile leaf.ext
# The loop: B self-signed first (only to sign A), then A by B, B by A, the leaf by A.
openssl req -newkey rsa:2048 -nodes -keyout loop-a.key -out loop-a.csr -subj "/O=Crane tests/CN=net2 Loop A"
openssl req -newkey rsa:2048 -nodes -keyout loop-b.key -out loop-b.csr -subj "/O=Crane tests/CN=net2 Loop B"
openssl x509 -req -in loop-b.csr -signkey loop-b.key -out loop-b-self.pem -days $D -sha256 -extfile ca.ext
openssl x509 -req -in loop-a.csr -CA loop-b-self.pem -CAkey loop-b.key -CAcreateserial -out loop-a.pem -days $D -sha256 -extfile ca.ext
openssl x509 -req -in loop-b.csr -CA loop-a.pem -CAkey loop-a.key -CAcreateserial -out loop-b.pem -days $D -sha256 -extfile ca.ext
openssl req -newkey rsa:2048 -nodes -keyout loop-leaf.key -out loop-leaf.csr -subj "/O=Crane tests/CN=tls1.test"
openssl x509 -req -in loop-leaf.csr -CA loop-a.pem -CAkey loop-a.key -CAcreateserial -out loop-leaf.pem -days $D -sha256 -extfile leaf.ext
```

## The HTTP/2 loopback server's certificate (queue 221, batch 2)

| File | Subject | Issuer | Use |
|---|---|---|---|
| h2-root.pem | O=Crane tests, CN=net2 HTTP2 Test Root (CA) | itself | the trust anchor (the context's extra bundle) |
| h2-localhost.pem, h2-localhost.key | CN=localhost, SAN DNS:localhost, IP:127.0.0.1 (serverAuth) | h2-root | tests/fetch/net2_h2_server.zig's certificate |

```sh
# leaf.ext: basicConstraints=critical,CA:FALSE; keyUsage=critical,digitalSignature,keyEncipherment;
#           extendedKeyUsage=serverAuth; subjectAltName=DNS:localhost,IP:127.0.0.1
openssl req -x509 -newkey rsa:2048 -nodes -keyout root.key -out h2-root.pem -days 36500 \
  -subj "/O=Crane tests/CN=net2 HTTP2 Test Root" -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -newkey rsa:2048 -nodes -keyout h2-localhost.key -out leaf.csr -subj "/O=Crane tests/CN=localhost"
openssl x509 -req -in leaf.csr -CA h2-root.pem -CAkey root.key -CAcreateserial -out h2-localhost.pem -days 36500 -sha256 -extfile leaf.ext
```
