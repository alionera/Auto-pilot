#!/data/data/com.termux/files/usr/bin/bash
set -e
cd "$HOME/Auto-pilot"

echo "== packages (output dikhega) =="
pkg install -y x11-repo
pkg update -y
pkg install -y chromium iproute2 gawk curl
command -v chromium-browser >/dev/null || { echo "CHROMIUM NAHI AAYA — termux-change-repo karo, mirror badlo, phir pkg install -y chromium"; exit 1; }
chromium-browser --version || echo "version check fail (par binary hai)"
node -v
df -h "$HOME" | tail -1

mkdir -p .github/workflows app/src/main/assets app/src/main/res/drawable app/src/main/java/ai/venice/swarmgrid

cat > app/src/main/AndroidManifest.xml <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
    <application
        android:allowBackup="true"
        android:icon="@drawable/ic_hood"
        android:label="SwarmGrid"
        android:supportsRtl="true"
        android:theme="@style/Theme.AppCompat.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true"
            android:configChanges="orientation|screenSize|keyboardHidden"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <service android:name=".Engine" android:exported="false" android:foregroundServiceType="dataSync" />
        <receiver android:name=".Boot" android:exported="true">
            <intent-filter><action android:name="android.intent.action.BOOT_COMPLETED" /></intent-filter>
        </receiver>
    </application>
</manifest>
XML

cat > app/src/main/res/drawable/ic_hood.xml <<'XML'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="72dp" android:height="72dp"
    android:viewportWidth="72" android:viewportHeight="72">
    <path android:pathData="M36,4 C50,4 62,14 62,30 C62,46 52,60 36,68 C20,60 10,46 10,30 C10,14 22,4 36,4 Z"
        android:fillColor="#071A20" android:strokeColor="#2FE9D6" android:strokeWidth="2.5" />
    <path android:pathData="M36,11 C46,11 54,19 54,30 C54,43 46,54 36,61 C26,54 18,43 18,30 C18,19 26,11 36,11 Z"
        android:fillColor="#030D12" />
    <path android:pathData="M24,32 L33,37 L24,40 Z" android:fillColor="#2FE9D6" />
    <path android:pathData="M48,32 L39,37 L48,40 Z" android:fillColor="#2FE9D6" />
    <path android:pathData="M30,50 L36,58 L42,50 L36,53 Z" android:fillColor="#0F5A55" />
</vector>
XML

cat > app/src/main/java/ai/venice/swarmgrid/Shell.kt <<'KOT'
package ai.venice.swarmgrid

import android.content.Context
import java.io.File
import java.util.concurrent.TimeUnit

object Shell {
    private val SUS = arrayOf("/system/bin/su", "/system/xbin/su", "/sbin/su",
        "/debug_ramdisk/su", "/data/adb/magisk/su", "su")
    private val ENVP = "export PATH=/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin:$PATH; "

    fun dir(c: Context): File = File(c.filesDir, "sg").apply { mkdirs() }

    fun install(c: Context) {
        val d = dir(c)
        try {
            for (n in c.assets.list("") ?: emptyArray()) {
                if (n == "images" || n == "webkit") continue
                try {
                    val f = File(d, n)
                    c.assets.open(n).use { i -> f.outputStream().use { o -> i.copyTo(o) } }
                    f.setExecutable(true, false)
                } catch (e: Exception) {}
            }
        } catch (e: Exception) {}
    }

    private fun su(): String? { for (s in SUS) if (File(s).exists()) return s; return null }

    fun run(cmd: String): String = try {
        val bin = su() ?: "/system/bin/sh"
        val p = ProcessBuilder(bin, "-c", ENVP + cmd).redirectErrorStream(true).start()
        val out = p.inputStream.bufferedReader().readText()
        p.waitFor(45, TimeUnit.SECONDS)
        out
    } catch (e: Exception) { e.message ?: "" }

    fun runAsync(cmd: String) { Thread { run(cmd) }.start() }
    fun hasRoot(): Boolean = run("id -u").trim().endsWith("0")
    fun memMb(): Int = try {
        File("/proc/meminfo").readLines().firstOrNull { it.startsWith("MemTotal") }
            ?.replace(Regex("[^0-9]"), "")?.toInt()?.div(1024) ?: 0
    } catch (e: Exception) { 0 }
}
KOT

cat > app/src/main/java/ai/venice/swarmgrid/Boot.kt <<'KOT'
package ai.venice.swarmgrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.io.File

class Boot : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action != Intent.ACTION_BOOT_COMPLETED) return
        val l = File(Shell.dir(c), "links.txt")
        if (!l.exists() || l.readText().isBlank()) return
        if (!Shell.hasRoot()) return
        c.startForegroundService(Intent(c, Engine::class.java)
            .putExtra("action", "start")
            .putExtra("n", (Shell.memMb() / 700).coerceIn(2, 16))
            .putExtra("mode", 2).putExtra("par", if (Shell.memMb() > 5000) 2 else 1))
    }
}
KOT

