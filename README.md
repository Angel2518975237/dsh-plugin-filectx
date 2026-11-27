# dsh-plugin-filectx

[English](README.en.md) | 中文

**为 DeepSeek Harness 的聊天文件加上右键菜单** —— 像 Codex 一样，对会话里产生的文件点击右键，即可打开、用浏览器打开、选择浏览器、在访达中定位、复制路径。

<p align="center">
  <img src="screenshots/menu.png" width="720" alt="右键菜单：打开 / 在浏览器中打开 / 用浏览器打开 / 在访达中显示 / 复制路径">
</p>

<p align="center">
  <em>对「产物」行的文件 chip 点击右键</em>
</p>

## 菜单项

| 菜单项 | 行为 |
| --- | --- |
| **打开** | 系统默认应用打开 |
| **在浏览器中打开** | 用你的**默认浏览器**打开（读取 macOS LaunchServices 的 https 处理器，与 DSH 原生打开行为一致） |
| **用浏览器打开… ▸** | 展开本机已安装浏览器列表（自动标注“默认”），`open -a` 指定浏览器打开 |
| **在访达中显示** | Finder 定位并选中该文件（`open -R`） |
| **复制路径** | 完整绝对路径进剪贴板（`pbcopy`，已处理 UTF-8 中文路径的 locale 问题） |

<p align="center">
  <img src="screenshots/menu-browsers.png" width="560" alt="展开的浏览器子菜单：Tabbit（默认）/ Safari / Google Chrome / Microsoft Edge / 豆包浏览器">
</p>

<p align="center">
  <em>浏览器子菜单自动检测本机已安装的浏览器，并标注系统默认</em>
</p>

## 右键生效位置

菜单识别两类文件元素（都是产品自带的“文件”表面，`title` 属性携带完整路径这一稳定 DOM 契约）：

1. **「产物」行的文件 chips** —— 每轮回复末尾，模型实际创建/修改过的文件会列出：

   <p>
     <img src="screenshots/produced-row.png" width="480" alt="会话末尾的产物行：产物 label 与文件 chips">
   </p>

2. **正文中的文件引用** —— 模型在回复里用行内代码写出的文件名（如 `` `报告.html` ``）会渲染为可点击引用，右键同样有效。

> 工具卡片折叠行（如 write/edit 行）不在右键范围内：其显示文本是相对路径缩写，DOM 不携带完整路径。

## 安装

### 前置要求

- macOS（访达定位、`open -R`、`pbcopy` 均为 darwin 路径；Linux 下自动退化为 xdg-open / xclip / xsel）
- [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) ≥ 0.1.1

### 三步安装

```bash
git clone https://github.com/Angel2518975237/dsh-plugin-filectx.git
cd dsh-plugin-filectx
./install.sh
```

`install.sh` 会：

1. 把插件包复制到 `~/node_modules/dsh-plugin-filectx/`（DSH 的宿主加载器与 web 客户端模块扫描都能从这里解析，已实测验证）
2. **同步已存在的 profile 拷贝**：若插件是用 `dsh plugin install` 装的（profile 依赖），实际被解析的是 `~/.dsh/profiles/<profile>/node_modules/dsh-plugin-filectx/`，它**优先于** `~/node_modules/`。只更新后者会继续跑旧代码，症状就是下面的“HTTP 405”
3. 给出把插件行加入 agent preset 的指引（也可直接运行 `./add-to-preset.sh standard` 自动完成）

### 为什么是 agent preset 行？

DSH 的能力组合是 Cordis：**每个会话挂载一个 agent preset**，preset 里的插件行在该会话中生效。本插件不发布任何服务（只消费宿主的 `subprocess` / `webServer`），所以一行即可、无需 realm：

```yaml
# agent.cordis.yml 追加
- id: file-context-menu
  name: 'dsh-plugin-filectx'
```

