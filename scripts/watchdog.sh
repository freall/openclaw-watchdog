#!/bin/bash
#
# OpenClaw Gateway Watchdog - ServerChan Notification Version
#

set -euo pipefail

WATCHDOG_DIR="${WATCHDOG_DIR:-$HOME/.openclaw/watchdog}"
LOG_FILE="$WATCHDOG_DIR/watchdog.log"
PID_FILE="$WATCHDOG_DIR/watchdog.pid"
CHECK_INTERVAL="${CHECK_INTERVAL:-30}"
MAX_RETRIES="${MAX_RETRIES:-3}"
COOLDOWN="${COOLDOWN:-60}"

GATEWAY_PORT="${GATEWAY_PORT:-18789}"
GATEWAY_HOST="${GATEWAY_HOST:-localhost}"
GATEWAY_URL="http://$GATEWAY_HOST:$GATEWAY_PORT"

NOTIFICATION_TYPE="${NOTIFICATION_TYPE:-serverchan}"
SERVERCHAN_SENDKEY="${SERVERCHAN_SENDKEY:-}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "$timestamp [$level] $message" >> "$LOG_FILE"
    
    case "$level" in
        ERROR)   echo -e "${RED}$timestamp [$level] $message${NC}" ;;
        INFO)    echo -e "${GREEN}$timestamp [$level] $message${NC}" ;;
        WARNING) echo -e "${YELLOW}$timestamp [$level] $message${NC}" ;;
    esac
}

send_notification_serverchan() {
    local title="$1"
    local message="$2"
    local priority="${3:-normal}"
    
    if [ -z "$SERVERCHAN_SENDKEY" ]; then
        log "WARNING" "ServerChan sendkey not configured"
        write_notification_file "$title" "$message" "$priority"
        return 0
    fi
    
    log "INFO" "Sending notification: title='$title', desp=$message"
    
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local desp_content="**消息详情**

$message

---
📅 $timestamp
🤖 OpenClaw Watchdog"
    
    local response
    response=$(curl -s --max-time 10 -X POST "https://sctapi.ftqq.com/$SERVERCHAN_SENDKEY.send" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        --data-urlencode "title=$title" \
        --data-urlencode "desp=$desp_content" 2>&1)
    
    log "DEBUG" "ServerChan response: $response"
    
    if echo "$response" | grep -q '"errno":0'; then
        log "INFO" "ServerChan notification sent successfully"
        return 0
    else
        log "WARNING" "ServerChan notification failed: $response"
        write_notification_file "$title" "$message" "$priority"
        return 0
    fi
}

write_notification_file() {
    local title="$1"
    local message="$2"
    local priority="${3:-normal}"
    
    mkdir -p "/root/.openclaw/watchdog/notifications"
    
    local filename="/root/.openclaw/watchdog/notifications/$(date '+%Y%m%d_%H%M%S_%3N').json"
    
    cat > "$filename" << EOF
{
    "title": "$title",
    "message": "$message",
    "priority": "$priority",
    "timestamp": "$(date -Iseconds)"
}
EOF
    
    log "INFO" "Notification written to file: $filename"
}

send_notification() {
    local title="$1"
    local message="$2"
    local priority="${3:-normal}"
    
    if [ "$NOTIFICATION_TYPE" = "none" ] || [ -z "$NOTIFICATION_TYPE" ]; then
        return 0
    fi
    
    log "INFO" "Sending: title='$title', message=$message"
    
    case "$NOTIFICATION_TYPE" in
        serverchan)
            send_notification_serverchan "$title" "$message" "$priority"
            ;;
        file)
            write_notification_file "$title" "$message" "$priority"
            ;;
        *)
            log "WARNING" "Unknown notification type: $NOTIFICATION_TYPE"
            write_notification_file "$title" "$message" "$priority"
            ;;
    esac
}

check_gateway() {
    if pgrep -f "openclaw.*gateway" > /dev/null 2>&1; then
        if curl -s --connect-timeout 5 "$GATEWAY_URL" > /dev/null 2>&1; then
            return 0
        fi
    fi
    return 1
}

# Add configuration for doctor retry settings
# Maximum number of doctor repair attempts
DOCTOR_MAX_RETRIES="${DOCTOR_MAX_RETRIES:-2}"
# Interval between doctor attempts (seconds)
DOCTOR_RETRY_INTERVAL="${DOCTOR_RETRY_INTERVAL:-5}"
# Interval between restart attempts (seconds)
RESTART_RETRY_INTERVAL="${RESTART_RETRY_INTERVAL:-5}"

restart_gateway() {
    local attempt=1
    local max_attempts=3
    
    log "WARNING" "Gateway is down. Attempting to restart (attempt $attempt/$max_attempts)..."
    
    while [ $attempt -le $max_attempts ]; do
        log "INFO" "=== Restart Attempt $attempt/$max_attempts ==="
        
        # Stop existing process
        log "INFO" "Stopping existing gateway processes..."
        pkill -f "openclaw.*gateway" 2>/dev/null || true
        sleep 2
        
        # Try to start gateway directly first
        log "INFO" "Attempting to start gateway directly..."
        cd "$HOME/.openclaw/workspace" 2>/dev/null || cd "$HOME"
        openclaw gateway start >> "$LOG_FILE" 2>&1 &
        
        # Wait and check if started
        local started=false
        local wait_count=0
        while [ $wait_count -lt 15 ]; do
            if check_gateway; then
                log "INFO" "Gateway started successfully on attempt $attempt!"
                return 0
            fi
            sleep 2
            ((wait_count++))
        done
        
        # If direct start failed, try doctor repair
        if [ $attempt -lt $max_attempts ]; then
            log "WARNING" "Direct start failed. Attempting 'openclaw doctor' repair (attempt $attempt)..."
            
            # Run doctor to check and fix issues
            log "INFO" "Running 'openclaw doctor'..."
            local doctor_output
            doctor_output=$(openclaw doctor 2>&1 || echo "Doctor failed with exit code $?")
            
            log "INFO" "Doctor output:"
            echo "$doctor_output" | while read -r line; do
                log "INFO" "  > $line"
            done
            
            # Wait before next attempt
            log "INFO" "Waiting ${RESTART_RETRY_INTERVAL}s before next attempt..."
            sleep $RESTART_RETRY_INTERVAL
            
            ((attempt++))
        else
            # Last attempt failed
            log "ERROR" "All restart attempts failed (max: $max_attempts)"
            return 1
        fi
    done
    
    return 1
}

