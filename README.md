# GlassStats

一个基于 [Stats](https://github.com/exelban/stats) 的轻量 macOS 菜单栏监控工具。使用 Swift、AppKit 和系统提供的统计接口，一次展开即可查看整机状态和进程排行。界面为简体中文。

![标准菜单栏，示例数据](Docs/Menu.png)

## 使用

- 菜单栏从左到右显示整机 CPU 占用率、CPU 温度、内存压力、数据卷已用比例和上下行速率。内存压力色点跟随系统等级。
- 左键展开最近 60 秒的趋势，以及 CPU、内存、网络各自的前五名进程。活跃进程不足五个时只列出有数据的进程。屏幕高度不足时可在面板内滚动。CPU 进程占用以一个逻辑核心为 100%，可高于整机读数。进程内存按 physical footprint 排序。
- 右键菜单栏或点总览齿轮，可切换紧凑显示、管理登录时自动启动和退出。登录项默认关闭，使用 SMAppService，若系统要求批准，在系统登录项设置中完成。请先将应用放在固定位置。
- 点击半圆按钮切换明暗，按住 Option 点击恢复跟随系统。默认优先靠近时钟显示，按住 Command 拖动可调整位置。刘海右侧空间不足时自动使用双行紧凑布局，极窄时显示 CPU 百分比。若系统隐藏了菜单栏，可在访达里再次打开应用调出总览。
- macOS 26 及以上使用 NSGlassEffectView，较早的系统使用 NSVisualEffectView。

## 从源码构建

需要 macOS 13 及以上和包含 macOS 26 或更新 SDK 的 Xcode。已在 Apple M4 上构建测试。构建脚本使用本机临时签名，未做 Developer ID 公证。

```sh
git clone https://github.com/smoking778899/GlassStats.git
cd GlassStats
swift test -c release
./build.sh
open build/GlassStats.app
```

## 采样和限制

整机 CPU、内存和网速共用一个带调度容差的 1 秒定时器，温度每 3 秒、磁盘每 60 秒读取一次。收起时不扫描进程，不运行 nettop，不绘制总览。屏幕休眠时暂停，唤醒后重设基线。内存压力来自系统可用水平的反值，与已用内存比例分开计算。读取不到温度或内存压力百分比时显示横线。

展开时每约 2 秒扫描一次可访问的进程，共用一次扫描计算 CPU 和内存排行。网速排行用系统 nettop 的进程增量，按下载与上传合计排序。打开后需等待首个完整采样周期。菜单栏统计 en 系列物理接口，进程排行统计套接字，VPN、回环流量、系统权限及采样窗口会导致两者不完全一致。磁盘使用数据卷实际可用量，不计可清理空间。应用不上传监控数据，也不安装常驻特权服务。

### 测量 CPU 开销

预热后运行以下命令。展开时保持面板打开，单独传入 nettop 的 PID 一起测量。结果按单个逻辑核心为 100% 计算，使用累计 CPU 时间差，不包含 WindowServer。

```sh
clang -O2 Tools/measure.c -o build/measure
pid=$(pgrep -x GlassStats)
build/measure 60 "$pid" $(pgrep -P "$pid" -x nettop)
```

## 来源与许可

从 [exelban/stats 4e1eedf](https://github.com/exelban/stats/tree/4e1eedffa8157346d2548d26a91381cfb1fd5a49) 提取并精简 SMC 读取代码，沿用 CPU 温度传感器键、内存统计方法和网络进程解析思路。独立实现应用入口、菜单栏、总览、进程扫描、采样调度和登录项管理。保留上游 [MIT 许可](LICENSE) 和版权声明。
