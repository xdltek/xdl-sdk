<p align="center">
  <img src="images/logo_color_horizontal.png" width="280" alt="XDL">
</p>

# XDL SDK

Build and test OpenRT applications, or run an exported GraphIR graph on an XDL device.

**Release `1.6.12.x`** · [中文](README_CN.md) · [Release notes](release_note_en.md) · [Download packages](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x)

[Quick start](#quick-start) · [Verify the installation](#verify-the-installation) · [From ONNX to GraphIR](#from-onnx-to-graphir) · [Troubleshooting](#troubleshooting)

## Choose an environment

| Environment | Use it to | Included |
| --- | --- | --- |
| **Development** | Build and test OpenRT inference from ONNX, then export GraphIR | SDK development tools, runtime, and driver |
| **Deployment** | Run a verified GraphIR export on a clean target host | Driver, runtime, and `ae-smi` |

The installer targets Ubuntu and Debian on **x86-64** and **ARM64**. The device driver uses DKMS and needs headers that match the running kernel.

## Quick start

**1. Get the installer.**

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
```

**2. Check the target, then install.**

For development:

```bash
bash install.sh --check-only
bash install.sh
```

For GraphIR deployment:

```bash
bash install.sh --environment deployment --check-only
bash install.sh --environment deployment
```

The check leaves the host unchanged and reports any actions needed. The installer detects the architecture, downloads the matching files from GitHub Releases, and verifies each file's size and SHA-256 before installation.

## Verify the installation

Restart the host after installing the driver, then check that your XDL device appears:

```bash
ae-smi
```

Press **q** to exit. If `ae-smi` reports a missing shared library, see [Troubleshooting](#troubleshooting).

## From ONNX to GraphIR

When using the MPS-on runtime, start the service in a separate terminal if it is not already running:

```bash
/usr/local/rpp/bin/rpp_server
```

1. **Build an OpenRT baseline.** Parse the ONNX model, build the engine with `buildEngineWithConfig`, and run it through an execution context. A bindings-based application can use `executeV2`. Save the results for representative inputs.
2. **Combine and export.** Connect supported device preprocessing, inference, and postprocessing. Match the tensor shapes, layouts, and types at each boundary. Export with `exportIR` and keep the full export directory, including weights and other referenced files.
3. **Validate and deploy.** Compare GraphIR results with the baseline, then copy the replay application and full export directory to the target. The application uses `rppGraphIRValidate` and `rppGraphIRLoad` to open the graph, binds the required buffers, instantiates the graph, and submits it with `rppGraphLaunch`. Wait for completion before reading the results.

Keeping intermediate tensors on the device can reduce host-device transfers. Check model and operator compatibility and measure latency on your target.

## Installation options

| Task | Option |
| --- | --- |
| Select an architecture explicitly | `--arch x86_64` or `--arch aarch64` |
| Stage packages without installing | `--download-only` |
| Use an alternate package directory | `--download-dir /path/to/packages` |
| Accept installation prompts automatically | `--yes` |

Run `bash install.sh --help` for all options.

<details>
<summary><strong>Use local packages</strong></summary>

Download the files for your architecture from the [Release](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x). Keep the published filenames.

| Environment | Place the files in |
| --- | --- |
| Development | `downloads/` |
| Deployment | `downloads/1.6.12.x/<architecture>/deployment/` |

Use `x86_64` or `aarch64` for `<architecture>`. With `--download-dir`, the specified directory replaces `downloads/`. The installer uses verified local files first. The host still needs access to any required system dependencies it lacks.

</details>

## Upgrade or uninstall

When upgrading an older development build, the installer verifies the new package and asks before removing the old SDK. To reinstall the same build or switch between development and deployment on an existing host, stop SDK applications and run:

```bash
bash uninstall.sh
```

Wait for **REMOVAL SUCCESSFUL** before running the installer again.

## Troubleshooting

<details>
<summary><strong>Downloads are blocked</strong></summary>

Check that your network can reach the [Release assets](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x) over HTTPS. If access remains blocked, use the local package layout under [Installation options](#installation-options).

</details>

<details>
<summary><strong>ae-smi cannot find librpp_perf.so.1</strong></summary>

On a deployment-only host, the SDK library directory may be missing from the system loader configuration. First verify that `/usr/local/rpp/lib/librpp_perf.so.1` exists. For this release, x86-64 gets it from `azurengine-rpp-perf`; ARM64 gets it from the runtime package.

If the library is present, use this command for a temporary check:

```bash
LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ae-smi
```

</details>

<details>
<summary><strong>The device is missing or the driver failed to build</strong></summary>

After restarting, run `dkms status` and `lsmod | grep '^rpp '`.

If the build log reports missing headers or a missing `scripts/basic/fixdep` on an ARM board, check that the header package matches `uname -r` and comes from the board vendor. Include the DKMS build error when requesting support.

</details>

<details>
<summary><strong>APT reports incomplete packages</strong></summary>

Review the package-manager error and run the repair commands printed by `bash install.sh --check-only`. Then repeat the check. If the issue persists, include the APT error and SDK log when contacting support.

</details>

## Support

If you need help, share your **SDK version, architecture, OS version, kernel version, and relevant log** with XDL Technical Support. The installer prints the log path. Logs are saved under `downloads/` by default, with deployment logs in the architecture-specific subdirectory.

See [LICENSE](LICENSE) for repository licensing information.
