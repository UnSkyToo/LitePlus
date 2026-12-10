# LitePlus Changelog

## Unreleased

- Backpack gold tooltips align character names on the left and use the same right-aligned body text for every balance and the total. Zero denominations are omitted, with an empty purse shown as 0 copper.

- Inventory settings now show recorded characters in a scrollable list with class-colored names. Click the delete icon beside an offline character and confirm to remove its bag, personal bank, and gold records. When all rows fit, the mouse wheel scrolls the settings page.

- Added yellow quest-start markers to Blizzard's zone maps. Hover to see right-aligned bracketed levels and left-aligned quest names with a space between the columns. Each row uses its difficulty color.

- Added a movable leveling zone button with a current-zone quest count, ranked destinations, quest and turn-in details, and a next-level preview.
- The leveling window aligns quest levels and names in both the hover preview and the full list, and colors both columns by quest difficulty.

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
