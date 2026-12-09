<p align="center">
  <img src="images/logo_color_horizontal.png" width="340" alt="XDL">
</p>

<h1 align="center">XDL SDK</h1>

<p align="center">
  面向 XDL 加速平台的一站式 SDK 安装入口<br>
  <strong>环境预检 · 架构适配 · 安全下载 · 完整性校验 · 安装指引</strong>
</p>

<p align="center">
  <a href="#三步完成安装">快速安装</a> ·
  <a href="#支持范围">支持范围</a> ·
  <a href="#从-onnx-到-graphir">GraphIR</a> ·
  <a href="#安装前会检查什么">安装预检</a> ·
  <a href="release_note.md">版本说明</a> ·
  <a href="README.md">English</a>
</p>

---

## 产品简介

XDL SDK Installer 是 XDL SDK 的官方命令行交付入口。仓库不保存大型 SDK
安装包，而是根据客户主机架构选择正式发布包，在安装前完成系统与依赖检查，下载后
执行文件大小和 SHA-256 完整性校验，全部通过后才启动 SDK 安装。

| 客户价值 | 说明 |
| --- | --- |
| 安装前可见 | 预检报告显示主机兼容性、安装工具和下载包是否可用 |
| 风险前置 | 缺少依赖时列出用途与修复命令；仅包管理器损坏、架构不匹配等安全问题阻止安装 |
| 平台适配 | 自动识别 x86_64 / aarch64，也允许显式选择下载架构 |
| 交付可信 | 下载使用 HTTPS，并按发布元数据校验文件大小和 SHA-256 |
| 运维友好 | 支持只检查、只下载、无人值守安装和自定义下载目录 |

> **SDK 版本** `1.6.12.x` · [版本说明和软件包校验值](release_note.md)

## 支持范围

| 项目 | 支持范围 |
| --- | --- |
| 操作系统家族 | Ubuntu、Debian（APT / dpkg） |
| CPU 架构 | x86_64、aarch64 |
| SDK 安装包 | 开发环境 `.run` 安装包或部署环境 `.deb` 软件包 |
| 驱动方式 | DKMS；当前版本必须安装驱动 |

> 不同发行版版本、内核和 ARM 主机仍应在正式部署前执行 `--check-only`，并按贵司
> 变更流程完成验证。脚本通过不代表特定硬件型号或业务负载已经认证。

## 三步完成安装

### 1. 获取安装工具

```bash
git clone --branch 1.6.12.x https://github.com/xdltek/xdl-sdk.git
cd xdl-sdk
```

### 2. 只做环境检查（推荐）

```bash
bash install.sh --check-only
```

该命令只输出完整的安装就绪报告，不安装依赖、不下载 SDK、也不修改系统。

### 3. 下载并安装

```bash
bash install.sh
```

初次使用请安装**开发环境**，用于构建和验证 OpenRT 推理以及导出 GraphIR。完成开发并验证
GraphIR 后，在干净的目标主机上安装**部署环境**。部署环境提供设备驱动、运行时和
`ae-smi`，需要另行拷贝导出的图、配套文件以及加载图的应用程序。

| 目标平台 | 开发环境 | GraphIR 部署环境 |
| --- | --- | --- |
| x86-64 | `bash install.sh --arch x86_64` | `bash install.sh --environment deployment --arch x86_64` |
| ARM64 | `bash install.sh --arch aarch64` | `bash install.sh --environment deployment --arch aarch64` |