run_watchdog() {
    setup_watchdog
    local consecutive_failures=0
    
    log "INFO" "Watchdog started (every ${CHECK_INTERVAL}s)"
    log "INFO" "Notification: $NOTIFICATION_TYPE"
    log "INFO" "Doctor repair: enabled (max ${DOCTOR_MAX_RETRIES:-2} attempts)"
    log "INFO" "Restart attempts: ${RESTART_MAX_ATTEMPTS:-3} per cycle"
    
    while true; do
        if check_gateway; then
            consecutive_failures=0
        else
            ((consecutive_failures++))
            log "WARNING" "Gateway check failed ($consecutive_failures/$MAX_RETRIES)"
            
            if [ $consecutive_failures -ge $MAX_RETRIES ]; then
                send_notification "⚠️ OpenClaw Gateway 异常" "Gateway detected as down after $consecutive_failures checks. Attempting auto-restart with doctor repair..." "high"
                
                if restart_gateway; then
                    send_notification "✅ OpenClaw Gateway 已恢复" "Gateway has been successfully restarted after repair attempts." "normal"
                else
                    send_notification "🚨 OpenClaw Gateway 重启失败" "All restart and doctor repair attempts failed. Manual intervention required!" "critical"
                fi
                
                consecutive_failures=0
                sleep $COOLDOWN
            fi
        fi
        
        sleep $CHECK_INTERVAL
    done
}

setup_watchdog() {
    mkdir -p "$WATCHDOG_DIR"
    
    if [ ! -f "$WATCHDOG_DIR/watchdog.conf" ]; then
        cat > "$WATCHDOG_DIR/watchdog.conf" << 'EOF'
CHECK_INTERVAL=30
MAX_RETRIES=3
COOLDOWN=60
GATEWAY_HOST=localhost
GATEWAY_PORT=18789
NOTIFICATION_TYPE=serverchan
SERVERCHAN_SENDKEY=
EOF
        log "INFO" "Created default config"
    fi
    
    if [ -f "$WATCHDOG_DIR/watchdog.conf" ]; then
        set -a
        source "$WATCHDOG_DIR/watchdog.conf"
        set +a
        log "INFO" "Loaded config"
    fi
}

start_daemon() {
    setup_watchdog
    
    if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        echo "Watchdog is already running (PID: $(cat "$PID_FILE"))"
        exit 1
    fi
    
    run_watchdog &
    echo $! > "$PID_FILE"
    echo "Watchdog started (PID: $(cat "$PID_FILE"))"
    log "INFO" "Watchdog daemon started"
}

stop_daemon() {
    if [ -f "$PID_FILE" ]; then
        local pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid"
            rm -f "$PID_FILE"
            echo "Watchdog stopped"
            log "INFO" "Watchdog stopped"
        else
            echo "Watchdog not running"
            rm -f "$PID_FILE"
        fi
    else
        echo "Watchdog not running"
    fi
}

status_daemon() {
    if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        echo "✅ Watchdog is running (PID: $(cat "$PID_FILE"))"
        echo ""
        echo "Recent logs:"
        tail -10 "$LOG_FILE"
    else
        echo "❌ Watchdog is not running"
    fi
}

case "${1:-start}" in
    start)
        start_daemon
        ;;
    stop)
        stop_daemon
        ;;
    restart)
        stop_daemon
        sleep 2
        start_daemon
        ;;
    status)
        status_daemon
        ;;
    test-config)
        setup_watchdog
        echo "=== 配置检查 ==="
        echo "✅ 通知类型: $NOTIFICATION_TYPE"
        if [ "$NOTIFICATION_TYPE" = "serverchan" ]; then
            if [ -n "$SERVERCHAN_SENDKEY" ]; then
                echo "✅ SendKey: ${SERVERCHAN_SENDKEY:0:10}...${SERVERCHAN_SENDKEY: -5}"
                echo ""
                echo "要发送测试通知(会消耗额度): ./watchdog.sh test-notification"
            else
                echo "❌ SendKey 未配置"
            fi
        fi
        ;;
    test-notification)
        setup_watchdog
        echo "⚠️ 警告：此操作将发送真实通知（每天仅5次）"
        echo "   当前剩余: 约 2 次"
        echo ""
        read -p "确认发送? (y/n): " confirm
        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            send_notification "🧪 Watchdog 测试" "这是一条测试消息，用于验证 ServerChan 推送功能。" "normal"
            echo "✅ 测试通知已发送"
        else
            echo "已取消"
        fi
        ;;
    notify)
        setup_watchdog
        if [ -n "$2" ]; then
            title="$2"
            message="${3:-OpenClaw Watchdog 通知}"
            send_notification "$title" "$message" "normal"
            echo "✅ 已发送: $title"
        else
            echo "用法: $0 notify \"标题\" \"内容\""
        fi
        ;;
    *)
        echo "Usage: $0 {start|stop|restart|status|test-config|test-notification|notify}"
        exit 1
        ;;
esac
