import Foundation

/// Single source of truth for the bot-move pacing constants used by
/// `GameViewModel.botMoveDelay` and the lobby's speed picker:
///
/// - ``interactive``: the production default applied when no UI test
///   flag is set. Slow enough that an observer can read each move on
///   the felt. The lobby's user-chosen Bot speed picker overrides this
///   with values from `BotMoveSpeed` for live `bin/sim` and App Store
///   builds.
///
/// - ``testFast``: the test-flag value applied only when
///   ``UITestFlags.fastBotDelay`` is present. **Never** applied to a
///   manually launched simulator session — `bin/sim` and shipped builds
///   keep the picker speed. Set to a small non-zero duration so SwiftUI
///   gets a render cycle between consecutive bot moves; the centered
///   action banner and the auction-trail pills need at least one tick
///   to land before the next event re-keys them. A literal `.zero`
///   collapses multi-action bot stretches into a single SwiftUI tick
///   and the user-visible UI never updates between them.
///
/// - ``instant``: zero for the instant speed setting, the "Watch bots"
///   demo and the passer's explicit "Play out now" choice.
public enum BotPacing {
    /// Production default — applied when no test flag forces an override.
    public static let interactive: Duration = .milliseconds(500)

    /// Keep all three cards visible while the whister controls the viewer's hand.
    public static let delegatedTrickHold: Duration = .milliseconds(1500)

    /// Minimum time between individual plays when the passer chooses to watch.
    public static let watchedCard: Duration = .milliseconds(1500)

    /// The lobby's normal and slow reading speeds.
    public static let normal: Duration = .milliseconds(1200)
    public static let slow: Duration = .milliseconds(2200)

    /// Applied **only** when the `-uiTestFastBotDelay` launch flag is
    /// present. Not used by manual sim runs.
    public static let testFast: Duration = .milliseconds(10)

    /// Skip pacing without skipping any bot decisions.
    public static let instant: Duration = .zero
}
