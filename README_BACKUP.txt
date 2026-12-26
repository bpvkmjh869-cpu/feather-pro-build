Feather App 源码备份

此备份包含以下内容：
1. Feather/ - 主要app源码目录
   - Backend/ - 后端逻辑
   - Views/ - UI视图
   - Models/ - 数据模型
   - Utilities/ - 工具类
   - Resources/ - 资源文件
   - Supporting Files/ - 支持文件

2. Xcode项目文件
   - Feather.xcodeproj/ - Xcode项目
   - Feather.xcworkspace/ - Xcode工作区

3. FeatherTests/ - 单元测试代码

4. LocalPackages/ - 本地Swift Package依赖
   - IDeviceKitten/ - 设备交互包
   - NimbleKit/ - UI组件包
   - AltSourceKit/ - AltStore源包
   - Zsign/ - 签名工具包

5. 配置文件
   - Makefile - 构建脚本
   - license_plist.yml - 许可证配置
   - README.md - 项目说明

6. Documents/ - 项目文档

注意事项：
- 此备份不包含远程依赖包的二进制文件（如xcframework）
- 此备份不包含构建产物和临时文件
- 此备份不包含第三方服务器代码（app-source/, server/, web/）
- 如需完整还原，需要重新运行 swift package resolve 下载依赖

恢复项目：
1. 解压备份文件
2. 在Xcode中打开 Feather.xcworkspace
3. 等待Swift Package Manager自动解析依赖
4. 清理构建并重新编译

备份时间: $(date)
