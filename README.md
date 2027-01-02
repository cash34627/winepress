# Winepress

Runs Windows games on a Mac. It reads a game's `.exe`, works out which version of DirectX it uses, and picks a translator:

| Game uses | Translator |
|---|---|
| DirectX 12 | The Winepress engine, or D3DMetal from Apple's Game Porting Toolkit: whichever is faster with the game |
| DirectX 10 or 11 | The Winepress engine, a tuned build of DXMT |
| DirectX 8 or 9 | D9VK on macOS 26, otherwise WineD3D |
| Older, OpenGL | WineD3D |

Underneath is Wine 10 built from CrossOver's published open source. What Winepress changed in DXMT, and its source, is in the app under `Contents/Resources/Source/engine`.

## Install

Needs a Mac with Apple silicon (M1 or newer), macOS 14 or newer and about 5 GB free. Apple's D3DMetal needs macOS 15.

1. Double-click `Winepress.app`. macOS blocks it, because it is not registered with Apple. Click **Done**.
2. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**. This is needed once.
3. Wait for the engine to download and Windows to be set up, then add a game. Winepress then measures your Mac for about 25 seconds, in the background.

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

The top of the menu says whether the upscaler is **on or off**, and from which size to which it enlarges.

**Compare engines here** finds out which graphics engine is faster with this game, in the very place where you stand. It asks you to save, measures ten seconds, and starts the game again with the other engine. Go back to the same place, look the same way, wait until the picture runs smoothly again (new shaders are made at first), open the menu, and choose **Measure here**. While it measures, nothing holds the game back: no frame rate limit, no waiting for the screen, no Frame Boost. Should another limit hold both engines to the same pace, it compares how long the graphics chip and the busiest thread worked for each picture instead. Differences under 3 %, or within what chance can do, count as none. The faster engine stays, and the numbers of both are on the game's page.

**Take a report** watches the game for ten seconds and says right away what held it back. In Winepress, the page **Reports** keeps the last twelve of each game. A report opens with its findings in plain words: what the limit was, which step of the graphics chip takes the most time, what a smaller picture would bring at least, why the picture stood still, and whether heat, full memory or Low Power Mode cost speed. It compares itself with the report before, and below that are the chip's steps, the busiest threads and everything else that was measured.

If a game stops right away, Winepress tries it once more without this menu.

## Make a game faster

**Automatic**, which new games start with, works in two steps and aims for 60 FPS:

1. **Before the start**, Winepress looks at the Mac (chip, graphics cores, memory, screen, Low Power Mode, heat) and at the game (its engine, DirectX version and size). From that it picks the graphics engine and how heavy the picture may be. **Before You Play** on the game's page shows what it found and why it chose so. It looks again before every start.
2. **After each session** of a minute or more it compares that with the real frame rate and changes one thing for the next start: the one that held the game back. If the graphics chip was the limit, the picture gets smaller. If the processor was, a smaller picture would not help, so it stays as it is. If the game only waited for the screen or kept to a limit of its own, such as 30 FPS, that goes and the picture stays. Far below 45 FPS, this sure gain comes first. Then a DirectX 12 game gets a turn with the Winepress engine and with Apple's, always with the same picture, and the faster one stays. Should a game not run with one of them, it starts with the other.

The upscaler and Frame Boost go together with Automatic. Only a picture size that you choose yourself turns it off; the engines are still compared then.

**Quality**, **Balanced** and **Fastest** set the same things together, and leave them that way:

- **Picture size** is how much the game itself draws. The list holds the sizes your screen really has: on a 13-inch MacBook 1024 × 640, 1280 × 800, 1440 × 900, 1680 × 1050, 2048 × 1280 and more, up to all 2880 × 1800. The screen takes that size until the game closes, so play in full screen. With the upscaler on, a larger size gives it more to work with: 1680 × 1050 has 72 % more pixels than 1280 × 800. From 2048 × 1280 on, the game's picture is so large already that the screen itself does the rest.

Also useful:

