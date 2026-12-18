# Tide: Project Documentation

Generated 2026-04-20. Documented through commit `c4e2b90`.

<!-- projectdoc:begin id=abstract -->
Tide sends one email a day to people building a habit. Each email contains a
single-use link. Clicking it records that the habit was done and shows the
current streak. There are no passwords and no mobile app.
<!-- projectdoc:end id=abstract -->

## Contents

- [Part I: Conceptual Overview](#part-i-conceptual-overview)
- [Part II: Computational and Technical Workflow](#part-ii-computational-and-technical-workflow)
- [Part III: Bibliography and Requirements](#part-iii-bibliography-and-requirements)

# Part I: Conceptual Overview

## What This Application Is

<!-- projectdoc:begin id=part1.what -->
Tide is a web service with two jobs. At a set hour each day it emails every
person whose habit is due. When that person clicks the link in the email, Tide
records a check-in and shows their streak.
<!-- projectdoc:end id=part1.what -->

## Why It Was Built

<!-- projectdoc:begin id=part1.why -->
Habit apps lose people because opening the app is itself a habit. Tide moves the
whole interaction into the inbox, where the person already is. Login was removed
for the same reason: a user who opens the product once a day forgets a password
between visits, so the email link is the credential.
<!-- projectdoc:end id=part1.why -->

## Core Idea and Scope

<!-- projectdoc:begin id=part1.scope -->
The core idea is that one click in an email is the whole product. Out of scope:
a web dashboard, push notifications, groups, and any editing of past check-ins.
<!-- projectdoc:end id=part1.scope -->

## Glossary of Domain Terms

<!-- projectdoc:begin id=part1.glossary -->
**Habit**: a thing a person wants to do on a schedule. Each habit has one owner,
one reminder hour and a list of check-ins.

**Check-in**: a record that a habit was done on a given calendar day. There is
at most one per habit per day.

**Streak**: the number of consecutive days, ending today or yesterday, that have
a check-in.

**Check-in link**: a URL containing a random token that is valid for one use and
for 36 hours.
<!-- projectdoc:end id=part1.glossary -->

# Part II: Computational and Technical Workflow

## System Architecture

<!-- projectdoc:begin id=part2.architecture -->
One Express process serves the check-in links and also runs a scheduled job.
Both read and write the same PostgreSQL database. Email goes out through the
SendGrid HTTP API.

<!-- diagram: architecture -->
```mermaid
flowchart LR
  user([User]) -->|check-in link| api[Express API]
  cron[node-cron job] -->|due habits| api
  api --> db[(PostgreSQL)]
  api -->|reminder email| mail[SendGrid]
```
<!-- projectdoc:end id=part2.architecture -->

## Data Model and Storage

<!-- projectdoc:begin id=part2.datamodel -->
Three tables hold everything.

| Table | Key columns | Notes |
| --- | --- | --- |
| `habits` | `id`, `owner_email`, `reminder_hour` | `reminder_hour` is 0 to 23, in UTC |
| `checkins` | `habit_id`, `day` | Unique on (`habit_id`, `day`), so a second click is ignored |
| `tokens` | `token_hash`, `habit_id`, `expires_at`, `used_at` | Only a SHA-256 hash of the token is stored |
<!-- projectdoc:end id=part2.datamodel -->

## Subsystem Breakdown

<!-- projectdoc:begin id=part2.subsystems -->
**Reminder job.** Runs at minute 0 of every hour. It selects habits whose
`reminder_hour` equals the current UTC hour and that have no check-in today. For
each one it creates a token and sends one email. It sends at most 100 emails per
run and carries any remainder into the next hour.

**Check-in endpoint.** `GET /c/:token` hashes the token, looks it up, and
rejects it if `used_at` is set or `expires_at` has passed. Otherwise it inserts
the check-in and sets `used_at` in one transaction.

> **TODO:** the retry policy for a failed SendGrid call is not stated in the source.
<!-- projectdoc:end id=part2.subsystems -->

## Security Model

<!-- projectdoc:begin id=part2.security -->
There are no accounts. Possession of a valid check-in link is the only
credential, and it grants one action: recording one check-in for one habit.
Tokens are 32 random bytes and are stored only as hashes, so a database leak does
not yield working links.
<!-- projectdoc:end id=part2.security -->

# Part III: Bibliography and Requirements

## Runtime Dependencies

<!-- projectdoc:begin id=part3.dependencies -->
| Package | Version | Purpose |
| --- | --- | --- |
| `express` | 4.19.2 | HTTP server |
| `pg` | 8.11.5 | PostgreSQL client |
| `node-cron` | 3.0.3 | Hourly reminder job |
<!-- projectdoc:end id=part3.dependencies -->

## External Services and APIs

<!-- projectdoc:begin id=part3.services -->
SendGrid v3 Mail Send API, used to deliver reminder emails.
<!-- projectdoc:end id=part3.services -->
