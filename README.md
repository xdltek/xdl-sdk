<p align="center">
  <img src="images/logo_color_horizontal.png" width="340" alt="XDL">
</p>

<h1 align="center">XDL SDK</h1>

<p align="center">
  One installation entry point for the XDL acceleration platform<br>
  <strong>Readiness check · Architecture selection · Secure download · Integrity verification · Guided installation</strong>
</p>

<p align="center">
  <a href="#install-in-three-steps">Quick start</a> ·
  <a href="#support-scope">Support scope</a> ·
  <a href="#from-onnx-to-graphir">GraphIR</a> ·
  <a href="#what-is-checked-before-installation">Preflight</a> ·
  <a href="release_note_en.md">Release notes</a> ·
  <a href="README_CN.md">中文</a>
</p>

---

## Overview

XDL SDK Installer is the official command-line delivery entry point for the XDL SDK.
This repository does not store large SDK packages. It selects the published package for the
customer host, checks system readiness and dependencies, and verifies the downloaded file's
size and SHA-256 before starting the SDK installer.

| Customer benefit | Description |
| --- | --- |
| Visible readiness | The preflight report shows host compatibility, setup tools, and package availability |
| Fail-safe workflow | Auto-fixable tools include repair guidance; safety issues such as a broken package database, architecture mismatch, or insufficient storage stop installation |
| Platform-aware delivery | Detects x86_64/aarch64 automatically and supports explicit package selection |
| Delivery integrity | Uses HTTPS and validates the published file size and SHA-256 |
| Operations-friendly | Supports check-only, download-only, unattended, and custom-directory modes |

> **SDK release:** `1.6.12.x` · [Release notes and package checksums](release_note_en.md)

## Support Scope

| Item | Scope |
| --- | --- |
| Operating-system family | Ubuntu and Debian using APT/dpkg |
| CPU architectures | x86_64 and aarch64 |
| SDK format | Development `.run` installer or deployment `.deb` packages |
| Driver integration | DKMS; driver installation is required by the current release |

> Run `--check-only` before deployment on every distribution release, kernel, and ARM host.
> A successful script check does not certify a particular accelerator model or workload.

## Install in Three Steps

### 1. Get the installer

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
```

### 2. Run a read-only readiness check (recommended)

```bash
bash install.sh --check-only
```

This command prints the complete readiness report without installing packages, downloading
the SDK, or modifying the host.

### 3. Download and install

```bash
bash install.sh
```

Start with **development** to build and test OpenRT inference and export GraphIR. For an
application with a verified GraphIR export, install **deployment** on a clean target host.
Deployment provides the device driver, runtime, and `ae-smi`. Bring your own exported graph,
its companion files, and the application that loads it.

| Target | Development | GraphIR deployment |
| --- | --- | --- |
| x86-64 | `bash install.sh --arch x86_64` | `bash install.sh --environment deployment --arch x86_64` |
| ARM64 | `bash install.sh --arch aarch64` | `bash install.sh --environment deployment --arch aarch64` |

Architecture is detected automatically when `--arch` is omitted. Add `--check-only` to either
command to assess the target or `--download-only` to stage its files. The installer fetches assets
from the [GitHub Release](https://github.com/xdltek/xdl-sdk/releases/tag/v1.6.12.x), verifies each
file, then installs only the selected environment. This release includes one extra x86 deployment
package to supply `librpp_perf.so.1`.

The installer prints the preflight results and installation plan first. If dependencies are
missing, it asks before using APT. It requests final confirmation only after every requirement
has passed.

During installation, colored separators identify five stages: preparing files, checking system
components, installing SDK components, installing the device driver, and finalizing the system.
The complete original output is saved as `downloads/install-*.log` for support. A successful
installation ends with prominent restart and device-verification instructions.

For unattended installation:

```bash
bash install.sh --yes
```

### Offline or limited-network installation

Obtain the SDK package matching the host architecture through removable storage, an internal
file server, or XDL Technical Support. The repository already includes an empty `downloads/`
directory. Place the package there, then run the same single command:

```text
xdl-sdk/
├── install.sh
└── downloads/
    └── xdl_sdk_1.6.12.1_x86_64_debian.run
