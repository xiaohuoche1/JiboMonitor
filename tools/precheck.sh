#!/bin/sh
# 本地/CI 通用快速校验：语法 + 流量 schema 逻辑 + 关键缺陷回归
set -u
cd "$(dirname "$0")/.." || exit 1
FAIL=0

echo "=== 1. 助手语法检查 ==="
STUB=""
if [ -d /tmp/stub ]; then STUB="-I/tmp/stub"; fi
if command -v clang >/dev/null 2>&1; then
  clang -fsyntax-only -Wall -Wextra -Wno-unused-parameter $STUB -IJiboMonitor -I. jmctl/main.c \
    && echo "OK  jmctl/main.c" || { echo "FAIL jmctl/main.c"; FAIL=1; }
else
  echo "SKIP clang 不可用"
fi

echo "=== 2. 流量 schema 逻辑 ==="
python3 tools/test_netusage_schema.py >/tmp/_t1.log 2>&1 \
  && echo "OK  真实 LiveUsage/Process JOIN" || { echo "FAIL 流量 JOIN"; cat /tmp/_t1.log; FAIL=1; }

echo "=== 3. 关键缺陷回归检查 ==="
check() {
  desc="$1"; pattern="$2"; file="$3"; want="$4"
  if [ "$want" = "absent" ]; then
    if grep -q "$pattern" "$file" 2>/dev/null; then
      echo "FAIL $desc ($file 仍含 $pattern)"; FAIL=1
    else
      echo "OK   $desc"
    fi
  else
    if grep -q "$pattern" "$file" 2>/dev/null; then
      echo "OK   $desc"
    else
      echo "FAIL $desc ($file 缺少 $pattern)"; FAIL=1
    fi
  fi
}

check "root CPU 使用独立基线" "_prevCpuRoot" "JiboMonitor/JMCollector.m" "present"
check "已移除死字典 _prevNet" "_prevNet\[" "JiboMonitor/JMCollector.m" "absent"
check "已移除死字典声明 _prevNet;" "_prevNet;" "JiboMonitor/JMCollector.m" "absent"
check "磁盘用累计字节差" "_prevDiskReadCum" "JiboMonitor/JMCollector.m" "present"
check "setuid 助手优先直连" "denied = YES" "JiboMonitor/JMAudit.m" "present"
check "助手用 CF 解析 Info.plist" "plist_bundle_id" "jmctl/main.c" "present"
check "已移除 strstr 找 bundle" "strstr(buf, bundle)" "jmctl/main.c" "absent"
check "IOMasterPort 容错" "if (master) master(&port)" "JiboMonitor/JMCollector.m" "present"
check "流量失效清空" "invalidateNetUsage" "JiboMonitor/JMCollector.m" "present"

echo
if [ "$FAIL" = "0" ]; then echo "全部通过"; else echo "有失败项"; fi
exit $FAIL