#!/data/data/com.termux/files/usr/bin/bash
set -e
cd "$HOME/Auto-pilot"

echo "== 1/7 node theek =="
yes | pkg upgrade -y >/dev/null 2>&1 || true
pkg install -y --reinstall libc++ nodejs-lts >/dev/null 2>&1 || true
node -v || { echo "NODE STILL BROKEN — ye chala: pkg uninstall nodejs && pkg install nodejs-lts"; exit 1; }

echo "== 2/7 baaki packages =="
pkg install -y x11-repo >/dev/null 2>&1 || true
pkg update -y >/dev/null 2>&1 || true
pkg install -y chromium iproute2 gawk curl >/dev/null 2>&1 || true
command -v chromium >/dev/null && chromium --version

mkdir -p .github/workflows app/src/main/assets app/src/main/res/drawable app/src/main/java/ai/venice/swarmgrid

echo "== 3/7 manifest + icon =="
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

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:configChanges="orientation|screenSize|keyboardHidden"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".Engine"
            android:exported="false"
            android:foregroundServiceType="dataSync" />

        <receiver android:name=".Boot" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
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

echo "== 4/7 Shell + Boot =="
cat > app/src/main/java/ai/venice/swarmgrid/Shell.kt <<'KOT'
package ai.venice.swarmgrid

import android.content.Context
import java.io.File
import java.util.concurrent.TimeUnit

object Shell {
    private val SUS = arrayOf(
        "/system/bin/su", "/system/xbin/su", "/sbin/su",
        "/debug_ramdisk/su", "/data/adb/magisk/su", "su"
    )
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

    private fun su(): String? {
        for (s in SUS) if (File(s).exists()) return s
        return null
    }

    fun run(cmd: String): String = try {
        val bin = su() ?: "/system/bin/sh"
        val p = ProcessBuilder(bin, "-c", ENVP + cmd).redirectErrorStream(true).start()
        val out = p.inputStream.bufferedReader().readText()
        p.waitFor(45, TimeUnit.SECONDS)
        out
    } catch (e: Exception) { e.message ?: "" }

    fun runAsync(cmd: String) {
        Thread { run(cmd) }.start()
    }

    fun hasRoot(): Boolean = run("id -u").trim().endsWith("0")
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
            .putExtra("action", "start").putExtra("n", 8)
            .putExtra("mode", 2).putExtra("par", 2))
    }
}
KOT