- **Faster, Same Picture** under Settings holds everything that speeds a game up without changing how it looks. All of it is on to begin with, and one button turns it all back on.
- **How It Runs** shows how long you played and the frame rate of each session.
- **Measured Settings** keeps the frame rate of each combination of settings you played for a minute or more. Click *Use* to go back to the best one. It also tells what the last session was waiting for (the graphics chip, the processor, memory, the screen, or a limit in the game itself) and how large the game's pictures really were.
- **Performance**, in the sidebar, compares the graphics engines on your Mac in about 25 seconds, without showing anything on the screen. The Winepress engine is only used after it drew exactly the same picture there as the standard DXMT, without being clearly slower. The same scene then runs with DirectX 12, and only an engine that gets this right as well starts DirectX 12 games.
- **Quick response** shortens the delay between your hands and the screen. Finished frames otherwise wait in line for the graphics chip, up to three of them, and at 40 FPS each adds 25 ms. *Automatic*, the default, tries for a few seconds at the start whether a shorter line costs frames, and uses the shortest one that does not. *Most* always lets just one wait. Some graphics chips work on several frames at once, and then that costs a few FPS.
- **Wait for the screen** shows every picture whole. Off is a trace quicker, but the picture can look torn while you turn the camera. If a game's own waiting holds it back, Automatic takes only that away.
- **Smooth loading** keeps the picture moving when something new turns up in the world and its shaders have to be made: that thing appears a few frames later. Off waits for it, as Windows does.
- **Several cores for drawing** lets up to three processor cores write down a large scene for the graphics chip, where one did it alone. For the Winepress engine. In a test on an Intel Mac, scenes with 6000 objects were written down in half the time. Games that wait for the graphics chip gain nothing from it.
- **Packed pictures** lets the graphics chip keep more of a game's pictures compressed, without loss, so that it moves less memory. Apple's chips [stop compressing](https://developer.apple.com/videos/play/wwdc2021/10148/) a picture once a program may write to it freely. Many games ask for that and never use it, so the Winepress engine now waits until they do. For DirectX 10 and 11. How much it brings has not been measured yet.
- **Overlapping frames** lets the graphics chip begin the next frame while the last one still gets its effects. Apple's chips work on shapes, pixels and computations side by side, but most of the time a game leaves one of them waiting. The Winepress engine knows what every step reads and writes, and makes each wait only for that. In a calculation with the times of a real game it gave between 0 and 16 % more frames. It has not been measured on an Apple chip yet. For DirectX 10 and 11.
- **Lean drawing** is a trial for DirectX 10 and 11, and off. The Winepress engine then spares the graphics chip from fetching pictures that a game paints over completely right away. It has not been seen on an Apple chip yet, so turn it off again if parts of the picture flash black.
- **DirectX 11 instead of 12** is a trial as well, and only there for games of the RE Engine whose settings file names a DirectX version, such as older releases of Resident Evil 2. If the game does not start that way, Winepress goes back to DirectX 12 by itself.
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

- **Frame Boost** shows made pictures between the game's own, at any frame rate, so a game that draws 20, 30 or 40 moves like 60 on a 60 Hz screen. It follows where each part of the picture and the camera move, and draws the moments in between, at the very time the screen shows them. What only appears or disappears comes from the one picture that has it. Together with the upscaler, each of the game's pictures is enlarged once, and the made ones are put together from those. Making them takes a little time on the graphics chip, so a game that keeps the chip fully busy draws slightly less itself; Winepress does not hold it back beyond that. The price is delay: a picture in between needs the one after it, so everything appears one to two of the game's pictures later. Repeating patterns such as railings can still shimmer. It never turns itself off: if the graphics chip is too full for more, it makes one picture for each of the game's, and returns to filling every refresh of the screen when there is room. **Show frame rate** then shows both numbers, such as *30 › 60 FPS*. A game that already keeps up with the screen gains nothing.
- **Winepress upscaler** redraws the game's picture for every pixel the screen has. One of two small neural networks looks at the surroundings of each pixel and adds the fine detail that plain enlarging loses: crisp edges, thin lines, texture. They learned that from photographs (`test/learn`), and their numbers were chosen so that they fit into the instructions of Apple's graphics chips, which makes it quick. Winepress looks at how soft the game's picture is, a few times a second: one network is for crisp pictures, the other for those that a game has smoothed over time, as most new ones do. With the Winepress engine, games also read the sharper versions of their textures while the upscaler is on, which is real detail and not a guess; that takes effect at the next start. It never goes far beyond what the pixels around allow, so there are no bright seams along edges. In soft pictures it gets more room, so slanting edges come out as lines, not as stairs, while writing on top of them stays clean. It tries for a few seconds whether taking noise out first costs frames, and leaves that out if it does. It works with every picture size below that of the screen. If you turn it on during a game, restart the game.
- **Detail from several frames** is the second half of the upscaler, for games that run with the Winepress engine and DirectX 10 or 11. Many games, most Unreal games among them, move the camera by a fraction of a pixel in every frame and blend the frames. The engine recognizes that step, collects what each of those frames shows in a picture of the screen's size, and then gives it the light and color that the game gave its own. So detail comes out that no single frame has. In a test with an Unreal demo, enlarged from 320 × 180 to 640 × 360 and compared with the same scene drawn at 640 × 360, it came 3.1 to 3.4 dB closer to the real thing than plain enlarging, where the networks alone came 0.8 dB closer. Writing on top of the picture, and games in which the engine finds no such step, keep the networks. The report says what it found.
- **HDR** makes lamps, fire and the sun brighter than white, as far as the screen can go: a MacBook Pro with a Liquid Retina XDR screen a lot, other Macs some. Most screens only have light to spare while their brightness is not at its highest, so turn it down a little if the menu says that there is no room. *Automatic* uses the game's own HDR if it is on in the game, and otherwise raises the brightest parts itself. *Only the game's own* tells games that run with the Winepress engine about your screen; then turn HDR on in the game's settings. Where the game is brighter than the screen can be, the brightest parts are rolled off gently. Frame Boost and the upscaler work with both.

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
3. Try another option under **Graphics engine**. For Steam, this applies to every game it launches, so quit Steam first.
4. Under Reports, click **Copy** or **Save** next to *Everything in one text* and send it to whoever helps you. It starts with what is wrong, and leaves out your account name.

Everything in the app is also a command:

    /Applications/Winepress.app/Contents/Resources/winepress help

## What will not work

Online games whose anti-cheat blocks Wine, such as Valorant, Fortnite and Call of Duty.

## Good to know

- Games, saves and the engine live in `~/Library/Application Support/Winepress`. Removing a game with its files moves them to the Trash.
- Windows programs can read your files, as in CrossOver. Only run ones you trust.
- The components are downloaded from their publishers and keep their own licenses: Wine and winetricks (LGPL), DXMT (LGPL, modified by Winepress), DXVK (zlib), cabextract (GPL), 7-Zip (LGPL, with the unRAR restriction), the Visual C++ Runtime (Microsoft's own license). The upscaler's noise filter and sharpening are a port of AMD FidelityFX Super Resolution 1.0 (MIT license, in `FSR-LICENSE.txt`).
- Apple licenses D3DMetal for developing, testing and evaluating games, and only for non-commercial distribution. Read `License.rtf` in the engine's `d3dmetal` folder. Do not sell anything that includes it.
- Winepress is not made, endorsed or supported by Apple.
