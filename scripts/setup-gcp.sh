#!/usr/bin/env bash
# One-time Google Cloud setup for the demo. Run from your own machine, NOT inside a sandbox.
set -euo pipefail
PROJECT_ID="${PROJECT_ID:?set PROJECT_ID}"
REGION="${REGION:-europe-west3}"
REPO="gccdahm-demo"
SA_NAME="cloudbuild-deployer"
SA="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud config set project "$PROJECT_ID"
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  aiplatform.googleapis.com apikeys.googleapis.com

# Create only what is missing, and fail loudly on real errors (a fresh API can take a minute to activate).
if ! gcloud artifacts repositories describe "$REPO" --location="$REGION" >/dev/null 2>&1; then
  for attempt in 1 2 3 4 5 6; do
    gcloud artifacts repositories create "$REPO" --repository-format=docker --location="$REGION" && break
    [ "$attempt" -eq 6 ] && { echo "Could not create Artifact Registry repo $REPO" >&2; exit 1; }
    echo "Artifact Registry not ready yet, retrying in 20s..."; sleep 20
  done
fi

# Dedicated, least-privilege service account for the Cloud Build trigger.
if ! gcloud iam service-accounts describe "$SA" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$SA_NAME" --display-name="Cloud Build deployer (demo)"
fi
for role in roles/run.admin roles/artifactregistry.writer roles/logging.logWriter; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:$SA" --role="$role" --condition=None >/dev/null
done
# Cloud Run runs as the default compute SA; the deployer must be allowed to act as it.
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')
gcloud iam service-accounts add-iam-policy-binding \
  "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
  --member="serviceAccount:$SA" --role=roles/iam.serviceAccountUser >/dev/null

# The agent's identity: a service account that can only call Vertex AI, and an API key bound to it
# that only works for Vertex AI. This key is the only thing the sandbox gets (via the sbx proxy).
AGENT_SA="gemini-agent@${PROJECT_ID}.iam.gserviceaccount.com"
if ! gcloud iam service-accounts describe "$AGENT_SA" >/dev/null 2>&1; then
  gcloud iam service-accounts create gemini-agent --display-name="Gemini CLI agent (Vertex AI only)"
fi
for attempt in 1 2 3 4 5 6; do   # a new service account takes a moment to become visible to IAM
  if out=$(gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:$AGENT_SA" \
    --role=roles/aiplatform.user --condition=None 2>&1); then break; fi
  [ "$attempt" -eq 6 ] && { echo "$out" >&2; echo "Could not grant roles/aiplatform.user to $AGENT_SA" >&2; exit 1; }
  sleep 10
done
echo "Granted roles/aiplatform.user to $AGENT_SA"

# The key. gcloud prints the new key string in its result, so all its output is captured and never
# shown (on failure, only lines without the key). Set KEY_ID to roll to a new key, e.g. after a leak.
KEY_ID="${KEY_ID:-gemini-agent-vertex}"
KEY="projects/${PROJECT_ID}/locations/global/keys/${KEY_ID}"
quiet() { local out; out=$("$@" 2>&1) || { echo "$out" | grep -v -i keystring >&2; exit 1; }; }
KEY_DELETED=$(gcloud services api-keys describe "$KEY" --format='value(deleteTime)' 2>/dev/null || echo missing)
if [ -n "$KEY_DELETED" ] && [ "$KEY_DELETED" != missing ]; then
  # A deleted key keeps its name for 30 days. Don't bring it back: it may have been deleted because it leaked.
  echo "The key $KEY_ID was deleted on $KEY_DELETED and its name is blocked for 30 days." >&2
  echo "Run again with a new name, e.g.: KEY_ID=${KEY_ID}-2 ./scripts/setup-gcp.sh" >&2
  exit 1
elif [ "$KEY_DELETED" = missing ]; then
  quiet gcloud services api-keys create --key-id="$KEY_ID" --display-name="Gemini agent (Vertex AI)" \
    --service-account="$AGENT_SA" --api-target=service=aiplatform.googleapis.com
fi

echo
echo "Vertex AI key for the agent: $KEY (IAM can take a few minutes to allow it)."
echo "Store it without printing it:"
echo "  gcloud services api-keys get-key-string $KEY --format='value(keyString)' | tr -d '\\n' | sbx secret set google --force"
echo "  gcloud services api-keys get-key-string $KEY --format='value(keyString)' | tr -d '\\n' | gh secret set VERTEX_API_KEY"
echo
echo "Done. Next: connect the GitHub repo in Cloud Build (console: Cloud Build > Repositories),"
echo "then create a trigger on push to ^main\$ using cloudbuild.yaml and service account:"
echo "  $SA"
