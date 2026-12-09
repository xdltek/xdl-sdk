# XDL SDK 1.6.12.x Release Notes

## What's available

Start with the development environment to build and run OpenRT models and export GraphIR. Use the deployment environment on a clean target after verifying your exported graph. The same installer selects packages for x86-64 and ARM64.

| Environment | x86-64 | ARM64 |
| --- | --- | --- |
| Development | `xdl_sdk_1.6.12.1_x86_64_debian.run` | `xdl_sdk_1.6.12.2_aarch64_debian.run` |
| Deployment | DKMS driver, runtime, `ae-smi`, and performance library | DKMS driver, runtime, and `ae-smi` |

The x86-64 deployment includes `azurengine-rpp-perf` in this release to supply `librpp_perf.so.1`. The ARM64 runtime already supplies the library. The two driver assets use architecture prefixes because their contents differ.

## Install

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
bash install.sh
```

For verified GraphIR applications, use `bash install.sh --environment deployment` on the target. Select the mode and review the [installation guide](README.md) before installing. [中文](release_note.md)

## SHA-256

The installer checks the byte size and SHA-256 of each selected file. The [release manifest](release-assets.sh) records both values for every asset.

Package contents and the installer’s file selection and verification have been checked locally. Full installation and GraphIR replay on target hardware still need to be validated for this release.
