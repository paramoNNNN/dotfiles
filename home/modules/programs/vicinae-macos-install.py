"""Install, locally sign, and launch Nix-built Vicinae.app directly on macOS."""
import hashlib
import os
from pathlib import Path
import plistlib
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import time

BUNDLE_ID = "com.vicinaehq.Vicinae"
AGENT_LABEL = "org.vicinae.server"
LEGACY_HM_LABEL = "org.nix-community.home.vicinae"
SECURITY = "/usr/bin/security"
CODESIGN = "/usr/bin/codesign"
LAUNCHCTL = "/bin/launchctl"
LSREGISTER = (
    "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
    "LaunchServices.framework/Support/lsregister"
)
MAKE_CWRAPPER_PREFIX_RE = re.compile(
    r"--prefix\s+'([^']+)'\s+'([^']+)'\s+'([^']+)'"
)
MAKE_CWRAPPER_SET_RE = re.compile(r"--set\s+'([^']+)'\s+'([^']+)'")


def run(*args, check=True):
    result = subprocess.run(args, capture_output=True, text=True)
    if check and result.returncode:
        # Do not print command arguments: Keychain import uses an ephemeral password.
        raise RuntimeError(f"{Path(args[0]).name}: {result.stderr.strip()}")
    return result


def extract_wrapper_env(wrapper_binary: Path, overrides_path: str, home: Path) -> dict[str, str]:
    """Read Qt/Nix runtime env vars from nixpkgs' makeCWrapper binary docstring."""
    data = wrapper_binary.read_bytes()
    marker = b"makeCWrapper "
    start = data.find(marker)
    if start == -1:
        raise RuntimeError(f"Could not find makeCWrapper metadata in {wrapper_binary}")
    end = data.find(b"\x00", start)
    text = data[start : end if end != -1 else None].decode("utf-8", errors="replace")

    env: dict[str, str] = {}
    for key, sep, value in MAKE_CWRAPPER_PREFIX_RE.findall(text):
        env[key] = f"{value}{sep}{env[key]}" if key in env else value
    for key, value in MAKE_CWRAPPER_SET_RE.findall(text):
        env[key] = value

    if "QT_PLUGIN_PATH" not in env or "PATH" not in env:
        raise RuntimeError(f"Expected QT_PLUGIN_PATH and PATH in {wrapper_binary} wrapper metadata")

    default_path = ":".join([
        f"{home}/.nix-profile/bin",
        f"/etc/profiles/per-user/{home.name}/bin",
        "/run/current-system/sw/bin",
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
    ])
    env["PATH"] = f"{env['PATH']}:{default_path}"
    if overrides_path:
        env["VICINAE_OVERRIDES"] = overrides_path
    return env


def ensure_signing_identity(openssl: str) -> tuple[str, str]:
    os.umask(0o077)
    signing = Path.home() / "Library/Application Support/Vicinae Signing"
    signing.mkdir(parents=True, exist_ok=True, mode=0o700)
    certificate = signing / "certificate.pem"
    keychain = run(SECURITY, "default-keychain", "-d", "user").stdout.strip().strip('"')

    if not certificate.exists():
        with tempfile.TemporaryDirectory(prefix="identity-", dir=signing) as temporary:
            root = Path(temporary)
            key, cert, archive = (root / name for name in ("key.pem", "cert.pem", "identity.p12"))
            password = secrets.token_urlsafe(32)
            password_file = root / "password"
            password_file.write_text(password)
            run(
                openssl, "req", "-x509", "-newkey", "rsa:3072", "-nodes",
                "-keyout", str(key), "-out", str(cert), "-days", "3650",
                "-subj", "/CN=Vicinae Local Signing/",
                "-addext", "basicConstraints=critical,CA:TRUE",
                "-addext", "keyUsage=critical,digitalSignature,keyCertSign",
                "-addext", "extendedKeyUsage=codeSigning",
            )
            run(
                openssl, "pkcs12", "-export", "-legacy", "-inkey", str(key),
                "-in", str(cert), "-out", str(archive),
                "-passout", f"file:{password_file}",
            )
            run(SECURITY, "import", str(archive), "-k", keychain, "-P", password, "-T", CODESIGN)
            shutil.copyfile(cert, certificate)

    trusted = signing / "trusted"
    if not trusted.exists():
        run(
            SECURITY, "add-trusted-cert", "-r", "trustRoot", "-p", "codeSign",
            "-k", keychain, str(certificate),
        )
        trusted.touch()

    der = run(openssl, "x509", "-in", str(certificate), "-fingerprint", "-sha1", "-noout").stdout.strip()
    fingerprint = der.split("=", 1)[1].replace(":", "")
    return fingerprint, keychain


