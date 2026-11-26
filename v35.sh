#!/data/data/com.termux/files/usr/bin/bash
set -e
cd "$HOME/Auto-pilot"

echo "== node + packages =="
yes | pkg upgrade -y >/dev/null 2>&1 || true
pkg install -y --reinstall libc++ nodejs-lts >/dev/null 2>&1 || true
node -v || { echo "NODE BROKEN: pkg uninstall nodejs && pkg install nodejs-lts"; exit 1; }
pkg install -y x11-repo >/dev/null 2>&1 || true
pkg update -y >/dev/null 2>&1 || true
pkg install -y chromium iproute2 gawk curl >/dev/null 2>&1 || true
chromium-browser --version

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

        <service android:name=".Engine" android:exported="false" android:foregroundServiceType="dataSync" />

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
        val n = (Shell.memMb() / 700).coerceIn(2, 16)
        c.startForegroundService(Intent(c, Engine::class.java)
            .putExtra("action", "start").putExtra("n", n)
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
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nTICKS_MIN=3\nTICKS_MAX=5\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            3 -> "N=$n\nPAR=$par\nDWELL_MIN=5\nDWELL_MAX=9\nTICKS_MIN=2\nTICKS_MAX=3\nMAX_TEMP=50\nDUTY_OFF=6\nMODE=rush\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        }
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

echo "== platforms =="
cat > app/src/main/assets/platforms.js <<'EOF'
const GENERIC = /continue|get ?link|click here|proceed|verify|skip ad|next|unlock|access|download/i;

const SHORT = [
  { h: ['linkshortx.in', 'shrinkme.io', 'shrtfly.com', 'shrinkearn.com', 'fc.lc', 'clk.sh', 'cuty.io', 'shortun.com', 'exe.io', 'gplinks.in', 'clicksfly.com'],
    stepRe: GENERIC, maxSteps: 6, stepWait: [1600, 3200], pre: [1800, 3400], post: [1800, 3800], captcha: true, adHold: [600, 1200] },
  { h: ['ouo.io'],
    stepRe: /continue|get ?link|i am human|click here/i, maxSteps: 5, stepWait: [2200, 4200], pre: [2200, 4000], post: [2000, 4000], captcha: true, adHold: [800, 1600] },
  { h: ['linkvertise.com', 'link-to.net'],
    stepRe: /continue|get ?link|access|proceed|unlock|free access/i, maxSteps: 5, stepWait: [3000, 5500], pre: [2600, 4600], post: [2200, 4200], captcha: false, adHold: [1200, 2200] },
  { h: ['lootlabs.com', 'loot-link.com', 'lootlinks.co'],
    stepRe: /continue|unlock|get ?link|access|verify/i, maxSteps: 5, stepWait: [3200, 6000], pre: [2800, 5000], post: [2400, 4400], captcha: true, adHold: [1400, 2400] }
];

const DIRECT = [
  { h: ['monetag.com'], cta: true, hold: [3000, 7000], adHold: [1500, 2600] },
  { h: ['adsterra.com'], cta: true, hold: [3000, 6000], adHold: [1400, 2400] },
  { h: ['propellerads.com', 'propellerads.net'], cta: true, hold: [3200, 6800], adHold: [1600, 2800] }
];

const SITE = [
  { h: ['adsense.google.com', 'admanager.google.com', 'media.net', 'ezoic.com', 'pubfuture.com'] }
];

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
  if (d) return Object.assign({ kind: 'direct', cta: true, hold: [3000, 6000], adHold: [1200, 2200] }, d);
  if (match(SITE, url)) return { kind: 'site', adHeavy: true };
  return { kind: 'generic' };
}

module.exports = { forUrl, GENERIC };
EOF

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
      const sel = 'iframe[src*="ad"], iframe[id*="ad"], iframe[src*="monetag"], iframe[src*="adsterra"], iframe[src*="popads"], iframe[src*="hilltop"], iframe[src*="propeller"], ins.adsbygoogle, div[id*="ad-"], div[class*="ads"], div[data-ad-slot]';
      return [...document.querySelectorAll(sel)].map(e => {
        const r = e.getBoundingClientRect();
        return { y: r.top + window.scrollY, h: r.height, w: r.width };
      }).filter(b => b.h > 40 && b.w > 100);
    });
  } catch (e) {}
  let ms = 0;
  for (const b of boxes.slice(0, 3)) {
    try { await page.evaluate(y => window.scrollTo(0, Math.max(0, y - 100)), b.y); } catch (e) {}
    const hold = r(1250, 2400);
    ms += hold;
    await sleep(hold);
  }
  return { ms, n: boxes.length };
}

