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
  gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:$AGENT_SA" \
    --role=roles/aiplatform.user --condition=None >/dev/null && break
  [ "$attempt" -eq 6 ] && { echo "Could not grant roles/aiplatform.user to $AGENT_SA" >&2; exit 1; }
  sleep 10
done
KEY="projects/${PROJECT_ID}/locations/global/keys/gemini-agent-vertex"
KEY_DELETED=$(gcloud services api-keys describe "$KEY" --format='value(deleteTime)' 2>/dev/null || echo missing)
if [ -n "$KEY_DELETED" ] && [ "$KEY_DELETED" != missing ]; then
  # deleted by cleanup-gcp.sh in the last 30 days: bring it back (it keeps its restrictions)
  gcloud services api-keys undelete "$KEY" >/dev/null
elif [ "$KEY_DELETED" = missing ]; then
  gcloud services api-keys create --key-id=gemini-agent-vertex --display-name="Gemini agent (Vertex AI)" \
    --service-account="$AGENT_SA" --api-target=service=aiplatform.googleapis.com >/dev/null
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
