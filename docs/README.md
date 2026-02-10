# OpenClaw Watchdog 配置文档 ✅

## 当前状态
```bash
✅ systemctl status openclaw-watchdog
   Active: active (running)
✅ Doctor repair: enabled
```

## 新功能：Doctor 自动修复 🚀

当 Gateway 异常时，watchdog 会自动：

1. **检测异常** - 连续 3 次检查失败后触发
2. **尝试直接重启** - 快速启动 gateway
3. **Doctor 修复** - 如果重启失败，自动运行 `openclaw doctor`
4. **多次重试** - 最多 3 轮重启尝试
5. **间隔等待** - 每次尝试间隔 5 秒

## 修复流程

```
Gateway 异常检测
       ↓
尝试直接启动 (15秒等待)
       ↓
  成功? → ✅ 发送恢复通知
       ↓ 否
运行 openclaw doctor 修复
       ↓
等待 5 秒
       ↓
再次尝试启动 (第 2 轮)
       ↓
  成功? → ✅ 发送恢复通知
       ↓ 否
运行 openclaw doctor 修复
       ↓
等待 5 秒
       ↓
再次尝试启动 (第 3 轮)
       ↓
  成功? → ✅ 发送恢复通知
       ↓ 否
🚨 发送失败通知，需要人工处理
```

## 配置参数

在 `/root/.openclaw/watchdog/watchdog.conf` 中可调整：

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `CHECK_INTERVAL` | 30 | 健康检查间隔（秒） |
| `MAX_RETRIES` | 3 | 触发重启的连续失败次数 |
| `RESTART_MAX_ATTEMPTS` | 3 | 每轮最大重启尝试次数 |
| `RESTART_RETRY_INTERVAL` | 5 | 重试之间的等待时间（秒） |
| `DOCTOR_MAX_RETRIES` | 2 | Doctor 修复最大次数 |
| `DOCTOR_RETRY_INTERVAL` | 5 | Doctor 重试之间的等待时间（秒） |

## 服务管理

```bash
# 查看状态
sudo systemctl status openclaw-watchdog

# 重启服务
sudo systemctl restart openclaw-watchdog

# 查看日志
sudo journalctl -u openclaw-watchdog -f

# 查看 watchdog 日志
tail -f /root/.openclaw/watchdog/watchdog.log
```

## 常用命令

```bash
./watchdog.sh status          # 查看运行状态
./watchdog.sh test-config    # 验证配置
./watchdog.sh notify "标题" "内容"  # 手动发送通知
```

## 通知场景

| 场景 | 标题 | 内容 |
|------|------|------|
| Gateway 异常 | ⚠️ OpenClaw Gateway 异常 | 连续检查失败，尝试自动修复... |
| 修复成功 | ✅ OpenClaw Gateway 已恢复 | Gateway 已成功重启 |
| 修复失败 | 🚨 OpenClaw Gateway 重启失败 | 所有修复尝试失败，需要人工处理 |

## 开机自启动

✅ 已配置，开机自动启动

## 通知余额

- 总计: 5 次/天
- 已用: 4 次
- 剩余: 1 次

请珍惜剩余的通知额度！

## 故障排除

如果 Gateway 持续异常，可以手动运行：

```bash
# 1. 检查问题
openclaw doctor

# 2. 手动重启
openclaw gateway stop
openclaw gateway start

# 3. 查看详细日志
tail -f /root/.openclaw/watchdog/watchdog.log
```
