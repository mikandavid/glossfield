# Microsoft icons — optional, not open source

These are **Microsoft Windows XP / Windows 7 icons**, not original Glossfield icons. Windows imagery and wallpapers are © Microsoft and their respective creators. No license for these assets is granted by this repository. Attribution is not permission. Check [Microsoft’s guidance](https://www.microsoft.com/en-us/legal/intellectualproperty/permissions) and your own rights before use. Do not include vendor files in a pull request, app build or release.

Only the [mapping](mapping.json) and [pinned source references](sources.json) live here. Normal setup never contacts these archives. The default Glossfield theme works offline without them.

If you have the necessary rights:

```sh
./glossfield classic --licensed                 # Microsoft icons and optional-theme Start art
./glossfield restart
# Or add the original Bliss and Harmony images to the wallpaper menu as well:
./glossfield classic --licensed --wallpapers
./glossfield restart
```

The importer downloads two pinned GitHub archives (allow about 200 MB of transfer) and individual files over HTTPS. It checks each selected file against its Git blob ID and writes only the selected artwork to `~/Library/Application Support/Glossfield/Classic/`. No vendor binaries are executed. `--wallpapers` adds menu choices, not an automatic wallpaper change. The menu uses the original Glossfield wallpapers too.

- Microsoft Windows 7: [Visnalize/resources](https://github.com/Visnalize/resources/tree/8a76b8b129ef3518eb693e8b9de5c806bbcf1284/icons/win7), 561 ICO files.
- Microsoft Windows XP: [softwarehistorysociety/XPIcons](https://github.com/softwarehistorysociety/XPIcons/tree/3887f20148463a100b2cc6fb053fc620fefd0858/XP), 139 PNGs.
- Start artwork: [TheRealBYK/win7-start-orbs](https://github.com/TheRealBYK/win7-start-orbs/tree/df15b5112613c0034bcd069b58658e02215a617c).
- Windows XP Bliss (Charles O'Rear) and Windows 7 Harmony: [bartekl1/WindowsResources](https://github.com/bartekl1/WindowsResources/tree/21970f48b8f66b4d44742cb30388c1454512d681/Wallpapers).

**Offline legacy import:** `./glossfield classic --licensed --from-zip /path/to/collection.zip --wallpapers`. The legacy ZIP layout is `Art/W7-0.png` through `Art/W7-560.png`, the `Art/XP-*.png` keys in the manifest, `Art/Start_button.svg.png`, and optional `Wallpapers/*.jpg`. Extra PNGs are kept locally. Supply a complete collection, not an arbitrary ZIP of a few apps. For a single icon use `icons add` instead.

`mapping.json` lists candidate keys by app. The first is selected; `useByDefault: false` leaves the included custom illustration in place. Local overrides always win. To return to the default icons use `./glossfield classic --off && ./glossfield restart`. This leaves the local files and wallpaper menu intact. To remove the assets, choose a different wallpaper before deleting the `Classic` folder.