```

```bash
bash install.sh
```

For an aarch64 development host, use `xdl_sdk_1.6.12.2_aarch64_debian.run`. For deployment,
copy the release files for your target to `downloads/1.6.12.x/<architecture>/deployment/`
using their release asset names. The target still needs access to any OS dependencies not already
installed. The installer checks the local
file size and SHA-256 first. A verified local package requires neither `curl` nor proxy or
GitHub access. Online download is used only when the local package is absent or invalid.

If the package is already in another directory, point the installer to that directory without
copying it into the repository:

```bash
bash install.sh --download-dir /data/xdl-sdk
```

### Existing SDK version handling

Before downloading a new package, the installer reads
`/usr/local/rpp/doc/creation_timestamp.txt` and applies these rules:

The `[CURRENT]` check shows any existing SDK. If the selected development build is already
installed, the installer shows `[RESULT]` and exits.

| Installed state | Installer behavior |
| --- | --- |
| Not installed | Continue with the normal preflight, download, and installation |
| Same as the requested version | Clearly report that no action is required and exit successfully; an optional two-step reinstall path emphasizes the uninstall command, the requirement to wait for completion, and the installer rerun command |
| Older development build | Verify the new package first, then remove the old SDK after confirmation |
| Newer than the requested version | Block downgrade; to switch versions, uninstall manually and run the installer again |
| SDK detected but version unknown | Block installation to avoid overwriting an unknown environment; contact XDL Technical Support or uninstall manually |
| SDK packages or `rc` configuration remnants remain after uninstall | List the exact packages; a normal installation cleans and verifies them after confirmation, `--yes` confirms automatically, and `--check-only` prints the exact cleanup command without changing the host |

Unified uninstall command:

```bash
bash uninstall.sh
```

> Uninstall and installation never run concurrently. During an upgrade, the installer waits
> for the uninstaller to finish and verifies that the old SDK record is gone. Any failure
> stops the workflow before the new installation starts. The unified uninstaller also cleans
> and verifies SDK packages and `rc` configuration remnants left by the bundled uninstaller.

## What Is Checked Before Installation

Each item is marked `OK`, `MISSING`, `WARNING`, `SKIPPED`, or `BLOCKED`:

| Category | Checks |
| --- | --- |
| Installed-version precheck | Detect an existing SDK and show whether to keep it, upgrade it, or remove it first |
| System compatibility | Distribution, CPU architecture, Linux kernel, APT/dpkg, package database, sudo/root access |
| Base tooling | `coreutils`; `curl` and `ca-certificates` are required only for online download |
| SDK-owned dependencies | The `.run` installer and Debian packages handle runtime libraries, build tools, DKMS, and kernel headers |
| Delivery readiness | Verify a local package first; check HTTPS proxy and artifact server only when no valid local package exists |

Example:

```text
[REQUIREMENTS] Installation requirements
  Required setup tools                       OK         available

[PACKAGE] SDK installation files
  Installation files                        OK         1 local file(s) verified by SHA-256
  Free disk space                            OK         54.3 GiB available

============================================================
  READY TO INSTALL XDL SDK 1.6.12.x
============================================================
  Next step:
    bash install.sh