async function readPause(page) {
  const p = Math.random();
  await sleep(p < 0.2 ? r(400, 900) : p < 0.82 ? r(1200, 3200) : r(4000, 7000));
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
    for (const e of [...document.querySelectorAll('a, button, [role="button"], .btn, div[onclick]')]) {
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
    for (const e of [...document.querySelectorAll('a, button, [role="button"], input[type="submit"], .btn, div[onclick]')]) {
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

echo "== worker =="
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
if (!ident) {
  ident = { idx: Math.abs(+ns) % 8, born: Date.now() };
  fs.writeFileSync(identFile, JSON.stringify(ident));
}
const P = PROF(ident.idx);
const SEED = ident.idx * 7919 + (+ns) * 131;

let CV = '130';
try { CV = (execSync('chromium-browser --version').toString().match(/(\d+)\.\d+\.\d+\.\d+/) || [, '130'])[1]; } catch (e) {}
P.ua = 'Mozilla/5.0 (Linux; Android ' + P.android + '; ' + P.model + ') AppleWebKit/537.36 (KHTML, like Gecko) Chrome/' + CV + '.0.0.0 Mobile Safari/537.36';

const env = Object.fromEntries(
  fs.readFileSync(DIR + '/sg.env', 'utf8').trim().split('\n').map(l => l.split('=')));
const DMIN = +env.DWELL_MIN || 8, DMAX = +env.DWELL_MAX || 14;
const TMIN = +env.TICKS_MIN || 3, TMAX = +env.TICKS_MAX || 6;
const PAR = Math.max(1, Math.min(3, +env.PAR || 1));
const RUSH = (env.MODE || '') === 'rush';
const K = RUSH ? 0.62 : 1;
const sl = (a, b) => sleep(Math.round(r(a, b) * K));

const SEARCHES = ['best recharge plan', 'sarkari yojana list', 'cricket score aaj', 'free wallpaper hd', 'online form kaise bhare'];

async function launch() {
  return puppeteer.launch({
    executablePath: process.env.CHROME, headless: 'new',
    userDataDir: '/data/local/tmp/sg_ud_' + ns,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage',
      '--disable-gpu', '--disable-software-rasterizer', '--disable-extensions',
      '--memory-pressure-off', '--disable-background-timer-throttling',
      '--disable-renderer-backgrounding', '--disable-blink-features=AutomationControlled',
      '--window-size=' + P.w + ',' + P.h, '--lang=' + P.lang, '--accept-lang=' + P.lang]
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
            try {
              const c = this.getContext('2d');
              if (c) { c.fillStyle = 'rgba(' + (SEED % 255) + ',0,0,0.01)'; c.fillRect(0, 0, 1, 1); }
            } catch (e) {}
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
        const ref = Math.random() < 0.5 ? null
          : (Math.random() < 0.7
              ? 'https://www.google.co.in/search?q=' + encodeURIComponent(SEARCHES[r(0, 4)])
              : 'https://www.facebook.com/');

        let viewable = 0, pages = 0, clicks = 0, popups = 0, ads = 0;
        const t0 = Date.now();
        let url = pick.url;

        if (pick.type === 'direct') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sl(1400, 2400);
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          const hd = (pf.adHold || [1200, 2200]);
          await sleep(r(hd[0], hd[1]));
          if (Math.random() < 0.4) { await H.tapBiggest(p); clicks++; }
          await sl(2600, 5200);
        } else if (pick.type === 'smart') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sl(1100, 2200);
          let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
          const before = (await ctx.pages()).length;
          if (await H.tapBiggest(p)) clicks++;
          await sl(900, 1800);
          if ((await ctx.pages()).length > before) { popups++; await sl(2600, 4400); }
          await sl(2200, 5200);
        } else if (pick.type === 'short') {
          const pre = pf.pre || [1800, 3400], post = pf.post || [1800, 3600];
          const maxSteps = pf.maxSteps || 6, sw = pf.stepWait || [1600, 3200];
          const stepRe = pf.stepRe || PLAT.GENERIC;
          const adHold = pf.adHold || [600, 1200];
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sl(pre[0], pre[1]);
          let steps = 0;
          for (let s = 0; s < maxSteps; s++) {
            let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n;
            await sleep(r(adHold[0], adHold[1]));
            const before = (await ctx.pages()).length;
            let hit = await H.tapByText(p, stepRe);
            if (!hit && pf.captcha) hit = await H.tapCaptcha(p);
            if (!hit) hit = await H.tapByText(p, PLAT.GENERIC);
            if (!hit) { await sl(1200, 2600); continue; }
            steps++;
            await sleep(r(sw[0], sw[1]));
            if ((await ctx.pages()).length > before) { popups++; await sl(2400, 4200); }
            let done = false;
            try { done = await p.evaluate(() => /final link|destination|you may now|open link|link ready|success/i.test(document.body.innerText || '')); } catch (e) {}
            if (done) break;
          }
          clicks += steps;
          await sl(post[0], post[1]);
        } else {
          const plan = Math.random();
          const bounce = plan < 0.25;
          const depth = bounce ? 1 : (RUSH ? r(1, 2) : (plan < 0.85 ? r(2, 3) : r(3, 5)));
          const doClick = Math.random() < 0.55;

          if (ref && Math.random() < 0.3) {
            try { await p.goto(ref, { waitUntil: 'domcontentloaded', timeout: 15000 }); await sl(1200, 2600); } catch (e) {}
          }

          for (let d = 0; d < depth; d++) {
            try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 20000, referer: ref || undefined }); } catch (e) {}
            pages++;
            let fa0 = await H.forceAds(p); viewable += fa0.ms; ads += fa0.n;
            if (pf.adHeavy) { await sl(1200, 2200); let fb = await H.forceAds(p); viewable += fb.ms; ads += fb.n; }

            if (bounce) { await sl(4000, 7000); break; }

            for (let a = r(TMIN, TMAX); a > 0; a--) {
              const until = Date.now() + r(DMIN, DMAX) * 1000;
              while (Date.now() < until) {
                await H.moveTo(p, r(50, 360), r(250, 720));
                if (Math.random() < 0.65) await H.scrollBy(p, r(180, 900));
                if (doClick && Math.random() < 0.22) {
                  const before = (await ctx.pages()).length;
                  await H.tap(p, r(70, 340), r(280, 640));
                  clicks++;
                  await sleep(900);
                  if ((await ctx.pages()).length > before) { popups++; await sl(2800, 4400); }
                }
                if (Math.random() < 0.2) { let fa = await H.forceAds(p); viewable += fa.ms; ads += fa.n; }
                await sleep(r(700, 1600));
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
                    out.push({ x: b.x + b.width / 2, y: b.top + window.scrollY });
                  } catch (e) {}
                });
                return out;
              });
            } catch (e) {}
            if (!cands.length) break;
            const c = cands[r(0, cands.length - 1)];
            await p.evaluate(y => window.scrollTo(0, Math.max(0, y - 300)), c.y);
            await sleep(r(300, 900));
            await Promise.all([
              p.waitForNavigation({ timeout: 9000 }).catch(() => {}),
              H.tap(p, c.x, c.y)
            ]);
            url = p.url();
            await sl(1000, 2600);
          }
        }

        let ip = '';
        try { ip = await p.evaluate(() => fetch('https://api64.ipify.org').then(x => x.text()).catch(() => '')); } catch (e) {}
        fs.appendFileSync(DIR + '/log.jsonl', JSON.stringify({
          t: Date.now(), ns, k, type: pick.type, kind: pf.kind, ip, pages, clicks, popups, ads, viewable,
          secs: Math.round((Date.now() - t0) / 1000), ref: !!ref,
          invalid: viewable < 1200 || pages < 1 || ads === 0
        }) + '\n');

        try { fs.writeFileSync(jarFile, JSON.stringify(await ctx.cookies())); } catch (e) {}
        await ctx.close();
        await sl(400, 1600);
      } catch (e) {
        fs.appendFileSync(DIR + '/log.jsonl',
          JSON.stringify({ t: Date.now(), ns, k, err: String(e.message).slice(0, 90) }) + '\n');
        try { if (ctx) await ctx.close(); } catch (e2) {}
        await sleep(3000);
      }
    }
  }

  for (let k = 0; k < PAR; k++) { session(k); await sleep(1200); }
})();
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
V6=$(ip -6 addr show dev "${IF:-lo}" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+' | head -1 | cut -d' ' -f2)
echo "IPV6: ${V6:-NONE}"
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
export CHROME=$(command -v chromium)
[ -z "$CHROME" ] && { echo "chromium missing"; exit 1; }

CORES=$(nproc)
BIG=$(( CORES > 4 ? CORES - 4 : 0 ))
BIGSET="$BIG-$((CORES-1))"
echo "chrome=$CHROME n=$N par=$PAR cores=$CORES set=$BIGSET mode=$MODE"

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
  if [ "${FREE:-999}" -lt 260 ]; then
    echo "$(date +%T) RAM ${FREE}MB — spawn ruka"
    sleep 20; continue
  fi
  for i in $(seq 1 "$N"); do
    pgrep -f "worker.js $i\$" >/dev/null || spawn "$i"
  done
  sleep $((RANDOM % 6 + 4))
done
EOF

echo "== UI =="
cat > app/src/main/java/ai/venice/swarmgrid/MainActivity.kt <<'KOT'
package ai.venice.swarmgrid

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.widget.*
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {

    private val BG = 0xFF05090C.toInt()
    private val PANEL = 0xFF08141B.toInt()
    private val STROKE = 0x332FE9D6
    private val ACCENT = 0xFF2FE9D6.toInt()
    private val ACCENT2 = 0xFF12A899.toInt()
    private val TEXT = 0xFFE6FBFA.toInt()
    private val MUTED = 0xFF6E8B92.toInt()
    private val WARN = 0xFFFFB020.toInt()
    private val OK = 0xFF2BE08A.toInt()
    private val BAD = 0xFFFF5C5C.toInt()

    private lateinit var links: EditText
    private lateinit var nVal: SeekBar
    private lateinit var nLabel: TextView
    private lateinit var parSwitch: Switch
    private lateinit var mode: Spinner
    private lateinit var modeHint: TextView
    private lateinit var ramLine: TextView
    private lateinit var logView: TextView
    private lateinit var strip: TextView
    private lateinit var readyChip: TextView
    private lateinit var diag: LinearLayout
    private lateinit var diagText: TextView
    private lateinit var pages: FrameLayout
    private lateinit var dash: LinearLayout
    private lateinit var actPage: LinearLayout
    private lateinit var setPage: LinearLayout
    private lateinit var actLog: TextView
    private lateinit var stats: TextView
    private lateinit var supportField: EditText
    private lateinit var pauseBtn: TextView
    private lateinit var instTile: TextView
    private lateinit var parTile: TextView
    private lateinit var modeTile: TextView
    private lateinit var rootTile: TextView
    private val ui = Handler(Looper.getMainLooper())
    private var page = 0
    private var tick = 0

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun box(fill: Int, radius: Int, stroke: Int = 0, sw: Int = 0) = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(radius).toFloat()
        setColor(fill)
        if (sw > 0) setStroke(dp(sw), stroke)
    }

    private fun txt(t: String, size: Float = 13f, color: Int = TEXT, bold: Boolean = false) =
        TextView(this).apply {
            text = t; textSize = size; setTextColor(color); gravity = Gravity.CENTER_VERTICAL
            if (bold) setTypeface(Typeface.DEFAULT_BOLD)
        }

    private fun card(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = box(PANEL, 18, STROKE, 1)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) }
    }

    private fun row(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
    }

    private fun btn(t: String, primary: Boolean, color: Int = ACCENT): TextView =
        txt(t, 14f, if (primary) 0xFF04211E.toInt() else TEXT, true).apply {
            gravity = Gravity.CENTER
            background = if (primary)
                GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, intArrayOf(ACCENT, ACCENT2))
                    .apply { cornerRadius = dp(26).toFloat() }
            else box(0xFF0C1A21.toInt(), 26, STROKE, 1)
            setPadding(dp(16), dp(14), dp(16), dp(14))
            isClickable = true; isFocusable = true
        }

    private fun tile(icon: String, caption: String, color: Int): LinearLayout {
        val t = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            background = box(PANEL, 16, STROKE, 1)
            setPadding(dp(2), dp(12), dp(2), dp(12))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
        }
        t.addView(txt(icon, 17f, color).apply { gravity = Gravity.CENTER })
        val v = txt("—", 17f, TEXT, true).apply { gravity = Gravity.CENTER }
        t.addView(v)
        t.addView(txt(caption, 10f, MUTED).apply { gravity = Gravity.CENTER })
        t.tag = v
        return t
    }

    private fun val_(t: LinearLayout): TextView = t.tag as TextView

    private fun send(action: String, start: Boolean = false) {
        val i = Intent(this, Engine::class.java).putExtra("action", action)
        if (start) {
            i.putExtra("n", nVal.progress + 4)
            i.putExtra("mode", mode.selectedItemPosition)
            i.putExtra("par", if (parSwitch.isChecked) 2 else 1)
        }
        startForegroundService(i)
    }

    private fun dir() = Shell.dir(this)
    private fun maxN() = (Shell.memMb() / 700).coerceIn(2, 16)

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        Shell.install(this)
        window.statusBarColor = BG
        window.navigationBarColor = BG
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(BG)
            setPadding(dp(14), dp(10), dp(14), dp(6))
        }
        root.addView(header())
        pages = FrameLayout(this).apply { layoutParams = LinearLayout.LayoutParams(-1, 0, 1f) }
        dash = buildDashboard()
        actPage = buildActivity()
        setPage = buildSettings()
        pages.addView(dash, FrameLayout.LayoutParams(-1, -2))
        pages.addView(actPage, FrameLayout.LayoutParams(-1, -2))
        pages.addView(setPage, FrameLayout.LayoutParams(-1, -2))
        actPage.visibility = View.GONE
        setPage.visibility = View.GONE
        root.addView(ScrollView(this).apply { isFillViewport = true; addView(pages) })
        root.addView(nav())
        setContentView(root)

        refreshReady()
        ui.postDelayed(object : Runnable {
            override fun run() { loop(); ui.postDelayed(this, 1500) }
        }, 600)
    }

    private fun header(): LinearLayout {
        val h = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(4), dp(6), dp(4), dp(12))
        }
        h.addView(ImageView(this).apply {
            setImageResource(R.drawable.ic_hood)
            layoutParams = LinearLayout.LayoutParams(dp(46), dp(46))
        })
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(10) }
        }
        col.addView(txt("SwarmGrid", 22f, TEXT, true))
        col.addView(txt("POWER · CONTROL · TRAFFIC", 9f, MUTED))
        h.addView(col)
        readyChip = txt("● CHECK", 11f, MUTED, true).apply {
            background = box(0x22000000, 20, MUTED, 1)
            setPadding(dp(12), dp(6), dp(12), dp(6)); gravity = Gravity.CENTER
        }
        h.addView(readyChip)
        return h
    }

    private fun buildDashboard(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val target = card()
        val th = row().apply { gravity = Gravity.CENTER_VERTICAL }
        th.addView(txt("◎  TARGET CONNECTION", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        th.addView(btn("Paste", false).apply {
            textSize = 12f; setPadding(dp(12), dp(7), dp(12), dp(7))
            setOnClickListener {
                val cm = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
                val c = cm.primaryClip?.getItemAt(0)?.text?.toString()
                if (c.isNullOrBlank()) toast("clipboard khali hai") else { links.setText(c); toast("paste ho gaya") }
            }
        })
        target.addView(th)
        links = EditText(this).apply {
            minLines = 3; textSize = 13f; setTextColor(TEXT); setHintTextColor(MUTED)
            hint = "https://tumhari-site.com/page\nL|https://shortener-link\nS|https://smartlink"
            setBackground(box(0xFF061016.toInt(), 12, STROKE, 1))
            setPadding(dp(12), dp(10), dp(12), dp(10))
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
            val f = File(dir(), "links.txt")
            if (f.exists()) setText(f.readText().trim())
        }
        target.addView(links)
        target.addView(txt("https:// = site · L| = shortener · S| = smartlink · D| = direct",
            10f, MUTED).apply { setPadding(0, dp(8), 0, 0) })
        p.addView(target)

        val tiles = row()
        val t1 = tile("▸", "Running", ACCENT); val t2 = tile("≣", "Parallel", ACCENT)
        val t3 = tile("⚡", "Mode", ACCENT); val t4 = tile("◈", "Root", WARN)
        tiles.addView(t1); tiles.addView(t2); tiles.addView(t3); tiles.addView(t4)
        p.addView(tiles)
        instTile = val_(t1); parTile = val_(t2); modeTile = val_(t3); rootTile = val_(t4)
        parTile.text = "1"

        val cfg = card()
        cfg.addView(txt("⚙  CONFIGURATION", 12f, ACCENT, true))
        ramLine = txt("RAM — · recommend N —", 10f, MUTED).apply { setPadding(0, dp(6), 0, 0) }
        cfg.addView(ramLine)

        val presets = row().apply { topMargin = dp(10) }
        presets.addView(btn("SAFE", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(4, 0, false) }
        })
        presets.addView(btn("BALANCED", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(6, 1, true) }
        })
        presets.addView(btn("MAX", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(maxN().coerceAtMost(10), 2, true) }
        })
        presets.addView(btn("RUSH", true).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnClickListener { preset(maxN(), 3, true) }
        })
        cfg.addView(presets)

        val nr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(10), 0, 0) }
        nLabel = txt("Instances: 6", 13f, TEXT)
        nr.addView(nLabel, LinearLayout.LayoutParams(0, -2, 1f))
        nr.addView(btn("−", false).apply {
            textSize = 16f; setPadding(dp(14), dp(4), dp(14), dp(4))
            setOnClickListener { if (nVal.progress > 0) nVal.progress -= 1 }
        })
        nr.addView(btn("+", false).apply {
            textSize = 16f; setPadding(dp(14), dp(4), dp(14), dp(4))
            setOnClickListener { if (nVal.progress < nVal.max) nVal.progress += 1 }
        })
        cfg.addView(nr)
        nVal = SeekBar(this).apply {
            max = 12; progress = 2
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, v: Int, f: Boolean) { nLabel.text = "Instances: ${v + 4}" }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        cfg.addView(nVal)

        val mr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(4), 0, 0) }
        mr.addView(txt("Mode:", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        mode = Spinner(this).apply {
            adapter = ArrayAdapter(this@MainActivity, android.R.layout.simple_spinner_dropdown_item,
                arrayOf("NORMAL", "TURBO", "BURST", "RUSH"))
            setSelection(2)
            background = box(0xFF061016.toInt(), 10, STROKE, 1)
            layoutParams = LinearLayout.LayoutParams(dp(150), -2)
        }
        mr.addView(mode)
        cfg.addView(mr)
        modeHint = txt("", 10f, MUTED).apply { setPadding(0, dp(6), 0, 0) }
        cfg.addView(modeHint)
        mode.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(a: AdapterView<*>?, v: View?, pos: Int, id: Long) {
                modeHint.text = when (pos) {
                    0 -> "25-60s · 42°C · ~700/hr"
                    1 -> "12-25s · 46°C · ~1200/hr"
                    2 -> "8-14s · 48°C · ~2000/hr"
                    else -> "5-9s · 50°C · ~2500-3000/hr · fan chahiye"
                }
                modeTile.text = arrayOf("NORMAL", "TURBO", "BURST", "RUSH")[pos]
            }
            override fun onNothingSelected(a: AdapterView<*>?) {}
        }

        val pr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(10), 0, 0) }
        pr.addView(txt("Parallel Tabs (PAR=2)", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        parSwitch = Switch(this).apply { isChecked = true }
        parSwitch.setOnCheckedChangeListener { _, on -> parTile.text = if (on) "2" else "1" }
        pr.addView(parSwitch)
        cfg.addView(pr)
        p.addView(cfg)

        p.addView(btn("▶  AUTOPILOT START", true).apply {
            textSize = 16f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
            setOnClickListener {
                if (!Shell.hasRoot()) { toast("pehle root grant karo"); return@setOnClickListener }
                if (links.text.toString().isBlank()) { toast("links daalo"); return@setOnClickListener }
                File(dir(), "links.txt").writeText(links.text.toString().trim())
                File(dir(), "paused").delete()
                send("start", true)
            }
        })

        val ctl = row()
        ctl.addView(btn("■  STOP", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { stopService(Intent(this@MainActivity, Engine::class.java)) }
        })
        pauseBtn = btn("‖  PAUSE", false)
        pauseBtn.layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
        pauseBtn.setOnClickListener {
            if (File(dir(), "paused").exists()) { send("resume"); File(dir(), "paused").delete() }
            else { send("pause"); File(dir(), "paused").writeText("1") }
        }
        ctl.addView(pauseBtn)
        ctl.addView(btn("↻  RESET", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnClickListener {
                AlertDialog.Builder(this@MainActivity).setTitle("RESET")
                    .setMessage("Workers, chromium, netns, logs, cookies saaf honge. Links rahenge.")
                    .setPositiveButton("Kar do") { _, _ ->
                        send("reset"); File(dir(), "paused").delete(); logView.text = "reset bheja gaya"
                    }
                    .setNegativeButton("Ruko", null).show()
            }
        })
        p.addView(ctl)

        strip = txt("—", 11f, MUTED).apply {
            background = box(0xFF061016.toInt(), 10, STROKE, 1)
            setPadding(dp(12), dp(8), dp(12), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
        }
        p.addView(strip)

        val lg = card()
        val lh = row().apply { gravity = Gravity.CENTER_VERTICAL }
        lh.addView(txt("›_  SYSTEM LOGS", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        lh.addView(btn("Copy", false).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener {
                (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager)
                    .setPrimaryClip(ClipData.newPlainText("log", logView.text))
                toast("copy ho gaya")
            }
        })
        lg.addView(lh)
        logView = txt("engine band hai — START dabao", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF040C11.toInt(), 10)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setTextIsSelectable(true)
        }
        lg.addView(logView)
        p.addView(lg)

        diag = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            background = box(0x1AFFB020, 16, WARN, 1)
            setPadding(dp(14), dp(12), dp(14), dp(12))
        }
        diag.addView(txt("⚠", 16f, WARN).apply { setPadding(0, 0, dp(10), 0) })
        diagText = txt("Root chahiye. Magisk → Superuser → SwarmGrid ON.", 11f, 0xFFF6DDAF.toInt())
        diagText.layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        diag.addView(diagText)
        diag.addView(btn("Fix", false, WARN).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener { refreshReady(); toast("Magisk → Superuser → SwarmGrid ON") }
        })
        p.addView(diag)
        return p
    }

    private fun preset(n: Int, m: Int, par: Boolean) {
        nVal.progress = (n - 4).coerceIn(0, nVal.max)
        mode.setSelection(m)
        parSwitch.isChecked = par
        toast("preset: N=${nVal.progress + 4} · ${arrayOf("NORMAL", "TURBO", "BURST", "RUSH")[m]} · PAR=${if (par) 2 else 1}")
    }

    private fun buildActivity(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val c = card()
        c.addView(txt("ACTIVITY", 12f, ACCENT, true))
        stats = txt("abhi koi session nahi", 12f, TEXT).apply { setPadding(0, dp(8), 0, dp(8)) }
        c.addView(stats)
        c.addView(btn("Refresh", false).apply { setOnClickListener { refreshActivity() } })
        p.addView(c)
        actLog = txt("", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF040C11.toInt(), 12, STROKE, 1)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            setTextIsSelectable(true)
        }
        p.addView(actLog)
        return p
    }

    private fun platformRow(c: LinearLayout, name: String, tag: String, url: String) {
        c.addView(btn("$name  ·  $tag", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
            setOnClickListener { open(url) }
        })
    }

    private fun buildSettings(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val sp = card()
        sp.addView(txt("♥  PLATFORMS", 12f, ACCENT, true))
        sp.addView(txt("Shortener pe L| lagao. Direct/smart pe D| ya S|. Site pe bina prefix.",
            11f, MUTED).apply { setPadding(0, dp(6), 0, dp(10)) })
        for ((n, u) in listOf(
            "LinkShortX" to "https://linkshortx.in/", "ShrinkMe" to "https://shrinkme.io/",
            "Ouo.io" to "https://ouo.io/", "ShrtFly" to "https://shrtfly.com/",
            "ShrinkEarn" to "https://shrinkearn.com/", "fc.lc" to "https://fc.lc/",
            "GPLinks" to "https://gplinks.in/", "exe.io" to "https://exe.io/",
            "ClicksFly" to "https://clicksfly.com/", "Linkvertise" to "https://linkvertise.com/",
            "LootLabs" to "https://lootlabs.com/", "Cuty.io" to "https://cuty.io/",
            "Shortun" to "https://shortun.com/", "clk.sh" to "https://clk.sh/"
        )) platformRow(sp, n, "L|", u)
        for ((n, u) in listOf(
            "Monetag" to "https://monetag.com/", "Adsterra" to "https://adsterra.com/",
            "PropellerAds" to "https://propellerads.com/"
        )) platformRow(sp, n, "D| / S|", u)
        for ((n, u) in listOf(
            "AdSense" to "https://adsense.google.com/", "Ad Manager" to "https://admanager.google.com/",
            "Media.net" to "https://www.media.net/"
        )) platformRow(sp, n, "site", u)
        p.addView(sp)

        val dn = card()
        dn.addView(txt("★  MY DONATION LINK", 12f, ACCENT, true))
        supportField = EditText(this).apply {
            textSize = 12f; setTextColor(TEXT); setHintTextColor(MUTED); hint = "https://..."
            setBackground(box(0xFF061016.toInt(), 10, STROKE, 1))
            setPadding(dp(12), dp(8), dp(12), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
            setText(getSharedPreferences("sg", 0).getString("support", "") ?: "")
        }
        dn.addView(supportField)
        dn.addView(btn("Save", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setOnClickListener {
                getSharedPreferences("sg", 0).edit().putString("support", supportField.text.toString().trim()).apply()
                toast("save ho gaya")
            }
        })
        p.addView(dn)

        val sys = card()
        sys.addView(txt("⚙  SYSTEM", 12f, ACCENT, true))
        sys.addView(btn("Battery exempt", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10); bottomMargin = dp(8) }
            setOnClickListener {
                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")))
            }
        })
        sys.addView(btn("ROOT + ENV CHECK", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
            setOnClickListener {
                page = 1; show(1)
                actLog.text = Shell.run("bash ${dir().path}/check_env.sh")
                refreshReady()
            }
        })
        sys.addView(btn("Copy Termux setup", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2)
            setOnClickListener {
                (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(
                    ClipData.newPlainText("cmd",
                        "pkg update -y && pkg install -y nodejs iproute2 gawk x11-repo curl && pkg install -y chromium"))
                toast("Termux me paste karo")
            }
        })
        sys.addView(txt("v3.5 · mobile data + IPv6 /64 · WiFi pe IPv4 fallback", 10f, MUTED)
            .apply { setPadding(0, dp(10), 0, 0) })
        p.addView(sys)
        return p
    }

    private fun nav(): LinearLayout {
        val n = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            background = box(PANEL, 20, STROKE, 1)
            setPadding(0, dp(8), 0, dp(8))
        }
        for ((idx, pair) in listOf("⌂" to "Dashboard", "≡" to "Activity", "⚙" to "Settings").withIndex()) {
            val col = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
                isClickable = true
                setOnClickListener { page = idx; show(idx) }
            }
            col.addView(txt(pair.first, 17f, if (idx == 0) ACCENT else MUTED).apply { gravity = Gravity.CENTER })
            col.addView(txt(pair.second, 10f, if (idx == 0) ACCENT else MUTED).apply { gravity = Gravity.CENTER })
            n.addView(col)
        }
        return n
    }

    private fun show(idx: Int) {
        dash.visibility = if (idx == 0) View.VISIBLE else View.GONE
        actPage.visibility = if (idx == 1) View.VISIBLE else View.GONE
        setPage.visibility = if (idx == 2) View.VISIBLE else View.GONE
        if (idx == 1) refreshActivity()
    }

    private fun loop() {
        tick++
        if (tick % 2 == 0) refreshLive()
        if (tick % 4 == 0) refreshReady()
        if (page == 1) refreshActivity()
    }

    private fun tail(f: File, n: Int): List<String> =
        try { if (f.exists()) f.readLines().takeLast(n) else emptyList() } catch (e: Exception) { emptyList() }

    private fun refreshLive() {
        if (!::logView.isInitialized) return
        val d = dir()
        val out = Shell.run("echo w=$(pgrep -f worker.js | wc -l); echo t=$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)")
        var running = 0
        var temp = 0
        for (l in out.lines()) {
            if (l.startsWith("w=")) running = l.drop(2).trim().toIntOrNull() ?: 0
            if (l.startsWith("t=")) temp = (l.drop(2).trim().toIntOrNull() ?: 0) / 1000
        }
        val paused = File(d, "paused").exists()
        instTile.text = if (paused) "0" else "$running"
        instTile.setTextColor(if (paused) WARN else if (running > 0) OK else MUTED)
        pauseBtn.text = if (paused) "▶  RESUME" else "‖  PAUSE"
        val ram = Shell.memMb()
        ramLine.text = "RAM ${ram}MB · recommend N=${maxN()}"
        strip.text = "running: $running · temp: ${if (temp > 0) "$temp°C" else "—"} · " + if (paused) "PAUSED" else "live"

        val runLines = tail(File(d, "run.log"), 12)
        val newest = d.listFiles()?.filter { it.name.startsWith("worker_") }?.maxByOrNull { it.lastModified() }
        val wLines = if (newest != null) tail(newest, 8).map { "[w${newest.name.replace(Regex("[^0-9]"), "")}] " + it.take(110) } else emptyList()
        val all = (runLines + wLines).filter { it.isNotBlank() }.takeLast(16)
        logView.text = if (all.isEmpty()) "engine band hai — START dabao" else all.joinToString("\n")
    }

    private fun refreshReady() {
        val root = Shell.run("id -u").trim() == "0"
        val env = Shell.run("command -v node >/dev/null && echo n; command -v chromium >/dev/null && echo c")
        val hasNode = env.contains("n")
        val hasChrome = env.contains("c")
        if (root && hasNode && hasChrome) {
            readyChip.text = "● READY"
            readyChip.setTextColor(OK)
            readyChip.background = box(0x22000000, 20, OK, 1)
            diag.visibility = View.GONE
            rootTile.text = "ROOT"
            rootTile.setTextColor(OK)
        } else {
            readyChip.text = if (!root) "● NO ROOT" else "● ENV"
            readyChip.setTextColor(WARN)
            readyChip.background = box(0x22000000, 20, WARN, 1)
            diag.visibility = View.VISIBLE
            diagText.text = when {
                !root -> "Root chahiye. Magisk → Superuser → SwarmGrid ON."
                !hasNode || !hasChrome -> "Termux packages missing. Settings → Copy Termux setup."
                else -> "env check karo."
            }
            rootTile.text = if (root) "ROOT" else "NO"
            rootTile.setTextColor(if (root) OK else BAD)
        }
    }

    private fun refreshActivity() {
        val f = File(dir(), "log.jsonl")
        if (!f.exists()) { stats.text = "abhi koi session nahi"; actLog.text = ""; return }
        val lines = tail(f, 400)
        var ok = 0; var bad = 0; var err = 0; var views = 0L; var ads = 0L
        for (l in lines) {
            if (l.contains("\"invalid\":false")) ok++
            if (l.contains("\"invalid\":true")) bad++
            if (l.contains("\"err\":")) err++
            Regex("\"viewable\":(\\d+)").find(l)?.let { views += it.groupValues[1].toLong() }
            Regex("\"ads\":(\\d+)").find(l)?.let { ads += it.groupValues[1].toLong() }
        }
        val done = ok + bad
        stats.text = "sessions: ${lines.size} · ok: $ok · invalid: $bad · err: $err\n" +
            "valid-view: ${views / 1000}s · avg ads: ${if (done > 0) ads / done else 0}"
        actLog.text = lines.takeLast(60).joinToString("\n")
    }

    private fun open(u: String) {
        try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u))) } catch (e: Exception) { toast("browser nahi mila") }
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_SHORT).show()
}
KOT

echo "== syntax =="
node --check app/src/main/assets/worker.js
node --check app/src/main/assets/human.js
node --check app/src/main/assets/platforms.js
bash -n app/src/main/assets/runner.sh
bash -n app/src/main/assets/check_env.sh
echo SYNTAX_OK

sed -i 's/versionCode = [0-9]*/versionCode = 8/; s/versionName = "[^"]*"/versionName = "3.5"/' app/build.gradle.kts
git add -A
git commit -qm "v3.5: RUSH mode, platform profiles (20), identity lock, RAM autotune, mem guard, persistent profiles"
git push
echo PUSH_DONE
