# Decisions

Newest first. Each entry: what was decided, by whom (team = product owner's call, agent = agent's call
that the team can override), and why. When a decision is reversed, edit or delete its entry.

## 2026-11-29: email confirmation only when SMTP is configured
Signup (neighbors and charities) sends a confirmation email only when `SMTP_HOST` is set; without it accounts work right away
(and a charity's contact email counts as confirmed), so a missing mail server cannot block registration. The hackathon VM cannot
send mail (outbound port 25 is blocked), so use an SMTP service on port 587 (e.g. Gmail app password, Brevo) via `SMTP_*` and `EMAIL_FROM`.
Password reset needs `SMTP_*` either way. The "Preview the app without an account" button is removed from the login sheet;
the mock session stays reachable only via the `mockSession` launch flag for UI tests.

Mail in the cloud: the hackathon team has no direct GCP access, so the deploy workflow passes the GitHub repository secrets
`SMTP_HOST`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `EMAIL_FROM` to Cloud Run as environment variables (`scripts/deploy.sh`). This
deviates from "keys live in Secret Manager": the SMTP password is readable by anyone with Cloud Run access. Move it to Secret Manager
(`--update-secrets SMTP_PASSWORD=...`) once someone with GCP access can.
