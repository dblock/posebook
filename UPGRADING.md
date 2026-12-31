# Upgrading

## Ruby 4.1

Posebook now requires Ruby 4.1 and is tested on Ruby 4.1.0. The production image installs it. A deployment that runs outside the image must install Ruby 4.1.0 before it starts this version. No migration is required.

## Google Outbox Delivery

The worker now delivers the Google Calendar and Contacts outboxes in its own loop instead of through `GoogleCalendarSyncJob` and `GoogleContactSyncJob`, which no longer exist and no longer run every five seconds. Deploy web and worker at the same version. A sync job that was queued during the deploy fails once with an uninitialized constant error and can be deleted from `queued_jobs`; the outbox entries it would have delivered are delivered by the new worker. No migration is required, and the `calendar` queue still decides which workers deliver.

## Program Booking History

A program's **History** page now shows 50 bookings per page, newest session first, with First, Previous, and Next links. Startup creates two booking indexes that end in `_id` for this paging. No migration is required. The indexes they replace, `program_id_1_user_id_1_date_-1` and `program_id_1_date_-1_created_at_-1` on `bookings`, are no longer used and may be dropped.

## Google Sync

A program's Google settings page moved from `/programs/:slug/google_calendar` to `/programs/:slug/google_sync`, under **Settings > Google Sync**; replace saved links. The OAuth redirect URI `/google_calendar/callback` is unchanged, so no Google Cloud Console change is required.

## API

Posebook now serves a token-authenticated GraphQL API at `/graphql`; see [API](docs/api.md). Startup creates the `api_tokens` indexes and program and venue name, program membership, and booking end-time indexes used by API paging. No migration is required, and no API tokens exist until users create them on **Profile > API**. Proxies must pass the `Authorization` header to the application.

## Google Contacts

Google Calendar connections gain separate **Sync Calendar** and **Sync Contacts** options. Existing connections keep calendar synchronization on and contacts off; nothing is written to Google Contacts until an organizer selects **Sync Contacts**, which reconnects to grant the `contacts` permission and record the authorizing Google account. To offer contacts, enable the **Google People API** in the Google Cloud project that owns the OAuth client and add the `contacts` scope to the consent screen, completing any Google verification it requires; see [Google Calendar Setup](docs/google-calendar.md).

Connections now record the permissions Google granted, and calendar synchronization requires `calendar.events`. Before serving this version, run `bundle exec rake google_calendar:backfill_scopes` using the new application image and the production `MONGODB_URI`, and do not start the new web or worker until it succeeds, because connections without recorded calendar permission neither queue nor deliver calendar changes. The command records `calendar.events` and `calendar.calendarlist.readonly`, which every existing connection was granted, for connections without recorded permissions; other connections are unchanged, and it is safe to repeat. It does not run at startup.

Deploy web and worker at the same version. Contact delivery, cleanup, and the daily contact check run on the existing `calendar` queue, so no `JOB_QUEUES` change is required. Normal startup creates the indexes for contacts, contact labels, contact cleanups, and system events; the scope backfill is the only data migration. System events expire after 90 days and appear to system admins under **Admin**, **Events**. The Privacy Policy covers Google Contacts; review hosted copies if you have customized it.

## Coordinator Booking Emails

Coordinators now receive **Coordinator New Booking**, **Coordinator Booking Changed**, **Coordinator Booking Canceled**, and **Coordinator Attendance Confirmation Cleared** emails instead of the participant-addressed **Booking Created**, **Booking Changed**, **Booking Canceled**, and **Attendance Confirmation Cleared** messages. Existing admin, venue, and program template edits or disabled settings for the participant templates no longer apply to coordinators; review the new coordinator templates in **Settings > Notifications** and reapply any edits or disabled states there. These coordinator emails honor each coordinator's **Coordinator Alerts** preference. Notices queued before the upgrade still deliver with their original template. No database migration is required.

## Application Draft Maintenance

Deploy web and worker at the same version. The default shared worker handles the new `maintenance` queue automatically; installations filtering `JOB_QUEUES` must add it, for example `JOB_QUEUES=calendar,mailers,maintenance`, or deploy a dedicated maintenance worker. Completion reminders require the existing `mailers` worker and SMTP configuration. Startup creates the draft status/creation index; existing submitted applications need no migration and are never cleaned up as drafts. Maintenance runs hourly, so reminders and cleanup depend on worker and queue availability. See [Background Jobs](docs/background-jobs.md).

## Program URLs

Program calendars and booking history use `/programs/:slug/calendar` and `/programs/:slug/history`. Replace saved `?section=calendar` and `?section=history` links; query parameters no longer select pages and there are no compatibility redirects. Calendar month selection remains `?month=YYYY-MM` on the calendar route. No database migration is required.

Program URLs now use `/programs` instead of `/sessions`, including calendars, bookings, galleries, management, and Google Calendar settings. Creating a program uses `/venues/:venue_slug/programs/new` and posts to `/venues/:venue_slug/programs`. Update saved bookmarks, shared links, and external clients to the new prefix; old `/sessions` paths are not redirected or aliased. Authentication remains at `/session`, and the Google OAuth callback is unchanged. No database or slug migration is required.

## Queued Transactional Email

Account recovery, email-change verification, participant/coordinator invitations, and invitations to book again now require the shared background worker. Deploy web and worker together with the same version, SMTP settings, `MAIL_FROM`, `APP_HOST`, and `SECRET_KEY_BASE`. Remove a calendar-only queue filter, include `mailers` in `JOB_QUEUES=calendar,mailers`, or add a dedicated mail worker before serving the new web version. Startup creates the encrypted email outbox indexes; no data migration is required.

