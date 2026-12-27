# Glowstrip

An iPhone app for controlling Bluetooth RGB LED strips, such as 5050 and 2835 4-pin strips. Control one strip or several at once.

## Features

- **Color wheel** with every hue and saturation, plus a **warm-to-cool white wheel** (1800 K – 8000 K)
- Brightness, quick colors and favorites
- **102 effects** in 7 categories: built-in, ambient, nature, party, holidays, scenes and relax
- **Music sync**: plays songs from your music library or Files and pulses the strips to every beat, even with the screen locked
- **Mic sync**: reacts to sound in the room, using the controller's own microphone where it has one
- **Several strips at once**: choose which strips follow the controls; they reconnect automatically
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
| Hao Deng Mesh | Hao Deng |

Close the controller's original app before connecting, since most controllers accept only one connection at a time. If a strip doesn't respond, choose its controller type in the strip's settings.

New Hao Deng mesh controllers connect by themselves. One that was already set up in the Hao Deng app only accepts that app's mesh password: enter it in the strip's settings, or reset the controller to factory settings.

## Install

Download `Glowstrip.ipa` from [Releases](../../releases) and install it with a sideloading tool such as AltStore or Sideloadly. The IPA is unsigned, so the tool signs it with your own Apple ID.

Requires iOS 26 or later.

## Build from source

Open `Glowstrip.xcodeproj` in Xcode 27 or later and run the **Glowstrip** scheme on your iPhone. Bluetooth doesn't work in the Simulator.