echo "== 5/7 Engine =="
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

    private fun note(title: String, body: String): Notification =
        Notification.Builder(this, "sg")
            .setContentTitle(title).setContentText(body)
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setOngoing(true).build()

    private fun fg(n: Notification) {
        if (Build.VERSION.SDK_INT >= 34)
            startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(1, n)
    }

    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val dir = Shell.dir(this)
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("sg", "SwarmGrid", NotificationManager.IMPORTANCE_LOW))

        val act = i?.getStringExtra("action") ?: "start"

        if (act == "reset") {
            fg(note("SwarmGrid", "reset chal raha hai..."))
            hardReset(dir)
            wake?.release(); wake = null
            stopForeground(true); stopSelf()
            return START_NOT_STICKY
        }

        if (act == "pause") {
            fg(note("SwarmGrid paused", "workers band, queue ruki"))
            File(dir, "paused").writeText("1")
            Shell.runAsync("pkill -f worker.js")
            return START_STICKY
        }

        if (act == "resume") {
            fg(note("SwarmGrid chalu", "workers wapas"))
            File(dir, "paused").delete()
            Shell.runAsync("pgrep -f runner.sh >/dev/null || (nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &)")
            return START_STICKY
        }

        val n = i?.getIntExtra("n", 6) ?: 6
        val m = i?.getIntExtra("mode", 2) ?: 2
        val par = i?.getIntExtra("par", 2) ?: 2
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        }
        File(dir, "sg.env").writeText(env)
        File(dir, "paused").delete()

        fg(note("SwarmGrid autopilot", "$n x PAR$par — mode $m"))
        if (wake == null) wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sg:engine").apply { acquire() }

        Shell.runAsync("dumpsys deviceidle disable")
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js")
        Shell.runAsync("nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &")
        return START_STICKY
    }

    private fun hardReset(dir: File) {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        for (i in 1..10) Shell.runAsync("ip netns del sg$i; ip link del v$i")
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

echo "== 6/7 assets =="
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
V6=$(ip -6 addr show dev "${IF:-lo}" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+' | head -1 | cut -d' ' -f2)
echo "IPV6: ${V6:-NONE}"
readlink /proc/self/ns/net >/dev/null 2>&1 && echo "NETNS: KERNEL OK" || echo "NETNS: KERNEL ME NAHI"
if ip netns add sgtest 2>/dev/null; then ip netns del sgtest; echo "NETNS: OK"; else echo "NETNS: FAIL"; fi
echo "chromium: $(chromium --version 2>&1 | head -1)"
echo "RAM: $(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)MB"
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
export CHROME=$(command -v chromium)
[ -z "$CHROME" ] && { echo "chromium missing"; exit 1; }

CORES=$(nproc)
BIG=$(( CORES > 4 ? CORES - 4 : 0 ))
BIGSET="$BIG-$((CORES-1))"
echo "chrome=$CHROME n=$N par=$PAR cores=$CORES set=$BIGSET"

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
  for i in $(seq 1 "$N"); do
    pgrep -f "worker.js $i\$" >/dev/null || spawn "$i"
  done
  sleep $((RANDOM % 6 + 4))
done
EOF

echo "== 7/7 human.js + worker.js =="
cat > app/src/main/assets/human.js <<'EOF'
const sleep = ms => new Promise(s => setTimeout(s, ms));
const r = (a, b) => Math.floor(Math.random() * (b - a + 1)) + a;

async function moveTo(page, tx, ty) {
  const sx = r(60, 340), sy = r(300, 700);
  const cx = sx + (tx - sx) * 0.4 + r(-70, 70);
  const cy = sy + (ty - sy) * 0.6 + r(-90, 90);
  const steps = r(12, 22);
  for (let i = 1; i <= steps; i++) {
    const t = i / steps, u = 1 - t;
    const x = u*u*u*sx + 3*u*u*t*cx + 3*u*t*t*(tx + r(-4,4)) + t*t*t*tx;
    const y = u*u*u*sy + 3*u*u*t*cy + 3*u*t*t*(ty + r(-4,4)) + t*t*t*ty;
    await page.mouse.move(x, y);
    await sleep(r(8, 18));
  }
}

async function scrollBy(page, dist) {
  let left = dist, v = 0.4;
  while (Math.abs(left) > 4) {
    const step = Math.sign(left) * Math.min(Math.abs(left), r(50, 150) * v);
    await page.mouse.move(r(80, 320), r(300, 650));
    await page.mouse.wheel({ deltaY: Math.round(step) });
    left -= step; v = Math.max(0.1, v * 0.8);
    await sleep(r(24, 70));
  }
}

async function forceAds(page) {
  let boxes = [];
  try {
    boxes = await page.evaluate(() => {
      const sel = 'iframe[src*="ad"], iframe[id*="ad"], iframe[src*="monetag"], iframe[src*="adsterra"], iframe[src*="popads"], iframe[src*="hilltop"], iframe[src*="propeller"], ins.adsbygoogle, div[id*="ad-"], div[class*="ads"]';
      return [...document.querySelectorAll(sel)].map(e => {
        const r = e.getBoundingClientRect();
        return { y: r.top + window.scrollY, h: r.height, w: r.width };
      }).filter(b => b.h > 40 && b.w > 100);
    });
  } catch (e) {}
  let ms = 0;
  for (const b of boxes.slice(0, 3)) {
    await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 100)), b.y);
    const hold = r(1250, 2400);
    ms += hold;
    await sleep(hold);
  }
  return { ms, n: boxes.length };
}

async function readPause(page) {
  const p = Math.random();
  await sleep(p < 0.2 ? r(500, 1100) : p < 0.82 ? r(1500, 4000) : r(5000, 9000));
  if (Math.random() < 0.25) await scrollBy(page, -r(100, 350));
}

async function tap(page, x, y) {
  await page.mouse.move(x + r(-6, 6), y + r(-6, 6));
  await sleep(r(50, 140));
  if (page.touchscreen) await page.touchscreen.tap(x + r(-5, 5), y + r(-5, 5));
  else await page.mouse.click(x, y);
}

