const DEVICES = [
  { model:'TECNO LH8n',    android:14, w:393, h:851, dpr:2.75, cores:8, mem:6, gl:['Qualcomm','Adreno (TM) 642L'] },
  { model:'SM-A536E',      android:13, w:412, h:915, dpr:2.625,cores:8, mem:6, gl:['ARM','Mali-G68'] },
  { model:'Pixel 7',       android:14, w:412, h:892, dpr:2.625,cores:8, mem:8, gl:['Qualcomm','Adreno (TM) 730'] },
  { model:'Redmi Note 11', android:12, w:360, h:800, dpr:2,    cores:8, mem:4, gl:['Qualcomm','Adreno (TM) 610'] },
  { model:'SM-M135F',      android:13, w:360, h:780, dpr:3,    cores:8, mem:6, gl:['ARM','Mali-G52'] },
  { model:'moto g54 5G',   android:13, w:412, h:915, dpr:2.625,cores:8, mem:8, gl:['Qualcomm','Adreno (TM) 619'] },
  { model:'V2206',         android:13, w:360, h:800, dpr:3,    cores:8, mem:8, gl:['ARM','Mali-G57'] },
  { model:'CPH2477',       android:13, w:393, h:873, dpr:2.75, cores:8, mem:6, gl:['Qualcomm','Adreno (TM) 610'] }
];
const TZ = 'Asia/Kolkata', LANG = 'en-IN', PLAT = 'Linux armv8l';
module.exports = ns => Object.assign({}, DEVICES[Math.abs(+ns) % DEVICES.length], { tz:TZ, lang:LANG, plat:PLAT });
module.exports.TZ = TZ; module.exports.LANG = LANG;