Requests now report email queued rather than sent. Existing token lifetimes are unchanged, including the 30-minute recovery/verification deadline measured from the request; monitor worker delays and failures. In development, email files appear only after the worker runs. See [Background Jobs](docs/background-jobs.md) for safe retries and at-least-once SMTP delivery.

## Instagram Tagging

First-user and invitation registration forms select Instagram tagging by default and require a valid handle when selected. Users can clear the checkbox. Existing account preferences remain unchanged except for users who selected the retired private identity option; run the explicit retirement task below before starting this version.

## Required Phone and Gender

Before serving this version, stop all application writers, back up MongoDB, and run `bundle exec rake users:backfill_required_details` using the new application image and the production `MONGODB_URI`. The command runs explicitly, not at startup. It fills only blank phone values with the fictional US number `+12025550100` and only blank gender values with `male`, including inactive accounts; existing values are preserved. Each changed account is saved with audit history in its own transaction. If a validation or database error stops the command, fix it and rerun; completed accounts are skipped. Do not start the new application until it succeeds.

## Retiring Private Identity

Before serving this version, also run `bundle exec rake users:retire_private_identity` using the new application image and production `MONGODB_URI`. This explicit, repeatable task uses raw MongoDB updates: users whose legacy field is true have their display name cleared, Instagram tagging disabled, and every embedded profile photo marked private; the field is then unset from every user document. Stop all application writers and back up MongoDB before running it, and do not start the new application until it succeeds.

These are placeholders, not verified contact details or confirmed genders. Ask affected users to update their profiles. The default gender can affect consecutive-gender booking rules; review affected bookings and scheduling decisions. New registrations and profile edits now require both fields; formatted phone input is normalized to international format. Phone verification and messaging remain unavailable.

## Generic Defaults

New programs default to **Program** and **Participant**, zero pay, Mondays at 09:00 UTC, and a six-month booking horizon. Existing stored labels, schedules, pay, memberships, and booking history are not rewritten. Configured gender rules and explicit organizer overrides remain supported.

`APP_HOST` now defaults to `localhost`. Set it to your actual hostname for an external deployment, particularly if the installation previously relied on the old built-in hostname. Authentication remains at `/session`. No data migration is required.

## Optional Invitation Email Restrictions

All invitation types now allow a blank recipient email, generating a private single-use link without sending email. When an email is specified, registration and existing-account acceptance must match it. This also applies to pending participant invitations created before this change: their optional delivery address now restricts acceptance. Revoke and reissue an invitation without email, or with the intended address, if its existing recipient address is unsuitable. Already-consumed invitations and memberships are unchanged; no token or database migration is required.

Wrong signed-in accounts must sign out and switch to the invited address; the invitation is preserved across logout/login. Direct acceptance clients now receive 403 for an existing-account email mismatch or 422 for a registration mismatch, rather than consuming participant invitations or reporting a coordinator link as expired. Blank-email coordinator creation clients may omit the `email` parameter.

## Coordinator Invitations

Coordinator pages accept new or registered email addresses. Existing-email promotion requires an explicit confirmation; direct email-based assignment clients must submit `grant_access=1` to confirm. Existing user-ID assignment remains supported. Coordinator invitations use a separate collection; see the optional email policy above. Normal startup creates its declared indexes; no data migration or changes to existing memberships are required.

## Booking Notifications

Program settings now include **Notifications**, with default confirmation opening at the previous scheduled session's end, unconfirmed reminders five days before at noon, and final reminders one day before at noon. Coordinator overdue alerts default off. Review program notification settings before starting the updated maintenance/mail workers: existing upcoming bookings participate in future reminder checkpoints, but historical booking-change events are not reconstructed. All times use saved booking time zones; previous sessions without an end use local midnight. Participant reminder preferences default on and can be disabled in **Profile > Notifications** or through reminder emails. No data migration is required; normal startup creates notification indexes. Restart workers with the same application version as the web process.

Admin **Settings > Notifications** supplies global defaults for every email. Venue and program settings add scoped overrides; existing program booking overrides remain valid. Missing settings inherit the built-in defaults, and the global defaults document is created only on the first admin save. Security emails remain mandatory. Existing accounts default to receiving optional application reminders and coordinator alerts, with controls in **Profile > Notifications**. Normal startup adds the pending-draft-reminder index; reminder delays remain seven elapsed days unless configured otherwise, and draft cleanup remains 30 days.

All scheduled booking emails now support **At Previous Session End** as well as a calendar-day offset and clock time in venue/program notification settings. Existing defaults and saved overrides are unchanged; timing inherits independently of template content. No migration is required. Changing a reminder's timing does not change confirmation opening or make immediate service/security messages delayed.

## Retired One-Time Conversions

The sole instance must deploy [PR #52](https://github.com/dblock/posebook/pull/52) and finish its automatic conversion before deploying the migration-free application. That version supplies the schema rename, legacy venue split, Instagram handle conversion, and slug backfills. Stop older application versions before that conversion and verify the existing admin, venue, and program afterward. Do not deploy the current version directly against an older schema.

Current startup creates declared MongoDB indexes only. Historical conversion classes, rake tasks, tests, and schema flags are no longer shipped; there are no automatic collection/field/role conversions, Instagram data rewrites, or startup slug backfills. This removal does not delete stored accounts, venues, programs, photos, bookings, or audit history.

Normal saves still generate and retain venue/program slugs, and normal profile input still accepts Instagram handles or profile URLs. Public program pages use `/programs/:slug`, venues use `/venues/:slug`, and authentication uses `/session`.
