# DeskPaper

原生 Mac 桌面便利贴墙。产品说明见 [agent.md](agent.md)，设计稿和实装对照见 [design/compare.html](design/compare.html)。

## 本地运行

使用 macOS 14 或更高版本与 Swift 命令行工具。在项目根目录运行以下命令。构建前请先退出旧版应用。

~~~sh
./build.sh
open dist/DeskPaper.app
~~~

构建产物按本机架构编译并使用临时签名，仅供本机开发，未公证。无第三方依赖。运行 ./test.sh 会使用临时数据打开测试窗口，检查清单、布局、编辑焦点和保存恢复，生成 .build 下的 board.png、styles.png 和 sticky.png。

## 试用

- 点击右上角的连笔 D 或按 ⌘N 新建。⌘N 仅在 DeskPaper 位于前台时生效。点纸面写 Markdown，按 Esc、点勾或切换窗口结束编辑。拖动上沿或胶带移动。
- ⌘1 打开总览，⌘2 修改新纸条的默认样式。悬停后点击调色板修改单张便签。右侧设置区可滚动查看更多装饰。
- 看板自动归类 Markdown 清单，普通便签可以拖动分栏。设置里可以移除未改动的示例，窗口菜单可撤销本次运行中的移除。
- 数据保存在 ~/Library/Application Support/DeskPaper/notes.json。首次启动创建七张示例，后续以本机文件为准。
- 桌面右键为实验功能。在「设置 → 管理访达扩展」中启用 DeskPaper。系统可能限制临时签名扩展或桌面空白处的菜单。扩展只为桌面目录请求背景菜单，通过 deskpaper://new?x=300&y=600 调用应用。没有扩展也可使用菜单栏。
- 使用台前调度时，总览可能在侧边，点 Dock 图标或菜单栏「打开总览」切回。显示桌面手势和访达右键仍需在目标系统上验证。