```

Missing dependencies are reported as `WARNING`: `--check-only` completes successfully and prints
each missing item, its purpose, and a repair command; normal installation offers to install them.
Only safety-critical `FAILED` or `BLOCKED` conditions prevent SDK installation.
`--check-only` prints copy-ready remediation commands based on the packages actually missing
from the host. For example, when `curl` is missing during an online installation, it displays:

```bash
sudo apt update
sudo apt install -y curl
bash install.sh --check-only
```

For a broken Debian package database, follow the report and run:

```bash
sudo apt --fix-broken install -y
sudo dpkg --configure -a
```

## Common Installation Scenarios

| Scenario | Command |
| --- | --- |
| Detect architecture and install | `bash install.sh` |
| Select x86_64 | `bash install.sh --arch x86_64` |
| Select ARM64 | `bash install.sh --arch aarch64` |
| Check without modifying the host | `bash install.sh --check-only` |
| Download and verify only | `bash install.sh --download-only` |
| Unattended installation | `bash install.sh --yes` |
| Use another download directory | `bash install.sh --download-dir /data/xdl-sdk` |
| Disable terminal colors | `bash install.sh --no-color` |
| Complete uninstall and remnant cleanup | `bash uninstall.sh` |
| Unattended uninstall | `bash uninstall.sh --yes` |

Show complete help:

```bash
bash install.sh --help
```

## From ONNX to GraphIR

Run the SDK's MPS service before opening the OpenRT or GraphIR application. On a deployment host
without an existing service instance, start one in a separate terminal or through your service manager:

```bash
LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" /usr/local/rpp/bin/rpp_server
```

1. **Build and run the OpenRT baseline.** Parse the ONNX model, then build the engine with
   `IBuilder::buildEngineWithConfig`. Create an execution context, bind the input and output
   buffers, and run inference. A bindings-based application can use `executeV2`. Save the final
   outputs for representative inputs after running your existing pre- and postprocessing.
2. **Compose and export the graph.** For an image model, connect device resize and normalization
   to the model input, then connect the model output to supported device postprocessing.
   Match the shape, layout, and type at each boundary. Keep unsupported operations in the
   application. Build the resulting network and use its execution context's `exportIR` with the
   export settings for your model. Preserve the entire export directory, including the weights
   and other referenced files.
3. **Verify and replay on the target.** Compare replay results with the OpenRT baseline using
   model-appropriate tolerance before deploying. In your target application, validate with
   `rppGraphIRValidate`, load with `rppGraphIRLoad`, set the base directory for companion files,
   bind the required memory, and instantiate the graph. Get the executable graph and submit it
   with `rppGraphLaunch`. Synchronize before reading the results. The target runs the exported
   graph directly without building an ONNX engine.

Keeping intermediate tensors on the device can reduce host-device transfers and improve
end-to-end latency. Measure the result on the target with real inputs. Export support depends
on the model and operators. Replay compatibility depends on the target runtime and hardware.

## Verify the Installation

For development, check the SDK build record:

```bash
cat /usr/local/rpp/doc/creation_timestamp.txt
```

Check installed package states:

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

An `ii` state means the package is installed correctly. States such as `iU` or `iF` mean
installation or configuration is incomplete.

After installing the driver, reboot so DKMS can load the module for the running kernel.
Then validate the device (press `q` to exit):

```bash
ae-smi
```

On a deployment host, set the SDK library path for `ae-smi` and for your GraphIR application:

```bash
export LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
ae-smi
```

## Uninstall

```bash
bash uninstall.sh
```

This one command runs and waits for the bundled SDK uninstaller, cleans detected SDK packages
and `rc` configuration remnants, and verifies complete removal. For unattended removal:

Removal is presented in three colored stages: removing XDL SDK, cleaning remaining components,
and confirming removal. Complete original output is saved as `downloads/uninstall-*.log`; the
screen emphasizes customer-relevant progress, warnings, and errors. Success ends with a prominent
`REMOVAL SUCCESSFUL` result.

```bash
bash uninstall.sh --yes
```

## FAQ and Troubleshooting

<details>
<summary><strong>How do I verify Debian packages after installation?</strong></summary>

This SDK uses Debian packages. Use `dpkg`, not `rpm`:

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

Representative output (components and architecture can differ):

```text
ii  azurengine-ae-smi                         1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-graph-loader-py311             1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-mppsdk-core-mpu1-mode          1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-openrt-core-py311              1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-drv-api-mps-on             1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-mpu-tools                  1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-perf                       1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-system-config              1         all    RPP system config files
ii  azurengine-rpp-tool-chain-main            1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-tool-chain-rppblas         1-1       amd64  Package created with checkinstall 1.6.3
ii  azurengine-rpp-tool-chain-rppfft          1-1       amd64  Package created with checkinstall 1.6.3
ii  rpp-dkms                                  2.0.16.1  all    Azurengine RPP kernel module
```

| State | Meaning | Recommended action |
| --- | --- | --- |
| `ii` | Installed and configured | Ready to use |
| `iU` | Unpacked but not configured | Run `sudo apt --fix-broken install -y` and `sudo dpkg --configure -a` |
| `iF` | Configuration failed | Review the apt/dpkg error and repair dependencies |
| `rc` | Software removed; configuration remains | Use `apt purge` if complete removal is required |

Inspect one package:

```bash
dpkg -s azurengine-rpp-drv-api-mps-on
```

`Status: install ok installed` means the package is healthy.

</details>

<details>
<summary><strong>ae-smi reports “No devices initialized successfully.” What should I do?</strong></summary>

Reboot first so DKMS can load the RPP module for the running kernel. Then run:

```bash
dkms status
lsmod | grep rpp
ae-smi
```

If the host cannot be rebooted, an experienced administrator can inspect and load the
module manually:

```bash
MODULE_DIR="/lib/modules/$(uname -r)/updates/dkms"
ls -lh "$MODULE_DIR"/rpp.ko*

