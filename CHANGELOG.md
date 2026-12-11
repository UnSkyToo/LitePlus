# LitePlus Changelog

## Unreleased

- Equipment without a name suffix now prefers its current item-ID quote over older name-keyed prices. Exact attribute prices from daily searches are saved only after the same item's full name group resolves, while base quotes and other ready items still update immediately. Interrupted groups keep previous exact prices.
- Backpack gold tooltips now default to the current faction and ruleset. Hold Shift to show all recorded characters and the account total; the tooltip updates while hovered. Existing records are preserved, and each character's faction is filled in on login. Older records with unknown faction or ruleset remain visible in the Shift view.

- Removed the LitePlus settings shortcut from the unified backpack title bar.
- Auction scans collect item-ID prices even when names are not loaded. Equipment prefers exact variant prices and falls back to base-item reference prices under the same **Auction** label. Missing names no longer discard an item's base quote; old name-keyed prices remain compatible.
- Recipe chat links now use the original recipe link for prices, supplemental item levels and equipment eligibility when native tooltip data points to the crafted item.
- Holding Shift over outgoing mail attachments now uses the attachment quantity for both vendor and auction estimates, matching received mail.

- The unified backpack groups general-purpose bags above profession and ammunition bags, merging each special type and keeping keys last. It follows Baganator's single-view spacing, Blizzard frame style and unlabeled dividers, with named bottom icons and scrolling for tall inventories. Existing reagent/keyring choices carry over to the per-type preferences.
- Enabling the unified backpack preserves the existing manual or NPC-opened state. Native bag-bar highlights now follow the unified window and clear when it closes or the replacement is disabled.

- Completed commodity searches now update cached prices when Forever sends its item-less completion notification. Pending searches retain their item IDs and observation order, and clear when the auction house closes or price tracking is disabled.

- The opt-in backpack now opens through normal bag keys and buttons, saves its dragged position, and restores native windows when disabled. It includes a sorting button beside the search field, a currency menu and the existing account-gold tooltip. Combat changes to the main toggle are deferred. Native item buttons retain use, drag/drop and stack splitting; closing cancels pending item refreshes and stops visual event updates.

- Large auction scans read all listings, retry missing gear data by item ID independently of the listing queue, then make one final pass after a short wait. They retain usable base quotes and report incomplete variant coverage. A slow trickle of names no longer keeps the scan running for minutes. Scan diagnostics distinguish server waiting, initial reading, base-price coverage and skipped variant data.
- Full scans no longer wait for an optional metadata-completeness flag after all required price fields are readable. Missing names can be resolved through the listing's item link. Failed scans are distinguished from successful cooldowns and retain a small outcome record for diagnosis.
- Inventory tooltips list only positive recorded bag and bank quantities, combining them on one compact row when both contain the item.
- Daily auction updates save ready items immediately while waiting only for unnamed items. Commodity prices update when initial or appended results complete a search.
- **Show auction prices** adds Vendor and Auction rows to item tooltips, with Shift showing stack estimates and record times. Manually run a full `ReplicateItems` scan from the default auction house's title bar; its button displays the saved cooldown. Normal browsing and searches also update observed prices. Interrupted scans keep previous records, and random-suffix items keep separate prices.
- Auction prices survive closing the auction house immediately after a response. Delayed item names preserve the original quote time, and same-second scans and searches follow their actual order. Repeated scan attempts no longer extend an existing cooldown. Recipe browse tips use the recipe's prices and level without showing its crafted item's equipment scores; native vendor price ranges remain intact.
- Quest recommendations and map pins support quests that require a spell to remain unlearned, including the Camping 101 series. Learning the spell refreshes their availability.
- Item tooltip additions use a fixed order: vendor and auction prices, equipment scores, then character inventory. Nonempty sections are separated by one blank line. Native item levels keep their original position; missing levels are added below the item name, above prices. Gain and loss percentages use green and red. One setting controls added item levels and the bundled wow-mcp scores.
  Scores read the game's structured item stats, including mana regeneration aliases and combined spell power, damage and healing bonuses. Equivalent stat totals display a gray 0%.