cat > app/src/main/java/ai/venice/swarmgrid/Engine.kt <<'KOT'
package ai.venice.swarmgrid

import android.app.*
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.*
import java.io.File

class Engine : Service() {
    private var wake: PowerManager.WakeLock? = null
    override fun onBind(i: Intent?): IBinder? = null

    private fun note(t: String, b: String): Notification =
        Notification.Builder(this, "sg").setContentTitle(t).setContentText(b)
            .setSmallIcon(android.R.drawable.stat_sys_upload).setOngoing(true).build()

    private fun fg(n: Notification) {
        if (Build.VERSION.SDK_INT >= 34) startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(1, n)
    }

    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val dir = Shell.dir(this)
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("sg", "SwarmGrid", NotificationManager.IMPORTANCE_LOW))
        val act = i?.getStringExtra("action") ?: "start"

        if (act == "reset") {
            fg(note("SwarmGrid", "reset..."))
            hardReset(dir); wake?.release(); wake = null
            stopForeground(true); stopSelf(); return START_NOT_STICKY
        }
        if (act == "pause") {
            fg(note("SwarmGrid paused", "workers band"))
            File(dir, "paused").writeText("1")
            Shell.runAsync("pkill -f worker.js"); return START_STICKY
        }
        if (act == "resume") {
            fg(note("SwarmGrid chalu", "workers wapas"))
            File(dir, "paused").delete()
            Shell.runAsync("pgrep -f runner.sh >/dev/null || (nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &)")
            return START_STICKY
        }

        val mb = Shell.memMb()
        val maxN = (mb / 700).coerceIn(2, 16)
        val n = (i?.getIntExtra("n", 6) ?: 6).coerceIn(2, maxN)
        val m = i?.getIntExtra("mode", 2) ?: 2
        val par = if (mb < 5000) 1 else (i?.getIntExtra("par", 2) ?: 2).coerceIn(1, 2)
        val proxy = i?.getStringExtra("proxy")?.trim() ?: ""
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nTICKS_MIN=3\nTICKS_MAX=5\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            3 -> "N=$n\nPAR=$par\nDWELL_MIN=5\nDWELL_MAX=9\nTICKS_MIN=2\nTICKS_MAX=3\nMAX_TEMP=50\nDUTY_OFF=6\nMODE=rush\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        } + "PROXY=$proxy\n"
        File(dir, "sg.env").writeText(env)
        File(dir, "paused").delete()
        fg(note("SwarmGrid autopilot", "$n x PAR$par · mode $m · RAM ${mb}MB"))
        if (wake == null) wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sg:engine").apply { acquire() }
        Shell.runAsync("dumpsys deviceidle disable")
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js")
        Shell.runAsync("nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &")
        return START_STICKY
    }

    private fun hardReset(dir: File) {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        for (i in 1..16) Shell.runAsync("ip netns del sg$i; ip link del v$i")
        dir.listFiles()?.filter {
            it.name.startsWith("log.jsonl") || it.name.startsWith("run.log") ||
            it.name.startsWith("state_") || it.name.startsWith("jar_") || it.name.startsWith("worker_")
        }?.forEach { it.delete() }
        File(dir, "paused").delete()
        Shell.runAsync("bash ${dir.path}/turbo_off.sh")
    }

    override fun onDestroy() {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        Shell.runAsync("bash ${Shell.dir(this).path}/turbo_off.sh")
        wake?.release(); super.onDestroy()
    }
}
KOT

cat > app/src/main/assets/setup_ns.sh <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
N=${1:-6}
command -v ip >/dev/null && ip netns list >/dev/null 2>&1 || { echo "iproute2 missing: pkg install iproute2"; exit 1; }
mkdir -p /var/run/netns 2>/dev/null
mountpoint -q /var/run/netns || mount -t tmpfs tmpfs /var/run/netns 2>/dev/null
mount --make-shared /var/run/netns 2>/dev/null
mkdir -p /etc/netns 2>/dev/null