# Run only when rpp.ko.xz exists and rpp.ko does not already exist.
sudo xz -dk "$MODULE_DIR/rpp.ko.xz"
sudo insmod "$MODULE_DIR/rpp.ko"
lsmod | grep rpp
```

For temporary troubleshooting when device nodes exist but access is denied:

```bash
sudo chmod 666 /dev/rpp0_entire_ctrl /dev/ve0_entire_ctrl
```

Mode `666` grants every local user read/write access. Use it only temporarily in a controlled
environment; production systems should use a device group or udev rule with least privilege.
Do not force-load a module after signature, kernel-version, or unresolved-symbol errors.

</details>

<details>
<summary><strong>What if I need to switch the RPP MPS multi-thread/single-thread mode?</strong></summary>

- `azurengine-rpp-drv-api-mps-on`: multi-thread mode; requires `rpp_server`.
- `azurengine-rpp-drv-api-mps-off`: single-thread mode.

The deployment environment ships the MPS-on runtime. To change the mode, contact XDL Technical
Support and provide the SDK version, CPU architecture, current `rpp-drv-api` package state,
and intended use case. Support will confirm compatibility, provide the matching package,
and guide the change.

```bash
dpkg -l | grep -Ei "rpp-drv-api"
```

Until XDL Technical Support confirms the procedure, do not remove the current package,
install a `.deb` from an unverified source, or install mps-on and mps-off together.

</details>

<details>
<summary><strong>What if rpp-dkms or an rc state remains after uninstall?</strong></summary>

The installer recognizes remaining SDK packages whose names begin with `azurengine-`, `xdl-`,
or `rpp-` and prints the exact names. A normal installation can clean them after one
confirmation; `--yes` confirms automatically. The read-only check never changes the host:

```bash
bash install.sh --check-only
```

For manual investigation, inspect package states and RPP processes:

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
pgrep -af 'rpp_server|rpp'
```

After stopping related workloads, purge only the packages reported by the installer. For example:

```bash
sudo apt purge -y \
  azurengine-rpp-system-config \
  rpp-dkms \
  azurengine-rpp-drv-api-mps-off
sudo dpkg --configure -a
```

An `rc` state means only configuration files remain; `ii` means the package is still installed.
The installer waits for APT and verifies cleanup before starting the new SDK installation.

</details>

