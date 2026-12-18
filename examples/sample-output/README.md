> This folder is a worked example of what backlore writes. The project, "Tide",
> is invented for illustration. Real output is longer and cites real files.

<!-- projectdoc:begin id=readme.title -->
# Tide

A small web service that sends a daily reminder email to people who want to
keep a habit going, and records whether they did it.
<!-- projectdoc:end id=readme.title -->

<!-- projectdoc:begin id=readme.stack -->
## Tech Stack

- **Runtime**: Node.js 20
- **Web framework**: Express 4.19
- **Database**: PostgreSQL 16, accessed through `pg` 8.11
- **Email**: SendGrid HTTP API
- **Scheduler**: `node-cron` 3.0
<!-- projectdoc:end id=readme.stack -->

<!-- projectdoc:begin id=readme.setup -->
## Running Locally

### Prerequisites

- Node.js 20 or later
- A PostgreSQL 16 database

### Setup

```bash
npm install
npm run migrate
npm start
```

### Configuration

Copy `.env.example` to `.env` and fill in:

| Variable | Purpose |
| --- | --- |
| `DATABASE_URL` | Connection string for PostgreSQL |
| `SENDGRID_API_KEY` | Key used to send reminder emails |
| `REMINDER_HOUR_UTC` | Hour of day (0 to 23) at which reminders go out |
<!-- projectdoc:end id=readme.setup -->

<!-- projectdoc:begin id=readme.architecture -->
## Architecture

<!-- diagram: architecture -->
```mermaid
flowchart LR
  user([User]) -->|check-in link| api[Express API]
  cron[node-cron job] -->|due habits| api
  api --> db[(PostgreSQL)]
  api -->|reminder email| mail[SendGrid]
```
<!-- projectdoc:end id=readme.architecture -->

<!-- projectdoc:begin id=readme.docs-pointer -->
## Full Documentation

For the full write-up, see [`docs/documentation.md`](docs/documentation.md). It
covers the domain glossary, the subsystem-by-subsystem breakdown, the data
model, the security model and the full dependency list.
Design decisions are logged in [`docs/decisions.md`](docs/decisions.md).
<!-- projectdoc:end id=readme.docs-pointer -->
