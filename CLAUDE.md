# CLAUDE.md — watchOS 天气应用

> 本文件是 Claude Code 的项目约定。PRD v1.3(`docs/PRD.md`)是产品需求的单一事实来源;本文件是工程约定的单一事实来源。两者冲突时先停下询问,不要自行裁决。

## 项目概览

- 独立 watchOS 26 App(支持手表 App Store 直接下载,无 iPhone 可完整运行),配套 iOS App 后续立项。
- 功能编号 F1-F9:同步 / 地点管理 / 警报 / 逐时 / 7天 / 地图(F6a 预览 + F6b 全屏) / 单位 / 独立运行 / 引导。提交与 PR 一律引用功能编号。
- 首发仅北美;警报源为 NWS,闪电为第三方商业数据(经服务端 APNs 推送)。

## 技术栈

- Swift 6(Strict Concurrency 开启)、SwiftUI、watchOS 26 SDK、Xcode 26
- SwiftData(持久化)、Swift Charts(图表)、MapKit(仅 F6b)、WatchConnectivity + CloudKit(同步)、WeatherKit(预报主源)
- 最低部署目标 watchOS 26,不写向下兼容代码

## 工程结构

```
App/
  Features/            # 每个功能一个目录:Overview / Hourly / Daily / Map / Locations / Alerts / Settings / Onboarding
  Core/
    Models/            # SwiftData 模型与领域类型
    Services/          # WeatherService / AlertService / LocationStore / EntitlementService …(protocol + 默认实现)
    Sync/              # SyncService:WatchConnectivity + CloudKit 双通道,LWW + 删除墓碑
    Networking/        # URLSession 封装,唯一的网络出口
  DesignSystem/        # 通用组件、单位格式化、颜色与排版
Tests/                 # 单测与快照测试,目录镜像 App/
```

分层铁律:

1. View 层禁止直接使用 URLSession、WeatherKit、CloudKit——一律经 `Core/Services` 的 protocol 调用。
2. 每个 Service 先定义 protocol,再给默认实现;PR 必须附带对应 mock。
3. 所有付费权益判断必须走 `EntitlementService.isEntitled(_:)`,禁止在业务代码里散落 if 或独立 feature flag。免费常量集中在 `Entitlements.swift`:`maxFreeLocations = 10`(不含当前定位)、`freeHourlyHours = 24`。
4. 单位换算与格式化只允许用 Foundation 的 `Measurement` / `MeasurementFormatter`,禁止手写换算系数。
5. 同步冲突解决集中在 `SyncService`(字段级 Last-Write-Wins + 删除墓碑 30 天),模型层不得私自处理冲突。

## 并发规范

- 新代码不得引入 `@unchecked Sendable`(确需例外必须先询问)。
- UI 状态标注 `@MainActor`;Service 用 `actor` 或 Sendable 值类型。
- 禁止新增 `DispatchQueue` 与信号量,统一 async/await + Task。

## 手势与导航铁律(PRD §5.1)

- 根视图使用 `.tabViewStyle(.verticalPage)`;分页容器内禁止放置任何消费拖动手势的视图。
- 可交互地图只允许存在于 push 出的全屏页(F6b);分页内的地图(F6a)必须是静态图片。
- 表冠等价:任何竖直滚动交互必须同时可用 Digital Crown 完成(`.digitalCrownRotation` 或系统容器自带)。
- 水平换城仅作用于概览 / 逐时 / 7 天三页;地点列表页保留行内左滑删除。

## 动效与图表铁律(PRD §5.2 / F10)

- 天气动效全部经统一 `ParticleEngine`(`TimelineView` + 单一 `Canvas`)渲染,天气态差异只允许存在于 `ParticleRecipe` 配方数据;禁止为单一天气态写专用动画视图,禁止第三方动画/粒子库。
- 粒子池预分配、零每帧堆分配、单 draw pass、更新频率 ≤ 30 Hz;同屏粒子硬上限 12(含特效粒子),透明度 ≤ 0.3,动效层永远在文字与数据之下。配方数值改动只改 `ParticleRecipe`,不碰引擎。
- AOD 常显、"减弱动态效果"、低电量三态必须冻结为静态帧——写动效前先写冻结分支。
- 图表一律用 Swift Charts;逐时组合图与 7 天区间带的形态以 PRD §5.2 为准,每张图表必须附 VoiceOver 文字摘要。

## 视觉设计铁律(PRD §5.3 · Minimalism & Swiss Style)