def make_writable(root: Path) -> None:
    root.chmod(root.stat().st_mode | 0o700)
    for path in root.rglob("*"):
        if not path.is_symlink():
            path.chmod(path.stat().st_mode | 0o200)


def compute_stamp(source: Path, env: dict[str, str]) -> str:
    digest = hashlib.sha256()
    digest.update(Path(__file__).read_bytes())
    digest.update(b"\0")
    digest.update(str(source.resolve()).encode())
    for key in sorted(env):
        digest.update(f"\0{key}={env[key]}".encode())
    return digest.hexdigest()


def install_app(source: Path, destination: Path, env: dict[str, str], openssl: str) -> bool:
    fingerprint, keychain = ensure_signing_identity(openssl)
    identity = f'identifier "{BUNDLE_ID}" and anchor H"{fingerprint}"'
    requirement = f"=designated => {identity}"

    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.is_symlink():
        raise RuntimeError(f"Refusing to replace symlink: {destination}")
    if destination.exists():
        with (destination / "Contents/Info.plist").open("rb") as stream:
            if plistlib.load(stream).get("CFBundleIdentifier") != BUNDLE_ID:
                raise RuntimeError(f"Another app already occupies {destination}")

    stamp = compute_stamp(source, env)
    marker = destination / "Contents/Resources/nix-source"
    if marker.exists() and marker.read_text() == stamp:
        verify = run(CODESIGN, "--verify", "--deep", "--strict", "-R", f"={identity}", str(destination), check=False)
        if verify.returncode == 0:
            print("Vicinae.app already installed and signature verified.")
            return False

    with tempfile.TemporaryDirectory(prefix=".vicinae-app-", dir=destination.parent) as temporary:
        staged = Path(temporary) / destination.name
        shutil.copytree(source, staged, symlinks=True)
        make_writable(staged)

        macos_dir = staged / "Contents/MacOS"
        # Replace nixpkgs' makeCWrapper binaries with the real Mach-O binaries
        # so the signed app bundle itself stays the running process for macOS TCC.
        for name, wrapped_name in (("Vicinae", ".Vicinae-wrapped"), ("vicinae-cli", ".vicinae-cli-wrapped")):
            wrapped = macos_dir / wrapped_name
            target = macos_dir / name
            if wrapped.exists():
                target.unlink(missing_ok=True)
                wrapped.rename(target)

        info_plist = staged / "Contents/Info.plist"
        with info_plist.open("rb") as stream:
            plist_data = plistlib.load(stream)
        plist_data["LSEnvironment"] = env
        plist_data.setdefault(
            "NSCameraUsageDescription",
            "Vicinae script commands can open your camera for a quick preview.",
        )
        plist_data.setdefault("NSCameraUseContinuityCameraDeviceType", True)
        with info_plist.open("wb") as stream:
            plistlib.dump(plist_data, stream)

        (staged / "Contents/Resources/nix-source").write_text(stamp)

        # Sign nested code from the inside out before signing the app bundle.
        framework = staged / "Contents/Frameworks/MediaRemoteAdapter.framework"
        if framework.exists():
            fw_version_a = framework / "Versions/A"
            fw_wrapped = fw_version_a / ".MediaRemoteAdapter-wrapped"
            fw_bin = fw_version_a / "MediaRemoteAdapter"
            if fw_wrapped.exists():
                fw_bin.unlink(missing_ok=True)
                fw_wrapped.rename(fw_bin)
            top_bin = framework / "MediaRemoteAdapter"
            if top_bin.exists() or top_bin.is_symlink():
                top_bin.unlink()
            top_bin.symlink_to("Versions/Current/MediaRemoteAdapter")
            run(
                CODESIGN, "--force", "--sign", fingerprint, "--keychain", keychain,
                "--timestamp=none", str(framework),
            )
        cli = macos_dir / "vicinae-cli"
        if cli.exists():
            run(
                CODESIGN, "--force", "--sign", fingerprint, "--keychain", keychain,
                "--timestamp=none", str(cli),
            )
        run(
            CODESIGN, "--force", "--sign", fingerprint, "--keychain", keychain,
            "--timestamp=none", "--requirements", requirement, str(staged),
        )
        run(CODESIGN, "--verify", "--deep", "--strict", "-R", f"={identity}", str(staged))

        backup = Path(temporary) / "previous.app"
        if destination.exists():
            destination.rename(backup)
        try:
            staged.rename(destination)
        except OSError:
            if backup.exists():
                backup.rename(destination)
            raise

    run(LSREGISTER, "-f", str(destination))
    print(f"Installed and verified {destination}")
    return True