IF=$(ip route | awk '/default/{print $5; exit}')
FULL=$(ip -6 addr show dev "$IF" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+/[0-9]+' | head -1 | cut -d' ' -f2)
[ -z "$FULL" ] && { echo "NO_IPV6 on ${IF:-none}"; exit 1; }
ADDR=${FULL%/*}; PLEN=${FULL#*/}
echo "addr=$ADDR/$PLEN iface=$IF"

sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null 2>&1 || echo 1 > /proc/sys/net/ipv6/conf/all/forwarding 2>/dev/null
echo 1 > /proc/sys/net/ipv6/conf/$IF/forwarding 2>/dev/null
h() { printf '%x' $((RANDOM % 65536)); }

B1=$(echo "$ADDR" | cut -d: -f1); B2=$(echo "$ADDR" | cut -d: -f2)
B3=$(echo "$ADDR" | cut -d: -f3); B4=$(echo "$ADDR" | cut -d: -f4); B4=${B4:-0}

build() {
  local mode=$1 i C4 PFX A
  for i in $(seq 1 "$N"); do
    ip netns del sg$i 2>/dev/null; ip link del v$i 2>/dev/null
    ip netns add sg$i || { echo "netns add fail (CONFIG_NET_NS?)"; return 1; }
    ip link add v$i type veth peer name p$i || { echo "veth fail"; return 1; }
    ip link set p$i netns sg$i || { echo "veth move fail"; return 1; }
    ip -6 addr add fe80::1/64 dev v$i nodad 2>/dev/null
    ip link set v$i up
    ip netns exec sg$i ip link set lo up
    ip netns exec sg$i ip link set p$i up
    if [ "$mode" = subnet ] && [ "$PLEN" -le 56 ]; then
      C4=$(printf '%x' $(( (16#$B4 + i) % 65536 )))
      PFX="$B1:$B2:$B3:$C4"
    else
      PFX="$B1:$B2:$B3:$B4"
    fi
    A="$PFX:$(h):$(h):$(h):$(h)"
    ip netns exec sg$i ip -6 addr add "$A/128" dev p$i nodad
    ip netns exec sg$i ip -6 route add default via fe80::1 dev p$i 2>/dev/null
    mkdir -p /etc/netns/sg$i 2>/dev/null && printf 'nameserver 2606:4700:4700::1111\nnameserver 2620:fe::fe\n' > /etc/netns/sg$i/resolv.conf 2>/dev/null
    echo "$PFX" > /data/local/tmp/sg_pfx_$i
    echo "$A" > /data/local/tmp/sg_a_$i
    echo "ns sg$i -> $A"
  done
}

test1() { sleep 1; ip netns exec sg1 curl -s -6 --max-time 12 https://api64.ipify.org; echo; }

if [ "$PLEN" -le 56 ]; then
  if build subnet && test1; then echo "MODE subnet (har instance alag /64, prefix /$PLEN)"; exit 0; fi
  echo "subnet fail -> hostbit"
fi
build hostbit || exit 1
if test1; then echo "MODE hostbit (sab ek /64, host-bits rotate)"; exit 0; fi
echo "V6 SELF-TEST FAIL"
exit 1
EOF

cat > app/src/main/assets/rotate.sh <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
i=$1
PFX=$(cat /data/local/tmp/sg_pfx_$i 2>/dev/null); [ -z "$PFX" ] && exit 0
OLD=$(cat /data/local/tmp/sg_a_$i 2>/dev/null)
h() { printf '%x' $((RANDOM % 65536)); }
A="$PFX:$(h):$(h):$(h):$(h)"
[ -n "$OLD" ] && ip netns exec sg$i ip -6 addr del "$OLD/128" dev p$i 2>/dev/null
ip netns exec sg$i ip -6 addr add "$A/128" dev p$i nodad 2>/dev/null || exit 0
echo "$A" > /data/local/tmp/sg_a_$i
EOF

cat > app/src/main/assets/check_env.sh <<'EOF'
#!/system/bin/sh
echo "uid: $(id -u)"
echo "---"
for b in node chromium curl; do
  p=$(command -v $b); [ -n "$p" ] && echo "$b: $p" || echo "$b: MISSING"
done
echo "---"
mkdir -p /var/run/netns 2>/dev/null
mountpoint -q /var/run/netns || mount -t tmpfs tmpfs /var/run/netns 2>/dev/null
mount --make-shared /var/run/netns 2>/dev/null
IF=$(ip route | awk '/default/{print $5; exit}')
echo "iface: ${IF:-none}"
V6=$(ip -6 addr show dev "${IF:-lo}" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+/[0-9]+' | head -1 | cut -d' ' -f2)
echo "IPV6: ${V6:-NONE}"
PL=${V6#*/}
if [ -n "$V6" ] && [ "${PL:-64}" -le 56 ] 2>/dev/null; then echo "SUBNET: possible (/ $PL — har instance alag /64)"; else echo "SUBNET: nahi (ek hi /64)"; fi
readlink /proc/self/ns/net >/dev/null 2>&1 && echo "NETNS: KERNEL OK" || echo "NETNS: KERNEL ME NAHI"
if ip netns add sgtest 2>/dev/null; then ip netns del sgtest; echo "NETNS: OK"; else echo "NETNS: FAIL"; fi
echo "chromium: $(chromium-browser --version 2>&1 | head -1)"
RAM=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
echo "RAM: ${RAM}MB"
echo "recommended_N: $(( RAM / 700 ))"
echo "cores: $(nproc)"
echo "thermal: $(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)"
EOF

cat > app/src/main/assets/runner.sh <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
cd "$(dirname "$0")"
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
export PREFIX=/data/data/com.termux/files/usr
export LD_LIBRARY_PATH=$PREFIX/lib
export HOME=/data/data/com.termux/files/home
export TMPDIR=/data/local/tmp
source sg.env

[ -d node_modules/puppeteer-core ] || npm i --silent --no-audit --no-fund puppeteer-core@23
export CHROME=$(command -v chromium-browser)
[ -z "$CHROME" ] && { echo "chromium missing"; exit 1; }

CORES=$(nproc)
BIG=$(( CORES > 4 ? CORES - 4 : 0 ))
BIGSET="$BIG-$((CORES-1))"
echo "chrome=$CHROME n=$N par=$PAR cores=$CORES set=$BIGSET mode=$MODE proxy=${PROXY:-none}"

dumpsys deviceidle disable
svc power stayon true
bash turbo_on.sh

bash setup_ns.sh "$N" || { echo "NO_IPV6 -> ipv4 fallback"; bash fallback_ipv4.sh; }

spawn() {
  local i=$1
  if ip netns list 2>/dev/null | grep -q "sg$i"; then
    ip netns exec sg$i taskset -c "$BIGSET" node worker.js "$i" >> "worker_$i.log" 2>&1 &
  else
    taskset -c "$BIGSET" node worker.js "$i" >> "worker_$i.log" 2>&1 &
  fi
  sleep 0.6
  local p=$(pgrep -f "worker.js $i\$" | head -1)
  if [ -n "$p" ]; then
    renice -10 -p "$p" >/dev/null 2>&1
    ionice -c 1 -n 0 -p "$p" >/dev/null 2>&1
  fi
}

while true; do
  if [ -f paused ]; then
    echo "$(date +%T) paused"
    pgrep -f "worker.js" >/dev/null && { pkill -f worker.js; echo "$(date +%T) workers band"; }
    sleep 3; continue
  fi
  T=$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)
  T=$(( ${T:-0} / 1000 ))
  if [ "$T" -gt "$MAX_TEMP" ]; then
    echo "$(date +%T) HOT ${T}C — rest ${DUTY_OFF}m"
    pkill -f worker.js
    sleep $((DUTY_OFF * 60)); continue
  fi
  FREE=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
  if [ "${FREE:-999}" -lt 260 ]; then echo "$(date +%T) RAM ${FREE}MB — spawn ruka"; sleep 20; continue; fi
  for i in $(seq 1 "$N"); do
    pgrep -f "worker.js $i\$" >/dev/null || spawn "$i"
  done
  sleep $((RANDOM % 6 + 4))
done
EOF

cat > app/src/main/assets/platforms.js <<'EOF'
const GENERIC = /continue|get ?link|click here|proceed|verify|skip ad|next|unlock|access|download/i;
const SHORT = [
  { h: ['linkshortx.in','shrinkme.io','shrtfly.com','shrinkearn.com','fc.lc','clk.sh','cuty.io','shortun.com','exe.io','gplinks.in','clicksfly.com'],
    stepRe: GENERIC, maxSteps: 6, stepWait: [1600,3200], pre: [1800,3400], post: [1800,3800], captcha: true, adHold: [600,1200] },
  { h: ['ouo.io'], stepRe: /continue|get ?link|i am human|click here/i, maxSteps: 5, stepWait: [2200,4200], pre: [2200,4000], post: [2000,4000], captcha: true, adHold: [800,1600] },
  { h: ['linkvertise.com','link-to.net'], stepRe: /continue|get ?link|access|proceed|unlock|free access/i, maxSteps: 5, stepWait: [3000,5500], pre: [2600,4600], post: [2200,4200], captcha: false, adHold: [1200,2200] },
  { h: ['lootlabs.com','loot-link.com','lootlinks.co'], stepRe: /continue|unlock|get ?link|access|verify/i, maxSteps: 5, stepWait: [3200,6000], pre: [2800,5000], post: [2400,4400], captcha: true, adHold: [1400,2400] }
];
const DIRECT = [
  { h: ['monetag.com'], cta: true, hold: [3000,7000], adHold: [1500,2600] },
  { h: ['adsterra.com'], cta: true, hold: [3000,6000], adHold: [1400,2400] },
  { h: ['propellerads.com','propellerads.net'], cta: true, hold: [3200,6800], adHold: [1600,2800] }
];
const SITE = [{ h: ['adsense.google.com','admanager.google.com','media.net','ezoic.com'] }];
function match(list, url) {
  let host = '';
  try { host = new URL(url).hostname.replace(/^www\./, ''); } catch (e) { return null; }
  for (const e of list) for (const h of e.h) if (host === h || host.endsWith('.' + h)) return e;
  return null;
}
function forUrl(url) {
  const s = match(SHORT, url);
  if (s) return Object.assign({ kind: 'short', generic: GENERIC }, s);
  const d = match(DIRECT, url);
  if (d) return Object.assign({ kind: 'direct', cta: true, hold: [3000,6000], adHold: [1200,2200] }, d);
  if (match(SITE, url)) return { kind: 'site', adHeavy: true };
  return { kind: 'generic' };
}
module.exports = { forUrl, GENERIC };
EOF

cat > app/src/main/assets/human.js <<'EOF'
const sleep = ms => new Promise(s => setTimeout(s, ms));
const r = (a, b) => Math.floor(Math.random() * (b - a + 1)) + a;
async function moveTo(page, tx, ty) {
  const sx = r(60,340), sy = r(300,700);
  const cx = sx + (tx - sx) * 0.4 + r(-70,70), cy = sy + (ty - sy) * 0.6 + r(-90,90);
  const steps = r(12,22);
  for (let i = 1; i <= steps; i++) {
    const t = i / steps, u = 1 - t;
    const x = u*u*u*sx + 3*u*u*t*cx + 3*u*t*t*(tx + r(-4,4)) + t*t*t*tx;
    const y = u*u*u*sy + 3*u*u*t*cy + 3*u*t*t*(ty + r(-4,4)) + t*t*t*ty;
    await page.mouse.move(x, y); await sleep(r(8,18));
  }
}
async function scrollBy(page, dist) {
  let left = dist, v = 0.4;
  while (Math.abs(left) > 4) {
    const step = Math.sign(left) * Math.min(Math.abs(left), r(50,150) * v);
    await page.mouse.move(r(80,320), r(300,650));
    await page.mouse.wheel({ deltaY: Math.round(step) });
    left -= step; v = Math.max(0.1, v * 0.8); await sleep(r(24,70));
  }
}
async function forceAds(page) {
  let boxes = [];
  try {
    boxes = await page.evaluate(() => {
      const sel = 'iframe[src*="ad"], iframe[id*="ad"], iframe[src*="monetag"], iframe[src*="adsterra"], iframe[src*="popads"], iframe[src*="hilltop"], iframe[src*="propeller"], ins.adsbygoogle, div[id*="ad-"], div[class*="ads"], div[data-ad-slot]';
      return [...document.querySelectorAll(sel)].map(e => {
        const r = e.getBoundingClientRect();
        return { y: r.top + window.scrollY, h: r.height, w: r.width };
      }).filter(b => b.h > 40 && b.w > 100);
    });
  } catch (e) {}
  let ms = 0;
  for (const b of boxes.slice(0,3)) {
    try { await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 100)), b.y); } catch (e) {}
    const hold = r(1250,2400); ms += hold; await sleep(hold);
  }
  return { ms, n: boxes.length };
}
async function readPause(page) {
  const p = Math.random();
  await sleep(p < 0.2 ? r(400,900) : p < 0.82 ? r(1200,3200) : r(4000,7000));
  if (Math.random() < 0.25) await scrollBy(page, -r(100,350));
}
async function tap(page, x, y) {
  await page.mouse.move(x + r(-6,6), y + r(-6,6)); await sleep(r(50,140));
  if (page.touchscreen) await page.touchscreen.tap(x + r(-5,5), y + r(-5,5));
  else await page.mouse.click(x, y);
}
async function tapBiggest(page) {
  const t = await page.evaluate(() => {
    let best = null, bestA = 0;
    for (const e of [...document.querySelectorAll('a, button, [role="button"], .btn, div[onclick]')]) {
      const b = e.getBoundingClientRect(), a = b.width * b.height;
      if (b.width < 80 || b.height < 30) continue;
      if (a > bestA) { bestA = a; best = { x: b.x + b.width/2, y: b.top + b.height/2 + window.scrollY }; }
    }
    return best;
  });
  if (!t) return false;
  await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 250)), t.y);
  await sleep(r(400,900));
  await tap(page, t.x, t.y - (await page.evaluate(() => window.scrollY)));
  return true;
}
async function tapByText(page, re) {
  const t = await page.evaluate((src) => {
    const rx = new RegExp(src, 'i');
    for (const e of [...document.querySelectorAll('a, button, [role="button"], input[type="submit"], .btn, div[onclick]')]) {
      const label = (e.innerText || e.value || e.getAttribute('aria-label') || '').trim();
      if (!label || label.length > 60 || !rx.test(label)) continue;
      const b = e.getBoundingClientRect();
      if (b.width < 30 || b.height < 14) continue;
      return { x: b.x + b.width/2, y: b.top + b.height/2 + window.scrollY };
    }
    return null;
  }, re.source);
  if (!t) return false;
  await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 200)), t.y);
  await sleep(r(300,800));
  await tap(page, t.x, t.y - (await page.evaluate(() => window.scrollY)));
  return true;
}
async function tapCaptcha(page) {
  const b = await page.evaluate(() => {
    const f = [...document.querySelectorAll('iframe')].find(i => /turnstile|recaptcha|hcaptcha/i.test(i.src || ''));
    if (!f) return null;
    const r = f.getBoundingClientRect();
    return { x: r.x + 30, y: r.y + r.height/2 };
  });
  if (!b) return false;
  await tap(page, b.x, b.y); await sleep(2600); return true;
}
module.exports = { moveTo, scrollBy, forceAds, readPause, tap, tapBiggest, tapByText, tapCaptcha, sleep, r };
EOF

