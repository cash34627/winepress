# Winepress

Runs Windows games on a Mac. It reads a game's `.exe`, works out which version of DirectX it uses, and picks a translator:

| Game uses | Translator |
|---|---|
| DirectX 12 | D3DMetal, from Apple's Game Porting Toolkit |
| DirectX 10 or 11 | The Winepress engine, a tuned build of DXMT |
| DirectX 8 or 9 | D9VK on macOS 26, otherwise WineD3D |
| Older, OpenGL | WineD3D |

Underneath is Wine 10 built from CrossOver's published open source. What Winepress changed in DXMT, and its source, is in the app under `Contents/Resources/Source/engine`.

## Install

Needs a Mac with Apple silicon (M1 or newer), macOS 14 or newer and about 5 GB free. DirectX 12 needs macOS 15.

1. Double-click `Winepress.app`. macOS blocks it, because it is not registered with Apple. Click **Done**.
2. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**. This is needed once.
3. Wait for the engine to download and Windows to be set up, then add a game. Winepress then measures your Mac for about 15 seconds, in the background.

To update, replace the old `Winepress.app` with the new one. Your games stay.

## Add a game

Drag whatever you downloaded into the window. Winepress looks at the contents, not the name:

- **Archives:** zip, rar, 7z, tar, wim, cab and most others, in several pieces, locked with a password, or one inside another.
- **Disc images:** iso, bin/cue, mdf, nrg and img. The disc stays available as drive D:.
- **Installers:** exe or msi. Click through the installer; the game it installs is added with its own options.
- **Game folders and single programs**, which are used where they are.

Your download is never changed. If the wrong program starts, choose another under **Program to start**.

## The menu inside a game

Click the **round button** at the edge of the screen, or press **Option-Esc**. Drag the button wherever it is out of the way; it stays there. Esc alone always belongs to the game.

While a game holds the pointer, as shooters do, the button cannot be clicked by accident. Press Option-Esc there. Under Settings on the game's page, **Menu button** can also show it only when the pointer is free, or hide it.

In the menu, use the arrow keys or the mouse, and Esc to close it. It also draws the frame rate of the last moments.

The frame rate limit, waiting for the screen, the frame rate display, Frame Boost and the upscaler change right away. The other settings apply after **Restart game**, which is in the same menu. Restarting and quitting there do not save your progress.

The top of the menu says whether the upscaler is **on or off**, from which size to which it enlarges, and with what.

**Take a report** watches the game for ten seconds. It writes down every step of the graphics chip and how long it took, how busy each thread was, all settings, the Mac itself, and each time the picture stood still, with the reason: new shaders, short memory, loading, or the game itself. In Winepress, **Health › Report › Copy** then includes it.

If a game stops right away, Winepress tries it once more without this menu.

## Make a game faster

**Automatic**, which new games start with, works in two steps and aims for 60 FPS:

1. **Before the start**, Winepress looks at the Mac (chip, graphics cores, memory, screen, Low Power Mode, heat) and at the game (its engine, DirectX version and size). From that it picks the graphics engine and how heavy the picture may be. **Before You Play** on the game's page shows what it found and why it chose so. It looks again before every start.
2. **After each session** of a minute or more it compares that with the real frame rate and changes one thing for the next start: the one that held the game back. If the graphics chip was the limit, the picture gets smaller. If the processor was, there are fewer things to draw. If the game only waited for the screen or kept to a limit of its own, such as 30 FPS, that goes and the picture stays. Far below 45 FPS, this sure gain comes first. Then an Unreal or Unity game that can use DirectX 11 and 12 gets a turn with both, always with the same picture, and the faster one stays.

The upscaler and Frame Boost go together with Automatic. Only a picture size or Unreal tuning that you choose yourself turns it off; the engines are still compared then.

**Quality**, **Balanced** and **Fastest** set the same things together, and leave them that way:

- **Picture size** lowers the screen's resolution until the game closes. *Smallest* draws about half as many pixels on a 13-inch MacBook. Play in full screen. An Unreal game with tuning keeps the whole screen instead: it draws fewer pixels and rebuilds the rest from its earlier pictures, which looks sharper for the same work. The menu in the game shows both sizes.
- **Full native resolution**, under Settings on the game's page, lets the game's own menu offer every pixel of the screen, such as 2880 × 1800 on a 13-inch MacBook, where Windows games otherwise see half of that each way. That is up to four times the work for the graphics chip.
- **Unreal tuning** turns down costly effects in Unreal Engine games, through the settings file in the player's own folder. *Strong* also draws fewer pixels inside the game. *Maximum* removes most shadows, plants and distant details, for games that the processor holds back. *Off* takes the lines out again. Your own lines in that file are kept.

Also useful:

- **Your Sessions** shows how long you played and the frame rate of each session.
- **Measured Settings** keeps the frame rate of each combination of settings you played for a minute or more. Click *Use* to go back to the best one. It also tells what the last session was waiting for (the graphics chip, the processor, memory, the screen, or a limit in the game itself) and how large the game's pictures really were.
- **Performance**, in the sidebar, compares the graphics engines on your Mac in about 15 seconds, without showing anything on the screen. The Winepress engine is only used after it drew exactly the same picture there as the standard DXMT, without being clearly slower.
- **Quick response** shortens the delay between your hands and the screen. Finished frames otherwise wait in line for the graphics chip, up to three of them, and at 40 FPS each adds 25 ms. *Automatic*, the default, tries for a few seconds at the start whether a shorter line costs frames, and uses the shortest one that does not. *Most* always lets just one wait. Some graphics chips work on several frames at once, and then that costs a few FPS.
- **Wait for the screen** shows every picture whole. Off is a trace quicker, but the picture can look torn while you turn the camera. If a game's own waiting holds it back, Automatic takes only that away.
- **Smooth loading** keeps the picture moving when something new turns up in the world and its shaders have to be made: that thing appears a few frames later. Off waits for it, as Windows does.
- **Lean drawing** is a trial, and off. The Winepress engine then spares the graphics chip from fetching pictures that a game paints over completely right away. It has not been seen on an Apple chip yet, so turn it off again if parts of the picture flash black.
- Winepress warns about Low Power Mode, full memory and a full disk.
- The first minutes of a new game are the least smooth, because most of its shaders are made then. Judge the speed after that.

