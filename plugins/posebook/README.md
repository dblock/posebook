# Posebook Agent Skills

Skills for [Claude Code](https://code.claude.com/) and [GitHub Copilot CLI](https://github.com/features/copilot/cli) that answer questions about your Posebook programs, such as who is posing tomorrow, through the read-only [GraphQL API](../../docs/api.md) with your own API token.

| Skill               | Answers                                                                                  |
| ---                 | ---                                                                                      |
| `posebook-schedule` | Who is posing on a day, tomorrow, at the next session, or over a week.                   |
| `posebook-people`   | Someone's contact details, programs, paused status, notes, and bookings, found by name.  |
| `posebook-roster`   | A program's participants and coordinators: paused, invited but never booked, or lapsed.  |
| `posebook-query`    | Anything else, by writing GraphQL against [schema.graphql](schema.graphql); token setup. |

## Installation

In Claude Code:

```sh
claude plugin marketplace add dblock/posebook
claude plugin install posebook@posebook
```

In GitHub Copilot CLI:

```sh
copilot plugin install dblock/posebook:plugins/posebook
```

The skills run [scripts/posebook-graphql](scripts/posebook-graphql), which needs `bash`, `curl`, and `jq`.

## Configuration

Create a token on your Posebook profile's **API** tab, named after the tool, such as Claude Code; it is shown once. Copy it and save it without pasting it into a chat:

```sh
mkdir -p ~/.config/posebook && install -m 600 /dev/null ~/.config/posebook/token && pbpaste > ~/.config/posebook/token
```

On Linux, use `xclip -o -selection clipboard` or `wl-paste` in place of `pbpaste`.

| Variable              | Default                       | Purpose                                    |
| ---                   | ---                           | ---                                        |
| `POSEBOOK_TOKEN`      | None                          | The token; takes precedence over the file. |
| `POSEBOOK_TOKEN_FILE` | `~/.config/posebook/token`    | Where to read the token from.              |
| `POSEBOOK_URL`        | `https://posebook.dblock.org` | The Posebook instance.                     |

Then ask your agent to check the Posebook token, or something like "who is posing tomorrow?". The token acts as your account with its web permissions and stops working when you revoke it or your sessions are signed out, such as after a password change.

## Queries

The skills share the queries in [queries](queries). `spec/plugins/posebook_plugin_spec.rb` validates them against the schema and runs the script against a test server, and `bundle exec rake graphql:schema` writes [schema.graphql](schema.graphql) along with [docs/schema.graphql](../../docs/schema.graphql).
