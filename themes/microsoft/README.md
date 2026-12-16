# Windows artwork · not open source

**The standard install uses the original Windows XP and Windows 7 icons, not recreations.** Microsoft Windows imagery and wallpapers are © Microsoft and the respective creators, including Charles O’Rear (Bliss). App logos and marks belong to their owners. No license for these files is granted by Glossfield’s MIT license. Attribution is not permission. Review [Microsoft’s guidance](https://www.microsoft.com/en-us/legal/intellectualproperty/permissions) and your own rights before use. Do not commit the downloaded artwork or submit vendor icons as new designs.

`./glossfield install` retrieves the artwork directly from the sources below. It checks SHA-256 for individual downloads, and the 700 selected Git blobs against pinned IDs. AppKit renders the icons locally. No vendor executable runs. Allow ~220 MB of downloads on the first install or a theme update. If a source changes, installation stops before the Dock is modified. `./glossfield install --offline` skips these downloads, keeps the wallpaper and uses only available local assets.

## Wallpapers

| Menu | File | Source |
| --- | --- | --- |
| Windows XP · Bliss (default) | 4510 × 3627 | Charles O’Rear / Microsoft, [600 dpi scan](https://archive.org/download/theoriginalfilesofsomewindowswallpapers/bliss%20600dpi.jpg) |
| Windows 7 · Harmony | 1920 × 1200 | Microsoft, [original img0.jpg](https://github.com/bartekl1/WindowsResources/blob/21970f48b8f66b4d44742cb30388c1454512d681/Wallpapers/Windows%207/Desktop/Windows/img0.jpg) |
| Bliss · Nostalgia | 4089 × 2726 | Microsoft Design, [Nostalgic Windows Wallpaper 4K](https://microsoft.design/wp-content/uploads/2025/08/microsoft_nostalgic.zip) |

## Artwork credits

- Microsoft Windows 7 icons via [Visnalize/resources](https://github.com/Visnalize/resources/tree/8a76b8b129ef3518eb693e8b9de5c806bbcf1284/icons/win7), 561 ICOs, including Internet Explorer and Explorer.
- Microsoft Windows XP icons via [softwarehistorysociety/XPIcons](https://github.com/softwarehistorysociety/XPIcons/tree/3887f20148463a100b2cc6fb053fc620fefd0858/XP), 139 PNGs.
- Start button drawings: [TheRealBYK](https://github.com/TheRealBYK/win7-start-orbs/tree/df15b5112613c0034bcd069b58658e02215a617c). Normal, pressed and hover states.
- Microsoft Office Assistant Clippit: resting frame from [quinnjr’s archive](https://github.com/quinnjr/clippy-desktop/tree/eee3e71fc2ad5fcd404c6e878aa453a7b89e0a39/assets/clippy).
- Historic Microsoft Office, Google Chrome, Blender, Python, Audacity and WhatsApp artwork via Wikimedia Commons. [Individual source links and SHA-256 values](artwork.json). The two Windows archives are indexed in [sources.json](sources.json).

## Local controls

[The mapping](mapping.json) connects app IDs and display names to the imported images and the `library:` illustrations. Private overrides take precedence. `./glossfield classic --off && ./glossfield restart` disables the Windows icons without deleting data. `./glossfield classic && ./glossfield restart` enables them again. To remove the files, switch away from the wallpaper before removing `~/Library/Application Support/Glossfield/Classic/`.

For an existing complete personal Aero archive use `./glossfield classic --from-zip /path/to/collection.zip --wallpapers`. The legacy ZIP has `Art/W7-0.png` through `Art/W7-560.png`, `Art/XP-*.png`, `Art/Start_*.svg.png`, extra app icons, and `Wallpapers/*.jpg`. For one icon use `./glossfield icons add` instead.
