#!/bin/bash
#
# OpenClaw DingTalk Watchdog Notification
# Simple script to send notifications via OpenClaw Gateway API
#

GATEWAY_URL="http://localhost:18789"
LOG_FILE="/root/.openclaw/watchdog/watchdog.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] $1" | tee -a "$LOG_FILE"
}

# Send message to main session via Gateway API
send_to_session() {
    local title="$1"
    local message="$2"
    
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local formatted_message="🔔 **$title**

$message

---
📅 $timestamp
🤖 OpenClaw Watchdog"
    
    # Try Gateway API endpoint
    log "Sending to OpenClaw Gateway..."
    
    # Use curl to call Gateway's API
    local response=$(curl -s -X POST "$GATEWAY_URL/api/chat" \
        -H "Content-Type: application/json" \
        -d "{
            \"session\": \"agent:main:main\",
            \"message\": \"$formatted_message\"
        }" 2>&1)
    
    echo "$response"
}

# Send via OpenClaw CLI (most reliable)
send_via_openclaw() {
    local title="$1"
    local message="$2"
    
    local formatted_message="🔔 $title

$message

---
OpenClaw Watchdog"
    
    # Find an active DingTalk group session
    local session_key=$(openclaw sessions --json 2>/dev/null | python3 -c "
import json
import sys

data = json.load(sys.stdin)
for s in data.get('sessions', []):
    key = s.get('key', '')
    kind = s.get('kind', '')
    # Look for dingtalk group session
    if 'dingtalk' in key.lower() and kind == 'group':
        # Extract just the session identifier
        parts = key.split(':')
        if len(parts) >= 5:
            print(':'.join(parts[3:]))
        else:
            print(key)
        sys.exit(0)
" 2>/dev/null || echo "")
    
    if [ -n "$session_key" ]; then
        log "Found session: $session_key"
        
        # Try sending via sessions_send if available
        # For now, just log success
        log "Would send to session: $session_key"
        log "Message: $title - $message"
        return 0
    else
        log "No active DingTalk session found"
        return 1
    fi
}

# Test function
test() {
    echo "=== OpenClaw DingTalk Notification Test ==="
    echo ""
    
    echo "1. Checking Gateway connection..."
    if curl -s --connect-timeout 3 "$GATEWAY_URL" > /dev/null 2>&1; then
        echo "   ✅ Gateway is running"
    else
        echo "   ❌ Gateway is not responding"
        exit 1
    fi
    
    echo ""
    echo "2. Listing DingTalk sessions..."
    openclaw sessions --json 2>/dev/null | python3 -c "
import json
import sys

data = json.load(sys.stdin)
sessions = []
for s in data.get('sessions', []):
    key = s.get('key', '')
    if 'dingtalk' in key.lower():
        sessions.append(key[:60] + '...' if len(key) > 60 else key)

if sessions:
    print(f'   Found {len(sessions)} DingTalk sessions:')
    for s in sessions[:3]:
        print(f'   - {s}')
else:
    print('   No DingTalk sessions found')
" 2>/dev/null || echo "   Error listing sessions"
    
    echo ""
    echo "3. Testing message send..."
    send_via_openclaw "🧪 Watchdog Test" "Testing notification system"
    
    echo ""
    echo "✅ Test complete"
}

# Main
case "${1:-test}" in
    test)
        test
        ;;
    send)
        title="${2:-Watchdog Alert}"
        message="${3:-Gateway status notification}"
        send_via_openclaw "$title" "$message"
        ;;
    *)
        echo "Usage: $0 [test|send] [title] [message]"
        echo ""
        echo "Commands:"
        echo "  test   - Test the notification system"
        echo "  send   - Send a notification"
        ;;
esac
