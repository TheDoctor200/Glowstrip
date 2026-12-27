import Foundation

/// A day of the week, numbered from Monday as the controllers do.
enum Weekday: Int, Codable, CaseIterable, Identifiable, Hashable, Sendable {
  case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

  var id: Int { rawValue }

  /// Creates a day from `Calendar`'s numbering, which starts with Sunday as 1.
  init(calendarWeekday: Int) {
    self = Weekday(rawValue: (calendarWeekday + 5) % 7 + 1) ?? .monday
  }

  var calendarWeekday: Int { rawValue % 7 + 1 }
  var next: Weekday { Weekday(rawValue: rawValue % 7 + 1) ?? .monday }

  var name: String { Calendar.current.standaloneWeekdaySymbols[calendarWeekday - 1] }
  var shortName: String { Calendar.current.shortStandaloneWeekdaySymbols[calendarWeekday - 1] }
  var initial: String { Calendar.current.veryShortStandaloneWeekdaySymbols[calendarWeekday - 1] }

  static let everyDay = Set(allCases)
  static let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
  static let weekend: Set<Weekday> = [.saturday, .sunday]

  /// Every day, starting with the first day of the week where the person lives.
  static var ordered: [Weekday] {
    let first = Weekday(calendarWeekday: Calendar.current.firstWeekday)
    return (0..<7).compactMap { Weekday(rawValue: (first.rawValue - 1 + $0) % 7 + 1) }
  }
}

/// A moment in the week when a strip switches on or off.
struct ScheduleEvent: Hashable, Sendable {
  var weekday: Weekday
  /// Minutes since midnight.
  var minute: Int
  var turnsOn: Bool
}

/// A time profile for one controller: when to switch on, when to switch off, and on which days.
struct ScheduleProfile: Codable, Identifiable, Equatable, Sendable {
  var id = UUID()
  var name = ""
  var isEnabled = true
  var turnsOn = true
  /// Minutes since midnight.
  var onMinute = 18 * 60
  var turnsOff = true
  var offMinute = 23 * 60
  /// The days the profile starts on.
  var weekdays = Weekday.everyDay

  /// Whether the strip switches off on the day after it switched on.
  var endsNextDay: Bool { turnsOn && turnsOff && offMinute <= onMinute }

  var isValid: Bool { (turnsOn || turnsOff) && !weekdays.isEmpty && !(turnsOn && turnsOff && onMinute == offMinute) }

  var events: [ScheduleEvent] {
    guard isEnabled, isValid else { return [] }
    return weekdays.flatMap { day in
      var events: [ScheduleEvent] = []
      if turnsOn { events.append(ScheduleEvent(weekday: day, minute: onMinute, turnsOn: true)) }
      if turnsOff { events.append(ScheduleEvent(weekday: endsNextDay ? day.next : day, minute: offMinute, turnsOn: false)) }
      return events
    }
  }

  var repeatText: String {
    if weekdays == Weekday.everyDay { return "Every day" }
    if weekdays == Weekday.weekdays { return "Weekdays" }
    if weekdays == Weekday.weekend { return "Weekends" }
    if weekdays.count == 1, let day = weekdays.first { return "Every \(day.name)" }
    return Weekday.ordered.filter(weekdays.contains).map(\.shortName).joined(separator: ", ")
  }

  var timeText: String {
    switch (turnsOn, turnsOff) {
    case (true, true): "\(Self.format(onMinute)) – \(Self.format(offMinute))"
    case (true, false): "On at \(Self.format(onMinute))"
    default: "Off at \(Self.format(offMinute))"
    }
  }

  static func format(_ minute: Int) -> String {
    date(for: minute).formatted(date: .omitted, time: .shortened)
  }

  static func date(for minute: Int) -> Date {
    Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
  }

  static func minute(of date: Date) -> Int {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
  }
}

/// Finds when the events of a week happen on the calendar.
enum ScheduleTimeline {
  typealias Occurrence = (date: Date, event: ScheduleEvent)

  /// The most recent event after `start`, up to and including `end`. Only the last week counts.
  static func latest(_ events: Set<ScheduleEvent>, after start: Date, through end: Date, calendar: Calendar = .current) -> Occurrence? {
    occurrences(events, around: end, days: -7...0, calendar: calendar)
      .filter { $0.date > start && $0.date <= end }
      .max { isEarlier($0, $1) }
  }

  /// The first event after `date`.
  static func next(_ events: Set<ScheduleEvent>, after date: Date, calendar: Calendar = .current) -> Occurrence? {
    occurrences(events, around: date, days: 0...7, calendar: calendar)
      .filter { $0.date > date }
      .min { isEarlier($0, $1) }
  }

  /// When two profiles disagree about the same minute, switching on comes last and wins.
  private static func isEarlier(_ first: Occurrence, _ second: Occurrence) -> Bool {
    first.date == second.date ? !first.event.turnsOn && second.event.turnsOn : first.date < second.date
  }

  private static func occurrences(
    _ events: Set<ScheduleEvent>, around date: Date, days: ClosedRange<Int>, calendar: Calendar
  ) -> [Occurrence] {
    days.flatMap { offset -> [Occurrence] in
      guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: date)) else { return [] }
      let weekday = Weekday(calendarWeekday: calendar.component(.weekday, from: day))
      return events.filter { $0.weekday == weekday }.compactMap { event in
        calendar.date(bySettingHour: event.minute / 60, minute: event.minute % 60, second: 0, of: day).map { ($0, event) }
      }
    }
  }
}

/// What to store in a controller that has its own clock. It holds a single time to switch on and a
/// single time to switch off, so with more profiles it gets whichever times come next.
struct ControllerTimers: Equatable, Sendable {
  struct Slot: Equatable, Sendable {
    var minute: Int
    var weekdays: Set<Weekday>
  }

  var on: Slot?
  var off: Slot?
  /// Events the controller has no room for, which the app has to take care of.
  var remaining: Set<ScheduleEvent> = []

  init(events: Set<ScheduleEvent>, after date: Date, calendar: Calendar = .current) {
    on = Self.slot(for: events.filter(\.turnsOn), after: date, calendar: calendar)
    off = Self.slot(for: events.filter { !$0.turnsOn }, after: date, calendar: calendar)
    remaining = events.filter { $0.minute != ($0.turnsOn ? on : off)?.minute }
  }

  private static func slot(for events: Set<ScheduleEvent>, after date: Date, calendar: Calendar) -> Slot? {
    guard let next = ScheduleTimeline.next(events, after: date, calendar: calendar) else { return nil }
    let minute = next.event.minute
    return Slot(minute: minute, weekdays: Set(events.filter { $0.minute == minute }.map(\.weekday)))
  }
}
