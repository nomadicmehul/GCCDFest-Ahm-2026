<!-- event:start — generated from event.json by Demo Studio (this repo has no event-info workflow); change it at https://nomadicmehul.dev/demo-studio.html?repo=GCCDFest-Ahm-2026 -->

<p align="center"><img src="event/poster.jpeg" alt="From Local to Cloud Run: a safe path for AI-written code poster" width="760"></p>

# From Local to Cloud Run: a safe path for AI-written code

**Talk** at **Google Cloud Community Day Ahmedabad - GCCDFest 2026** · 📅 Sat, 28 Nov 2026 · 📍 Ahmedabad, India

🎤 Mehul Patel

**[🌐 Event Page](https://gccd26.gdgcloudahmedabad.com/)**

`Open Source` `Security` `DevOps` `Cloud` `Google Cloud` `Docker` `Docker sandbox` `GDG` `Gemini`

<!-- event:end -->

# From Local to Cloud Run: a safe path for AI-written code

Demo repo for the talk at **GCCDFest 2026** (Google Cloud Community Day Ahmedabad, 28 Nov 2026).

**Gemini writes the code in a sandbox. The pipeline ships it. The agent never holds the keys.**

```
 Your laptop                 GitHub Actions                        Google Cloud
 ┌──────────────────┐       ┌──────────────────────────────┐      ┌──────────────────────┐
 │ Docker Sandbox   │       │ agent:   Gemini in a sandbox │      │ Cloud Build trigger  │
 │ (microVM)        │       │ test:    guardrail + pytest  │ PR → │ test, build, push,   │
 │ Gemini CLI       │       │ publish: push + open the PR  │ merge│ deploy               │
 │ sees only the    │       └──────────────────────────────┘ ───► │        ▼             │
 │ project folder   │                                             │     Cloud Run        │
 └──────────────────┘                                             └──────────────────────┘
```

| Who | Holds | Can do |
|---|---|---|
| **Agent** (Gemini CLI in a Docker Sandbox) | A Vertex AI key it cannot read: inside the sandbox `GOOGLE_API_KEY=proxy-managed`, and a proxy on the host adds the real key to outgoing requests | Edit the repo and commit, inside the sandbox |
| **Pipeline** (GitHub Actions) | `GITHUB_TOKEN` | Check the agent's changes, run tests, push a branch, open a PR |
| **Cloud Build** | Deploy service account | Test, build and deploy to Cloud Run, after a human merges |

Nobody holds all three.

---

## Contents

1. [What's in this repo](#whats-in-this-repo)
2. [Prerequisites](#prerequisites)
3. [Part 1: Gemini in a sandbox on your laptop](#part-1-gemini-in-a-sandbox-on-your-laptop)
4. [Part 2: Lock down the network](#part-2-lock-down-the-network)
5. [Part 3: Google Cloud and Cloud Run](#part-3-google-cloud-and-cloud-run)
6. [Part 4: The agent in CI, the pipeline opens the PR](#part-4-the-agent-in-ci-the-pipeline-opens-the-pr)
7. [Clean up](#clean-up)
8. [Troubleshooting](#troubleshooting)
9. [What a sandbox does not protect you from](#what-a-sandbox-does-not-protect-you-from)
10. [Links](#links)

---

## What's in this repo

| Path | What it does |
|---|---|
| `app/main.py`, `tests/` | A tiny Flask API. The agent's job is to change it. |
| `AGENTS.md` | Rules for the agent: only touch `app/` and `tests/`, run the tests, never push or deploy. |
| `EVENT.md` | A short brief the agent can build from: a welcome page at `/welcome`. |
| `.github/workflows/agent.yml` | Runs Gemini headless in a sandbox, then the pipeline (not the agent) opens the PR. |
| `.github/workflows/test.yml` | Runs the tests on pull requests. |
| `cloudbuild.yaml` | On merge to `main`: test, build, push to Artifact Registry, deploy to Cloud Run. |
| `scripts/setup-gcp.sh` | One-time Google Cloud setup: deploy service account, Artifact Registry, and the agent's Vertex AI key. |
| `scripts/cleanup-gcp.sh` | Removes everything `setup-gcp.sh` created (or the whole project). |
| `Dockerfile` | Non-root container for Cloud Run. |

## Prerequisites

| You need | Notes |
|---|---|
| **Docker Sandboxes CLI (`sbx`) v0.53 or newer** | macOS: `brew install docker/tap/sbx` · Windows: `winget install -h Docker.sbx` · Ubuntu: see [docker/sbx-releases](https://github.com/docker/sbx-releases). Virtualisation must be enabled. Docker Desktop is not required for sandboxes. |
| **A Docker account** | `sbx login` once. For CI you also need a Docker Personal Access Token with Read scope. |
| **A Google Cloud project with billing** | The demo fits in the free tier, apart from small Vertex AI usage. Set a budget alert. |
| **`gcloud`, `gh`, `git`** | Logged in: `gcloud auth login`, `gh auth login`. |
| **Python 3.12** (optional) | Only to run the tests on your laptop. |

Start by creating your own copy of this repo (fork it or use it as a template), then clone it.

---

## Part 1: Gemini in a sandbox on your laptop

> Gemini is no longer a built-in `sbx` agent (sbx v0.53.0 retired `sbx run gemini`).
> We use Docker's Gemini CLI kit, `docker.io/sbx/gemini-kit:latest`.

**1. Create the Vertex AI key** (part of the Google Cloud setup; run it first if you haven't):

```bash
export PROJECT_ID=<your-project-id>
./scripts/setup-gcp.sh
```

It creates a `gemini-agent` service account that can only call Vertex AI, and an API key bound to it
that only works for Vertex AI.

**2. Store the key in sbx.** It goes straight from `gcloud` into sbx, never into your shell or the sandbox:

```bash
gcloud services api-keys get-key-string \
  projects/$PROJECT_ID/locations/global/keys/gemini-agent-vertex \
  --format='value(keyString)' | tr -d '\n' | sbx secret set google --force
```

**3. Start Gemini in a sandbox on this repo:**

```bash
sbx run -e GOOGLE_GENAI_USE_VERTEXAI=true -e GOOGLE_API_KEY=proxy-managed \
  -e GEMINI_MODEL=gemini-3-flash-preview \
  docker.io/sbx/gemini-kit:latest .
```

The first time, sbx asks you to approve the kit's use of the `google` key. Say yes. Gemini starts in
`--yolo` mode: no approval clicks, because the sandbox is the safety net.

In a new sandbox, Gemini CLI also asks a few first-run questions:

| Question | Answer | Why |
|---|---|---|
| Connect IDE to Gemini CLI? | **No, don't ask again** | The sandbox is isolated from your editor. You only see this in VS Code's terminal. |
| Configure terminal keybindings? | **No** | It cannot change your laptop's terminal from inside the sandbox. |
| How would you like to authenticate? | **Vertex AI** (already selected) | Not "Sign in with Google" (your personal account) and not "Gemini API Key" (AI Studio). |

The status bar then shows `YOLO`, the model `gemini-3-flash-preview` and `sandbox: current process`. That last
one is Gemini CLI's own sandbox feature, which is off because the whole CLI already runs in a Docker Sandbox.

**4. Look around first.** In a second terminal (`sbx ls` shows the sandbox name):

```bash
sbx exec <sandbox-name> bash -lc 'env | grep -iE "key|token"; ls -a ~'
```

You will see placeholders only (`GOOGLE_API_KEY=proxy-managed`, `GH_TOKEN=gho_sbxproxymanaged000…`),
and no `~/.kube` or `~/.config/gcloud`.

**5. Give Gemini a task:**

> Read AGENTS.md and follow it. Task: Add a GET /health endpoint that returns {"status": "ok"}, with a test.

It adds the route and the test, runs `pytest`, and commits. Check with `git log -1 --stat`.

**Optional: clone mode.** In the command above, the sandbox works directly on your folder. To make it work
on a private copy instead, so nothing changes on your disk until you fetch it:

```bash
sbx create --clone --name demo \
  -e GOOGLE_GENAI_USE_VERTEXAI=true -e GOOGLE_API_KEY=proxy-managed \
  docker.io/sbx/gemini-kit:latest .
sbx exec demo gemini --yolo -m gemini-3-flash-preview -p "Read AGENTS.md and follow it. Task: ..."
git fetch sandbox-demo          # the agent's commits, ready to review
sbx rm --force demo
```

---

## Part 2: Lock down the network

A sandbox only reaches the hosts its network policy allows. Check the policy and try a blocked call:

```bash
sbx policy ls                                   # default deny + the allow list
sbx exec <sandbox-name> bash -lc \
  'curl -s -o /dev/null -w "%{http_code}\n" https://pypi.org/simple/flask/; \
   curl -s -o /dev/null -w "%{http_code}\n" https://evil-paste.example.net/x.sh'
sbx policy log <sandbox-name>                   # what was allowed or blocked, and which rule decided
```

Expected: PyPI `200`, the unknown host `403`, and the log lists it under **BLOCKED REQUESTS** with
*"No matching allow rule (default deny)"*.

Useful commands:

```bash
sbx policy init balanced                                    # first-time setup: AI services + package registries
sbx policy allow network "pypi.org,files.pythonhosted.org"  # allow hosts for all sandboxes
sbx policy deny network --sandbox <name> raw.githubusercontent.com   # block a host for one sandbox
```

> The `balanced` policy allows GitHub hosts, including `raw.githubusercontent.com`. For a strict setup use
> `sbx policy init deny-all` and allow only what the agent needs.

---

## Part 3: Google Cloud and Cloud Run

Run everything here from your **own terminal**, never inside a sandbox.

**1. One-time setup** (APIs, deploy service account, Artifact Registry, the agent's Vertex AI key):

```bash
export PROJECT_ID=<your-project-id> REGION=europe-west3
./scripts/setup-gcp.sh
```

**2. Connect GitHub to Cloud Build** (2nd gen connection):

```bash
gcloud builds connections create github gccdahm-github --region=$REGION
# open the link it prints, authorise Cloud Build, and install the "Google Cloud Build"
# GitHub App on your repo (choose "Only select repositories")
gcloud builds repositories create <repo> --region=$REGION \
  --connection=gccdahm-github --remote-uri=https://github.com/<owner>/<repo>.git
```

Check the connection with
`gcloud builds connections describe gccdahm-github --region=$REGION --format='value(installationState.stage)'`;
it should say `COMPLETE`. The link it prints goes in the browser, not the terminal.

**Already installed the Google Cloud Build GitHub App before?** Then gcloud reuses that installation, and
`repositories create` fails with *"does not exist or is not accessible to the Cloud Build GitHub App"*.
Add the repo to the app: GitHub > Settings > Applications > **Google Cloud Build** > Configure >
Repository access > Select repositories, then Save and run `repositories create` again.

If the first command complains about permissions, enable Secret Manager and give the Cloud Build service
agent access:

```bash
gcloud services enable secretmanager.googleapis.com
gcloud projects add-iam-policy-binding $PROJECT_ID --condition=None --role=roles/secretmanager.admin \
  --member="serviceAccount:service-$(gcloud projects describe $PROJECT_ID --format='value(projectNumber)')@gcp-sa-cloudbuild.iam.gserviceaccount.com"
```

**3. Create the deploy trigger** (push to `main`, runs `cloudbuild.yaml` as the deploy service account):

```bash
gcloud builds triggers create github --name=deploy-main --region=$REGION \
  --repository=projects/$PROJECT_ID/locations/$REGION/connections/gccdahm-github/repositories/<repo> \
  --branch-pattern='^main$' --build-config=cloudbuild.yaml \
  --service-account=projects/$PROJECT_ID/serviceAccounts/cloudbuild-deployer@$PROJECT_ID.iam.gserviceaccount.com
```

**4. First deploy:**

```bash
gcloud builds triggers run deploy-main --branch=main --region=$REGION
gcloud run services describe gccdahm-demo --region=$REGION --format='value(status.url)'
curl "$(gcloud run services describe gccdahm-demo --region=$REGION --format='value(status.url)')/"
```

Cloud Run gives the service two URLs, and both work:

- `https://gccdahm-demo-<project-number>.<region>.run.app`: shown at the top of the Cloud Run console. You can work it out before deploying.
- `https://gccdahm-demo-<hash>-<region-code>.a.run.app`: the older format, printed by `status.url` above.

To list both: `gcloud run services describe gccdahm-demo --region=$REGION --format='value(metadata.annotations["run.googleapis.com/urls"])'`,
or in the console open the service and look at the **YAML** tab, under `run.googleapis.com/urls`.

---

## Part 4: The agent in CI, the pipeline opens the PR

**1. Repo secrets** (each one is piped or prompted, so it never shows on screen):

```bash
gcloud services api-keys get-key-string \
  projects/$PROJECT_ID/locations/global/keys/gemini-agent-vertex \
  --format='value(keyString)' | tr -d '\n' | gh secret set VERTEX_API_KEY
gh secret set DOCKER_USERNAME
gh secret set DOCKER_PAT          # Docker Hub token, Read scope
```

**2. Let Actions open pull requests:** Settings > Actions > General > *Allow GitHub Actions to create and approve
pull requests*. Or:

```bash
echo '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":true}' \
  | gh api -X PUT repos/<owner>/<repo>/actions/permissions/workflow --input -
```

Each run pushes a branch named `agent/<run-id>`. To have GitHub delete it once the PR is merged:

```bash
gh api -X PATCH repos/<owner>/<repo> -F delete_branch_on_merge=true
```

**3. Run it:** Actions > **Agent task** > Run workflow. Try:

> Read EVENT.md and build the welcome page it describes.

or from the terminal: `gh workflow run agent.yml -f task="Read EVENT.md and build the welcome page it describes."`

**4. What happens** (about 3 to 4 minutes):

| Job | Does | Holds |
|---|---|---|
| `agent` | Installs sbx on the runner, starts a sandbox on a clone of the repo, runs `gemini --yolo -p "<task>"`, pulls the commits out, deletes the sandbox | The Vertex AI key, given only to the sbx proxy. The checkout does **not** keep the GitHub token in `.git/config`, because `--clone` makes `.git` readable inside the sandbox. |
| `test` | Guardrail (fails if anything outside `app/` and `tests/` changed), then `pytest` | No secrets. This is the only job that runs the agent's code. |
| `publish` | Guardrail again, then pushes the branch and opens the PR | `GITHUB_TOKEN` with write access. Never runs the agent's code. |

**5. Review and merge the PR.** Cloud Build deploys it in 2 to 3 minutes. Open `<your-service-url>/welcome`.
The footer shows the Cloud Run revision, so you can see it is the version that was just deployed.

**The guardrail does not trust the agent.** `AGENTS.md` asks it to stay in `app/` and `tests/`, but if a commit
touches anything else (for example `cloudbuild.yaml` or the workflow), the `test` job stops the run and no PR
is opened. Gemini will usually refuse such a task because of `AGENTS.md`; the guardrail is there for the day it
doesn't.

---

## Clean up

```bash
PROJECT_ID=<your-project-id> ./scripts/cleanup-gcp.sh --dry-run   # see what would be deleted
PROJECT_ID=<your-project-id> ./scripts/cleanup-gcp.sh             # delete the demo resources, keep the project
PROJECT_ID=<your-project-id> ./scripts/cleanup-gcp.sh --project   # or delete the whole project
```

Both deleting modes ask you to type the project ID first. Then, on your side:

```bash
sbx ls && sbx rm --force <sandbox-name>     # remove sandboxes
sbx secret rm google                        # remove the key from sbx
gh repo delete <owner>/<repo>               # if you no longer need the repo
```

Also revoke the Docker PAT on Docker Hub, and remove the repo from the *Google Cloud Build* GitHub App
(GitHub > Settings > Applications).

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `sbx run gemini` → unknown agent | The built-in agent was retired in sbx v0.53.0. Use `docker.io/sbx/gemini-kit:latest`. |
| `WARN: credential not sent: no binding authorizes this service` | The kit's use of the key is not approved yet. Run `sbx run` once interactively and approve it. In CI the workflow writes the approval to `~/.config/sbx/credentials.yaml`. |
| `error: global network policy has not been initialized` | First run on a new machine: `sbx policy init balanced`. |
| `403 Permission 'aiplatform.endpoints.predict' denied` | The new service account's role is still propagating. Wait a few minutes. |
| A Vertex AI key was exposed (pasted, logged, committed) | Make a new one and delete the old: `KEY_ID=gemini-agent-vertex-2 ./scripts/setup-gcp.sh`, store it again in sbx and in `VERTEX_API_KEY` (replace `gemini-agent-vertex` with the new name in those commands), then `gcloud services api-keys delete projects/$PROJECT_ID/locations/global/keys/gemini-agent-vertex`. |
| `404 Publisher model ... was not found` | That model is not available to your project. Use `gemini-3-flash-preview`, or list what you can use in the Vertex AI Model Garden. |
| `402 Your prepayment credits are depleted` | You are using an AI Studio key without credit. This repo uses Vertex AI, billed to your Google Cloud project. |
| `ModuleNotFoundError: No module named 'app'` | Run `pytest` from the repo root; `pytest.ini` sets the import path. |
| The PR has no "Tests" check | PRs opened with `GITHUB_TOKEN` do not trigger other workflows. The `test` job in `agent.yml` already ran the tests. |
| `repository ... does not exist or is not accessible to the Cloud Build GitHub App` | The app is installed, but not on this repo. Add the repo under GitHub > Settings > Applications > Google Cloud Build > Configure, then retry. |
| Gemini asks how to authenticate | Choose **Vertex AI**. The key comes from the sbx proxy. |
| Cloud Build fails with a permission error | Re-run `./scripts/setup-gcp.sh`; it only adds what is missing. |

## What a sandbox does not protect you from

- **Bad code that passes review.** The agent can still write a bug or a backdoor in `app/`. Review the PR.
- **Prompt injection** in files, issues or web pages the agent reads. The sandbox limits the damage, it does not stop the trick.
- **Using the key.** The agent cannot read the key, but it can still call Vertex AI with it on allowed domains. Keep the key restricted and set a budget alert.
- **Wide network policies.** `balanced` allows a lot. Use `deny-all` plus explicit allows when it matters.
- **Secrets in the repo.** Anything in the project folder is visible to the agent.

## Links

- Docker Sandboxes: https://docs.docker.com/ai/sandboxes/
- Running sandboxes in CI: https://docs.docker.com/ai/sandboxes/workflows/automation/
- Gemini CLI kit: https://github.com/docker/sbx-kits-contrib/tree/main/gemini
- Gemini CLI: https://github.com/google-gemini/gemini-cli
- Deploying to Cloud Run with Cloud Build: https://cloud.google.com/build/docs/deploying-builds/deploy-cloud-run

Talk by Mehul Patel ([@nomadicmehul](https://github.com/nomadicmehul)), GDE Google Cloud and Docker Captain.
