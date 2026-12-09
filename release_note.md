# XDL SDK 1.6.12.x 版本说明

## 交付内容

初次使用请安装开发环境，用于构建和运行 OpenRT 模型以及导出 GraphIR。导出并验证后，在干净的目标主机上使用部署环境。同一安装器会为 x86-64 和 ARM64 选择对应软件包。

| 环境 | x86-64 | ARM64 |
| --- | --- | --- |
| 开发 | `xdl_sdk_1.6.12.1_x86_64_debian.run` | `xdl_sdk_1.6.12.2_aarch64_debian.run` |
| 部署 | DKMS 驱动、运行时、`ae-smi` 和性能库 | DKMS 驱动、运行时和 `ae-smi` |

本版 x86-64 部署额外包含 `azurengine-rpp-perf`，用于提供 `librpp_perf.so.1`。ARM64 运行时已包含该库。两个驱动包的内容不同，因此 Release 资产文件名带有架构前缀。

## 安装

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
bash install.sh
```

部署已验证的 GraphIR 应用时，在目标主机运行 `bash install.sh --environment deployment`。完整流程见[安装指南](README_CN.md)。[English](release_note_en.md)

## SHA-256 校验

安装器逐个验证所选文件的大小和 SHA-256。[发布清单](release-assets.sh)记录了每项资产的这两个值。

软件包内容以及安装器的文件选择和完整性校验已在本地检查。本版在目标硬件上的完整安装与 GraphIR 回放仍待验证。