省略 `--arch` 时自动识别主机架构。两种模式均可加 `--check-only` 预检，或加
`--download-only` 提前下载文件。安装器从 [GitHub Release](https://github.com/xdltek/xdl-sdk/releases/tag/v1.6.12.x)
获取对应的资产，逐个校验后安装。本版 x86 部署额外包含一个提供 `librpp_perf.so.1` 的包。

脚本会先展示预检结果和安装计划；缺少依赖时会询问是否通过 APT 安装。所有条件
满足后，需要客户再次确认才会下载和安装 SDK。

安装过程中会用彩色分隔显示五个阶段：准备安装文件、检查系统组件、安装 SDK 组件、
安装设备驱动和完成系统配置。完整原始日志会保存在 `downloads/install-*.log`，方便在
需要技术支持时提供；安装成功后会醒目提示重启和设备验证命令。

无人值守安装：

```bash
bash install.sh --yes
```

### 无网络或弱网络安装

客户可以通过移动存储、内网文件服务器或 XDL 技术支持预先获取与主机架构匹配的
SDK 安装包。仓库已经包含空的 `downloads/` 目录；将安装包放入其中，然后仍然只需
运行一条命令：

```text
xdl-sdk/
├── install.sh
└── downloads/
    └── xdl_sdk_1.6.12.1_x86_64_debian.run
```

```bash
bash install.sh
```

ARM64 开发包为 `xdl_sdk_1.6.12.2_aarch64_debian.run`。部署环境请将目标架构的资产
按 Release 上的文件名放入 `downloads/1.6.12.x/<架构>/deployment/`。如果系统依赖尚未
安装，目标主机仍需能获取这些依赖。安装器会优先检查
本地文件的大小和 SHA-256；校验通过后直接安装，不要求 `curl`，也不检查代理或
GitHub 下载地址。文件缺失或校验失败时，才会切换到在线下载。

安装包位于其他目录时，无需复制到仓库，可直接指定所在目录：

```bash
bash install.sh --download-dir /data/xdl-sdk
```

### 已安装版本处理

安装器会在下载新安装包之前读取 `/usr/local/rpp/doc/creation_timestamp.txt`，并按以下
规则处理已有 SDK：

`[CURRENT]` 显示已有 SDK。若已安装所选开发构建，脚本会显示 `[RESULT]` 并结束。

| 已安装状态 | 安装器行为 |
| --- | --- |
| 未安装 | 继续正常预检、下载和安装 |
| 与目标版本相同 | 明确显示“无需操作”并正常退出；如需重新安装，会以可选的两步操作显示卸载命令、等待卸载完成的警告及重新运行命令 |
| 低于目标版本的开发环境 | 先校验新包，经确认后卸载旧版本 |
| 高于目标版本 | 阻止降级；如确需切换版本，先手动卸载，再重新运行安装器 |
| 已检测到 SDK 但版本未知 | 阻止安装，避免覆盖不明确的环境；请联系 XDL 技术支持或先手动卸载 |
| 卸载后仍有 SDK 软件包或 `rc` 配置残留 | 显示具体包名；正常安装经确认后自动清理并验证，`--yes` 自动确认，`--check-only` 只显示精确清理命令而不修改系统 |

统一卸载命令：

```bash
bash uninstall.sh
```

> 卸载和安装不会并发执行。升级时，安装器会等待卸载脚本完整结束，并确认旧 SDK
> 安装记录已清除；任一步失败都会停止，不会启动新版本安装。统一卸载脚本还会自动
> 清理并验证 SDK 自带卸载器可能留下的软件包及 `rc` 配置残留。

## 安装前会检查什么

安装器将检查以下内容，并在终端逐项标记 `OK`、`MISSING`、`WARNING`、`SKIPPED`
或 `BLOCKED`：

| 分类 | 检查内容 |
| --- | --- |
| 已安装版本预检 | 识别已有 SDK，并提示保留、升级或先卸载 |
| 系统兼容性 | 发行版、CPU 架构、Linux 内核、APT/dpkg、包数据库健康状态、sudo/root 权限 |
| 基础工具 | `coreutils`；仅在线下载时需要 `curl` 和 `ca-certificates` |
| SDK 自身依赖 | 运行库、构建工具、DKMS 和内核头文件由 `.run` 安装器及 Debian 软件包处理 |
| 交付条件 | 优先校验本地安装包；仅无有效本地包时检查 HTTPS 代理和 SDK 下载源 |

示例：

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

缺失依赖显示为 `WARNING`：`--check-only` 仍会完成报告并返回成功，同时给出缺少项、
用途和修复命令；正常安装会询问是否自动补齐。只有 `FAILED` 或 `BLOCKED` 的安全问题
才会阻止 SDK 安装。包数据库损坏时请先执行：

`--check-only` 会在报告末尾根据当前主机的实际缺失项生成可直接复制的修复命令。
在线下载且缺少 `curl` 时会显示：

```bash
sudo apt update
sudo apt install -y curl
bash install.sh --check-only
```

如果是包数据库损坏，则按报告提示执行：

```bash
sudo apt --fix-broken install -y
sudo dpkg --configure -a
```

## 常用安装场景

| 场景 | 命令 |
| --- | --- |
| 自动识别架构并安装 | `bash install.sh` |
| 指定 x86_64 | `bash install.sh --arch x86_64` |
| 指定 ARM64 | `bash install.sh --arch aarch64` |
| 只检查、不修改系统 | `bash install.sh --check-only` |
| 只下载并校验 | `bash install.sh --download-only` |
| 无人值守安装 | `bash install.sh --yes` |
| 指定下载目录 | `bash install.sh --download-dir /data/xdl-sdk` |
| 关闭终端颜色 | `bash install.sh --no-color` |
| 完整卸载并清理残留 | `bash uninstall.sh` |
| 无人值守卸载 | `bash uninstall.sh --yes` |

查看完整帮助：

```bash
bash install.sh --help
```

## 从 ONNX 到 GraphIR

运行 OpenRT 或 GraphIR 应用前，先确认 SDK 的 MPS 服务已启动。如果部署主机还没有运行
实例，可在单独终端执行以下命令，或通过服务管理器启动：

```bash
LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" /usr/local/rpp/bin/rpp_server
```

1. **构建并运行 OpenRT 基线。** 解析 ONNX 模型，用 `IBuilder::buildEngineWithConfig`
   构建引擎，创建执行上下文并绑定输入输出缓冲区。基于绑定的应用可用 `executeV2`
   运行推理。对代表性输入执行原有的前处理、推理和后处理，保存最终结果。
2. **组图并导出。** 以图像模型为例，将设备侧缩放、归一化接到模型输入，再将模型输出
   接到设备支持的后处理。确保各阶段的张量形状、布局和类型匹配。不支持的操作保留在应用中。
   构建组合后的网络，再用执行上下文的 `exportIR` 按模型对应的配置导出。保留整个导出目录，
   包括权重和其他依赖文件。
3. **验证并在目标端回放。** 先按模型所需容差比较 GraphIR 回放和 OpenRT 基线结果。
   目标应用使用 `rppGraphIRValidate` 校验、`rppGraphIRLoad` 加载，设置配套文件所在目录，
   绑定所需内存并实例化图。获取可执行图后使用 `rppGraphLaunch` 提交，等执行同步完成再
   读取结果。目标端直接运行导出的图，无需构建 ONNX 引擎。

让中间张量留在设备侧可以减少主机和设备之间的数据搬运，有机会降低端到端时延。请用实际
输入在目标主机测量。导出取决于模型和算子，回放兼容性取决于目标运行时和硬件。

## 安装后验证

### 1. 查看开发环境的 SDK 版本记录

```bash
cat /usr/local/rpp/doc/creation_timestamp.txt
```

### 2. 检查软件包状态

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

状态列为 `ii` 表示软件包已正确安装；`iU`、`iF` 等状态表示安装或配置未完成。

### 3. 验证 RPP 设备

完成驱动安装后，建议重启主机，让 DKMS 自动加载与当前内核匹配的模块。重启后执行：

```bash
ae-smi
```

正常显示设备信息表示驱动与设备已生效；按 `q` 退出。

部署环境请先为 `ae-smi` 与 GraphIR 应用设置 SDK 动态库路径：

```bash
export LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
ae-smi
```

## 卸载

```bash
bash uninstall.sh
```

该命令会执行 SDK 自带卸载器、等待其结束、清理检测到的软件包及 `rc` 配置残留，
最后验证卸载结果。无人值守卸载：

卸载过程会分为“移除 XDL SDK”“清理剩余组件”和“确认移除”三个彩色阶段。完整原始
输出保存在 `downloads/uninstall-*.log`，屏幕只突出客户需要关注的进度、警告和错误。
成功后会显示醒目的 `REMOVAL SUCCESSFUL` 结果。

```bash
bash uninstall.sh --yes
```

## FAQ 与异常处理

<details>
<summary><strong>安装后如何确认 Debian 软件包是否正常？</strong></summary>

本 SDK 使用 Debian 包体系，请使用 `dpkg`，不要使用 `rpm`：

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

正常输出示例（包名会因安装组件和架构不同而变化）：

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

常见状态：

| 状态 | 含义 | 处理建议 |
| --- | --- | --- |
| `ii` | 已安装并正确配置 | 可以使用 |
| `iU` | 已解包但未配置 | 执行 `sudo apt --fix-broken install -y` 和 `sudo dpkg --configure -a` |
| `iF` | 配置失败 | 查看 apt/dpkg 错误并修复依赖 |
| `rc` | 软件已删除，但配置文件残留 | 如需完全清理，使用 `apt purge` |

查看单个包的详细状态：

```bash
dpkg -s azurengine-rpp-drv-api-mps-on
```

其中 `Status: install ok installed` 表示安装正常。

</details>

<details>
<summary><strong>ae-smi 提示 No devices initialized successfully 怎么处理？</strong></summary>

如果出现：

```text
Warning: No devices initialized successfully. init false
Warning: ae-smi init false.
Warning: No DEV to monitor.
```

优先重启主机，让 DKMS 自动加载与当前内核匹配的 RPP 模块。重启后执行：

```bash
dkms status
lsmod | grep rpp
ae-smi
```

如果现场不能重启，可进行高级手动处理：

```bash
MODULE_DIR="/lib/modules/$(uname -r)/updates/dkms"
ls -lh "$MODULE_DIR"/rpp.ko*

# 仅存在 rpp.ko.xz 时解压；不要覆盖已有 rpp.ko
sudo xz -dk "$MODULE_DIR/rpp.ko.xz"

sudo insmod "$MODULE_DIR/rpp.ko"
lsmod | grep rpp
```

如果设备节点存在但当前用户无权访问，可临时按现场方案执行：

```bash
sudo chmod 666 /dev/rpp0_entire_ctrl /dev/ve0_entire_ctrl
```

`chmod 666` 会授予所有本机用户读写权限，只建议用于受控环境的临时排障。生产环境应
由管理员通过设备组或 udev 规则配置最小权限。若 `insmod` 报模块签名、版本不匹配或
符号错误，不要强制加载，应检查 DKMS 构建日志和当前内核版本。

</details>

<details>
<summary><strong>需要切换 RPP MPS 多线程/单线程配置怎么办？</strong></summary>

- `azurengine-rpp-drv-api-mps-on`：多线程模式，需要配合 `rpp_server`。
- `azurengine-rpp-drv-api-mps-off`：单线程模式。

部署环境提供 MPS-on 运行时。如业务需要变更模式，请联系 XDL 技术支持人员，并提供
SDK 版本、CPU 架构、当前
`rpp-drv-api` 包状态和使用场景。技术支持将确认兼容性、提供匹配的软件包和操作指导。

```bash
dpkg -l | grep -Ei "rpp-drv-api"
```

在获得 XDL 技术支持确认前，请勿卸载当前包、安装来源不明的 `.deb` 包或同时安装
mps-on 与 mps-off，以免破坏 SDK 依赖关系。

</details>

<details>
<summary><strong>卸载后仍有 rpp-dkms 或 rc 状态怎么办？</strong></summary>

安装器会识别名称以 `azurengine-`、`xdl-` 或 `rpp-` 开头的 SDK 软件包残留，并打印
具体包名。正常执行安装时，确认一次即可由安装器自动清理并继续；使用 `--yes` 时自动
确认。只读检查不会清理系统：

```bash
bash install.sh --check-only
```

如果需要手动排查，可检查包状态和 RPP 进程：

```bash
dpkg -l | grep -Ei "rpp|azurengine|xdl"
pgrep -af 'rpp_server|rpp'
```

停止相关业务后，只清理安装器实际列出的残留包。例如：

```bash
sudo apt purge -y \
  azurengine-rpp-system-config \
  rpp-dkms \
  azurengine-rpp-drv-api-mps-off
sudo dpkg --configure -a
```

`rc` 只表示软件主体已删除但配置文件仍在；`ii` 表示包仍然安装。安装器会等待 APT
完成并再次验证，确认残留已清除后才开始新 SDK 安装。

</details>

<details>
<summary><strong>下载源显示 BLOCKED 怎么办？</strong></summary>

确认目标主机可以访问 HTTPS，检查企业防火墙、白名单和代理设置。如需代理：

```bash
export https_proxy=http://proxy.example.com:port
bash install.sh --check-only
```

HTTP `403` 表示服务器或 CDN 拒绝请求，需要检查链接权限、来源策略或网络出口；
反复重试通常无法解决。也可以将对应架构的安装包放入 `downloads/`，由安装器完成
大小和 SHA-256 校验后离线安装：

```bash
bash install.sh
```

</details>

<details>
<summary><strong>找不到当前内核头文件怎么办？</strong></summary>

```bash
sudo apt update
sudo apt install linux-headers-$(uname -r)
```

如果软件源中没有完全匹配的版本，应先确认当前内核来源和软件源配置，不要用其他
内核版本的 headers 代替。

</details>

<details>
<summary><strong>RK3588 编译驱动提示 /lib/modules/5.10.160/build: No such file or directory 怎么办？</strong></summary>

该错误表示当前内核的构建目录或 Header 不存在。先确认实际内核版本和链接状态：

```bash
uname -r
ls -ld /lib/modules/$(uname -r)/build
```

从瑞芯微（Rockchip）或板卡厂商的官方发布渠道获取与以下三项**完全匹配**的 Linux
Header：当前系统镜像、`uname -r` 输出和 ARM64 架构。以 `5.10.160-31` 包为例：

```bash
sudo dpkg -i linux-headers-5.10.160_5.10.160-31_arm64.deb
sudo apt --fix-broken install -y
ls -ld /lib/modules/$(uname -r)/build
```

示例文件名不能用于其他内核。若安装后 `build` 仍不存在，说明 Header 包与当前板卡
镜像不匹配或包内容不完整，请向板卡厂商或 XDL 技术支持索取对应版本。

</details>

<details>
<summary><strong>RK3588 编译驱动提示 /usr/bin/env: ‘python’: No such file or directory 怎么办？</strong></summary>

部分内核构建脚本调用命令名 `python`，而系统可能只安装了 `python3`。安装明确的构建
依赖，并由发行版提供 `python` 到 Python 3 的兼容入口：

```bash
sudo apt update
sudo apt install -y \
  python3 python-is-python3 \
  git cmake gcc g++ \
  flex bison libboost-all-dev libsqlite3-dev net-tools

python --version
```

不建议仅为此问题执行整机 `apt upgrade`，避免改变已验证的内核和驱动环境。不要从
非可信来源安装名为 `python` 的包；如果板卡发行版不提供 `python-is-python3`，请联系
板卡厂商或 XDL 技术支持确认兼容方案。

</details>

<details>
<summary><strong>RK3588 编译驱动提示 /bin/bash: scripts/basic/fixdep: No such file or directory 怎么办？</strong></summary>

进入当前内核的构建目录并生成内核构建辅助脚本：

```bash
KERNEL_BUILD="/lib/modules/$(uname -r)/build"
test -d "$KERNEL_BUILD" || echo "Kernel build directory is missing"
cd "$KERNEL_BUILD"
sudo make scripts
test -x scripts/basic/fixdep && echo "fixdep is ready"
```

`make scripts` 后续步骤即使出现错误，也只有在最后一条命令确认 `fixdep is ready` 时，
才能继续驱动编译。如果 `scripts/basic/fixdep` 未生成，通常表示 Header/内核源码包不完整、
版本不匹配或仍缺少构建依赖，不要忽略错误，请联系板卡厂商或 XDL 技术支持。

</details>

## 安全与数据说明

- SDK 包通过配置的 HTTPS 发布地址下载。
- 安装器校验发布文件的字节数和 SHA-256；该校验用于确认下载内容与发布制品一致，不等同于数字签名。
- 仓库默认包含 `downloads/` 目录；其中的 `.gitignore` 会阻止下载的 `.run`、临时文件
  和其他本地内容被误提交。客户指定目录中的安装包也不属于本仓库交付内容。
- 脚本不采集、不上传主机信息。

## 获取支持

提交问题前，请准备以下信息，以便技术支持快速定位：

```bash
cat /etc/os-release
uname -a
dpkg --audit
dkms status
dpkg -l | grep -Ei "rpp|azurengine|xdl"
```

请通过本仓库的 Issue 或您的 XDL 技术支持联系人提交问题。请勿在公开 Issue
中粘贴账号、令牌、内网地址或其他敏感信息。

---

© XDL. See [LICENSE](LICENSE) for repository licensing information.
