---
name: posebook-roster
description: Summarize a Posebook program's roster of participants and coordinators from its GraphQL API, such as who is paused, who was invited but never booked, who has not posed in a while, and how often each person posed. Use when asked about a Posebook program's participants, models, coordinators, or who to invite back.
---

# Posebook Roster

Summarize the members of a program the user's Posebook account manages, with their booking history.

## Running Queries

`<plugin>` below is the directory two levels above this skill's base directory. Run queries with `<plugin>/scripts/posebook-graphql QUERY_FILE 'VARIABLES_JSON'`; it prints the JSON response and exits 1 with the errors on standard error when a request fails. If it reports no token, follow the setup in `<plugin>/README.md` and never ask for the token in chat.

## Reading the Roster

1. Find the program with `<plugin>/queries/programs.graphql`; when there are several and the user did not name one, ask which. `program` accepts an `id` or `slug`.
2. Read its members with `<plugin>/queries/members.graphql`, passing `{"program": "<id>", "role": "participant"}` for participants or `"program_coordinator"` for coordinators, and `cursor` from `nextCursor` until it is `null`.
3. Read confirmed bookings with `<plugin>/queries/bookings.graphql`, passing `status: "confirmed"`, `descending: true`, and `endsAfter` as far back as the question needs, such as a year, paging the same way. Group them by `user.id` for each member's latest and next session and session count.

## Answering

- **Paused**: `participantPaused`, with `participantPauseReason`.
- **Invited but never booked**: `bookingInvitedAt` is set and they have no bookings.
- **Not posed lately**: their latest past booking is older than the period asked about, or they have none.
- **Inactive accounts**: `user.active` is `false`; they cannot book.

Name people by `displayNameOverride`, `displayName`, or `name`, in that order, and give dates in the program's `timeZone`. Keep coordinator `notes` and contact details to the user's own questions.
