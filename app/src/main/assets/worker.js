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

        let viewable = 0, pages = 0, clicks = 0, popups = 0;
        const t0 = Date.now();
        let url = pick.url;

        if (pick.type === 'direct') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sleep(r(1500, 2500));
          viewable += await H.forceAds(p);
          await sleep(r(3000, 7000));
          if (Math.random() < 0.4) { await H.tapBiggest(p); clicks++; }
          await sleep(r(3000, 6000));
        } else if (pick.type === 'smart') {
          try { await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 25000, referer: ref || undefined }); } catch (e) {}
          pages++;
          await sleep(r(1200, 2600));
          viewable += await H.forceAds(p);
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
            viewable += await H.forceAds(p);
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
            viewable += await H.forceAds(p);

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
                if (Math.random() < 0.2) viewable += await H.forceAds(p);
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
          t: Date.now(), ns, k, type: pick.type, ip, pages, clicks, popups, viewable,
          secs: Math.round((Date.now() - t0) / 1000), ref: !!ref,
          invalid: viewable < 1200 || pages < 1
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
