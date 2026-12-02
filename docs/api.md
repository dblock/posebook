# Posebook API

Posebook serves a read-only JSON API at `/api` for your own tools, such as a texting assistant on your computer. Responses are [HAL](https://datatracker.ietf.org/doc/html/draft-kelly-json-hal): every resource carries `_links`, and clients follow links from the root instead of building URLs. The API acts as one account and sees exactly what that account manages on the web.

## Tokens

Create a token on your profile's **Security** tab under **API Tokens**. Name it after the tool that uses it and choose **Read Only** or **Read and Write** access. The token is shown once; copy it then. Posebook stores only a SHA-256 digest of the secret, so a lost token cannot be recovered; revoke it and create another. Each account can have 20 tokens. A token stops working when it is revoked or when its account's other sessions are signed out: after a password reset, a password or email change, or deactivation. **Read and Write** is reserved for write resources; the API has none yet, so both kinds of token can only read. **Last Used** updates at most once a minute.

Send the token in the `Authorization` header:

```sh
curl -H 'Authorization: Bearer posebook_...' -H 'Accept: application/vnd.posebook-v1+json' https://posebook.example/api
```

Requests without a valid token get `401` with a `WWW-Authenticate: Bearer` challenge. Read-only tokens get `403` for anything other than `GET`, `HEAD`, or `OPTIONS`.

## Versions

Request a version with the `application/vnd.posebook-v1+json` media type in `Accept`; `application/vnd.posebook-v1+hal+json` is equivalent. Requests without a vendor media type, including `application/hal+json` and `application/json`, get v1. Responses are `application/hal+json`. Version 1 grows only by adding fields, links, and resources, so clients should ignore what they do not recognize. Breaking changes get a new version alongside v1. Unknown versions get `406`.

## Resources

| Resource     | Path                                            | Contents                                                                                                   |
| ---          | ---                                             | ---                                                                                                        |
| Root         | `/api`                                          | Links to every resource, including `current_user` and templated `user`, `program`, and `venue` links.      |
| Current User | `/api/current_user`                             | Redirects (`302`) to the token's user at `/api/users/{id}`.                                                |
| User         | `/api/users/{id}`                               | You, with your account settings, or a participant or booked user's name, email, phone, gender, and status. |
| Programs     | `/api/programs`                                 | Programs the account manages, by name, embedded under `_embedded.programs`.                                |
| Program      | `/api/programs/{id}`                            | One managed program, by ID or slug, including pay and private instructions.                                |
| Venues       | `/api/venues`                                   | Venues the account coordinates or whose programs it manages, by name.                                      |
| Venue        | `/api/venues/{id}`                              | One of those venues, by ID or slug.                                                                        |
| Participants | `/api/programs/{id}/participants`               | A managed program's participants, oldest first, with private coordinator notes.                            |
| Participant  | `/api/programs/{id}/participants/{id}`          | One participant's membership, linked to their `user`.                                                      |
| Bookings     | `/api/programs/{id}/bookings`                   | A managed program's bookings; see below.                                                                   |
| Booking      | `/api/programs/{id}/bookings/{id}`              | One booking, linked to its `user`, its `program`, and the booking it replaced.                             |
| Photos       | `/api/{programs,venues,users}/{id}/photos`      | Photo metadata with `image` and `thumbnail` links; see below.                                              |
| Photo        | `/api/{programs,venues,users}/{id}/photos/{id}` | One photo.                                                                                                 |

Each record has one URL. Your own user carries `roles`, `pending_email`, `email_verified_at`, and reminder settings, links its `alternate` to your web profile, and always shows your Instagram handle; other users show their handle only when they allow tagging. IDs and decimal amounts are strings, times are ISO 8601, and references to other records are `*_id` fields. Collections are cursor pages with `first`, `next`, and `prev` links; follow them rather than reading the `cursor` parameter. Bookings take `when=upcoming` (the default), `when=past`, or `when=all`: upcoming bookings are confirmed and end after `as_of`, soonest first, and past ones end by then, newest first, as do all; past and all include canceled and rescheduled bookings. `as_of` defaults to the time of the first page, and page links repeat it, so bookings ending while a client pages do not shift pages. Photos follow the web galleries: program managers see all of a program's photos, venue coordinators all of a venue's, and managers of other programs at a venue only its public ones. You see all of your own profile photos; managers see all profile photos of their participants and only public ones of other users booked in their programs. A user's profile photos come on one page. The `image` and `thumbnail` links point at the WebP files on the web. Public photos load anywhere; private ones need a signed-in browser session and do not accept an API token. Programs the account does not manage, venues outside that list, and users other than you who neither participate nor booked in its programs are `404`, as are unknown paths. Errors are JSON objects with an `error` sentence, such as `{"error": "Not found."}`.

## Caching

Successful responses carry an `ETag` and `Cache-Control: max-age=0, private, must-revalidate`. Send the `ETag` back in `If-None-Match` to get `304 Not Modified` when nothing changed. Users are separate resources rather than embedded in rosters, so a client caches each user once and revalidates it cheaply.

## Documentation

`/api/docs` serves an OpenAPI (Swagger 2.0) description without a token. Load it into a client generator or an API explorer.
