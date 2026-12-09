#!/bin/sh
set -e

SNI="${SNI:-www.ateneo.edu}"
SNI_FALLBACK="${SNI_FALLBACK-www.dlsu.edu.ph www.ust.edu.ph www.up.edu.ph}"
PORT="${PORT:-38443}"
EXT_PORT="${EXT_PORT:-}"
HOST="${HOST:-}"
NAME="${NAME:-alpine-reality}"

# ---------- 1. 启用 community 源 ----------
sed -i 's/^#\(.*\/community\)$/\1/' /etc/apk/repositories
if ! grep -q '^[^#]*/community' /etc/apk/repositories; then
  main=$(grep -v '^#' /etc/apk/repositories | grep '/main' | head -1)
  echo "${main%/main}/community" >> /etc/apk/repositories
fi

# ---------- 2. 安装 ----------
apk update
apk add --no-cache sing-box sing-box-openrc ca-certificates ssl_client openssl
mkdir -p /etc/sing-box /usr/local/bin

# ---------- 3. 管理命令 /usr/local/bin/vless ----------
cat > /usr/local/bin/vless <<'EOF'
#!/bin/sh
ENV=/etc/sing-box/reality.env
CONF=/etc/sing-box/config.json
LOG=/var/log/sing-box.log

check_sni() {
  out=$(echo | timeout 10 openssl s_client -connect "$1:443" -servername "$1" -tls1_3 -alpn h2 2>&1) || true
  echo "$out" | grep -q 'TLSv1.3' || { echo "FAIL: $1 无法连接或不支持 TLS 1.3"; return 1; }
  echo "$out" | grep -qi 'ALPN protocol: h2' || { echo "FAIL: $1 不支持 h2"; return 1; }
  echo "OK: $1 支持 TLS 1.3 + h2"
}

if [ "$1" = "check" ]; then
  if [ -z "$2" ]; then [ -f "$ENV" ] && . "$ENV"; set -- check "$SNI"; fi
  check_sni "$2"; exit $?
fi

[ -f "$ENV" ] || { echo "未找到 $ENV"; exit 1; }
. "$ENV"

save() {
  cat > "$ENV" <<EOT
SNI="$SNI"
PORT="$PORT"
EXT_PORT="$EXT_PORT"
HOST="$HOST"
NAME="$NAME"
UUID="$UUID"
SID="$SID"
PUB="$PUB"
PRIV="$PRIV"
EOT
  chmod 600 "$ENV"
}

apply() {
  if [ -s /proc/net/if_inet6 ]; then LISTEN="::"; else LISTEN="0.0.0.0"; fi
  touch "$LOG"; chmod 666 "$LOG"
  cat > "$CONF" <<EOJ
{
  "log": { "level": "warn", "output": "$LOG" },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-reality",
      "listen": "$LISTEN",
      "listen_port": $PORT,
      "users": [ { "uuid": "$UUID", "flow": "xtls-rprx-vision" } ],
      "tls": {
        "enabled": true,
        "server_name": "$SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$SNI", "server_port": 443 },
          "private_key": "$PRIV",
          "short_id": ["$SID"]
        }
      }
    }
  ],
  "outbounds": [ { "type": "direct", "tag": "direct" } ]
}
EOJ
  sing-box check -c "$CONF"
}

get_host() {
  if [ -n "$HOST" ]; then echo "$HOST"; return; fi
  wget -qO- -T 5 https://api.ipify.org 2>/dev/null || echo "YOUR_IP"
}

link() {
  echo "vless://$UUID@$(get_host):${EXT_PORT:-$PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=$SNI&fp=chrome&pbk=$PUB&sid=$SID&type=tcp#$NAME"
}

status() {
  if rc-service sing-box status >/dev/null 2>&1; then
    echo "服务状态: 运行中"
    pid=$(pidof sing-box | awk '{print $1}')
    [ -n "$pid" ] && echo "PID: $pid   内存: $(awk '/VmRSS/{printf "%.1f MB", $2/1024}' /proc/$pid/status)"
  else
    echo "服务状态: 未运行（vless restart 启动，vless log 查看日志）"
  fi
  if netstat -ltn 2>/dev/null | grep -q ":$PORT "; then
    echo "本地监听: TCP $PORT 正常"
  else
    echo "本地监听: TCP $PORT 未监听"
  fi
  echo "SNI: $SNI    外部端口: ${EXT_PORT:-$PORT}"
}

