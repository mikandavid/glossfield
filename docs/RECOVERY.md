# What changes, and how to recover

The normal exit is **orb → Restore Mac…** or `./glossfield uninstall` in the checkout. The former leaves the bundle available, the latter removes it. Re-cloning the repo is sufficient if you lost your checkout. Neither requires sudo.

| Location | Purpose |
| --- | --- |
| `~/Applications/Glossfield.app` | Native executable, audio helper, wallpapers and restore utility |
| `~/Library/LaunchAgents/io.github.glossfield.desktop.plist` | Login startup for this user, interactive Aqua session only |
| `~/Library/Application Support/Glossfield/dock.json` | Prior values of `orientation`, `tilesize`, `autohide`, `magnification`; null means unset |
| `PreviousWallpaper.plist` in the same folder | Previous and applied wallpaper URLs and display ID, never a copy of your photo |
| `Icons/`, `Local/`, `Classic/`, `Wallpapers/` | Installed public library, overrides, optional external assets, personal backgrounds |
| `weather.json`, `forecast.json`, `identity`, `Glossfield.log` | Optional forecast settings/cache, signing identity name or hash (not a key), local startup errors |
| `io.github.glossfield.desktop` in user defaults | View preferences; not deleted by uninstall |

If the bar blocks access, open Terminal via Spotlight and stop just this job:

```sh
launchctl bootout "gui/$(id -u)/io.github.glossfield.desktop"
```

Then use `./glossfield uninstall` to undo settings and prevent login startup. If Terminal reports no service, continue with uninstall. Check the original monitor and Space before restoring: macOS can keep separate pictures on different Spaces. A change to a different wallpaper is respected. Select the original manually if the photo moved, a display was disconnected or a dynamic wallpaper needs reactivating. For a manual Dock reset, use System Settings → Desktop & Dock and the four values from `dock.json`; never delete your whole Dock domain.

Reinstallation keeps the saved state and local icons. For a full reset after successful uninstall, review those files and remove only the Glossfield data you no longer want. Never send these files, your launch job or your complete logs in a public issue.
