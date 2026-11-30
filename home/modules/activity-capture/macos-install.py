"""Install and locally sign the Nix-built app; never put signing keys in Nix."""
import hashlib
import os
from pathlib import Path
import plistlib
import secrets
import shutil
import subprocess
import sys
import tempfile

BUNDLE_ID = "local.activity-capture"
SECURITY = "/usr/bin/security"
CODESIGN = "/usr/bin/codesign"


def run(*args):
    result = subprocess.run(args, capture_output=True, text=True)
    if result.returncode:
        # Do not print command arguments: Keychain import uses an ephemeral password.
        raise RuntimeError(f"{Path(args[0]).name}: {result.stderr.strip()}")
    return result.stdout.strip()


def install(source, destination, openssl):
    os.umask(0o077)
    signing = Path.home() / "Library/Application Support/Activity Capture Signing"
    signing.mkdir(parents=True, exist_ok=True, mode=0o700)
    certificate = signing / "certificate.pem"
    keychain = run(SECURITY, "default-keychain", "-d", "user").strip('"')
    if not certificate.exists():
        # All private material is temporary; the persistent private key lives in Keychain.
        with tempfile.TemporaryDirectory(prefix="identity-", dir=signing) as temporary:
            root = Path(temporary)
            key, cert, archive = (root / name for name in ("key.pem", "cert.pem", "identity.p12"))
            password = secrets.token_urlsafe(32)
            password_file = root / "password"
            password_file.write_text(password)
            run(openssl, "req", "-x509", "-newkey", "rsa:3072", "-nodes",
                "-keyout", str(key), "-out", str(cert), "-days", "3650",
                "-subj", "/CN=Activity Capture Local Signing/",
                "-addext", "basicConstraints=critical,CA:TRUE",
                "-addext", "keyUsage=critical,digitalSignature,keyCertSign",
                "-addext", "extendedKeyUsage=codeSigning")
            run(openssl, "pkcs12", "-export", "-legacy", "-inkey", str(key),
                "-in", str(cert), "-out", str(archive),
                "-passout", f"file:{password_file}")
            run(SECURITY, "import", str(archive), "-k", keychain, "-P", password,
                "-T", CODESIGN)
            # Save the public certificate immediately: an interrupted setup must not
            # silently create a new identity on the next activation.
            shutil.copyfile(cert, certificate)
    # User-scoped trust for code signing only; macOS may request confirmation.
    trusted = signing / "trusted"
    if not trusted.exists():
        run(SECURITY, "add-trusted-cert", "-r", "trustRoot", "-p", "codeSign",
            "-k", keychain, str(certificate))
        trusted.touch()
    der = run(openssl, "x509", "-in", str(certificate), "-fingerprint", "-sha1", "-noout")
    fingerprint = der.split("=", 1)[1].replace(":", "")
    identity = f'identifier "{BUNDLE_ID}" and anchor H"{fingerprint}"'
    requirement = f"=designated => {identity}"

    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.is_symlink():
        raise RuntimeError(f"Refusing to replace symlink: {destination}")
    if destination.exists():
        with (destination / "Contents/Info.plist").open("rb") as stream:
            if plistlib.load(stream).get("CFBundleIdentifier") != BUNDLE_ID:
                raise RuntimeError(f"Another app already occupies {destination}")
    source_hash = hashlib.sha256()
    for path in sorted(source.rglob("*")):
        if path.is_file():
            source_hash.update(str(path.relative_to(source)).encode())
            source_hash.update(path.read_bytes())
    stamp = source_hash.hexdigest()
    marker = destination / "Contents/Resources/nix-source"
    if marker.exists() and marker.read_text() == stamp:
        run(CODESIGN, "--verify", "--strict", "-R", f"={identity}", str(destination))
        print("Activity Capture app already installed and signature verified.")
        return
    with tempfile.TemporaryDirectory(prefix=".activity-capture-", dir=destination.parent) as temporary:
        staged = Path(temporary) / destination.name
        shutil.copytree(source, staged)
        staged.chmod(staged.stat().st_mode | 0o700)
        for path in staged.rglob("*"):
            path.chmod(path.stat().st_mode | 0o200)
        (staged / "Contents/Resources/nix-source").write_text(stamp)
        run(CODESIGN, "--force", "--sign", fingerprint, "--keychain", keychain,
            "--timestamp=none", "--requirements", requirement, str(staged))
        run(CODESIGN, "--verify", "--strict", "-R", f"={identity}", str(staged))
        # Retain the old app until the replacement has a valid signature.
        backup = Path(temporary) / "previous.app"
        if destination.exists():
            destination.rename(backup)
        try:
            staged.rename(destination)
        except OSError:
            if backup.exists():
                backup.rename(destination)
            raise
    run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
        "-f", str(destination))
    print(f"Installed and verified {destination}")


if __name__ == "__main__":
    try:
        install(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
    except (OSError, RuntimeError) as error:
        sys.exit(f"Activity Capture installation failed: {error}")
