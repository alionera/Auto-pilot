# SwarmGrid v2
Root traffic engine. Android 12+, Magisk. APK GitHub Actions se build hota hai.

Link types:
- https://...  = site (ad wala page, browse + scroll + ad view)
- S|https://... = smartlink (CTA click karwayega)
- D|https://... = direct link (seedha offer)

Steps:
1. Actions -> build -> Run workflow -> artifact download
2. APK install, Magisk root grant
3. Termux: pkg update && pkg install nodejs x11-repo curl && pkg install chromium
4. App: ROOT + ENV CHECK -> links -> BURST -> Start
