#!/usr/bin/env python3
"""Makes BookNook's permanent release signing key from a secret phrase.

Android only installs an update over an existing app when both are signed
with the same key. CI runners start empty, so a key that lives only on the
runner changes on every build. Instead, the key is derived from one GitHub
Secret: the same secret always gives the same key and certificate, so every
build can update the last one without losing the reader's data.

Nothing secret is written to the repository or printed:
  * the secret phrase comes from the BOOKNOOK_SIGNING_SECRET environment
    variable (set by tool/ci/build_apks.sh from a GitHub Secret);
  * the keystore is written to a temporary path given on the command line,
    protected by a throwaway password from BOOKNOOK_STORE_PASSWORD, and is
    deleted by build_apks.sh after the build.

Usage: signing_key.py <output.p12>
Prints the certificate's SHA-256 fingerprint (public information).

Requires the `cryptography` package (44 or newer, for deterministic ECDSA).
"""

from __future__ import annotations

import datetime
import hashlib
import os
import sys

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

MIN_SECRET_LENGTH = 20
ALIAS = b"booknook"

# Changing anything below changes the key, and phones would then refuse the
# update. Never edit these values.
SALT = b"BookNook com.access21.booknook release signing key v1"
SCRYPT_N = 2**15
SCRYPT_R = 8
SCRYPT_P = 1
NOT_BEFORE = datetime.datetime(2026, 1, 1, tzinfo=datetime.timezone.utc)
NOT_AFTER = datetime.datetime(2076, 1, 1, tzinfo=datetime.timezone.utc)
SUBJECT = x509.Name(
    [
        x509.NameAttribute(NameOID.COMMON_NAME, "BookNook"),
        x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Access21"),
    ]
)

# Order of the P-256 group.
P256_ORDER = int(
    "FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551", 16
)


def derive_private_key(secret: str) -> ec.EllipticCurvePrivateKey:
    """The same secret always gives the same P-256 private key."""
    material = hashlib.scrypt(
        secret.encode("utf-8"),
        salt=SALT,
        n=SCRYPT_N,
        r=SCRYPT_R,
        p=SCRYPT_P,
        maxmem=64 * 1024 * 1024,
        dklen=64,
    )
    # 512 bits reduced into [1, order - 1]: no measurable bias.
    scalar = int.from_bytes(material, "big") % (P256_ORDER - 1) + 1
    return ec.derive_private_key(scalar, ec.SECP256R1())


def build_certificate(key: ec.EllipticCurvePrivateKey) -> x509.Certificate:
    """A self-signed certificate whose bytes never change for a given key."""
    public_der = key.public_key().public_bytes(
        serialization.Encoding.DER,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    serial = int.from_bytes(hashlib.sha256(public_der).digest()[:16], "big")
    serial = (serial >> 1) or 1  # positive and at most 127 bits
    builder = (
        x509.CertificateBuilder()
        .subject_name(SUBJECT)
        .issuer_name(SUBJECT)
        .public_key(key.public_key())
        .serial_number(serial)
        .not_valid_before(NOT_BEFORE)
        .not_valid_after(NOT_AFTER)
    )
    # RFC 6979 signing: no random nonce, so the certificate is identical on
    # every build.
    return builder.sign(key, hashes.SHA256(), ecdsa_deterministic=True)


def fingerprint(certificate: x509.Certificate) -> str:
    digest = certificate.fingerprint(hashes.SHA256())
    return ":".join(f"{byte:02X}" for byte in digest)


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: signing_key.py <output.p12>", file=sys.stderr)
        return 2
    secret = os.environ.get("BOOKNOOK_SIGNING_SECRET", "")
    store_password = os.environ.get("BOOKNOOK_STORE_PASSWORD", "")
    if len(secret) < MIN_SECRET_LENGTH:
        print(
            f"The signing secret must be at least {MIN_SECRET_LENGTH} "
            "characters long.",
            file=sys.stderr,
        )
        return 3
    if not store_password:
        print("BOOKNOOK_STORE_PASSWORD is not set.", file=sys.stderr)
        return 2

    key = derive_private_key(secret)
    certificate = build_certificate(key)
    keystore = pkcs12.serialize_key_and_certificates(
        name=ALIAS,
        key=key,
        cert=certificate,
        cas=None,
        encryption_algorithm=serialization.BestAvailableEncryption(
            store_password.encode("utf-8")
        ),
    )
    path = argv[1]
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(descriptor, "wb") as output:
        output.write(keystore)
    print(fingerprint(certificate))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
