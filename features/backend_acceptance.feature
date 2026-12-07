Feature: GradTrack student and supervisor workflows
  The real HTTP API must enforce the core project workflows and permissions.

  Scenario: Student registers and logs in
    Given a new synthetic student account is registered
    When the student logs in reads and updates their profile
    Then the profile matches the registered student

  Scenario: Student creates a team and loads the dashboard data
    Given an authenticated synthetic student
    When the student creates a team
    Then the student can load the team, task list, and milestone list

  Scenario: Team leader assigns a task and its member completes it
    Given a student-led team and a teammate exist
    When the leader assigns a task to the teammate
    And the teammate marks the task done
    Then the task list shows the completed task

  Scenario: Student revises a returned milestone submission
    Given a team has an assigned supervisor and a milestone
    When the student submits a milestone link
    And the supervisor returns it with feedback
    And the supervisor moves the milestone deadline into the past
    And the student submits a revision
    Then the student can read the returned feedback
    Then the milestone history contains both submission versions with the correct late flags

  Scenario: Only the assigned supervisor can review a submission
    Given a team has an assigned supervisor and a milestone
    When the student uploads a synthetic milestone file
    Then the assigned supervisor sees the submission in the pending queue
    And an unassigned supervisor cannot approve the submission
    And a student cannot approve the submission
    When the assigned supervisor approves the submission
    Then the student can read the approval decision and authorized file download

  Scenario: Student can pause resume and finish multiple focus sessions
    Given an authenticated synthetic student
    When the student starts two focus sessions and pauses and resumes one twice
    And the student finishes the first focus session
    Then both sessions are present and the first has a final duration

  Scenario: Student reads a deadline reminder and receives a read receipt
    Given an authenticated synthetic student
    When the student creates a task due within seven days
    Then the task reminder can be marked read and is no longer unread
