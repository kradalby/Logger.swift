import Testing

@testable import Logger

@Suite struct LoggerTests {
  @Test func defaultsToInfo() {
    #expect(Logger().logLevel == .INFO)
  }

  @Test(arguments: [
    (1, LogLevel.ERROR), (2, .WARNING), (3, .INFO), (4, .DEBUG), (5, .TRACE),
    (0, .INFO), (6, .INFO),
  ])
  func levelFromInt(_ level: Int, _ expected: LogLevel) {
    #expect(Logger(level).logLevel == expected)
  }
}
