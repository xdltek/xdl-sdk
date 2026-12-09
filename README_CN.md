<p align="center">
  <img src="images/logo_color_horizontal.png" width="280" alt="XDL">
</p>

# XDL SDK

在 XDL 设备上开发和验证 OpenRT 应用，或运行已导出的 GraphIR 图。

**版本 `1.6.12.x`** · [English](README.md) · [版本说明](release_note.md) · [下载软件包](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x)

[快速开始](#快速开始) · [安装后验证](#安装后验证) · [从 ONNX 到 GraphIR](#从-onnx-到-graphir) · [故障排查](#故障排查)

## 选择安装环境

| 环境 | 适用场景 | 包含内容 |
| --- | --- | --- |
| **开发环境** | 从 ONNX 构建和验证 OpenRT 推理，再导出 GraphIR | SDK 开发工具、运行时和驱动 |
| **部署环境** | 在干净的目标主机上运行已验证的 GraphIR 导出产物 | 驱动、运行时和 `ae-smi` |

安装器面向运行 Ubuntu 或 Debian 的 **x86-64** 和 **ARM64** 主机。设备驱动使用 DKMS，需要与运行内核匹配的头文件。

## 快速开始

**1. 获取安装器。**

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
```

**2. 先检查环境，再安装。**

开发环境：

```bash
bash install.sh --check-only
bash install.sh
```

GraphIR 部署环境：

```bash
bash install.sh --environment deployment --check-only
bash install.sh --environment deployment
```

预检会提示需要处理的事项，且不会改动主机。安装器自动识别架构，从 GitHub Releases 下载对应文件，并在安装前逐个检查大小和 SHA-256。

## 安装后验证

驱动安装完成后重启主机，确认能看到 XDL 设备：

```bash
ae-smi
```

按 **q** 退出。如果 `ae-smi` 提示找不到共享库，见[故障排查](#故障排查)。

## 从 ONNX 到 GraphIR

使用 MPS-on 运行时时，如果服务尚未启动，请在单独的终端运行：

```bash
/usr/local/rpp/bin/rpp_server
```

1. **建立 OpenRT 基线。** 解析 ONNX，用 `buildEngineWithConfig` 构建引擎，再通过执行上下文运行推理。基于绑定的应用可用 `executeV2`。保存代表性输入的推理结果。
2. **组合并导出。** 串联设备支持的前处理、推理和后处理，核对阶段之间的张量形状、布局和类型。通过 `exportIR` 导出，保留包含权重及其他引用文件的完整目录。
3. **验证并部署。** 比较 GraphIR 与 OpenRT 基线结果，再将回放应用和完整导出目录拷贝到目标主机。应用使用 `rppGraphIRValidate` 校验、`rppGraphIRLoad` 加载，绑定所需缓冲区并实例化图，再通过 `rppGraphLaunch` 提交执行。同步完成后读取结果。

让中间张量留在设备侧可减少主机与设备之间的数据搬运。请确认模型和算子兼容性，并在目标设备上测量时延。

## 安装选项

| 需求 | 参数 |
| --- | --- |
| 显式指定架构 | `--arch x86_64` 或 `--arch aarch64` |
| 只下载并校验 | `--download-only` |
| 指定软件包目录 | `--download-dir /path/to/packages` |
| 自动确认安装提示 | `--yes` |

运行 `bash install.sh --help` 查看全部参数。

<details>
<summary><strong>使用本地安装包</strong></summary>

从 [Release](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x) 获取对应架构的文件，保留发布时的文件名。

| 环境 | 文件存放位置 |
| --- | --- |
| 开发环境 | `downloads/` |
| 部署环境 | `downloads/1.6.12.x/<架构>/deployment/` |

`<架构>` 使用 `x86_64` 或 `aarch64`。`--download-dir` 可替换默认的 `downloads/`。安装器优先使用通过校验的本地文件。主机缺少的系统依赖仍需从可访问的软件源获取。

</details>

## 升级或卸载

升级旧版开发环境时，安装器先校验新包，经确认后再卸载旧 SDK。需要重装同一构建，或在已有 SDK 的主机上切换开发和部署环境时，请先退出 SDK 应用，再运行：

```bash
bash uninstall.sh
```

看到 **REMOVAL SUCCESSFUL** 后再运行安装器。

## 故障排查

<details>
<summary><strong>安装包无法下载</strong></summary>

检查当前网络能否通过 HTTPS 访问 [Release 附件](https://github.com/xdltek/xdl-sdk/releases/tag/1.6.12.x)。若仍无法访问，按[安装选项](#安装选项)中的目录结构放置本地包。

</details>

<details>
<summary><strong>ae-smi 找不到 librpp_perf.so.1</strong></summary>

仅安装部署环境的主机可能没有在系统加载器中配置 SDK 库目录。先确认 `/usr/local/rpp/lib/librpp_perf.so.1` 存在。本版 x86-64 的库由 `azurengine-rpp-perf` 提供，ARM64 由运行时包提供。

已安装该库时，可用以下命令临时验证：

```bash
LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ae-smi
```

</details>

<details>
<summary><strong>没有检测到设备，或驱动构建失败</strong></summary>

重启后运行 `dkms status` 和 `lsmod | grep '^rpp '`。

如果 ARM 板卡的构建日志提示缺少内核头文件或 `scripts/basic/fixdep`，请核对板卡厂商提供的头文件包是否与 `uname -r` 匹配。联系支持时请附上 DKMS 构建报错。

</details>

<details>
<summary><strong>APT 提示软件包未配置完成</strong></summary>

查看包管理器的报错，按 `bash install.sh --check-only` 输出的命令修复，然后重新检查。若问题仍存在，联系支持时可附上 APT 报错及 SDK 日志。

</details>

## 获取支持

请向 XDL 技术支持提供 **SDK 版本、架构、系统版本、内核版本和相关日志**。安装脚本会打印日志路径。日志默认位于 `downloads/`，部署日志位于对应架构的子目录。

仓库许可证见 [LICENSE](LICENSE)。
