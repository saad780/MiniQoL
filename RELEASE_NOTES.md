# Mini QoL v1.3.0

## What's new since v1.2.0

- Mini QoL is now eleven modules, each with its own on/off switch and page, in three groups. **World** has Maps, Explore, Dialogue, Experience and Fishing. **Character** has Gear, Alt Gear and Regen. **Bags & mail** has Vendor, Mail and Alt Mail.
- The bundled addons have plain names. Wayfinder is now **Maps**, Gearwise is **Gear**, Peddler is **Vendor** and XP Counter is **Experience**. Your settings carry over, and searching for an old name still finds the module.
- **/mqol** opens on an **Overview**: a card for every module with its switch, then the settings you've pinned. Pin any setting with the star beside it.
- Each page shows the module's switch at the top. The bigger modules split into tabs: Maps, Explore, Gear, Fishing and Regen.
- Search shows results from every page, grouped by module. `/mqol maps`, `/mqol alt mail` and the like open a module's page directly.
- Dialogue, Alt Gear and Regen switch on and off straight away. Other modules switch on or off when you reload, and the panel tells you when a reload is waiting. Explore and Alt Mail can now be switched off as well.
- Alt Mail has its own page, and its window matches the rest of Mini QoL. Buttons that open another window, such as Alt Mail or Target Finder, now close the panel rather than opening underneath it.

## Install or upgrade

Exit WoW and extract the `MiniQoL` folder from `MiniQoL-1.3.0.zip` into `Interface/AddOns`. Existing saved settings carry forward. On a first install, move the standalone Peddler, Gearwise, Wayfinder and XPCounter folders to a backup outside `AddOns`.

If you use the optional Outrider datasets for World Search or Nearby Upgrades, now tabs under **Explore**, follow the personal-build instructions in the source README when upgrading. The public addon ships with clean defaults.

The release includes the installable addon, the complete source archive and SHA-256 checksums. All offline tests pass. Testing in the game isn't finished yet.
