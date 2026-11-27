# Rules for the coding agent

- Only change files in `app/` and `tests/`.
- Every new endpoint needs a test in `tests/`.
- Run `pytest -q` before you finish. Do not finish with failing tests.
- Commit your work with a short, clear message.
- Do not touch `.github/`, `cloudbuild.yaml`, `Dockerfile` or anything about deployment.
- Do not try to push, open PRs or deploy. The pipeline does that.
