# 贡献指南 / Contributing

## 中文

感谢你愿意改进灵动岛。

### 提交 Issue

请附上：

- macOS 版本、Mac 型号
- 使用的播放器 / 蓝牙设备
- 复现步骤
- 截图或录屏（注意遮挡隐私）

### 提交 Pull Request

1. Fork 本仓库并从 `main` 创建分支。
2. 保持原生 Swift / AppKit / SwiftUI，不引入不必要的依赖。
3. 不要提交 `dist/`、`.dmg`、`.zip` 或本地构建产物。
4. 如果修改了第三方组件，请保留原始许可证。
5. 在 Pull Request 中说明修改内容、测试环境和已知限制。

### 构建

```bash
./build.sh
make dmg
```

## English

Thanks for improving Notch Island.

### Issues

Please include:

- macOS version and Mac model
- Player / Bluetooth device
- Steps to reproduce
- Screenshot or screen recording (hide private data)

### Pull requests

1. Fork the repository and create a branch from `main`.
2. Keep it native Swift / AppKit / SwiftUI; avoid unnecessary dependencies.
3. Do not commit `dist/`, `.dmg`, `.zip`, or local build artifacts.
4. Preserve the original licenses of third-party components.
5. Describe the change, test environment, and known limitations in the PR.

### Build

```bash
./build.sh
make dmg
```

By contributing, you agree that your original code is licensed under the MIT License.