def bootout_if_loaded(domain: str, label: str) -> None:
    service = f"{domain}/{label}"
    if run(LAUNCHCTL, "print", service, check=False).returncode != 0:
        return
    run(LAUNCHCTL, "bootout", service, check=False)
    for _ in range(25):
        if run(LAUNCHCTL, "print", service, check=False).returncode != 0:
            return
        time.sleep(0.2)


def stop_stray_instances(app_path: Path) -> None:
    """Stop any Vicinae server launched outside launchd (e.g. via macOS Quit & Reopen)."""
    executable = str(app_path / "Contents/MacOS/Vicinae")
    run("/usr/bin/pkill", "-f", f"^{re.escape(executable)}$", check=False)
    for _ in range(20):
        if run("/usr/bin/pgrep", "-f", f"^{re.escape(executable)}$", check=False).returncode != 0:
            return
        time.sleep(0.1)


def install_launch_agent(app_path: Path, env: dict[str, str], plist_path: Path, app_changed: bool) -> None:
    home = Path.home()
    log_path = home / "Library/Logs/vicinae.log"
    plist_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.parent.mkdir(parents=True, exist_ok=True)

    plist_bytes = plistlib.dumps({
        "Label": AGENT_LABEL,
        "ProgramArguments": [str(app_path / "Contents/MacOS/Vicinae")],
        "EnvironmentVariables": env,
        "RunAtLoad": True,
        "KeepAlive": {
            "Crashed": True,
            "SuccessfulExit": False,
        },
        "LimitLoadToSessionType": "Aqua",
        "ProcessType": "Interactive",
        "StandardOutPath": str(log_path),
        "StandardErrorPath": str(log_path),
    })

    domain = f"gui/{os.getuid()}"
    service = f"{domain}/{AGENT_LABEL}"

    # Stop Home Manager's legacy shell-wrapped agent if still loaded.
    bootout_if_loaded(domain, LEGACY_HM_LABEL)

    plist_same = plist_path.exists() and plist_path.read_bytes() == plist_bytes
    loaded = run(LAUNCHCTL, "print", service, check=False).returncode == 0

    if plist_same and loaded:
        if app_changed:
            stop_stray_instances(app_path)
            run(LAUNCHCTL, "kickstart", "-k", service)
        return

    bootout_if_loaded(domain, AGENT_LABEL)
    stop_stray_instances(app_path)
    plist_path.write_bytes(plist_bytes)
    plist_path.chmod(0o644)

    last_err = ""
    for _ in range(10):
        res = run(LAUNCHCTL, "bootstrap", domain, str(plist_path), check=False)
        if res.returncode == 0:
            return
        last_err = res.stderr.strip()
        if "Bootstrap failed: 5:" not in last_err:
            raise RuntimeError(f"launchctl bootstrap failed: {last_err}")
        time.sleep(0.5)
    raise RuntimeError(f"launchctl bootstrap failed: {last_err}")


def main() -> None:
    source = Path(sys.argv[1])
    destination = Path(sys.argv[2])
    overrides_path = sys.argv[3]
    openssl = sys.argv[4]
    plist_path = Path(sys.argv[5])

    env = extract_wrapper_env(source / "Contents/MacOS/Vicinae", overrides_path, Path.home())
    app_changed = install_app(source, destination, env, openssl)
    install_launch_agent(destination, env, plist_path, app_changed)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError) as error:
        sys.exit(f"Vicinae macOS installation failed: {error}")
