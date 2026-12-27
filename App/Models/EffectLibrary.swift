import Foundation

extension Effect {
  static let library: [Effect] = classicEffects + ambientEffects + natureEffects + partyEffects
    + holidayEffects + sceneEffects + relaxEffects + musicEffects

  static let byID: [String: Effect] = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })

  private static let rgb: [RGB] = [.red, .green, .blue]
  private static let sevenColors: [RGB] = [.red, .green, .blue, .yellow, .cyan, .magenta, .white]
  private static let hues: [RGB] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .magenta]

  // MARK: Built-in — these run on the controller itself when it supports them.

  private static let classicEffects: [Effect] = [
    Effect("classic.jump3", "RGB Jump", "square.grid.2x2.fill", .classic, rgb, .jump(step: 0.9), classic: .jump3),
    Effect("classic.jump7", "Rainbow Jump", "circle.hexagongrid.fill", .classic, sevenColors, .jump(step: 0.9), classic: .jump7),
    Effect("classic.fade3", "RGB Fade", "circle.lefthalf.filled", .classic, rgb, .fade(hold: 0.3, transition: 1.6), classic: .fade3),
    Effect("classic.fade7", "Rainbow Fade", "rainbow", .classic, sevenColors, .fade(hold: 0.3, transition: 1.6), classic: .fade7),
    Effect("classic.pulse.red", "Red Pulse", "drop.fill", .classic, [.red], .breathe(period: 2.6, minimum: 0), classic: .pulseRed),
    Effect("classic.pulse.green", "Green Pulse", "drop.fill", .classic, [.green], .breathe(period: 2.6, minimum: 0), classic: .pulseGreen),
    Effect("classic.pulse.blue", "Blue Pulse", "drop.fill", .classic, [.blue], .breathe(period: 2.6, minimum: 0), classic: .pulseBlue),
    Effect("classic.pulse.yellow", "Yellow Pulse", "drop.fill", .classic, [.yellow], .breathe(period: 2.6, minimum: 0), classic: .pulseYellow),
    Effect("classic.pulse.cyan", "Cyan Pulse", "drop.fill", .classic, [.cyan], .breathe(period: 2.6, minimum: 0), classic: .pulseCyan),
    Effect("classic.pulse.purple", "Purple Pulse", "drop.fill", .classic, [.magenta], .breathe(period: 2.6, minimum: 0), classic: .pulsePurple),
    Effect("classic.pulse.white", "White Pulse", "drop.fill", .classic, [.white], .breathe(period: 2.6, minimum: 0), classic: .pulseWhite),
    Effect("classic.fade.rg", "Red & Green Fade", "circle.lefthalf.filled", .classic, [.red, .green], .fade(hold: 0.4, transition: 1.6), classic: .fadeRedGreen),
    Effect("classic.fade.rb", "Red & Blue Fade", "circle.lefthalf.filled", .classic, [.red, .blue], .fade(hold: 0.4, transition: 1.6), classic: .fadeRedBlue),
    Effect("classic.fade.gb", "Green & Blue Fade", "circle.lefthalf.filled", .classic, [.green, .blue], .fade(hold: 0.4, transition: 1.6), classic: .fadeGreenBlue),
    Effect("classic.strobe7", "Rainbow Strobe", "laser.burst", .classic, sevenColors, .strobe(rate: 3, duty: 0.5), classic: .strobe7),
    Effect("classic.strobe.red", "Red Strobe", "bolt.fill", .classic, [.red], .strobe(rate: 3, duty: 0.5), classic: .strobeRed),
    Effect("classic.strobe.green", "Green Strobe", "bolt.fill", .classic, [.green], .strobe(rate: 3, duty: 0.5), classic: .strobeGreen),
    Effect("classic.strobe.blue", "Blue Strobe", "bolt.fill", .classic, [.blue], .strobe(rate: 3, duty: 0.5), classic: .strobeBlue),
    Effect("classic.strobe.yellow", "Yellow Strobe", "bolt.fill", .classic, [.yellow], .strobe(rate: 3, duty: 0.5), classic: .strobeYellow),
    Effect("classic.strobe.cyan", "Cyan Strobe", "bolt.fill", .classic, [.cyan], .strobe(rate: 3, duty: 0.5), classic: .strobeCyan),
    Effect("classic.strobe.purple", "Purple Strobe", "bolt.fill", .classic, [.magenta], .strobe(rate: 3, duty: 0.5), classic: .strobePurple),
    Effect("classic.strobe.white", "White Strobe", "bolt.fill", .classic, [.white], .strobe(rate: 3, duty: 0.5), classic: .strobeWhite),
    Effect("classic.breathe7", "Rainbow Breathe", "lungs.fill", .classic, sevenColors, .breathe(period: 3, minimum: 0), classic: .breathe7),
  ]

  // MARK: Ambient

  private static let ambientEffects: [Effect] = [
    Effect("ambient.rainbow", "Rainbow Flow", "rainbow", .ambient, [], .rainbow(period: 14)),
    Effect("ambient.loop", "Color Loop", "arrow.trianglehead.2.clockwise.rotate.90", .ambient, hues, .fade(hold: 2, transition: 3)),
    Effect("ambient.aurora", "Aurora", "sparkles", .ambient, [.teal, .green, .mint, .violet, .purple], .drift(period: 9)),
    Effect("ambient.nebula", "Nebula", "atom", .ambient, [.indigo, .purple, .hotPink, .deepBlue], .drift(period: 10)),
    Effect("ambient.lava", "Lava Lamp", "drop.halffull", .ambient, [.crimson, .orange, .hotPink, .amber], .drift(period: 14)),
    Effect("ambient.cotton", "Cotton Candy", "cloud.fill", .ambient, [.pink, .lavender, .sky], .fade(hold: 2, transition: 4)),
    Effect("ambient.vaporwave", "Vaporwave", "sun.horizon.fill", .ambient, [.hotPink, .aqua, .violet], .fade(hold: 1.5, transition: 3)),
    Effect("ambient.cyberpunk", "Cyberpunk", "bolt.horizontal.fill", .ambient, [.hotPink, .cyan, .yellow, .violet], .fade(hold: 0.8, transition: 1.2)),
    Effect("ambient.neon", "Neon Nights", "lightbulb.led.wide.fill", .ambient, [.magenta, .electric, .cyan], .wave(period: 6)),
    Effect("ambient.galaxy", "Galaxy", "star.fill", .ambient, [.navy, .white, .lavender, .hotPink], .sparkle(rate: 5, density: 0.35, decay: 5)),
    Effect("ambient.pastel", "Pastel Dream", "paintpalette.fill", .ambient, [.peach, .mint, .lavender, .sky, .pink], .fade(hold: 2.5, transition: 4)),
    Effect("ambient.tropical", "Tropical", "beach.umbrella.fill", .ambient, [.coral, .aqua, .lime, .yellow], .fade(hold: 1.5, transition: 3)),
    Effect("ambient.citrus", "Citrus Splash", "seal.fill", .ambient, [.orange, .yellow, .lime], .fade(hold: 1, transition: 2.5)),
    Effect("ambient.berry", "Berry Smoothie", "diamond.fill", .ambient, [.crimson, .purple, .hotPink, .violet], .fade(hold: 1.5, transition: 3)),
    Effect("ambient.golden", "Golden Hour", "sun.haze.fill", .ambient, [.amber, .gold, .peach, .orange], .drift(period: 12)),
    Effect("ambient.moonlight", "Moonlight", "moon.fill", .ambient, [RGB(0.25, 0.35, 0.6), RGB(0.4, 0.5, 0.8), RGB(0.3, 0.25, 0.55)], .drift(period: 15)),
  ]

  // MARK: Nature

  private static let natureEffects: [Effect] = [
    Effect("nature.ocean", "Ocean", "water.waves", .nature, [.navy, .deepBlue, .teal, .aqua], .wave(period: 8)),
    Effect("nature.deepsea", "Deep Sea", "fish.fill", .nature, [.navy, .deepBlue, .indigo, .teal], .wave(period: 13)),
    Effect("nature.forest", "Forest", "tree.fill", .nature, [.forest, .green, .lime, .mint], .drift(period: 10)),
    Effect("nature.meadow", "Spring Meadow", "leaf.fill", .nature, [.lime, .yellow, .mint, .green], .fade(hold: 2, transition: 3)),
    Effect("nature.storm", "Thunderstorm", "cloud.bolt.fill", .nature, [RGB(0.08, 0.12, 0.4), RGB(0.85, 0.9, 1)], .lightning(frequency: 0.12)),
    Effect("nature.lightning", "Lightning", "bolt.fill", .nature, [RGB(0.14, 0.04, 0.3), .white], .lightning(frequency: 0.3)),
    Effect("nature.rain", "Gentle Rain", "cloud.rain.fill", .nature, [.deepBlue, .sky, .iceBlue], .sparkle(rate: 6, density: 0.3, decay: 6)),
    Effect("nature.stars", "Starry Night", "moon.stars.fill", .nature, [RGB(0.02, 0.04, 0.22), .white, .iceBlue], .sparkle(rate: 1.5, density: 0.6, decay: 0)),
    Effect("nature.fireflies", "Fireflies", "sparkle", .nature, [RGB(0.02, 0.1, 0.03), RGB(0.75, 1, 0.1)], .sparkle(rate: 2, density: 0.55, decay: 0)),
    Effect("nature.campfire", "Campfire", "flame.fill", .nature, [.ember, .orange, .amber], .flicker(rate: 5, depth: 0.55)),
    Effect("nature.fireplace", "Fireplace", "fireplace.fill", .nature, [.ember, .crimson, .orange, .amber], .flicker(rate: 3.5, depth: 0.5)),
    Effect("nature.candle", "Candlelight", "flame", .nature, [.candle, .amber], .flicker(rate: 7, depth: 0.35)),
    Effect("nature.sunrise", "Sunrise", "sunrise.fill", .nature, [.ember, .orange, .amber, .gold, .warmWhite], .drift(period: 14)),
    Effect("nature.sunset", "Sunset", "sunset.fill", .nature, [.amber, .coral, .hotPink, .purple, .indigo], .drift(period: 14)),
    Effect("nature.desert", "Desert Heat", "sun.dust.fill", .nature, [.amber, .orange, .coral, .gold], .wave(period: 9)),
    Effect("nature.arctic", "Arctic Ice", "snowflake", .nature, [.white, .iceBlue, .aqua, .sky], .wave(period: 10)),
    Effect("nature.volcano", "Volcano", "mountain.2.fill", .nature, [.crimson, .ember, .orange], .flicker(rate: 2, depth: 0.7)),
  ]

  // MARK: Party

  private static let partyEffects: [Effect] = [
    Effect("party.disco", "Disco", "figure.dance", .party, [], .disco(rate: 2.5)),
    Effect("party.rave", "Rave", "party.popper.fill", .party, [.magenta, .cyan, .lime, .electric], .strobe(rate: 7, duty: 0.4)),
    Effect("party.strobe", "Strobe Light", "flashlight.on.fill", .party, [.white], .strobe(rate: 9, duty: 0.25)),
    Effect("party.police", "Police Lights", "light.beacon.max.fill", .party, [.red, .blue], .police(period: 1.1)),
    Effect("party.siren", "Siren", "light.beacon.min.fill", .party, [.red], .siren(period: 1)),
    Effect("party.club", "Club Mix", "music.note.house.fill", .party, [.hotPink, .violet, .electric, .cyan], .jump(step: 0.45)),
    Effect("party.fireworks", "Fireworks", "fireworks", .party, [.red, .gold, .white, .electric, .magenta, .green], .fireworks),
    Effect("party.neon", "Neon Pulse", "waveform.path", .party, [.hotPink, .cyan, .violet], .pulse(period: 0.75, decay: 5)),
    Effect("party.heartbeat", "Heartbeat", "waveform.path.ecg", .party, [.red], .heartbeat(period: 1)),
    Effect("party.random", "Random Colors", "dice.fill", .party, [], .random(step: 1.4, smooth: true)),
    Effect("party.pop", "Color Pop", "burst.fill", .party, [], .random(step: 0.35, smooth: false)),
    Effect("party.laser", "Laser Show", "laser.burst", .party, [.lime, .magenta, .cyan, .red], .strobe(rate: 5, duty: 0.6)),
    Effect("party.glow", "Glow Party", "balloon.2.fill", .party, [.lime, .hotPink, .electric, .yellow], .breathe(period: 1.2, minimum: 0.15)),
    Effect("party.birthday", "Birthday", "birthday.cake.fill", .party, [.gold, .hotPink, .sky, .lime, .violet], .fade(hold: 0.4, transition: 0.6)),
  ]

  // MARK: Holidays

  private static let holidayEffects: [Effect] = [
    Effect("holiday.christmas", "Christmas", "gift.fill", .holiday, [.red, .green], .fade(hold: 1, transition: 1.5)),
    Effect("holiday.candycane", "Candy Cane", "gift", .holiday, [.red, .white], .jump(step: 0.7)),
    Effect("holiday.winter", "Winter Wonderland", "snowflake.circle.fill", .holiday, [RGB(0.3, 0.42, 0.6), .white, .iceBlue], .sparkle(rate: 1.5, density: 0.7, decay: 0)),
    Effect("holiday.halloween", "Halloween", "moon.haze.fill", .holiday, [.orange, .purple], .flicker(rate: 2.5, depth: 0.45)),
    Effect("holiday.spooky", "Spooky", "eye.fill", .holiday, [RGB(0.12, 0.02, 0.22), RGB(0.4, 1, 0.1)], .lightning(frequency: 0.2)),
    Effect("holiday.valentine", "Valentine", "heart.fill", .holiday, [.red, .pink, .rose], .fade(hold: 1.5, transition: 2)),
    Effect("holiday.love", "Love Beat", "heart.circle.fill", .holiday, [.hotPink, .red], .heartbeat(period: 0.9)),
    Effect("holiday.stpatrick", "St. Patrick’s Day", "leaf.circle.fill", .holiday, [.green, .forest, .lime, .gold], .fade(hold: 1, transition: 2)),
    Effect("holiday.easter", "Easter Pastels", "carrot.fill", .holiday, [.lavender, .mint, .peach, RGB(1, 0.95, 0.5), .sky], .fade(hold: 1.5, transition: 2.5)),
    Effect("holiday.independence", "Stars & Stripes", "flag.fill", .holiday, [.red, .white, .blue], .jump(step: 0.8)),
    Effect("holiday.newyear", "New Year’s Eve", "crown.fill", .holiday, [RGB(0.5, 0.36, 0.08), .white, .gold], .sparkle(rate: 8, density: 0.45, decay: 7)),
    Effect("holiday.diwali", "Diwali", "light.max", .holiday, [.gold, .orange, .magenta, .amber], .flicker(rate: 4, depth: 0.35)),
    Effect("holiday.hanukkah", "Hanukkah", "star.circle.fill", .holiday, [.blue, .white, .sky], .fade(hold: 1.5, transition: 2)),
    Effect("holiday.lunar", "Lunar New Year", "lamp.table.fill", .holiday, [.red, .gold, .crimson], .flicker(rate: 1.5, depth: 0.3)),
    Effect("holiday.pride", "Pride", "rainbow", .holiday, [.red, .orange, .yellow, .green, .blue, .violet], .fade(hold: 0.8, transition: 1.2)),
    Effect("holiday.carnival", "Carnival", "theatermasks.fill", .holiday, [.yellow, .green, .purple, .red], .jump(step: 0.4)),
  ]

  // MARK: Scenes

  private static let sceneEffects: [Effect] = [
    Effect("scene.movie", "Movie Night", "popcorn.fill", .scenes, [RGB(0.05, 0.08, 0.35), RGB(0.12, 0.05, 0.3)], .drift(period: 20)),
    Effect("scene.gaming", "Gaming RGB", "gamecontroller.fill", .scenes, [], .rainbow(period: 4)),
    Effect("scene.tv", "Fake TV", "tv.fill", .scenes, [.sky, .white, .iceBlue, .amber, .teal], .tv),
    Effect("scene.cozy", "Cozy Glow", "sofa.fill", .scenes, [.candle, .amber, .warmWhite], .flicker(rate: 1.4, depth: 0.18)),
    Effect("scene.romance", "Romance", "wineglass.fill", .scenes, [RGB(0.7, 0.04, 0.12), RGB(0.8, 0.4, 0.1)], .flicker(rate: 2.2, depth: 0.3)),
    Effect("scene.reading", "Reading", "book.fill", .scenes, [RGB.kelvin(3200)], .solid),
    Effect("scene.focus", "Focus", "brain.head.profile", .scenes, [RGB.kelvin(5200)], .solid),
    Effect("scene.night", "Night Light", "moon.zzz.fill", .scenes, [RGB(0.22, 0.05, 0)], .solid),
  ]

  // MARK: Relax

  private static let relaxEffects: [Effect] = [
    Effect("relax.meditation", "Meditation", "figure.mind.and.body", .relax, [.indigo, .violet], .breathe(period: 8, minimum: 0.25)),
    Effect("relax.478", "4-7-8 Breathing", "lungs.fill", .relax, [.teal, .sky], .breathing478, usesSpeed: false),
    Effect("relax.calm", "Calm Waters", "drop.fill", .relax, [.teal, .aqua, .sky], .wave(period: 14)),
    Effect("relax.unwind", "Unwind", "cup.and.saucer.fill", .relax, [.amber, .peach], .breathe(period: 10, minimum: 0.5)),
    Effect("relax.spa", "Spa", "hands.and.sparkles.fill", .relax, [.mint, .aqua, .teal], .drift(period: 16)),
    Effect("relax.yoga", "Yoga Flow", "figure.yoga", .relax, [.lavender, .violet, .pink], .wave(period: 12)),
    Effect("relax.sleep", "Sleep Fade", "bed.double.fill", .relax, [.amber, .orange, .ember, RGB(0.15, 0.02, 0), .off], .ramp(duration: 1800), usesSpeed: false),
    Effect("relax.wake", "Wake-Up Sunrise", "alarm.fill", .relax, [.off, RGB(0.2, 0.02, 0), .ember, .orange, .amber, .gold, .warmWhite, RGB.kelvin(5000)], .ramp(duration: 900), usesSpeed: false),
  ]

  // MARK: Music

  private static let musicEffects: [Effect] = [
    Effect("music.pulse", "Beat Pulse", "waveform", .music, [.hotPink, .electric, .cyan, .lime, .orange], .music(.pulse)),
    Effect("music.spectrum", "Spectrum", "music.note", .music, [], .music(.spectrum)),
    Effect("music.party", "Party Beat", "music.quarternote.3", .music, [], .music(.disco)),
    Effect("music.strobe", "Bass Strobe", "speaker.wave.3.fill", .music, [.white], .music(.strobe)),
    Effect("music.mellow", "Mellow Groove", "headphones", .music, [.amber, .coral, .pink], .music(.mellow)),
  ]
}
