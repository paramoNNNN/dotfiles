# Activity capture on macOS

Home Manager builds a native `Activity Capture.app`, installs it in
`~/Applications`, and signs it locally during activation. The app embeds Python
in its own process. Its launch agent starts the signed executable directly,
without an intervening shell or Python executable owning capture permissions.

The first activation creates **Activity Capture Local Signing** in the default
user Keychain. macOS may ask to approve user-scoped trust for code signing and
access to the signing key. The key never enters the Nix store. The public
certificate is retained in
`~/Library/Application Support/Activity Capture Signing/certificate.pem`.
Subsequent activations reuse that identity and require both its certificate and
the `local.activity-capture` bundle identifier when verifying the app. A failed
signature leaves the previously installed app intact.

After activating, run:

```sh
activity-capture permissions
```

Allow **Activity Capture** under System Settings → Privacy & Security →
Screen & System Audio Recording and Camera, then restart the agent:

```sh
launchctl kickstart -k gui/$(id -u)/local.activity-capture
activity-capture status
```

The `permissions` command opens the signed app through LaunchServices, so access
is requested for the app. Checking permission from a terminal can instead reflect
the terminal's permission. The background service log is authoritative:

```sh
tail -f ~/Library/Logs/activity-capture.log
```

Captures run every 15 minutes, while unlocked and active within the last five
minutes. Skipped captures now include the blocking condition. To deliberately
run one immediate capture and upload, stop the agent first to release its lock:

```sh
activity-capture stop
open -W -n "$HOME/Applications/Activity Capture.app" --args once
activity-capture start
```

Uploads try `paranas`, then the VPN address `100.64.0.3`, then the LAN address
`192.168.1.215`, using the `paranas` account and the same archive path. Each
attempt keeps strict host-key checking and uses the dedicated
`~/.ssh/activity_capture_ed25519` key. Failed transfers retain unacknowledged
images for retry; the first successful destination ends that upload cycle.
The primary destination is configurable with `remote`, and ordered alternatives
with `fallback_remotes`, in `~/.config/activity-capture/config.json`.

Keep the signing certificate and its Keychain private key across rebuilds and
machine migrations. If the key is unavailable, installation fails instead of
silently generating a replacement identity. Replacing the identity or renewing
the certificate can require granting permissions again. The local certificate
expires after ten years. This is for local installation, not notarized app
distribution.

The app and launchd plist are installed during activation because the signed
copy must live outside the immutable store. Home Manager removes the former
`org.nix-community.home.activity-capture` job during migration, and the new
`local.activity-capture` job is managed by the module's activation hook.

Offline capture tests:

```sh
python -B -m unittest discover -s home/modules/activity-capture -p test_capture.py
```
