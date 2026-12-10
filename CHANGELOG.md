# LitePlus Changelog

## Unreleased

- Item tooltips show class-colored character names, link-colored bag and bank labels, and white counts in the Quantity column.
- Hover over the coins in the default backpack to see gold, silver, and copper for each character. The tooltip stays anchored to the money bar. Your current character is first and the total is last. This replaces the settings button that printed balances in chat.
- Character gold and bag items are now recorded even when Forever returns an empty realm name at login.
- Completed bag updates are saved before switching characters, even when logout happens before the next frame. Logging out keeps the last recorded gold balance.
- Characters use their name and surname in inventory tooltips. Only matching names show a ruleset or realm suffix to distinguish them.
- Reopening the combined backpack restores its saved position before the first frame is drawn.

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