启动会话时选择包含这一行的 preset（如 `add-to-preset.sh standard` 生成的 **标准模式·文件右键**），菜单即在该会话中可用；**如果页面是打开状态，刷新一次** 让浏览器加载菜单模块（web 客户端模块在页面加载时进入 boot graph）。

## 工作原理

双面（dual-face）插件包，与 DSH 官方 web UI 插件同构：

```
package.json        # dsh.client 声明 + exports["./client"]
lib/index.js        # 宿主半（Node）
lib/client.js       # 浏览器半（ModuleLoader bundle）
```

- **宿主半**在 webServer 上注册 `/filectx-api`（按会话引用计数，多会话共享一份注册），把 `/open` `/open-browser` `/open-with` `/reveal` `/copy` `/browsers` 转发到 `subprocess` 服务 —— **全部以 argv 数组执行，绝不经过 shell**，并校验路径（必须绝对路径、无 NUL、限长）。
- **浏览器半**通过产品正式的 `dsh.client` 模块系统加载（`require('react')` 来自平台 seed 表），在 `shell.overlay` 槽位注册菜单 UI，用捕获阶段 `contextmenu` 监听识别文件元素，操作走同源 `fetch` 调用 `/filectx-api`。
- **默认浏览器检测**与产品自带的 `native-path-opener` 同源：`defaults read com.apple.LaunchServices/com.apple.launchservices.secure` 解析 https 处理器 bundle id。
- 菜单样式完全复用产品菜单 token（`--dsw-specific-menu` / `--dsw-shadow-lv3`），界面语言跟随 DSH（中/英词典已注册到 `locale` 服务）。

## 排障

### 菜单能弹出，但动作报 “HTTP 405”/“HTTP 404”，浏览器列表显示“未检测到浏览器”

这是 1.0.0 的真实缺陷，1.0.1 已修。两条成因，任一条都造成同样现象：

1. **宿主半没注册路由**。`ctx.get()` 是**严格读**：提供方 fiber 还没进入 active 状态时它返回 `undefined`。插件原先没声明 `inject`，fiber 在 preset 行加载的瞬间就激活，可能早于宿主 `subprocess` / `webServer` 两行 → `apply()` 读不到服务、打一行告警后直接 `return`，路由从未注册。客户端半照旧从 loader 条目扫描并渲染菜单，于是菜单在、动作全部落到静态兜底：`GET` 返 404、`POST` 返 405。1.0.1 起声明 `export const inject = ['subprocess', 'webServer']`，fiber 会等服务就绪再激活。
2. **加载的是旧版拷贝**。见安装第 2 条：profile 内那份优先级更高，两处都要更新。

自检：

```bash
curl -s http://127.0.0.1:3080/filectx-api/ping         # 期望 {"ok":true,"plugin":"dsh-plugin-filectx"}
curl -s http://127.0.0.1:3080/filectx-api/browsers     # 期望列出本机浏览器，platform 为 darwin
```

`ping` 返 404 = 路由未注册（宿主半没跑）；`ping` 返 200 而 `browsers` 为空，才是浏览器检测本身的问题。宿主日志里出现
`dsh-plugin-filectx: host services unavailable (...)` 即成因 1。

## 已知边界

- **进程生命周期**：插件行随会话挂载 preset 而生效。DSH 进程重启后，在含该行的 preset 上开一个会话即可（页面刷新一次）。
- macOS 全功能；Linux 下“选择浏览器/访达”退化为 xdg-open 打开所在目录，复制走 xclip/xsel。Windows 未适配。
- 旧版会话里较早回合的「产物」行若未显示，点击会话顶部的“加载更早”加载全部事件后即可出现（DSH 会话视图按事件窗口分页渲染）。

## 卸载

```bash
./uninstall.sh          # 移除 ~/node_modules/dsh-plugin-filectx
```

再从 preset 的 `agent.cordis.yml` 删除 `file-context-menu` 区块（或整个删除该 preset 目录）。

## 许可

[MIT](LICENSE)