cat > app/src/main/assets/worker.js <<'EOF'
const puppeteer = require('puppeteer-core');
const { execSync } = require('child_process');
const fs = require('fs');
const H = require('./human');
const PLAT = require('./platforms');
const ns = process.argv[2];
const PROF = require('./profiles');
const DIR = __dirname;
const r = H.r, sleep = H.sleep;

const identFile = DIR + '/ident_' + ns + '.json';
let ident;
try { ident = JSON.parse(fs.readFileSync(identFile, 'utf8')); } catch (e) {}
if (!ident) { ident = { idx: Math.abs(+ns) % 8, born: Date.now() }; fs.writeFileSync(identFile, JSON.stringify(ident)); }
const P = PROF(ident.idx);
const SEED = ident.idx * 7919 + (+ns) * 131;

let CV = '130';
try { CV = (execSync('chromium-browser --version').toString().match(/(\d+)\.\d+\.\d+\.\d+/) || [, '130'])[1]; } catch (e) {}
P.ua = 'Mozilla/5.0 (Linux; Android ' + P.android + '; ' + P.model + ') AppleWebKit/537.36 (KHTML, like Gecko) Chrome/' + CV + '.0.0.0 Mobile Safari/537.36';

const env = {};
try {
  for (const l of fs.readFileSync(DIR + '/sg.env', 'utf8').trim().split('\n')) {
    const i = l.indexOf('=');
    if (i > 0) env[l.slice(0, i)] = l.slice(i + 1);
  }
} catch (e) {}
const DMIN = +env.DWELL_MIN || 8, DMAX = +env.DWELL_MAX || 14;
const TMIN = +env.TICKS_MIN || 3, TMAX = +env.TICKS_MAX || 6;
const PAR = Math.max(1, Math.min(3, +env.PAR || 1));
const RUSH = (env.MODE || '') === 'rush';
const PROXY = (env.PROXY || '').trim();
const K = RUSH ? 0.62 : 1;
const sl = (a, b) => sleep(Math.round(r(a, b) * K));

