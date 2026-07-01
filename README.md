# openclaw&codex MCP

OpenClaw 和 Codex 双向桥接包。

## 内容

- `mcp/server.mjs` - Codex -> OpenClaw MCP 入口
- `config/openclaw-relay.json` - MCP 默认路由配置
- `scripts/codex_bridge.ps1` - OpenClaw -> Codex 桥接脚本
- `scripts/gateway-watchdog.ps1` - OpenClaw Gateway 守护脚本

## 用法

### Codex -> OpenClaw

将 `mcp/server.mjs` 挂到 MCP 宿主，读取 `config/openclaw-relay.json`。

### OpenClaw -> Codex

运行：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\codex_bridge.ps1 -Message "你好"
```

### Gateway 守护

运行：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\gateway-watchdog.ps1
```
