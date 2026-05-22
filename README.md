# AntaTODO

AntaTODO 是一个 macOS 26+ 原生 SwiftUI 待办应用。它以 Apple Reminders 作为真实待办数据源，本机 JSON 只保存 AntaTODO 自己的分组、排序、归档、最近删除、窗口位置和置顶状态。

## 功能

- 新增、完成、编辑、删除待办
- 待办备注、优先级、截止时间同步到 Apple Reminders
- 拖拽排序
- 本机清单分组
- 最近删除、恢复、永久删除
- 归档已完成项目
- 搜索当前视图内的待办
- 原生 Settings、菜单命令、toolbar、sidebar
- 主窗口置顶，默认只在当前桌面空间悬浮
- 自动读取 Apple Reminders 外部变更

## 系统要求

- macOS 26.0 或更高
- Xcode/Swift 工具链支持 Swift 6.2 和 `.macOS(.v26)`
- 首次启动需要授予 Reminders 完整访问权限

## 构建和启动

```bash
./script/build_and_run.sh --verify
```

脚本会生成：

```text
dist/AntaTODO.app
```

开发时直接启动：

```bash
./script/build_and_run.sh
```

只执行 SwiftPM 测试：

```bash
swift test
```

隔离构建目录：

```bash
SWIFT_BUILD_SCRATCH=/tmp/AntaTODO-build ./script/build_and_run.sh --verify
```

## 权限

AntaTODO 需要 Reminders 完整访问权限，用于读写待办、备注、优先级和截止时间。

如果拒绝了权限，可以在应用里的授权页或 Settings 里点“打开系统设置”，然后在 macOS 系统设置里重新开启 AntaTODO 的提醒事项权限。

## 数据边界

Apple Reminders 保存：

- 标题
- 完成状态
- 备注
- 优先级
- 截止时间
- 所属系统 Reminders 列表

本机配置保存：

- AntaTODO 内部分组
- 排序
- 归档状态
- 最近删除
- 窗口大小位置
- 置顶状态
- AntaTODO 系统 Reminders 列表标识

AntaTODO 不把应用内分组写进 Reminders 备注，避免污染系统提醒事项内容。

## 签名状态

`script/build_and_run.sh` 会对生成的 `.app` 做本机 ad-hoc 签名，并执行 `codesign --verify --deep --strict`。这适合本机开发和验证。

正式分发还需要 Developer ID 证书、hardened runtime 和 notarization。本仓库没有包含这些证书配置。

## 已知限制

- 系统 Reminders 里只使用或创建一个 `AntaTODO` 列表；应用内清单是本机分组，不会变成多个系统 Reminders 列表。
- 搜索是当前视图内搜索，不是全库全字段搜索。
- 最近删除只保证覆盖 AntaTODO 内删除的项目；其他设备或系统 Reminders 里删除的项目会从同步结果中移除。
- 目前没有菜单栏常驻模式，也不跨所有 Space 显示。