const SEARCHES = ['best recharge plan','sarkari yojana list','cricket score aaj','free wallpaper hd','online form kaise bhare'];

async function launch() {
  const args = ['--no-sandbox','--disable-setuid-sandbox','--disable-dev-shm-usage','--disable-gpu',
    '--disable-software-rasterizer','--disable-extensions','--memory-pressure-off',
    '--disable-background-timer-throttling','--disable-renderer-backgrounding',
    '--disable-blink-features=AutomationControlled','--window-size=' + P.w + ',' + P.h,
    '--lang=' + P.lang,'--accept-lang=' + P.lang];
  if (PROXY) args.push('--proxy-server=' + PROXY, '--proxy-bypass-list=<-loopback>');
  return puppeteer.launch({ executablePath: process.env.CHROME, headless: 'new',
    userDataDir: '/data/local/tmp/sg_ud_' + ns, args });
}

function readLinks() {
  return fs.readFileSync(DIR + '/links.txt', 'utf8').trim().split('\n').filter(Boolean).map(l => {
    l = l.trim();
    if (l.startsWith('S|')) return { type: 'smart', url: l.slice(2).trim() };
    if (l.startsWith('D|')) return { type: 'direct', url: l.slice(2).trim() };
    if (l.startsWith('L|')) return { type: 'short', url: l.slice(2).trim() };
    return { type: 'site', url: l };
  });
}

