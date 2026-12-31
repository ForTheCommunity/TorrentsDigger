# Changelog

## [1.3.2] - 2027-01-01
-  fixed database bug that allowed same torrent to bookmark twice.
- added some animations to UI.
- improved UI/UX.
- improved update available notification.


## [1.3.1] - 2026-12-18
- Switched from pre-built torrent sources to external extensions.
- Add a new app icon across all platforms, including Android adaptive icon and Material You monochrome themed icon support.
- Settings and Cloudflare clearance cookies will not pollute app database.
- Dropped the custom Proxy & DNS feature due to cross-platform WebView compatibility limitations.
- Fixed other issues & bugs.
- Added Developer Mode for easier debugging and issue reporting.

## [1.3.0] - 2026-11-08
- Added new torrent sources: 1337x, TheRARBG, YTS, and SubsPlease (with custom listings).
- Added Source Management settings: enable/disable individual sources and toggle NSFW sources.
- Added dedicated In-App WebView browser for viewing torrent source webpages with option to toggle between in-app browser and external browser.
- Added feature to update default trackers lists directly within the app.
- Improved trackers downloading, caching, and loading mechanism.
- Added feature to reset Cloudflare clearance tokens.
- Improved app update checking mechanism and update dialog.
- UI responsiveness improvements and bug fixes.

## [1.2.9] - 2026-11-01
- added feature to fetch torrent from Clouflare protected sites.
- added feature to copy torrent's information.
- made database import/export easy in all supported platforms.
- added Dark & Amoled themes.
- added feature to copy torrent's information.
- redesigned UI.
- fixed bugs.

## [1.2.8] - 2026-07-14
- Added Feature : Add Torrent Manually.
- Fixed Previous issues.

## [1.2.7] - 2026-07-06
- Added Bookmarks Tagging Feature.
- Added Bookmark Tags Stats.
- Improved other internal things.

## [1.2.6] - 2026-06-26
- Added Bookmarks Search Feature.
- Improved Bookmarks Loading.
- Improved Bookmarks Categories.
- Improved UI.

## [1.2.5] - 2026-06-11
- Added Feature : Bookmarks Statistics
- Improved UI.

## [1.2.4] - 2026-06-06
- Added Feature : Bookmark Categories
- Improved UI.

## [1.2.3] - 2026-05-29
- Added Feature Custom DNS Resolver. [ Experimental ]
- Updated Dependencies.

## [1.2.2] - 2026-05-24
- Improved Torrents Bookmarking [Internal].

## [1.2.1] - 2026-04-23

- Fixed UIndex & Added Pagination for UIndex.
- Added Custom Listings for UIndex.
- Internal Improvements.
- In Linux : Database should be moved to new path mannually.
- Command to fix :
```
cp ~/.torrents_digger/torrents_digger.database ~/.local/share/io.gitlab.ForTheCommunity.torrentsdigger/
```

## [1.2.0] - 2026-02-15

- Added Torrent Description Page Button.
- Added Support for Flatpak / Flathub.
- Added Database Migration.
- Improved Database access with Connection Pooling.


## [1.1.9] - 2026-02-07

- Fixed Snackbar for Multiple Themes. Fixed By [@Wind Xebec](https://gitlab.com/sameerchettri707).
- Improved UI : Snackbar (Scaffold Messenger).
- Made UI Compatible for Major Platforms.
- Fixed App Icon not showing issue in Taskbar (Window OS). Fixed By [@Wind Xebec](https://gitlab.com/sameerchettri707).
- Improved IP Checking Mechanism.
- Magent URL Launch Fixed for Windows OS. Fixed By [@Wind Xebec](https://gitlab.com/sameerchettri707).
- Improved Update Checking Mechanism.

## [1.1.8] - 2026-01-29

- Added feature : Added go to top button.
- improved random UA Generation.
- improved Pagination for Solid Torrents.
- And Other Minor Improvements.

## [1.1.7] - 2026-01-09

- Added feature : Remember selected fields of sources, this feature can be enabled from setting (Opt-in / Opt-out).
- Added feature : Scrollbar for scrolling.
- Added Contribute Screen.
- Improved Pagination.
- Redesigned Custom Listings UI.
- And Other Minor Improvements.

## [1.1.6] - 2025-12-31

### Added
- Added New Source (ThePirateBay).
- Added Custom Listings For ThePirateBay.
- Improved Database Import (Android).
- Fixed Database Export (Android).


## [1.1.5] - 2025-12-26

### Changed

- The Cupertino Page Transition is now the default screen-switching effect on Linux and Android, providing a smoother experience when using app.
- Redesigned UI for showing informations about Default Trackers Lists.
