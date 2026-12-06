#!/bin/bash
# One-time setup for the per-client task queue (run once from Cloud Shell).
SA=802979394302-compute@developer.gserviceaccount.com
gcloud services enable cloudtasks.googleapis.com --quiet && echo "TASKS-API-ON"
gcloud tasks queues create client-jobs --location=europe-west2 \
  --max-concurrent-dispatches=20 --max-dispatches-per-second=5 \
  --max-attempts=3 --min-backoff=60s --max-backoff=600s --quiet 2>/dev/null \
  || gcloud tasks queues update client-jobs --location=europe-west2 \
  --max-concurrent-dispatches=20 --max-dispatches-per-second=5 \
  --max-attempts=3 --min-backoff=60s --max-backoff=600s --quiet
echo "QUEUE-READY"
# Access only on this queue and this account (no project-wide changes).
gcloud tasks queues add-iam-policy-binding client-jobs --location=europe-west2 \
  --member="serviceAccount:$SA" --role=roles/cloudtasks.enqueuer --quiet >/dev/null && echo "QUEUE-ACCESS-OK"
gcloud iam service-accounts add-iam-policy-binding "$SA" \
  --member="serviceAccount:$SA" --role=roles/iam.serviceAccountUser --quiet >/dev/null && echo "ACT-AS-OK"
echo "SETUP-DONE"
