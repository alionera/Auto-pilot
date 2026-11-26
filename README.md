# SwarmGrid v3.1
Root traffic engine. Android 12+, Magisk. APK GitHub Actions se build hota hai.

Link types:
- https://...   = apni site (ads)
- L|https://... = shortener link (steps khud poore honge)
- S|https://... = smartlink
- D|https://... = direct link

Steps: Actions -> build -> Run workflow -> artifact download -> install -> Magisk root -> env check -> links -> Start

Requirements: nodejs, iproute2, gawk, chromium in Termux. Mobile data only (IPv6 /64 chahiye).