async function tapBiggest(page) {
  const t = await page.evaluate(() => {
    let best = null, bestA = 0;
    const cands = [...document.querySelectorAll('a, button, [role="button"], .btn, div[onclick]')];
    for (const e of cands) {
      const b = e.getBoundingClientRect();
      const a = b.width * b.height;
      if (b.width < 80 || b.height < 30) continue;
      if (a > bestA) { bestA = a; best = { x: b.x + b.width / 2, y: b.top + b.height / 2 + window.scrollY }; }
    }
    return best;
  });
  if (!t) return false;
  await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 250)), t.y);
  await sleep(r(400, 900));
  const vy = t.y - (await page.evaluate(() => window.scrollY));
  await tap(page, t.x, vy);
  return true;
}

async function tapByText(page, re) {
  const t = await page.evaluate((src) => {
    const rx = new RegExp(src, 'i');
    const els = [...document.querySelectorAll('a, button, [role="button"], input[type="submit"], .btn, div[onclick]')];
    for (const e of els) {
      const label = (e.innerText || e.value || e.getAttribute('aria-label') || '').trim();
      if (!label || label.length > 60 || !rx.test(label)) continue;
      const b = e.getBoundingClientRect();
      if (b.width < 30 || b.height < 14) continue;
      return { x: b.x + b.width / 2, y: b.top + b.height / 2 + window.scrollY };
    }
    return null;
  }, re.source);
  if (!t) return false;
  await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 200)), t.y);
  await sleep(r(300, 800));
  const vy = t.y - (await page.evaluate(() => window.scrollY));
  await tap(page, t.x, vy);
  return true;
}

async function tapCaptcha(page) {
  const b = await page.evaluate(() => {
    const f = [...document.querySelectorAll('iframe')].find(i => /turnstile|recaptcha|hcaptcha/i.test(i.src || ''));
    if (!f) return null;
    const r = f.getBoundingClientRect();
    return { x: r.x + 30, y: r.y + r.height / 2 };
  });
  if (!b) return false;
  await tap(page, b.x, b.y);
  await sleep(2600);
  return true;
}

module.exports = { moveTo, scrollBy, forceAds, readPause, tap, tapBiggest, tapByText, tapCaptcha, sleep, r };
EOF

cat > app/src/main/assets/worker.js <<'EOF'
const puppeteer = require('puppeteer-core');
const { execSync } = require('child_process');
const fs = require('fs');
const H = require('./human');
const ns = process.argv[2];
const P = require('./profiles')(ns);
const DIR = __dirname;
const r = H.r, sleep = H.sleep;

let CV = '130';
try { CV = (execSync('chromium --version').toString().match(/(\d+)\.\d+\.\d+\.\d+/) || [, '130'])[1]; } catch (e) {}
P.ua = 'Mozilla/5.0 (Linux; Android ' + P.android + '; ' + P.model + ') AppleWebKit/537.36 (KHTML, like Gecko) Chrome/' + CV + '.0.0.0 Mobile Safari/537.36';

const env = Object.fromEntries(
  fs.readFileSync(DIR + '/sg.env', 'utf8').trim().split('\n').map(l => l.split('=')));
const DMIN = +env.DWELL_MIN || 8, DMAX = +env.DWELL_MAX || 14;
const PAR = Math.max(1, Math.min(3, +env.PAR || 1));

const SEARCHES = ['best recharge plan', 'sarkari yojana list', 'cricket score aaj', 'free wallpaper hd'];

async function launch() {
  return puppeteer.launch({
    executablePath: process.env.CHROME, headless: 'new',
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage',
      '--disable-gpu', '--disable-software-rasterizer', '--disable-extensions',
      '--memory-pressure-off', '--disable-background-timer-throttling',
      '--disable-renderer-backgrounding', '--disable-blink-features=AutomationControlled',
      '--enable-features=DnsOverHttps', '--lang=' + P.lang, '--accept-lang=' + P.lang]
  });
}

function readLinks() {
  return fs.readFileSync(DIR + '/links.txt', 'utf8').trim().split('\n')
    .filter(Boolean).map(l => {
      l = l.trim();
      if (l.startsWith('S|')) return { type: 'smart', url: l.slice(2).trim() };
      if (l.startsWith('D|')) return { type: 'direct', url: l.slice(2).trim() };
      if (l.startsWith('L|')) return { type: 'short', url: l.slice(2).trim() };
      return { type: 'site', url: l };
    });
}

