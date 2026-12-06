Feature: Milestone submission and supervisor approval rules
  Students submit milestone work and only the team's current supervisor may
  approve a pending submission.

  Scenario: A submission before the deadline is on time
    Given a student has a milestone with a future deadline
    When the student submits a valid link
    Then the submission is accepted
    And the submission is marked on time

  Scenario: A submission after the deadline is late
    Given a student has a milestone with a passed deadline
    When the student submits a valid link
    Then the submission is accepted
    And the submission is marked late

  Scenario: The assigned supervisor can approve a pending submission
    Given the student has submitted a link awaiting review
    When the assigned supervisor approves the submission
    Then the approval is recorded for the assigned supervisor

  Scenario: An unassigned supervisor cannot approve a team's submission
    Given the student has submitted a link awaiting review
    When an unassigned supervisor attempts to approve the submission
    Then the approval is rejected without creating a review

  Scenario: A student cannot approve their own submission
    Given the student has submitted a link awaiting review
    When the student attempts to approve the submission
    Then the approval is rejected without creating a review