## 0.3.0

### Leveling zones and quest maps

- The new movable leveling button shows how many suitable quests remain in your current zone. Hover for the top two destinations, or click to compare up to four based on your level, quest history, and prerequisites. **Preview level** shows how the ranking changes one level ahead.
- Select a zone to see its quests, known pickup and turn-in regions, and how much known XP comes from unfinished quests and ready turn-ins. Quest levels and names use the game's difficulty colors. The button and list stay behind the world map while it is open and return to their normal layers when it closes.
- Yellow exclamation marks on Blizzard's zone maps show known NPC pickup locations for one-time quests your character can accept. Hover over overlapping markers to see each quest once, with its suggested level. Map markers can be toggled independently of the leveling button and hide during combat.
- LitePlus includes an offline Forever quest database based on QuestieDB, with zone and eligibility data from All The Things. Both features work with LitePlus alone.

### Character inventory

- Open **Settings → AddOns → LitePlus → Character inventory** to remove an offline character's saved bag, bank, and gold records. Deletion requires confirmation and works while tracking is paused. When every character fits in the list, the mouse wheel scrolls the settings page.
- Backpack coin tooltips now align balances and the total in one column. Zero denominations are omitted, and an empty purse displays as 0 copper.

The complete addon and its combined quest database are distributed under GPLv3. Original LitePlus code is also available under MIT. See `LICENSE` and `NOTICES.txt` in the installation ZIP.

## 0.2.1

### Character inventory

- Hover over any coin in Blizzard's backpack to see each character's gold, silver, and copper. Your current character appears first, followed by the other recorded characters and the total. The tooltip stays anchored to the money bar in both combined and separate bag layouts. It replaces the settings button that printed balances in chat.
- Item tooltips now show class-colored character names and a **Quantity** column with separate bag and personal bank counts. The bag and bank labels use the game's link color, and the counts appear in white. Characters with the same full name show their ruleset or realm when available.
- Fixed missing gold and bag records when Forever returns an empty realm name at login. Switching characters immediately after a completed bag update now preserves the updated counts and the last recorded balance.

### Interface fixes

- The combined backpack reopens at its saved position without briefly appearing in Blizzard's default position.
- The in-game AddOns list now shows the LitePlus icon.

## 0.2.0

For World of Warcraft: Forever.

### Character inventory

- Hover over an item to see which characters on your account have it and how many are in each character's bags and personal bank. Log in to each character to start tracking. Offline characters and bags that are still loading show their last recorded counts.
- Moving a stack between bags preserves the recorded total, even if you log out during the transfer.
- Visit each character's bank to update its counts. LitePlus waits for all purchased bank tabs to load before saving. If you close the bank immediately after a transfer, reopen it to refresh the count.
- Choose **Show character gold** under **Settings → AddOns → LitePlus** to print each recorded balance and the total in chat. Tracking is on by default. Turning it off pauses collection and hides the tooltip counts while keeping your records.

### Minimap button

- Left-click the new button on the round minimap outside combat to open LitePlus settings. Drag it along the rim to save its position across characters. The button is visible by default and can be hidden in settings. Minimap button collectors can also position it.

### Backpack and bank fixes

- Click the combined backpack's title to toggle its bag menu, or drag the title to move the window.
- Resetting window positions or turning off dragging now restores Blizzard's bag scale after the bank returns to its default position.

## 0.1.0

Initial release for World of Warcraft: Forever.

- Drag the title bar of Blizzard's combined backpack or bank window outside combat. Each window remembers its own position across characters.
- **Move backpack and bank** is enabled on first use. Change it under **Settings → AddOns → LitePlus**. Existing preferences are preserved.
- Turn the option off to restore Blizzard's layout while keeping your saved positions. Choose **Reset positions** to clear both saved positions.
