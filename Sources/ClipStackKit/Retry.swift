/// Asks again after short pauses, for apps that are still preparing an answer.
///
/// Returns the first result that is settled, or else the last one once the pauses run
/// out, the time budget is spent, or the task is cancelled.
func retrying<Result>(
    after pauses: [Duration],
    budget: Duration,
    sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    attempt: () -> Result,
    isSettled: (Result) -> Bool
) async -> (result: Result, attempts: Int) {
    let clock = ContinuousClock()
    let deadline = clock.now + budget
    var result = attempt()
    var attempts = 1
    for pause in pauses {
        guard !isSettled(result), clock.now + pause < deadline else { break }
        do { try await sleep(pause) } catch { break }
        result = attempt()
        attempts += 1
    }
    return (result, attempts)
}
