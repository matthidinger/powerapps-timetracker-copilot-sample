# Security Policy

This is a **sample / teaching repo**, not a supported product. It is meant to be
read, adapted, and stood up in your *own* Power Platform environment. Even so, we
take security reports seriously and appreciate responsible disclosure.

## Reporting a vulnerability

Please **do not open a public issue** for security-sensitive problems.

Instead, use GitHub's private vulnerability reporting on this repository:
**Security → Report a vulnerability** (the "Report a vulnerability" button on the
repo's Security tab). This opens a private advisory visible only to the
maintainers.

Include, as best you can:

- what the issue is and where it lives (file/path, script, or component),
- how to reproduce it, and
- the potential impact.

We'll acknowledge your report and follow up with next steps.

## Scope and expectations

- This repo ships **no secrets**. Auth tokens and refresh tokens are written only
  to `.secrets/` (gitignored). If you ever find a credential, environment URL, or
  tenant identifier committed to tracked files, please report it.
- The PowerShell scripts authenticate with a well-known public client via
  device-code flow and cache a refresh token locally under `.secrets/`. Treat that
  folder like any other credential store on your machine.
- When you stand the sample up, you are responsible for the security of your own
  environment, connections, and the data you seed into it.