<details>
<summary><strong>The artifact server is BLOCKED. What should I check?</strong></summary>

Confirm outbound HTTPS access and review corporate firewall, allowlist, and proxy settings:

```bash
export https_proxy=http://proxy.example.com:port
bash install.sh --check-only
```

HTTP `403` means that the server or CDN rejected the request. Check URL permissions, origin
policy, or the network egress; repeated retries usually do not resolve it. Alternatively,
place the package for the selected architecture under `downloads/`; the installer verifies
its size and SHA-256 and then installs offline:

```bash
bash install.sh
```

</details>

<details>
<summary><strong>Headers for the running kernel are missing. What should I do?</strong></summary>

```bash
sudo apt update
sudo apt install linux-headers-$(uname -r)
```

If an exact match is unavailable, review the kernel source and configured repositories. Do
not substitute headers from another kernel version.

</details>

<details>
<summary><strong>RK3588 driver build fails with “/lib/modules/5.10.160/build: No such file or directory.”</strong></summary>

The build directory or headers for the running kernel are missing. Check the exact kernel
release and link first:

```bash
uname -r
ls -ld /lib/modules/$(uname -r)/build
```

Obtain Linux headers from an official Rockchip or board-vendor release that exactly match
the system image, `uname -r` output, and ARM64 architecture. Example for `5.10.160-31`:

```bash
sudo dpkg -i linux-headers-5.10.160_5.10.160-31_arm64.deb
sudo apt --fix-broken install -y
ls -ld /lib/modules/$(uname -r)/build
```

Do not use the example package with another kernel. If `build` is still missing, request
the matching package from the board vendor or XDL Technical Support.

</details>

<details>
<summary><strong>RK3588 driver build fails with “/usr/bin/env: ‘python’: No such file or directory.”</strong></summary>

Some kernel build scripts invoke `python`, while the host might provide only `python3`.
Install the explicit build dependencies and the distribution-managed Python 3 compatibility
command:

```bash
sudo apt update
sudo apt install -y \
  python3 python-is-python3 \
  git cmake gcc g++ \
  flex bison libboost-all-dev libsqlite3-dev net-tools

python --version
```

Do not perform a full `apt upgrade` only for this error, because that can change the validated
kernel/driver environment. If the board distribution does not provide `python-is-python3`,
contact the board vendor or XDL Technical Support for the compatible solution.

</details>

<details>
<summary><strong>RK3588 driver build fails with “/bin/bash: scripts/basic/fixdep: No such file or directory.”</strong></summary>

Generate the kernel build helper scripts in the running kernel's build directory:

```bash
KERNEL_BUILD="/lib/modules/$(uname -r)/build"
test -d "$KERNEL_BUILD" || echo "Kernel build directory is missing"
cd "$KERNEL_BUILD"
sudo make scripts
test -x scripts/basic/fixdep && echo "fixdep is ready"
```

Even if a later part of `make scripts` reports an error, continue only when the final check
prints `fixdep is ready`. Otherwise the headers/kernel source are incomplete or mismatched,
or another build dependency is missing; contact the board vendor or XDL Technical Support.

</details>

## Security and Data Handling

- SDK packages are downloaded from the configured HTTPS release endpoints.
- File size and SHA-256 are validated to confirm that the download matches the published artifact; this is not a digital signature.
- The repository includes the `downloads/` directory by default. Its `.gitignore` prevents
  downloaded `.run` packages, temporary files, and other local content from being committed
  accidentally. Packages in a customer-selected directory are also outside repository delivery.
- The installer does not collect or upload host information.

## Support

Prepare this diagnostic information before requesting assistance:

```bash
cat /etc/os-release
uname -a
dpkg --audit
dkms status
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

Open an issue in this repository or contact your XDL technical representative. Never
post credentials, tokens, internal addresses, or other sensitive information in a public issue.

---

© XDL. See [LICENSE](LICENSE) for repository licensing information.
