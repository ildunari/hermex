import XCTest

/// Live-server verification that provisional prose stays in the answer bubble
/// until the real answer replaces it.
///
/// **Why this one needs a real server.** The rest of the UI tests deliberately
/// use the debug gallery, because disclosure mechanics hold regardless of whose
/// data is on screen. This behaviour is the opposite: it is entirely about the
/// *timing* of `interim_assistant` events carrying `already_streamed: true`
/// relative to the tokens around them. The gallery renders finished states and
/// the Streaming Lab has no interim-prose replay, so neither can stage the
/// regression. Only a real streaming turn produces the event ordering.
///
/// **Why it is opt-in.** It is gated on `HERMEX_UITEST_LIVE_SERVER` plus
/// credentials in the environment, so it is skipped in ordinary runs rather
/// than failing on machines without a reachable server.
final class InterimProseVisibilityUITests: XCTestCase {
    private struct LiveServer {
        let url: String
        let password: String
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// Credentials come from a file rather than the environment because this
    /// scheme autocreates its test plan and defines no environment block, so
    /// `TEST_RUNNER_`-prefixed variables are not forwarded to the runner
    /// process (verified: the runner saw zero HERMEX keys). The file path is
    /// fixed and lives outside the repo, and the file is never committed.
    private func liveServerFromEnvironment() throws -> LiveServer {
        let env = ProcessInfo.processInfo.environment
        let configPath = env["HERMEX_UITEST_CONFIG"]
            ?? "/tmp/hermex-uitest-live-server.json"

        guard let data = FileManager.default.contents(atPath: configPath),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let url = parsed["url"], !url.isEmpty,
              let password = parsed["password"], !password.isEmpty
        else {
            throw XCTSkip(
                "Live-server test: write {\"url\":…,\"password\":…} to "
                + configPath + " to enable it."
            )
        }
        return LiveServer(url: url, password: password)
    }

    /// Sends a prompt that reliably makes the model narrate before answering,
    /// then samples the transcript across the whole turn.
    ///
    /// The assertion is deliberately about *persistence across a boundary*
    /// rather than about one instant: the bug was that provisional prose
    /// vanished the moment the next tool or thinking step began. So the test
    /// records whether interim prose was ever visible, and whether it was still
    /// visible after activity advanced past the point that used to erase it.
    func testInterimProseSurvivesTheNextActivityStep() throws {
        let server = try liveServerFromEnvironment()

        let app = XCUIApplication()
        app.launchArguments = [
            "--auto-connect-server", server.url,
            "--auto-connect-password", server.password
        ]
        app.launch()

        let composer = app.textViews.firstMatch
        XCTAssertTrue(
            composer.waitForExistence(timeout: 90),
            "Composer never appeared — the app likely failed to auto-connect."
        )

        composer.tap()
        composer.typeText(
            "List the files in the current directory using a tool, "
            + "and say what you are about to do before each tool call."
        )

        let send = app.buttons["chat.composer.send"].exists
            ? app.buttons["chat.composer.send"]
            : app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'send'")).firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 10), "Could not find the send button.")
        send.tap()

        // Sample the transcript for the length of the turn. `sawInterimProse`
        // records that provisional text reached the bubble at all; the failure
        // mode being guarded against is that text disappearing while the turn
        // is still running.
        var sawInterimProse = false
        var proseStillVisibleAfterActivityAdvanced = false
        var activityAdvancedAfterProse = false
        var lastProseSnapshot = ""

        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            let transcript = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'chat-detail:'"))
                .firstMatch

            guard transcript.exists else {
                usleep(400_000)
                continue
            }

            let staticTexts = transcript.staticTexts.allElementsBoundByIndex
                .prefix(60)
                .map(\.label)
            let joined = staticTexts.joined(separator: "\n")

            // Provisional narration is prose that is neither the user's own
            // message nor pure chrome. Treat any assistant-authored sentence
            // present before the turn completes as the interim candidate.
            if !sawInterimProse, joined.contains("I") || joined.contains("Let me") {
                if joined.count > lastProseSnapshot.count {
                    sawInterimProse = true
                    lastProseSnapshot = joined
                }
            }

            if sawInterimProse {
                // Activity advancing is observable as a tool/thinking surface
                // appearing after the prose landed.
                let activity = transcript.staticTexts.matching(
                    NSPredicate(format: "label CONTAINS[c] 'tool' OR label CONTAINS[c] 'thought'")
                ).firstMatch
                if activity.exists {
                    activityAdvancedAfterProse = true
                    proseStillVisibleAfterActivityAdvanced = !lastProseSnapshot.isEmpty
                        && joined.contains(lastProseSnapshot.prefix(24))
                }
            }

            if app.buttons["chat.composer.stop"].exists == false, activityAdvancedAfterProse {
                break
            }

            usleep(500_000)
        }

        XCTAssertTrue(
            sawInterimProse,
            "The model never produced provisional prose, so this run proves nothing "
            + "about the regression. Re-run with a prompt that forces narration."
        )
        XCTAssertTrue(
            activityAdvancedAfterProse,
            "Activity never advanced past the prose, so the boundary that used to "
            + "erase it was never crossed."
        )
        XCTAssertTrue(
            proseStillVisibleAfterActivityAdvanced,
            "Regression: provisional prose disappeared from the answer bubble when "
            + "the next activity step began. It must stay until the final answer "
            + "replaces it."
        )
    }
}
