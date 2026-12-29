# Glowstrip

An iPhone and Mac app for controlling Bluetooth RGB LED strips, such as 5050 and 2835 4-pin strips. Control one strip or several at once.

## Features

- **Color wheel** with every hue and saturation, plus a **warm-to-cool white wheel** (1800 K – 8000 K)
- Brightness, quick colors and favorites
- **102 effects** in 7 categories: built-in, ambient, nature, party, holidays, scenes and relax
- **Music sync**: plays songs from your music library or Files and pulses the strips to every beat, even with the screen locked
- **Mic sync**: reacts to sound in the room, using the controller's own microphone where it has one
- **Several strips at once**: choose which strips follow the controls; they reconnect automatically
- **Strips tab** with every strip at a glance, sorted into groups such as rooms that switch together
- **Organize** screen to drag strips into order and between groups, with details on each controller
- **Schedules** for every controller: several time profiles with an on time, an off time and the days they repeat on
- **Dynamic Island and Lock Screen** controls for power and brightness while your strips are on
- **Siri and Shortcuts** actions for power, colors, brightness and effects, also in automations
- **Refresh** button that checks and restores all Bluetooth connections at once
- Color order fix for strips that show the wrong colors (RGB, GRB, BRG and more)
- 8 app icons and your choice of accent color

## Supported controllers

Glowstrip recognizes these Bluetooth controllers automatically:

| Controller | Usually sold with the app |
| --- | --- |
| ELK-BLEDOM | duoCo Strip, Lotus Lamp X |
| MELK | Magic Lantern |
| Triones | HappyLighting, Magic Light |
| LEDBLE | LED+LAMP |
| BJ_LED | MohuanLED |
| Keepsmile | Keepsmile |
| LEDnetWF | Magic Home, Zengge |
| Hao Deng Mesh | Hao Deng, Koopower |
| ELK-BLEDOB | Lotus Lantern |
| SP110E | LED Hue |
| BanlanX SP602E, SP608E, SP611E, SP613E, SP614E, SP617E, SP620E, SP621E, SP623E, SP624E, SP630E – SP64AE | BanlanX |
| Govee (Bluetooth lights) | Govee Home |
| iDeal LED | iDeal LED |
| Hello Fairy | Hello Fairy |
| X Rocker | X Rocker chairs and desks |
| DMRRBA | – |

Support for the controllers from ELK-BLEDOB down follows public protocol documentation and hasn't been tested on every model. Please open an issue if yours doesn't respond.

Close the controller's original app before connecting, since most controllers accept only one connection at a time. If a strip doesn't respond, choose its controller type in the strip's settings.

A VPN can interrupt BLE connections (tested on 27.3.1).

New Hao Deng mesh controllers connect by themselves. One that's paired with the Hao Deng app only accepts that account's password. To use it in Glowstrip, choose Restore Factory Setting for it in the Hao Deng app, or switch its power on for 5 seconds and off again, 5 times in a row. Then tap Refresh.

## Schedules

ELK-BLEDOM and ELK-BLEDOB controllers have their own clock, so they switch even when Glowstrip is closed. They hold one time to turn on and one to turn off; with more profiles, Glowstrip stores whichever come next. A controller loses its clock when it's unplugged, and gets it back the next time Glowstrip connects.

Other controllers can't keep time. Glowstrip switches them while it's running, and otherwise sends a notification that switches the strip with one tap.

## Dynamic Island

While your strips are on, the Dynamic Island shows their brightness in the color they have. Hold it for the power button and the brightness. iPhones without a Dynamic Island show the same on the Lock Screen. It leaves shortly after the strips are switched off, and iOS removes it after 8 hours at the latest. You can turn it off in Glowstrip's settings.

## Siri and Shortcuts

| Action | What it does |
| --- | --- |
| Turn Lights On or Off | Switches all strips that follow the controls, or one strip or group |
| Toggle Lights | Same, but switches to the opposite |
| Set Light Color | 16 colors and whites |
| Set Light Brightness | 1 to 100 percent |
| Start Light Effect, Stop Light Effect | Effects that your iPhone has to play open Glowstrip |
| Check If Lights Are On | For conditions in your own shortcuts |

Say, for example, "Turn on Glowstrip", "Set Glowstrip to blue" or "Toggle Glowstrip". The actions also work while Glowstrip is closed, as long as the strips are in range. You can turn them off in Glowstrip's settings.

## Glowstrip for Mac

The Mac app connects to the strips itself, so it works without the iPhone. It has the same controls, effects, music and mic sync, schedules and shortcuts, plus:

- **Menu bar panel** with power, brightness, colors and a switch for every strip
- **Keeps running in the menu bar** after you close the window, so schedules and effects go on. It can also open at login; both are in Settings (⌘,)
- **Keyboard shortcuts**: ⌘L on or off, ⌘↑ and ⌘↓ brightness, ⌘. stop effect, ⌘R refresh, ⌘1 – ⌘5 sections
- **Drag audio files** into Music to add them

Add your strips on the Mac once: iPhone and Mac each keep their own strips, groups and schedules. Most controllers accept only one connection at a time, so only one of the two can control a strip. To switch to the iPhone, choose **Disconnect** in the menu bar panel. To switch to the Mac, disconnect the strip on the iPhone or close Glowstrip there.

## Install on iPhone

Download `Glowstrip.ipa` from [Releases](../../releases) and install it with a sideloading tool such as AltStore or Sideloadly. The IPA is unsigned, so the tool signs it with your own Apple ID. If the tool asks about app extensions, keep them: the Dynamic Island needs one.

Requires iOS 26 or later.

## Install on Mac

1. Download `Glowstrip-Mac.dmg` from [Releases](../../releases), open it and drag Glowstrip into Applications.
2. Open Glowstrip. macOS blocks it the first time, because the app isn't notarized by Apple.
3. Go to System Settings › Privacy & Security, scroll down and click **Open Anyway**.
4. Allow Bluetooth when macOS asks.

Requires macOS 26 or later, on Apple silicon or Intel.

## Build from source

Open `Glowstrip.xcodeproj` in Xcode 27 or later and run the **Glowstrip** scheme on your iPhone, or **GlowstripMac** on your Mac. Bluetooth doesn't work in the Simulator.

## Credits

Icons by [Phosphor Icons](https://phosphoricons.com), [MIT License](Licenses/Phosphor-Icons.txt).

## License

Glowstrip is available under the [MIT License](LICENSE).
