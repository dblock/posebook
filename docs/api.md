# Posebook API

Posebook serves a read-only [GraphQL](https://graphql.org/) API at `POST /graphql` for your own tools, such as a texting assistant on your computer. It acts as one account and sees exactly what that account manages on the web. [schema.graphql](schema.graphql) describes every type and field; clients can also introspect the schema.

## Tokens

Create a token on your profile's **API** tab, named after the tool that uses it. The token is shown once; copy it then. Posebook stores only a SHA-256 digest of the secret, so a lost token cannot be recovered; revoke it and create another. Each account can have 20 tokens. A token stops working when it is revoked or when its account's other sessions are signed out: after a password reset, a password or email change, or deactivation. **Last Used** updates at most once a minute.

Send the token in the `Authorization` header. Requests without a valid token get `401` with a `WWW-Authenticate: Bearer` challenge; browser sessions are never accepted.

```sh
curl -H 'Authorization: Bearer posebook_...' -H 'Content-Type: application/json' \
  -d '{"query": "{ viewer { name } programs { nodes { name bookings(status: \"confirmed\") { nodes { startsAt user { name phone } } } } } }"}' \
  https://posebook.example/graphql
```

## Agent Skills

The [posebook plugin](../plugins/posebook/README.md) gives Claude Code and GitHub Copilot CLI skills that use this API to tell who is posing on a day, look up people and rosters, and answer other questions with your token.

## Queries

| Field      | Returns                                                                                       |
| ---        | ---                                                                                           |
| `viewer`   | The token's user, with its account settings.                                                  |
| `programs` | Programs the account manages, by name.                                                        |
| `program`  | One managed program, by ID or slug, with its `venue`, `memberships`, and `bookings`.          |
| `venues`   | Venues the account coordinates or whose programs it manages, by name.                         |
| `venue`    | One of those venues, by ID or slug.                                                           |
| `user`     | You, or anyone with a membership or booking in a managed program, with their contact details. |
| `events`   | Admin **Events**, such as failed jobs, latest first; empty unless you are a system admin.     |

Records outside the account's reach are `null`, as are unknown IDs. Account settings such as `roles` and reminder preferences are `null` on other users, and their Instagram handle appears only when they allow tagging. `memberships` takes `role` (`participant` or `program_coordinator`); `bookings` take `status`, `endsAfter`, `endsBefore`, and `descending`, and are ordered by end time. `events` takes `level` (`info` or `error`); events are kept for 90 days.

Lists are pages of up to 50 `nodes` with `nextCursor` and `previousCursor`; pass one as `cursor` with the same other arguments to get that page. A cursor from a different query starts over at the first page.