(async () => {
  let br = null;
  while (!br) {
    try { br = await launch(); }
    catch (e) { console.log('launch fail', e.message); await sleep(5000); }
  }

  let rot = { onIp: 0, cap: r(12, 30) };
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
          rot.cap = r(12, 30);
        }
        if (k === 0) {
          rot.onIp = (rot.onIp + 1) % rot.cap;
          fs.writeFileSync(stateFile, JSON.stringify(rot));
        }

        const jarFile = DIR + '/jar_' + ns + '_' + k + '.json';
        ctx = await br.createBrowserContext();
        const p = await ctx.newPage();
        await p.emulateTimezone(P.tz);
        await p.setViewport({ width: P.w, height: P.h, deviceScaleFactor: P.dpr, isMobile: true, hasTouch: true });
        await p.setUserAgent(P.ua, {
          brands: [{brand:'Chromium',version:CV},{brand:'Google Chrome',version:CV},{brand:'Not?A_Brand',version:'99'}],
          fullVersionList: [{brand:'Chromium',version:CV+'.0.0.0'},{brand:'Google Chrome',version:CV+'.0.0.0'}],
          platform: 'Android', platformVersion: P.android + '.0.0', mobile: true, model: P.model,
          architecture: '', bitness: ''
        });
        try { if (fs.existsSync(jarFile)) await ctx.setCookie(...JSON.parse(fs.readFileSync(jarFile, 'utf8'))); } catch (e) {}

        await p.evaluateOnNewDocument((P) => {
          Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
          Object.defineProperty(navigator, 'platform', { get: () => P.plat });
          Object.defineProperty(navigator, 'hardwareConcurrency', { get: () => P.cores });
          Object.defineProperty(navigator, 'deviceMemory', { get: () => P.mem });
          Object.defineProperty(navigator, 'maxTouchPoints', { get: () => 5 });
          Object.defineProperty(navigator, 'languages', { get: () => [P.lang, 'en'] });
          Object.defineProperty(navigator, 'plugins', { get: () => [1,2,3,4,5] });
          Object.defineProperty(navigator, 'connection', { get: () => ({ effectiveType:'4g', rtt:100, downlink:9.8 }) });
          try { Object.defineProperty(Notification, 'permission', { get: () => 'default' }); } catch (e) {}
          const s = Math.random() * 1000;
          const o = HTMLCanvasElement.prototype.toDataURL;
          HTMLCanvasElement.prototype.toDataURL = function (...a) {
            const c = this.getContext('2d');
            if (c) { c.fillStyle = 'rgba(' + (s % 255) + ',0,0,0.01)'; c.fillRect(0, 0, 1, 1); }
            return o.apply(this, a);
          };
          const g = WebGLRenderingContext.prototype.getParameter;
          WebGLRenderingContext.prototype.getParameter = function (x) {
            if (x === 37445) return P.gl[0];
            if (x === 37446) return P.gl[1];
            return g.apply(this, x);
          };
        }, P);

        const pick = links[r(0, links.length - 1)];
        const ref = Math.random() < 0.5 ? null
          : (Math.random() < 0.7
              ? 'https://www.google.co.in/search?q=' + encodeURIComponent(SEARCHES[r(0, 3)])
              : 'https://www.facebook.com/');

        let viewable = 0, pages = 0, clicks = 0, popups = 0, ads = 0;
        const t0 = Date.now();
        let url = pick.url;

        if (pick.type === 'direct') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sleep(r(1500, 2500));
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          await sleep(r(3000, 7000));
          if (Math.random() < 0.4) { await H.tapBiggest(p); clicks++; }
          await sleep(r(3000, 6000));
        } else if (pick.type === 'smart') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sleep(r(1200, 2600));
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          const before = (await ctx.pages()).length;
          if (await H.tapBiggest(p)) clicks++;
          await sleep(r(1000, 2000));
          if ((await ctx.pages()).length > before) { popups++; await sleep(r(3000, 5000)); }
          await sleep(r(2500, 6000));
        } else if (pick.type === 'short') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sleep(r(1800, 3400));
          let steps = 0;
          for (let s = 0; s < 6; s++) {
            let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
            const before = (await ctx.pages()).length;
            let hit = await H.tapByText(p, /continue|get ?link|click here|proceed|verify|skip ad|next/i);
            if (!hit) hit = await H.tapCaptcha(p);
            if (!hit) { await sleep(r(1400, 3000)); continue; }
            steps++;
            await sleep(r(1600, 3200));
            if ((await ctx.pages()).length > before) { popups++; await sleep(r(2400, 4200)); }
            const done = await p.evaluate(() => /final link|destination|you may now|open link/i.test(document.body.innerText || ''));
            if (done) break;
          }
          clicks += steps;
          await sleep(r(1800, 3800));
        } else {
          const plan = Math.random();
          const bounce = plan < 0.25;
          const depth = bounce ? 1 : (plan < 0.85 ? r(2, 3) : r(3, 5));
          const doClick = Math.random() < 0.55;

          if (ref && Math.random() < 0.35) {
            try {
              await p.goto(ref, { waitUntil: 'domcontentloaded', timeout: 15000 });
              await sleep(r(1500, 3200));
            } catch (e) {}
          }

          for (let d = 0; d < depth; d++) {
            try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 20000, referer: ref || undefined }); } catch (e) {}
            pages++;
            let fa0 = await H.forceAds(p); viewable += fa0.ms; ads += fa0.n;

            if (bounce) { await sleep(r(5000, 9000)); break; }

            for (let a = r(3, 6); a > 0; a--) {
              const until = Date.now() + r(DMIN, DMAX) * 1000;
              while (Date.now() < until) {
                await H.moveTo(p, r(50, 360), r(250, 720));
                if (Math.random() < 0.65) await H.scrollBy(p, r(180, 900));
                if (doClick && Math.random() < 0.22) {
                  const before = (await ctx.pages()).length;
                  await H.tap(p, r(70, 340), r(280, 640));
                  clicks++;
                  await sleep(900);
                  if ((await ctx.pages()).length > before) { popups++; await sleep(r(3200, 5000)); }
                }
                if (Math.random() < 0.2) { let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n; }
                await H.sleep(r(800, 2000));
              }
            }

            const cands = await p.evaluate(() => {
              const out = [];
              document.querySelectorAll('a[href]').forEach(a => {
                try {
                  const u = new URL(a.href, location.href);
                  if (u.origin !== location.origin) return;
                  const b = a.getBoundingClientRect();
                  if (b.width < 40 || b.height < 16) return;
                  out.push({ x: b.x + b.width / 2, y: b.top + window.scrollY });
                } catch (e) {}
              });
              return out;
            });
            if (!cands.length) break;
            const c = cands[r(0, cands.length - 1)];
            await p.evaluate(y => window.scrollTo(0, Math.max(0, y - 300)), c.y);
            await sleep(r(350, 1000));
            await Promise.all([
              p.waitForNavigation({ timeout: 9000 }).catch(() => {}),
              H.tap(p, c.x, c.y)
            ]);
            url = p.url();
            await sleep(r(1200, 3200));
          }
        }

        const ip = await p.evaluate(() => fetch('https://api64.ipify.org').then(x => x.text()).catch(() => ''));
        fs.appendFileSync(DIR + '/log.jsonl', JSON.stringify({
          t: Date.now(), ns, k, type: pick.type, ip, pages, clicks, popups, ads, viewable,
          secs: Math.round((Date.now() - t0) / 1000), ref: !!ref,
          invalid: viewable < 1200 || pages < 1 || ads === 0
        }) + '\n');

        try { fs.writeFileSync(jarFile, JSON.stringify(await ctx.cookies())); } catch (e) {}
        await ctx.close();
        await sleep(r(500, 2000));
      } catch (e) {
        fs.appendFileSync(DIR + '/log.jsonl',
          JSON.stringify({ t: Date.now(), ns, k, err: String(e.message).slice(0, 90) }) + '\n');
        try { if (ctx) await ctx.close(); } catch (e2) {}
        await sleep(3000);
      }
    }
  }

  for (let k = 0; k < PAR; k++) {
    session(k);
    await sleep(1200);
  }
})();
EOF

echo "== syntax check =="
node --check app/src/main/assets/worker.js
node --check app/src/main/assets/human.js
node --check app/src/main/assets/profiles.js || true
bash -n app/src/main/assets/runner.sh
bash -n app/src/main/assets/check_env.sh
echo "SYNTAX OK"

sed -i 's/versionCode = [0-9]*/versionCode = 7/; s/versionName = "[^"]*"/versionName = "3.4"/' app/build.gradle.kts

git add -A
git commit -qm "v3.4: real UI, live log, pause fix, env-check fix, ads metric, fgs type, boot"
git push
echo "PUSH DONE"
