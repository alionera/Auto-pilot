# SwarmGrid v3.2
Root traffic engine. Android 12+, Magisk. APK GitHub Actions se build hota hai.

Link types:
- https://...   = apni site (ads)
- L|https://... = shortener link (steps khud poore honge)
- S|https://... = smartlink
- D|https://... = direct link

Steps: Actions -> build -> Run workflow -> artifact download -> install -> Magisk root -> env check -> links -> Start

Requirements: nodejs, iproute2, gawk, chromium in Termux. Mobile data only (IPv6 /64 chahiye).

## Support / paise wali sites
- Monetag — https://monetag.com (direct link + smartlink)
- Adsterra — https://adsterra.com (direct link)
- PropellerAds — https://propellerads.com (direct + popunder)

App ke Settings tab me ye links aur apna donation link dono hain.
