# 小提琴音阶教练 v0.3
SwiftUI / iOS 16+。四条空弦、G/D/A 大调、实时音准和自动进度。音频在本机分析。

## CI
推送后自动执行逻辑测试和模拟器编译。签名任务默认关闭。
在 GitHub 创建 ios-signing environment，添加 secrets IOS_P12_BASE64、IOS_P12_PASSWORD、IOS_PROFILE_BASE64。将 repository variable ENABLE_IPA 设为 true 后，默认分支推送或手动运行 workflow 会生成签名 IPA artifact。证书和描述文件必须匹配，且为显式 App ID。不要提交证书或密码。
Windows PowerShell 可用 [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path 'certificate.p12'))) 生成 base64；描述文件同理。仅粘贴到 GitHub Secrets。

此脚本使用 archive 内已签名 app 打包 IPA，适用于匹配设备的开发/Ad Hoc profile；App Store/TestFlight 需要另行配置 exportArchive 和上传。设备 UDID 必须包含在相应 profile 中，证书未过期且未撤销。下载 Actions artifact 后解压 IPA，使用适合签名类型的设备安装工具。未验证真实证书或 iPhone 安装。
