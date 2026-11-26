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