### Other apps while you play

Before a game starts, Winepress asks once about each app that uses a lot of memory, and remembers the answer under **Other Apps**:

- **Pause** stops the app without closing it. It uses no processor time, and macOS can move its memory out of the way. It wakes up as soon as you switch to it, and when the game ends, also if Winepress itself stops. Paused apps do not receive messages or finish downloads.
- **Quit, then reopen** asks the app to close, as its own Quit command does, so it can save first. It opens again after the game. This frees the most memory.
- **Leave alone** changes nothing.

Winepress never forces an app to close. Pausing needs the menu inside the game to be on.

### Smoother and sharper

These are off unless you turn them on:

- **Frame Boost** shows made pictures between the game's own, so a game that draws 30 can look like 60 on a 60 Hz screen. It starts about four seconds into the game, and only while the game itself runs at 30 FPS or more: below that, made pictures look wrong and add too much delay. Making them takes time on the graphics chip, so the game itself draws a few less, and it does not react faster. *Clean* draws the moment between two real pictures, so everything appears about one frame later. *Low delay* guesses what comes next, and edges of fast objects can shimmer. If the chip has little time to spare, Winepress uses a lighter way, and if even that does not get clearly more on the screen, it pauses and tries again later. **Show frame rate** then shows both numbers, such as *30 › 60 FPS*. A game that already keeps up with the screen gains nothing.
- **Winepress upscaler** lets the game draw a smaller picture, which is faster. Winepress cleans and sharpens it in one step while it is still small, then enlarges it to every pixel the screen has, with Apple's MetalFX, or with AMD's FidelityFX Super Resolution 1 where that is missing. It tries for a few seconds whether taking noise out as well costs frames, and leaves that out if it does. If you turn the upscaler on during a game, restart the game.

A native Mac version is usually faster still, because Winepress also has to translate Intel code.

## Saves

Winepress copies a game's saves after every session in which they changed, and keeps the last ten copies. Under **Saves** on the game's page you can go back to one, or make a copy right away. Going back copies the present state first.

Saves that a game keeps in its own program folder are not copied, nor are those of games inside Steam. Games you added from folders of your own share one Windows folder, so their copies hold each other's saves too; the page says so.

## Uninstall

Choose **Uninstall** under Settings, or in the Winepress menu, and confirm. It first lists what stays and what goes, with sizes. There is nothing to drag and no Trash to empty.

- **Everything goes:** the app itself, Steam for Windows, the engine, the Windows folders, settings, logs, compiled shaders, copies of saves, crash reports, and the app's own caches and preferences. What an earlier version left of Steam goes too.
- **Your games stay.** Games that Winepress unpacked or installed, and games you downloaded in Steam, move to `Winepress Games` in your home folder, each with its saves. Games you keep elsewhere are not touched. If you install Winepress again, drag a game in and its saves come back; Steam finds its games by itself. A game that needs its installer's registry entries may have to be installed again.
- Turn on **Delete my games and their saves as well** to remove those too. That cannot be undone.

If macOS does not let Winepress remove its own app, it says so and can try again.

Rosetta 2 stays, because other apps may use it, and so do saves that games wrote to your own Documents folder.

## If a game does not start

1. Winepress reads what the game left behind and says what went wrong. Where it knows a fix, such as a missing Microsoft component or another graphics engine, it offers that. Accept it.
2. Open **Health** in the sidebar. It checks the engine, the disk, memory and every game, puts problems first, and has a button for what it can fix. **Repair** sets the engine up again without touching your games.
3. Try another option under **Graphics**. For Steam, this applies to every game it launches, so quit Steam first.
4. Under Health, click **Copy** or **Save** next to Report and send it to whoever helps you. It starts with what is wrong, and leaves out your account name.

Everything in the app is also a command:

    /Applications/Winepress.app/Contents/Resources/winepress help

## What will not work

Online games whose anti-cheat blocks Wine, such as Valorant, Fortnite and Call of Duty.

## Good to know

- Games, saves and the engine live in `~/Library/Application Support/Winepress`. Removing a game with its files moves them to the Trash.
- Windows programs can read your files, as in CrossOver. Only run ones you trust.
- The components are downloaded from their publishers and keep their own licenses: Wine and winetricks (LGPL), DXMT (LGPL, modified by Winepress), DXVK (zlib), cabextract (GPL), 7-Zip (LGPL, with the unRAR restriction), the Visual C++ Runtime (Microsoft's own license). The upscaler is a port of AMD FidelityFX Super Resolution 1.0 (MIT license, in `FSR-LICENSE.txt`).
- Apple licenses D3DMetal for developing, testing and evaluating games, and only for non-commercial distribution. Read `License.rtf` in the engine's `d3dmetal` folder. Do not sell anything that includes it.
- Winepress is not made, endorsed or supported by Apple.
