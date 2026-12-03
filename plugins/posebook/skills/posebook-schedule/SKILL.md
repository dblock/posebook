---
name: posebook-schedule
description: Tell who is posing in Posebook on a day, tomorrow, at the next session, or over a week, with session times and contact details, from its GraphQL API. Use when asked who is posing, modeling, booked, or coming to a Posebook program or session, or what sessions are coming up.
---

# Posebook Schedule

Answer who is booked to pose from the confirmed bookings in the programs the user's Posebook account manages.

## Running Queries

`<plugin>` below is the directory two levels above this skill's base directory. Run queries with `<plugin>/scripts/posebook-graphql QUERY_FILE 'VARIABLES_JSON'`; it prints the JSON response and exits 1 with the errors on standard error when a request fails. If it reports no token, follow the setup in `<plugin>/README.md` and never ask for the token in chat.

## Who Is Posing on a Day

1. Work out the day in the program's time zone: "tomorrow" is the day after today there, for example `TZ=America/New_York date -v+1d +%F` on macOS or `TZ=America/New_York date -d tomorrow +%F` on Linux. Use the user's time zone until you know the program's.
2. Read confirmed bookings with `<plugin>/queries/schedule.graphql`, ending from the start of the day before through the end of the day after in UTC, so every time zone is covered.
3. Keep the bookings whose `date`, which is already in the program's time zone, is the day asked about, and drop the rest.
4. Answer per program, and per venue when there are several, with each session's start and end in the program's `timeZone` and each person's `displayName`, or `name` when it is empty. Say so plainly when nobody is booked.

For example, for December 4, 2026:

```sh
<plugin>/scripts/posebook-graphql <plugin>/queries/schedule.graphql \
  '{"endsAfter": "2026-12-03T00:00:00Z", "endsBefore": "2026-12-06T00:00:00Z"}'
```

Include phone, email, and Instagram only when the user asks how to reach someone or wants a roster to share; they are private details of the people booked. `instagramHandle` is `null` when the person does not allow tagging, so do not tag them.

## Next Session and Longer Ranges

- For the next session, read from now to 60 days ahead and take the earliest `date` per program, with everyone booked that day.
- For a week or month, use the whole range plus a day on each side and group the bookings by `date`.
- Bookings and programs come in pages of 50. When a program's `bookings.nextCursor` is set, read the rest of that program with `<plugin>/queries/bookings.graphql`, passing `program` (its `id`), `status: "confirmed"`, the same window, and `cursor`; when `programs.nextCursor` is set, repeat the schedule query with `cursor`.

## Canceled and Rescheduled Sessions

For who canceled or moved, read `<plugin>/queries/bookings.graphql` for a program with `status` `canceled` or `rescheduled`; `reason` says why and `previousBooking` is the booking a rescheduled one replaced.
