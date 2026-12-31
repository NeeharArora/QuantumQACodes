# Code format, version 1

All numbers are big-endian. "Text" is UTF-8 with its length in front (u8 or u16).

## Envelope

`43 51` ("CQ"), version `01`, kind u8, body.

| Kind | Name | Body |
|---|---|---|
| 0 | plain | text16 content |
| 1 | signed | alg u8, keyId 16, *claims*, signature |
| 2 | batch item | alg u8, keyId 16, batchId 16, salt 16, index u32, count u32, *claims*, proofLen u8, proof 32 x n |
| 3 | batch signature | alg u8, keyId 16, batchId 16, count u32, root 32, text8 batch name, issuedAt u32, signature |
| 4 | identity | alg u8, public key, text8 name, signature by that key |

*claims* = text8 title, text16 content, issuedAt u32, expiresAt u32 (seconds since 1970, 0 = never).

- alg: 1 = ML-DSA-44, 2 = ML-DSA-65 (FIPS 204). Anything else is refused. Room for later algorithms.
- keyId = first 16 bytes of SHA-256(alg byte, public key).
- The signature covers every byte of the envelope before it. The ML-DSA context is
  `ColorQR/1/signed`, `ColorQR/1/batch` or `ColorQR/1/identity`.
- Leaf = SHA-256(00, envelope bytes from the magic to the end of the claims). Node = SHA-256(01, left, right).
  The tree has the shape of RFC 6962: split at the largest power of two below the count.
- The salt is random for each item, so nobody can guess a neighbor's content from a proof.
- A decoder refuses unknown versions and kinds, trailing bytes, bad UTF-8 and wrong lengths.

## In a black-and-white QR code

`CQR1:` followed by the envelope in Base45 (RFC 9285), as an alphanumeric QR code.

## In a color code

The envelope is cut into 3 nearly equal parts. Each part is one byte-mode QR code of the same version and error
correction, in the red, green and blue channel. Each layer is `63 51`, version `01`, layer u8 (0 to 2),
set id 4 (first 4 bytes of SHA-256(envelope)), then the part. After joining, the set id must match.

A dark module in a layer means that channel is dark. Three dark layers are black, none is white.

## What a checked code proves

Only that the holder of a key made it and that nobody changed it. It doesn't prove that the paper is the original:
a copy of a genuine code is also genuine. The name in an identity code is what its maker typed. A person must
decide to trust it.
