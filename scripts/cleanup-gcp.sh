#!/usr/bin/env bash
# Remove the demo's Google Cloud resources after the talk. Run from your own terminal, NOT inside a sandbox.
#
#   PROJECT_ID=my-project ./scripts/cleanup-gcp.sh --dry-run   # show what would be deleted, delete nothing
#   PROJECT_ID=my-project ./scripts/cleanup-gcp.sh             # delete the demo resources, keep the project
#   PROJECT_ID=my-project ./scripts/cleanup-gcp.sh --project   # delete the whole project (simplest, if it only held this demo)
#
# Both deleting modes ask you to type the project ID first. GitHub is separate: delete the repo with
# `gh repo delete OWNER/REPO` and remove it from the "Google Cloud Build" GitHub App if you like.
set -euo pipefail
PROJECT_ID="${PROJECT_ID:?set PROJECT_ID}"
REGION="${REGION:-europe-west3}"
SERVICE="gccdahm-demo"
AR_REPO="gccdahm-demo"
CONNECTION="gccdahm-github"
DEPLOY_SA="cloudbuild-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
AGENT_SA="gemini-agent@${PROJECT_ID}.iam.gserviceaccount.com"
KEY_ID="${KEY_ID:-gemini-agent-vertex}"
API_KEY="projects/${PROJECT_ID}/locations/global/keys/${KEY_ID}"

MODE="resources"
case "${1:-}" in
  --dry-run) MODE="dry-run" ;;
  --project) MODE="project" ;;
  "") ;;
  *) echo "Unknown option: $1 (use --dry-run or --project)" >&2; exit 2 ;;
esac

G=(gcloud --project="$PROJECT_ID" --quiet)

confirm() {
  echo
  read -r -p "$1 Type the project ID to confirm: " answer
  [ "$answer" = "$PROJECT_ID" ] || { echo "Aborted, nothing deleted."; exit 1; }
}

# Run a delete command, or just print it in dry-run mode.
del() {
  echo "  - $1"
  shift
  if [ "$MODE" = "dry-run" ]; then
    printf '      would run:'; printf ' %q' "$@"; echo
  else
    # gcloud's result for an API key can include the key string, so its messages are filtered
    local out rc=0
    out=$("$@" 2>&1 >/dev/null) || rc=$?
    [ -z "$out" ] || printf '%s\n' "$out" | grep -v -i keystring >&2 || true
    [ "$rc" -eq 0 ] || exit "$rc"
  fi
}

if [ "$MODE" = "project" ]; then
  echo "This deletes the WHOLE project $PROJECT_ID and everything in it."
  echo "Google keeps it recoverable for about 30 days (gcloud projects undelete $PROJECT_ID)."
  confirm "Delete project $PROJECT_ID?"
  gcloud projects delete "$PROJECT_ID" --quiet
  echo "Project $PROJECT_ID scheduled for deletion."
  exit 0
fi

echo "Demo resources in project $PROJECT_ID ($REGION):"
[ "$MODE" = "resources" ] && confirm "Delete the resources listed below?"

# 1. Cloud Run service (the public URL stops working)
if "${G[@]}" run services describe "$SERVICE" --region="$REGION" >/dev/null 2>&1; then
  del "Cloud Run service $SERVICE" "${G[@]}" run services delete "$SERVICE" --region="$REGION"
fi

# 2. Cloud Build triggers, linked repos, the GitHub connection and its stored token
for t in $("${G[@]}" builds triggers list --region="$REGION" --format='value(name)' 2>/dev/null | grep '^deploy-main' || true); do
  del "Cloud Build trigger $t" "${G[@]}" builds triggers delete "$t" --region="$REGION"
done
if "${G[@]}" builds connections describe "$CONNECTION" --region="$REGION" >/dev/null 2>&1; then
  for r in $("${G[@]}" builds repositories list --connection="$CONNECTION" --region="$REGION" --format='value(name.basename())' 2>/dev/null); do
    del "Linked repository $r" "${G[@]}" builds repositories delete "$r" --connection="$CONNECTION" --region="$REGION"
  done
  del "Cloud Build GitHub connection $CONNECTION" "${G[@]}" builds connections delete "$CONNECTION" --region="$REGION"
fi
for s in $("${G[@]}" secrets list --format='value(name.basename())' --filter="name~${CONNECTION}" 2>/dev/null); do
  del "Secret Manager secret $s (GitHub token for Cloud Build)" "${G[@]}" secrets delete "$s"
done

# 3. Artifact Registry repo (all demo images)
if "${G[@]}" artifacts repositories describe "$AR_REPO" --location="$REGION" >/dev/null 2>&1; then
  del "Artifact Registry repo $AR_REPO and its images" "${G[@]}" artifacts repositories delete "$AR_REPO" --location="$REGION"
fi

# 4. The agent's Vertex AI API key (deleted keys stay visible for 30 days with a deleteTime, so skip those)
if KEY_STATE=$("${G[@]}" services api-keys describe "$API_KEY" --format='value(deleteTime)' 2>/dev/null) && [ -z "$KEY_STATE" ]; then
  del "Vertex AI API key $KEY_ID" "${G[@]}" services api-keys delete "$API_KEY"
fi

# 5. IAM bindings, then the two service accounts
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')
for role in roles/run.admin roles/artifactregistry.writer roles/logging.logWriter; do
  if gcloud projects get-iam-policy "$PROJECT_ID" --format=json | grep -q "serviceAccount:$DEPLOY_SA"; then
    del "IAM binding $role for cloudbuild-deployer" "${G[@]}" projects remove-iam-policy-binding "$PROJECT_ID" \
      --member="serviceAccount:$DEPLOY_SA" --role="$role" --condition=None
  fi
done
if gcloud projects get-iam-policy "$PROJECT_ID" --format=json | grep -q "serviceAccount:$AGENT_SA"; then
  del "IAM binding roles/aiplatform.user for gemini-agent" "${G[@]}" projects remove-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:$AGENT_SA" --role=roles/aiplatform.user --condition=None
fi
if gcloud iam service-accounts get-iam-policy "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
     --project="$PROJECT_ID" --format=json 2>/dev/null | grep -q "serviceAccount:$DEPLOY_SA"; then
  del "actAs binding for cloudbuild-deployer on the compute service account" "${G[@]}" iam service-accounts \
    remove-iam-policy-binding "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
    --member="serviceAccount:$DEPLOY_SA" --role=roles/iam.serviceAccountUser
fi
for sa in "$DEPLOY_SA" "$AGENT_SA"; do
  if "${G[@]}" iam service-accounts describe "$sa" >/dev/null 2>&1; then
    del "Service account $sa" "${G[@]}" iam service-accounts delete "$sa"
  fi
done

echo
if [ "$MODE" = "dry-run" ]; then
  echo "Dry run only: nothing was deleted. Run again without --dry-run to delete."
else
  echo "Done. APIs stay enabled (they cost nothing when unused)."
  echo "Also remove the key from sbx on your laptop: sbx secret rm google"
fi
