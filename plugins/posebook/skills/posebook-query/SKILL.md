---
name: posebook-query
description: Answer any question about Posebook venues, programs, rosters, bookings, people, or, for system admins, system events such as failed jobs and sync errors, by writing GraphQL queries against its read-only API with the user's API token, and set up the token. Use for Posebook questions that the schedule, people, and roster skills do not cover, such as counts, trends, or cancellation reasons, or when the token needs setting up.
---

# Posebook Query

Posebook serves a read-only GraphQL API at `POST /graphql`, acting as the account that owns the API token and seeing exactly what that account manages on the web. It cannot change anything; for bookings, invitations, or settings, point the user to the web pages.

## Running Queries

`<plugin>` below is the directory two levels above this skill's base directory. `<plugin>/schema.graphql` describes every type and field. Run a saved query from `<plugin>/queries` or write one on standard input:

```sh
<plugin>/scripts/posebook-graphql - '{"program": "figure-drawing"}' <<'GRAPHQL'
query($program: ID!) {
  program(id: $program) {
    name
    bookings(status: "canceled", descending: true) {
      nodes { date reason user { name } }
      nextCursor
    }
  }
}
GRAPHQL
```

The script prints the JSON response and exits 1, with the errors on standard error, when the request or a field fails.

## Rules of the API

- Lists are pages of up to 50 `nodes`. Pass `nextCursor` as `cursor`, with the same other arguments, until it is `null`; never assume one page is everything.
- Records beyond the account's reach and unknown IDs are `null`, never errors.
- `bookings` are ordered by end time and take `status` (`confirmed`, `canceled`, or `rescheduled`), `endsAfter`, `endsBefore`, and `descending`. A booking's `date` is in the program's `timeZone`.
- Account settings such as `roles` are `null` on other users, and `instagramHandle` is `null` unless they allow tagging.

## Setup

1. Create a token on the Posebook profile's **API** tab, named after the tool, such as Claude Code. It is shown once.
2. Copy it, then save it without pasting it into chat:

   ```sh
   mkdir -p ~/.config/posebook && install -m 600 /dev/null ~/.config/posebook/token && pbpaste > ~/.config/posebook/token
   ```

   On Linux, use `xclip -o -selection clipboard` or `wl-paste` in place of `pbpaste`. `POSEBOOK_TOKEN` in the environment takes precedence over the file.
3. For an instance other than https://posebook.dblock.org, set `POSEBOOK_URL`.
4. Check with `<plugin>/scripts/posebook-graphql <plugin>/queries/viewer.graphql`.

A token stops working when it is revoked or the account's sessions are signed out, such as after a password change; create another then. Never print, echo, or commit the token.
