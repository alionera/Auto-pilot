const DEVICES = [
  { ua:'Mozilla/5.0 (Linux; Android 14; TECNO LH8n) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    w:393, h:851, dpr:2.75, cores:8, gl:['Qualcomm','Adreno (TM) 642L'], tz:'Asia/Kolkata', lang:'en-IN', plat:'Linux armv8l' },
  { ua:'Mozilla/5.0 (Linux; Android 13; SM-A536E) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/119.0.0.0 Mobile Safari/537.36',
    w:412, h:915, dpr:2.625, cores:8, gl:['ARM','Mali-G68'], tz:'Asia/Kolkata', lang:'en-IN', plat:'Linux armv8l' },
  { ua:'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    w:412, h:892, dpr:2.625, cores:8, gl:['Qualcomm','Adreno (TM) 730'], tz:'Asia/Kolkata', lang:'en-IN', plat:'Linux armv8l' },
  { ua:'Mozilla/5.0 (Linux; Android 12; Redmi Note 11) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/118.0.0.0 Mobile Safari/537.36',
    w:360, h:800, dpr:2, cores:8, gl:['Qualcomm','Adreno (TM) 610'], tz:'Asia/Kolkata', lang:'en-IN', plat:'Linux armv8l' },
  { ua:'Mozilla/5.0 (Linux; Android 13; SM-M135F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    w:360, h:780, dpr:3, cores:8, gl:['ARM','Mali-G52'], tz:'Asia/Kolkata', lang:'en-IN', plat:'Linux armv8l' }
];
module.exports = ns => DEVICES[Math.abs(+ns) % DEVICES.length];
