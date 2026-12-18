# Decisions Log

Running, dated record of design decisions and changes of direction, appended by
the `backlore` skill. Append-only: existing entries are never rewritten or
reordered. Dates are the date the decision was actually made, never the date of
the documentation run.

<!-- projectdoc:log-start -->
## 2026-03-04
Chose PostgreSQL over SQLite because reminders must survive a redeploy, and the
host wipes the local disk on every deploy.
<!-- projectdoc: src=commit:3f9a1c2 -->

## 2026-03-19
Replaced password login with one-time check-in links in the reminder email,
because users forgot passwords for an app they opened once a day.
<!-- projectdoc: src=commit:a81d07e -->

## 2026-04-02
Moved the reminder schedule from a per-user cron entry to one job that runs
every hour and sends to whoever is due, because per-user entries were lost when
the process restarted.
<!-- projectdoc: src=derived:2026-04-02 -->
