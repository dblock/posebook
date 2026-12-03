---
name: posebook-people
description: Look up a person in Posebook by name, such as a model or coordinator, with contact details, programs, paused status, coordinator notes, and upcoming, past, and canceled bookings, from its GraphQL API. Use when asked about someone in a Posebook program, how to reach them, or when they last or next posed.
---

# Posebook People

Find people in the programs the user's Posebook account manages and summarize their memberships and bookings. The API has no search by name, so find people through program rosters.

## Running Queries

`<plugin>` below is the directory two levels above this skill's base directory. Run queries with `<plugin>/scripts/posebook-graphql QUERY_FILE 'VARIABLES_JSON'`; it prints the JSON response and exits 1 with the errors on standard error when a request fails. If it reports no token, follow the setup in `<plugin>/README.md` and never ask for the token in chat.

## Finding Someone

1. List the programs with `<plugin>/queries/programs.graphql`, passing `cursor` from `nextCursor` until it is `null`.
2. Read each program's members with `<plugin>/queries/members.graphql` and `{"program": "<id>"}`, paging the same way.
3. Match the name case-insensitively against `user.name`, `user.displayName`, and `displayNameOverride`, also by first name alone. When several people match, list them with their programs and ask which one is meant.

Someone who only booked, without a current membership, appears only in bookings; when no member matches, look through the programs' recent bookings for the name.

## Describing Someone

- **Contact**: `phone` (E.164), `email`, and `instagramHandle`, which is `null` unless they allow tagging. Share contact details only with the user, not in drafts for others, unless asked.
- **Membership**: each program's `roles`, when they joined (`createdAt`), whether participation is paused and why, when they were invited to book, and the private coordinator `notes`.
- **Bookings**: read `<plugin>/queries/bookings.graphql` per program and keep the nodes whose `user.id` is theirs. Use `endsAfter` now for upcoming sessions, and `descending: true` with `endsAfter` a year ago for the latest past ones. `displayStatus` is what the web shows, such as Booked or Completed; canceled and rescheduled bookings have a `reason`.

Give dates in the program's `timeZone`. A user that the account cannot see is `null`; say that they are not in any program the account manages.
