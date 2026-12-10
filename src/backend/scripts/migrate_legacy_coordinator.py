"""Explicitly migrate one legacy Coordinator to a team-scoped Supervisor.

Run from ``src/backend`` only after owner authorization and after confirming
the user's intended team assignments. The operation is atomic and invalidates
all previously issued access tokens for the account.
"""

from __future__ import annotations

import argparse
from uuid import UUID

from app.database import engine
from app.models import SupervisorAssignment, Team, User
from sqlalchemy import select
from sqlalchemy.orm import Session


def migrate(user_id: UUID, team_ids: list[UUID]) -> int:
    """Convert an explicitly selected account and assign only selected teams."""
    if not team_ids or len(set(team_ids)) != len(team_ids):
        raise ValueError("Provide one or more unique team IDs")

    with Session(engine) as session, session.begin():
        user = session.scalar(select(User).where(User.id == user_id).with_for_update())
        if user is None or user.system_role != "coordinator":
            raise ValueError("Selected account is not a legacy Coordinator")

        teams = list(
            session.scalars(
                select(Team).where(Team.id.in_(team_ids)).with_for_update()
            ).all()
        )
        if {team.id for team in teams} != set(team_ids):
            raise ValueError("One or more selected teams do not exist")

        existing_assignments = list(
            session.scalars(
                select(SupervisorAssignment).where(
                    SupervisorAssignment.team_id.in_(team_ids)
                )
            ).all()
        )
        if existing_assignments:
            raise ValueError("A selected team already has a supervisor assignment")

        user.system_role = "supervisor"
        user.auth_token_version += 1
        for team_id in team_ids:
            session.add(SupervisorAssignment(team_id=team_id, supervisor_id=user.id))

    return len(team_ids)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--user-id", required=True, type=UUID)
    parser.add_argument("--team-id", action="append", required=True, type=UUID)
    parser.add_argument(
        "--confirm-legacy-coordinator-migration",
        action="store_true",
        help="Confirm the owner-approved explicit migration and token invalidation.",
    )
    arguments = parser.parse_args()
    if not arguments.confirm_legacy_coordinator_migration:
        parser.error("explicit confirmation flag is required before migration")
    count = migrate(arguments.user_id, arguments.team_id)
    print(
        "Legacy account migrated to team-scoped Supervisor; "
        f"explicit assignments created: {count}."
    )


if __name__ == "__main__":
    main()
