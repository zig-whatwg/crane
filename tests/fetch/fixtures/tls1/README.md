# Lane tls1's TLS fixtures (GitHub #122, #132)

TEST-ONLY certificates and keys, made with OpenSSL 3.6.5 on 2026-12-04 and valid
for 100 years. The keys protect nothing: they exist so a test's loopback TLS
server (tests/fetch/tls1_tls12_server.zig) can sign its key exchange. The root's
key was not kept, so nothing else can be issued under it.

| File | Subject | Issuer | Use |
|---|---|---|---|
| root.pem | O=Crane tests, CN=tls1 Test Root (RSA 2048, CA, keyCertSign) | itself | the trust anchor a test installs |
| leaf.pem, leaf.key | O=Crane tests, CN=tls1.test, SAN DNS:tls1.test (RSA 2048, serverAuth) | root | the server's certificate |
| inter.pem | O=Crane tests, CN=tls1 Test Intermediate (CA, pathlen 0) | root | an intermediate a test can deny |
| leaf2.pem, leaf2.key | O=Crane tests, CN=tls1.test, SAN DNS:tls1.test | inter | the server's certificate through `inter` |

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout root.key -out root.pem -days 36500 \
  -subj "/O=Crane tests/CN=tls1 Test Root" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
# leaf.ext: basicConstraints=critical,CA:FALSE; keyUsage=critical,digitalSignature,keyEncipherment;
#           extendedKeyUsage=serverAuth; subjectAltName=DNS:tls1.test
openssl req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj "/O=Crane tests/CN=tls1.test"
openssl x509 -req -in leaf.csr -CA root.pem -CAkey root.key -CAcreateserial -out leaf.pem -days 36500 -sha256 -extfile leaf.ext
# inter.ext: basicConstraints=critical,CA:TRUE,pathlen:0; keyUsage=critical,keyCertSign,cRLSign
openssl req -newkey rsa:2048 -nodes -keyout inter.key -out inter.csr -subj "/O=Crane tests/CN=tls1 Test Intermediate"
openssl x509 -req -in inter.csr -CA root.pem -CAkey root.key -CAcreateserial -out inter.pem -days 36500 -sha256 -extfile inter.ext
openssl req -newkey rsa:2048 -nodes -keyout leaf2.key -out leaf2.csr -subj "/O=Crane tests/CN=tls1.test"
openssl x509 -req -in leaf2.csr -CA inter.pem -CAkey inter.key -CAcreateserial -out leaf2.pem -days 36500 -sha256 -extfile leaf.ext
```
