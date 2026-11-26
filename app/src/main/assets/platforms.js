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
