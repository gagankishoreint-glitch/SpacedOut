import XCTest
@testable import SpacedOutCore

@MainActor
final class FocusAccountabilityTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func test_commitmentAndMilestoneTrackingAreUserRecorded() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Write project brief",
            estimatedDurationSeconds: 1800,
            milestoneTitles: ["Outline", "Draft"],
            at: start
        )

        XCTAssertEqual(commitment.milestones.count, 2)
        try manager.completeMilestone(
            commitmentID: commitment.id,
            milestoneID: commitment.milestones[0].id,
            sessionID: nil,
            at: start.addingTimeInterval(60)
        )

        XCTAssertEqual(manager.commitments[0].milestones[0].completedAt, start.addingTimeInterval(60))
        XCTAssertNil(manager.commitments[0].milestones[1].completedAt)
    }

    func test_pauseAndResumeMeasureOnlyRunningTime() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Review document",
            estimatedDurationSeconds: 1800,
            milestoneTitles: [],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.pauseSession(id: session.id, at: start.addingTimeInterval(120))
        try manager.resumeSession(id: session.id, at: start.addingTimeInterval(300))

        XCTAssertEqual(
            try manager.elapsedSeconds(sessionID: session.id, at: start.addingTimeInterval(420)),
            240
        )
    }

    func test_breakTimeIsExcludedFromElapsedTime() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Prepare presentation",
            estimatedDurationSeconds: 1800,
            milestoneTitles: [],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.beginBreak(id: session.id, at: start.addingTimeInterval(60))
        try manager.endBreak(id: session.id, at: start.addingTimeInterval(300))

        XCTAssertEqual(
            try manager.elapsedSeconds(sessionID: session.id, at: start.addingTimeInterval(420)),
            180
        )
    }

    func test_invalidTransitionDoesNotMutateSession() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Plan focus block",
            estimatedDurationSeconds: 1800,
            milestoneTitles: [],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        XCTAssertThrowsError(
            try manager.resumeSession(id: session.id, at: start.addingTimeInterval(60))
        ) { error in
            XCTAssertEqual(
                error as? FocusAccountabilityError,
                .invalidTransition(from: .running, action: "resume")
            )
        }
        XCTAssertEqual(manager.sessions[0].status, .running)
    }

    func test_completionOutcomeIsExplicitAndNoOutcomeIsInferred() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Draft report",
            estimatedDurationSeconds: 1800,
            milestoneTitles: ["Outline"],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.completeMilestone(
            commitmentID: commitment.id,
            milestoneID: commitment.milestones[0].id,
            sessionID: session.id,
            at: start.addingTimeInterval(30)
        )
        try manager.endSession(
            id: session.id,
            outcome: .partial,
            at: start.addingTimeInterval(300)
        )

        XCTAssertEqual(manager.sessions[0].status, .ended)
        XCTAssertEqual(manager.sessions[0].outcome, .partial)
        XCTAssertEqual(manager.sessions[0].progressEvents.last?.outcome, .partial)
        XCTAssertEqual(manager.sessions[0].progressEvents.last?.kind, .sessionEnded)
    }

    func test_interruptionEventsAreVisibleAndDoNotInferDistraction() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Organize notes",
            estimatedDurationSeconds: 1800,
            milestoneTitles: [],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.recordInterruption(
            sessionID: session.id,
            kind: .systemSleep,
            at: start.addingTimeInterval(90)
        )

        XCTAssertEqual(manager.sessions[0].interruptionEvents.count, 1)
        XCTAssertEqual(manager.sessions[0].interruptionEvents[0].kind, .systemSleep)
        XCTAssertEqual(manager.sessions[0].status, .running)
    }

    func test_progressReportStoresWhereTheUserStoppedAndWhatRemains() throws {
        let manager = FocusAccountabilityManager()
        let commitment = try manager.createCommitment(
            title: "Write launch checklist",
            estimatedDurationSeconds: 1800,
            milestoneTitles: [],
            at: start
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.recordProgress(
            sessionID: session.id,
            completedThrough: "Finished the first two checklist sections",
            remaining: "Review release notes and verify the DMG",
            at: start.addingTimeInterval(120)
        )

        XCTAssertEqual(
            manager.sessions[0].progressReport?.completedThrough,
            "Finished the first two checklist sections"
        )
        XCTAssertEqual(
            manager.sessions[0].progressReport?.remaining,
            "Review release notes and verify the DMG"
        )
        XCTAssertEqual(manager.sessions[0].progressEvents.last?.kind, .progressReported)
    }

    func test_ambitionCommitmentReflectionAndGrowthStayExplicit() throws {
        let manager = FocusAccountabilityManager()
        let ambition = try manager.createAmbition(
            title: "Become a stronger writer",
            purpose: "Produce clear work without avoiding difficult chapters",
            at: start
        )
        let commitment = try manager.createCommitment(
            title: "Draft the opening chapter",
            estimatedDurationSeconds: 1800,
            milestoneTitles: ["Outline", "Draft"],
            at: start,
            ambitionID: ambition.id
        )
        let session = try manager.startSession(commitmentID: commitment.id, at: start)

        try manager.endSession(
            id: session.id,
            outcome: .partial,
            at: start.addingTimeInterval(300)
        )
        try manager.recordReflection(
            sessionID: session.id,
            outcome: .partial,
            completedThrough: "Completed the outline",
            remaining: "Write the first draft",
            learned: "Starting with an outline reduced hesitation",
            nextAdjustment: "Use the outline as the first checkpoint",
            at: start.addingTimeInterval(330)
        )

        XCTAssertEqual(manager.commitments[0].ambitionID, ambition.id)
        XCTAssertEqual(manager.reflections.count, 1)
        XCTAssertEqual(manager.growthSummary().partialSessions, 1)
        XCTAssertEqual(manager.growthSummary().reflectionCount, 1)
    }
}
