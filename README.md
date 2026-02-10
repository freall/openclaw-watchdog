# OpenClaw Watchdog

OpenClaw Gateway 自动监控与修复工具，支持健康检查、自动重启、Doctor 修复和 ServerChan 通知。

## 📁 目录结构

```
openclaw-watchdog/
├── scripts/
│   ├── watchdog.sh          # 主监控脚本
│   └── serverchan-notify.sh  # ServerChan 通知脚本
├── config/
│   ├── watchdog.conf.example  # 配置示例（不含敏感信息）
│   └── watchdog.local.conf   # 本地配置（已忽略）
├── docs/
│   └── README.md            # 详细文档
├── .gitignore              # Git 忽略规则
└── README.md               # 本文件
```

## 🔧 安装

### 1. 克隆仓库
```bash
git clone https://github.com/你的用户名/openclaw-watchdog.git
cd openclaw-watchdog
```

### 2. 配置
```bash
# 复制示例配置
cp config/watchdog.conf.example config/watchdog.conf

# 编辑配置（填入你的 ServerChan key）
nano config/watchdog.conf
```

### 3. 安装服务
```bash
# 复制服务文件
sudo cp openclaw-watchdog.service /etc/systemd/system/

# 重新加载
sudo systemctl daemon-reload

# 启动服务
sudo systemctl enable openclaw-watchdog
sudo systemctl start openclaw-watchdog
```

## ⚙️ 配置说明

### watchdog.conf.example
```bash
CHECK_INTERVAL=30        # 健康检查间隔（秒）
MAX_RETRIES=3            # 触发修复的连续失败次数
RESTART_MAX_ATTEMPTS=3    # 每轮最大重启尝试
RESTART_RETRY_INTERVAL=5  # 重试间隔（秒）
DOCTOR_MAX_RETRIES=2     # Doctor 修复次数
DOCTOR_RETRY_INTERVAL=5   # Doctor 间隔（秒）
NOTIFICATION_TYPE=serverchan
SERVERCHAN_SENDKEY=你的KEY
```

## 🚀 功能

- ✅ Gateway 健康监控（每 30 秒）
- ✅ 异常自动检测与通知
- ✅ Doctor 自动修复
- ✅ 多轮重启尝试
- ✅ ServerChan 微信推送

## 📖 文档

详见 [docs/README.md](docs/README.md)

## 🔐 安全提示

- **不要提交** `config/watchdog.local.conf` 到 git
- 确保 `.gitignore` 包含敏感文件
- 分享仓库时使用 `config/watchdog.conf.example` 作为模板