- 全部字号、颜色、间距必须引用 `DesignSystem` tokens(`TypeScale` 五档 / `Palette` / `Spacing` 4pt 网格),业务代码禁止硬编码任何字号、色值、间距。
- `Palette` 为深浅双主题语义 token 映射(如 `Palette.textPrimary` / `Palette.precipBlue`),任何视图不得感知具体主题;`ParticleRecipe` 的颜色字段同样引用 token。AOD 常显分支恒渲染深色静帧,与所选主题无关。外观三档:深色(默认)/ 浅色 / 自动(手表端按当前地点日出日落,iPhone 端跟随系统)。
- 数字文本一律 `.monospacedDigit()`;字重白名单 Light(仅温度巨号)/ Regular / Medium,禁止 Semibold 及以上。
- 内容排版齐左,页面共享统一左边距轴线;禁止居中排版(空态与系统弹窗除外)。
- 分隔用发丝线(`Divider` / 0.5pt),不用卡片填充底色;填充底色仅限系统控件与警报态。
- 内容层禁止渐变、投影、材质效果;功能色仅限 Palette 白名单(降水蓝 / 警报红 / 注意琥珀 / 图表冷暖),同屏 ≤ 2 种。
- 系统控件与导航保持 Liquid Glass 原生,不自绘。

## 无障碍铁律(PRD §7.4 · WCAG 2.2 AA)

- 每个控件必须暴露 accessibilityLabel / trait / value(开关状态、半径当前值、图层选中态、单位当前档);可见文本必须包含于朗读名称(WCAG 2.5.3)。
- 粒子层 `accessibilityHidden(true)`;每张图表挂 `AXChartDescriptor` 并附文字摘要,逐时图表含 Audio Graph。
- 字号一律经 TypeScale 的相对字体(Dynamic Type)实现,禁止固定 pt;特大字号(AX 档)下必须纵向重排,禁止截断——用 `ViewThatFits` 或等价方案。
- 任何拖动/滑动交互(排序、删除、地图平移、换城)必须同时暴露非拖动替代(VoiceOver 自定义操作或编辑模式);**新增手势的 PR 未附替代路径即视为不完整,不得合入**(WCAG 2.5.1 / 2.5.7)。
- 自绘可点目标 ≥ 24×24 pt(WCAG 2.5.8)。
- 状态变化(已添加、同步完成、警报清除)经 AX announcement 播报,不抢焦点(WCAG 4.1.3)。
- CI 的 UI 测试必须包含 `performAccessibilityAudit`,审计失败 = CI 红;VoiceOver 走查脚本归档 `docs/a11y/scripts/`。

## 测试与命令

```bash
# 构建(scheme 名以实际工程为准,初始化后回填)
xcodebuild -scheme Watch -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)' build
# 测试
xcodebuild test -scheme WatchTests -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)'
# 提交前必须通过
swiftformat . && swiftlint
```

- 数据层(Models / Services / Sync)单测覆盖率 ≥ 80%;UI 关键屏(概览、逐时、警报详情、引导各屏)用快照测试。
- 写测试时优先测行为与边界(上限 10 地点、单位换算取整、LWW 时间戳相等的平局规则),不要为覆盖率写空测试。

## Git 与 PR

- 分支:`feature/F{编号}-短描述`;commit 用 conventional commits(feat / fix / refactor / test / docs)。
- PR 描述必须链接 PRD 功能编号与验收标准条目;CI 绿才可合入。

## 人机分工

Claude Code 负责:脚手架与工程配置、数据模型与解析层、Service 及其 mock、单测与快照测试、重复性重构、验证脚本。
人负责:架构决策、真机功耗与 UI 手感验证、商务选型、App Store 提审材料。

以下改动 Claude Code 必须先停下询问,不得直接执行:
- 修改同步冲突逻辑(LWW / 墓碑规则)
- 修改任何权益判断或免费上限常量
- 新增第三方依赖(SPM 包)
- 修改 entitlements、Info.plist、签名与推送配置
- 修改本文件

## 禁止事项

- 不要在 View 里直接发网络请求或访问系统框架数据源。
- 不要绕过 `EntitlementService`;免费态不得发起 48 小时逐时数据请求(PRD F4)。
- 不要在没有降级路径的前提下实现 F6b 瓦片叠加(降级方案见 PRD §6.6)。
- 不要把坐标、地点名等用户数据写入日志;定位坐标上传前模糊到约 1 公里网格。
- 不要提交未跑通 `xcodebuild test` 的代码。

## 已知风险提示(写代码时留意)

- 手表 / 手机双 APNs 令牌可能导致同一警报双响,服务端用 collapse-id + 设备去重(PRD §6.9)。
- 水平换城依赖 F1 的"上次查看的地点"字段,任何导航改动须保证深链返回后停留原地点。
- watchOS 后台刷新预算有限:后台任务只刷新当前地点,其余地点打开时按需拉取。