(async () => {
  let br = null;
  while (!br) { try { br = await launch(); } catch (e) { console.log('launch fail', e.message); await sleep(5000); } }

  let rot = { onIp: 0, cap: r(12,30) };
  const stateFile = DIR + '/state_' + ns + '.json';
  try { rot = JSON.parse(fs.readFileSync(stateFile, 'utf8')); } catch (e) {}

  async function session(k) {
    for (;;) {
      let ctx;
      try {
        const links = readLinks();
        if (!links.length) { await sleep(12000); continue; }
        if (k === 0 && rot.onIp === 0) {
          try { execSync('bash ' + DIR + '/rotate.sh ' + ns, { timeout: 15000 }); } catch (e) {}
          rot.cap = r(12,30);
        }
        if (k === 0) { rot.onIp = (rot.onIp + 1) % rot.cap; fs.writeFileSync(stateFile, JSON.stringify(rot)); }

        const jarFile = DIR + '/jar_' + ns + '_' + k + '.json';
        ctx = await br.createBrowserContext();
        const p = await ctx.newPage();
        await p.emulateTimezone(P.tz);
        await p.setViewport({ width: P.w, height: P.h, deviceScaleFactor: P.dpr, isMobile: true, hasTouch: true });
        await p.setUserAgent(P.ua, {
          brands: [{brand:'Chromium',version:CV},{brand:'Google Chrome',version:CV},{brand:'Not?A_Brand',version:'99'}],
          fullVersionList: [{brand:'Chromium',version:CV+'.0.0.0'},{brand:'Google Chrome',version:CV+'.0.0.0'}],
          platform: 'Android', platformVersion: P.android + '.0.0', mobile: true, model: P.model, architecture: '', bitness: ''
        });
        try { if (fs.existsSync(jarFile)) await ctx.setCookie(...JSON.parse(fs.readFileSync(jarFile, 'utf8'))); } catch (e) {}

        await p.evaluateOnNewDocument((P, SEED) => {
          Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
          Object.defineProperty(navigator, 'platform', { get: () => P.plat });
          Object.defineProperty(navigator, 'hardwareConcurrency', { get: () => P.cores });
          Object.defineProperty(navigator, 'deviceMemory', { get: () => P.mem });
          Object.defineProperty(navigator, 'maxTouchPoints', { get: () => 5 });
          Object.defineProperty(navigator, 'languages', { get: () => [P.lang, 'en'] });
          Object.defineProperty(navigator, 'plugins', { get: () => [1,2,3,4,5] });
          Object.defineProperty(navigator, 'connection', { get: () => ({ effectiveType:'4g', rtt:100, downlink:9.8 }) });
          try { Object.defineProperty(Notification, 'permission', { get: () => 'default' }); } catch (e) {}
          const o = HTMLCanvasElement.prototype.toDataURL;
          HTMLCanvasElement.prototype.toDataURL = function (...a) {
            try { const c = this.getContext('2d'); if (c) { c.fillStyle = 'rgba(' + (SEED % 255) + ',0,0,0.01)'; c.fillRect(0,0,1,1); } } catch (e) {}
            return o.apply(this, a);
          };
          const g = WebGLRenderingContext.prototype.getParameter;
          WebGLRenderingContext.prototype.getParameter = function (x) {
            if (x === 37445) return P.gl[0];
            if (x === 37446) return P.gl[1];
            return g.apply(this, x);
          };
        }, P, SEED);

        const pick = links[r(0, links.length - 1)];
        const pf = PLAT.forUrl(pick.url);
        const ref = Math.random() < 0.5 ? null : (Math.random() < 0.7
          ? 'https://www.google.co.in/search?q=' + encodeURIComponent(SEARCHES[r(0,4)]) : 'https://www.facebook.com/');

        let viewable = 0, pages = 0, clicks = 0, popups = 0, ads = 0;
        const t0 = Date.now();
        let url = pick.url;

        if (pick.type === 'direct') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++; await sl(1400,2400);
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          const hd = pf.adHold || [1200,2200]; await sleep(r(hd[0], hd[1]));
          if (Math.random() < 0.4) { await H.tapBiggest(p); clicks++; }
          await sl(2600,5200);
        } else if (pick.type === 'smart') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++; await sl(1100,2200);
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          const before = (await ctx.pages()).length;
          if (await H.tapBiggest(p)) clicks++;
          await sl(900,1800);
          if ((await ctx.pages()).length > before) { popups++; await sl(2600,4400); }
          await sl(2200,5200);
        } else if (pick.type === 'short') {
          const pre = pf.pre || [1800,3400], post = pf.post || [1800,3600];
          const maxSteps = pf.maxSteps || 6, sw = pf.stepWait || [1600,3200];
          const stepRe = pf.stepRe || PLAT.GENERIC, adHold = pf.adHold || [600,1200];
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++; await sl(pre[0], pre[1]);
          let steps = 0;
          for (let s = 0; s < maxSteps; s++) {
            let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
            await sleep(r(adHold[0], adHold[1]));
            const before = (await ctx.pages()).length;
            let hit = await H.tapByText(p, stepRe);
            if (!hit && pf.captcha) hit = await H.tapCaptcha(p);
            if (!hit) hit = await H.tapByText(p, PLAT.GENERIC);
            if (!hit) { await sl(1200,2600); continue; }
            steps++; await sleep(r(sw[0], sw[1]));
            if ((await ctx.pages()).length > before) { popups++; await sl(2400,4200); }
            let done = false;
            try { done = await p.evaluate(() => /final link|destination|you may now|open link|link ready|success/i.test(document.body.innerText || '')); } catch (e) {}
            if (done) break;
          }
          clicks += steps; await sl(post[0], post[1]);
        } else {
          const plan = Math.random(), bounce = plan < 0.25;
          const depth = bounce ? 1 : (RUSH ? r(1,2) : (plan < 0.85 ? r(2,3) : r(3,5)));
          const doClick = Math.random() < 0.55;
          if (ref && Math.random() < 0.3) {
            try { await p.goto(ref, { waitUntil: 'domcontentloaded', timeout: 15000 }); await sl(1200,2600); } catch (e) {}
          }
          for (let d = 0; d < depth; d++) {
            try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 20000, referer: ref || undefined }); } catch (e) {}
            pages++;
            let fa0 = await H.forceAds(p); viewable += fa0.ms; ads += fa0.n;
            if (pf.adHeavy) { await sl(1200,2200); let fb = await H.forceAds(p); viewable += fb.ms; ads += fb.n; }
            if (bounce) { await sl(4000,7000); break; }
            for (let a = r(TMIN,TMAX); a > 0; a--) {
              const until = Date.now() + r(DMIN,DMAX) * 1000;
              while (Date.now() < until) {
                await H.moveTo(p, r(50,360), r(250,720));
                if (Math.random() < 0.65) await H.scrollBy(p, r(180,900));
                if (doClick && Math.random() < 0.22) {
                  const before = (await ctx.pages()).length;
                  await H.tap(p, r(70,340), r(280,640)); clicks++; await sleep(900);
                  if ((await ctx.pages()).length > before) { popups++; await sl(2800,4400); }
                }
                if (Math.random() < 0.2) { let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n; }
                await sleep(r(700,1600));
              }
            }
            let cands = [];
            try {
              cands = await p.evaluate(() => {
                const out = [];
                document.querySelectorAll('a[href]').forEach(a => {
                  try {
                    const u = new URL(a.href, location.href);
                    if (u.origin !== location.origin) return;
                    const b = a.getBoundingClientRect();
                    if (b.width < 40 || b.height < 16) return;
                    out.push({ x: b.x + b.width/2, y: b.top + window.scrollY });
                  } catch (e) {}
                });
                return out;
              });
            } catch (e) {}
            if (!cands.length) break;
            const c = cands[r(0, cands.length - 1)];
            await p.evaluate(y => window.scrollTo(0, Math.max(0, y - 300)), c.y);
            await sleep(r(300,900));
            await Promise.all([p.waitForNavigation({ timeout: 9000 }).catch(() => {}), H.tap(p, c.x, c.y)]);
            url = p.url(); await sl(1000,2600);
          }
        }

        let ip = '';
        try { ip = await p.evaluate(() => fetch('https://api64.ipify.org').then(x => x.text()).catch(() => '')); } catch (e) {}
        fs.appendFileSync(DIR + '/log.jsonl', JSON.stringify({
          t: Date.now(), ns, k, type: pick.type, kind: pf.kind, ip, pages, clicks, popups, ads, viewable,
          secs: Math.round((Date.now() - t0) / 1000), ref: !!ref, proxy: !!PROXY,
          invalid: viewable < 1200 || pages < 1 || ads === 0
        }) + '\n');
        try { fs.writeFileSync(jarFile, JSON.stringify(await ctx.cookies())); } catch (e) {}
        await ctx.close(); await sl(400,1600);
      } catch (e) {
        fs.appendFileSync(DIR + '/log.jsonl', JSON.stringify({ t: Date.now(), ns, k, err: String(e.message).slice(0,90) }) + '\n');
        try { if (ctx) await ctx.close(); } catch (e2) {}
        await sleep(3000);
      }
    }
  }
  for (let k = 0; k < PAR; k++) { session(k); await sleep(1200); }
})();
EOF

echo "== syntax =="
node --check app/src/main/assets/worker.js
node --check app/src/main/assets/human.js
node --check app/src/main/assets/platforms.js
bash -n app/src/main/assets/setup_ns.sh
bash -n app/src/main/assets/rotate.sh
bash -n app/src/main/assets/runner.sh
bash -n app/src/main/assets/check_env.sh
echo SYNTAX_OK

sed -i 's/versionCode = [0-9]*/versionCode = 9/; s/versionName = "[^"]*"/versionName = "3.6"/' app/build.gradle.kts
git add -A
git commit -qm "v3.6: per-instance /64 subnet rotation, proxy support, subnet self-test fallback"
git push
echo PUSH_DONE
