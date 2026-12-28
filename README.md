# FIRMA – Drug Dealer, Gang Management & Territory Wars

Single-player management for GTA VI. Run properties, track stock across locations, manage your crew and contest rival territories. Use the phone for shortcuts or open the full dashboard with **Ctrl + J**.

## Management & Private Security Update

The new dashboard separates operating costs from investments. Use Home and End to navigate lists, manage personal protection with one, two or four guards, and switch between automatic and manual upgrade placement. Phone shortcuts prioritize your current property and finances. [Release notes in four languages](CHANGELOG.md)

## Source code · 2.6

This snapshot corresponds to the FIRMA 2.6 package. Personal saves and local development builds are excluded.

- [Gameplay and UI](FIRMA/scripts/) — the Luau files are the runtime source, including the [management modules](FIRMA/scripts/lib/).
- [Native plugin](source/plugin/) — C sources and headers for drug-inv.asi. Use the included build.bat from the plugin directory with Visual Studio 2022 C++ Build Tools for x64. The plugin binary is unchanged from the previous version. Builds may have different timestamps.
- [Windows installer](Firma.ps1) and BAT launchers — use the release archive for installation. This source tree omits binaries, images and audio.
- [Release checksums](FIRMA.sha256) — paths are relative to FIRMA/. [Installation guide](INSTALACAO.md) in four languages.

## FIRMA Mapper

This release removes the former Homestead property catalog, lot boundaries and access tables. The [public catalog](FIRMA/scripts/lib/firma_properties.luau) starts empty. No third-party property data files are read. [FIRMA Mapper](FIRMA/scripts/lib/firma_mapper.luau) saves player surveys locally through VISE. The game supplies coordinates, interior detection and optional door identifiers. The old module name firma_salton is retained for installer compatibility and handles generic titles.

On foot outside a mission, stand by the door. Open Ctrl J > Real estate > Register property and mark the entrance. Press Enter to cycle type and price. Close the dashboard, walk inside and return to Register property. Record the interior within 35 m of the entrance. Use a game-recognized, accessible interior. Without a detected door, FIRMA cannot control the lock. Registration is free. Return to the list, open the listing and confirm the purchase. The catalog holds 17 listings.

The translation glossary includes machine-assisted drafts using Argos Translate and OPUS-MT (J. Tiedemann and S. Thottingal, 2020, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).

## Getting started

The mapper was tested in a personal build on Windows x64 with GTA VI 1.0.2.1, Vodka and VISE 1.0.1. Other launchers have not been verified. No Python, Kerosene or Homestead installation is required.

1. Set up VISE and close the game.
2. Extract the entire mod archive to a separate folder.
3. Run **Instalar.bat**, select your language, then choose the folder containing vise.ini.
4. Start the game, put away the phone and press **Ctrl + J**. Press **H** in the dashboard for the guide.

Português · English · Español · Français. Some dynamic text may still appear in Portuguese.

## Maintenance

Close the game first. Use **Verificar.bat** to check files, **Restaurar.bat** to undo the last operation or **Desinstalar.bat** to uninstall while keeping progress. Keep the backup folder and a separate copy of your saves.

## License and credits

Original contributions © 2026 FIRMA Mods · [CC BY-NC 4.0](LICENSE.txt) · [Third-party notices](THIRD_PARTY_NOTICES.txt)

2.6 ZIP SHA-256: f35349e5bacb834667a24a33abcfeb2d0b2d15af0fdc85e6089b9b2da87455bc

A non-commercial adaptation of ViceHustling 1.7.1 by sylvester © 2026, under [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/). Changes include property management, the dashboard, territory mechanics, translations and installation tools. Third-party assets remain subject to their own terms. Independent fan project.
