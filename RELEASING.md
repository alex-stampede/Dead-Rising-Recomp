# Building and releasing

Use Xcode command-line tools, Python 3, and an Apple Silicon Mac. The packaging step requires the prebuilt game host `compat_probe_dispatch_017`, runtime libraries, and the `vulkan` directory. Use `--runtime` to point at the directory containing them. The repository does not recreate the prebuilt game host.

```sh
python3 build.py --zip --runtime /path/to/runtime \
  --repository alex-stampede/Dead-Rising-Recomp \
  --public-key ReleaseTools/update-public-key.txt \
  --version 0.1.4 --build 5
Tests/check.sh
```

Increase both the version and numeric build for each release. Publish the ZIP and a signed `update.json` together. The manifest payload has `version`, `build`, `url`, `sha256`, `size`, `minimumSystem`, and `notes`. Use the permanent GitHub release asset URL for `url`.

```sh
swift ReleaseTools/SignUpdate.swift sign /private/path/update-ed25519.key payload.json update.json
```

Keep the private update key outside version control. Distributed launchers pin the public key, so future releases need to use the same signing key.