usage() {
  cat <<EOT
用法: vless [命令]
  (无参数)          显示状态 + 节点链接
  status            运行状态
  link              只输出 vless 链接
  info              显示全部节点参数
  check [域名]      检测 SNI 是否支持 TLS1.3 + h2（默认检测当前 SNI）
  sni <域名> [force] 检测并修改 Reality SNI，重启服务
  host <地址|auto>  修改节点地址（auto=自动获取公网IP）
  extport <端口>    修改链接中的外部端口
  start|stop|restart  控制服务
  log               查看最近 50 行日志
EOT
}

case "$1" in
  ""|status|st) status; echo; echo "节点链接:"; link ;;
  link|url) link ;;
  info)
    echo "地址: $(get_host)"
    echo "端口: ${EXT_PORT:-$PORT} (内部 $PORT)"
    echo "UUID: $UUID"
    echo "Flow: xtls-rprx-vision"
    echo "SNI: $SNI"
    echo "Public Key: $PUB"
    echo "Short ID: $SID"
    echo "Fingerprint: chrome"
    echo; link ;;
  sni)
    [ -n "$2" ] || { echo "用法: vless sni <域名> [force]"; exit 1; }
    echo "$2" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?\.[A-Za-z]{2,}$' || { echo "域名格式不对"; exit 1; }
    check_sni "$2" || { [ "$3" = "force" ] || { echo "未通过检测；确需使用请加 force: vless sni $2 force"; exit 1; }; }
    SNI="$2"; save; apply && rc-service sing-box restart
    echo "SNI 已改为 $SNI，客户端请同步修改"; link ;;
  host)
    [ -n "$2" ] || { echo "用法: vless host <地址|auto>"; exit 1; }
    if [ "$2" = "auto" ]; then HOST=""; else HOST="$2"; fi
    save; link ;;
  extport)
    echo "$2" | grep -Eq '^[0-9]+$' || { echo "用法: vless extport <端口>"; exit 1; }
    EXT_PORT="$2"; save; link ;;
  start|stop|restart) rc-service sing-box "$1"; sleep 1; status ;;
  log) tail -n 50 "$LOG" ;;
  apply) apply ;;
  *) usage ;;
esac
EOF
chmod +x /usr/local/bin/vless

# ---------- 4. 首次生成参数（重复执行不会覆盖已有节点） ----------
if [ ! -f /etc/sing-box/reality.env ]; then
  CHOSEN=""
  for d in $SNI $SNI_FALLBACK; do
    if /usr/local/bin/vless check "$d" >/dev/null 2>&1; then CHOSEN="$d"; break; fi
  done
  if [ -z "$CHOSEN" ]; then
    echo "警告: 所有候选 SNI 均未通过 TLS1.3+h2 检测，仍使用 $SNI，稍后请执行 vless check 排查"
    CHOSEN="$SNI"
  elif [ "$CHOSEN" != "$SNI" ]; then
    echo "提示: $SNI 未通过检测，已改用 $CHOSEN"
  fi
  SNI="$CHOSEN"

  UUID=$(sing-box generate uuid)
  SID=$(sing-box generate rand --hex 8)
  KP=$(sing-box generate reality-keypair)
  PRIV=$(echo "$KP" | awk '/PrivateKey/{print $2}')
  PUB=$(echo "$KP" | awk '/PublicKey/{print $2}')
  cat > /etc/sing-box/reality.env <<EOT
SNI="$SNI"
PORT="$PORT"
EXT_PORT="$EXT_PORT"
HOST="$HOST"
NAME="$NAME"
UUID="$UUID"
SID="$SID"
PUB="$PUB"
PRIV="$PRIV"
EOT
  chmod 600 /etc/sing-box/reality.env
fi

# ---------- 5. 生成配置、开机自启、启动 ----------
/usr/local/bin/vless apply
rc-update add sing-box default
rc-service sing-box restart || rc-service sing-box start || echo "警告: 服务启动失败，请执行 vless log 排查"
sleep 1

# ---------- 6. 输出结果 ----------
/usr/local/bin/vless
