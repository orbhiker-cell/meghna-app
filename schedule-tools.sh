#!/bin/bash
# Deploys the private nightly tool sync and schedules it at 04:13 London time
# (Square/SumUp sales and email list size for every client who connected a key).
cd "$(dirname "$0")"
git pull -q
SA=802979394302-compute@developer.gserviceaccount.com
gcloud functions deploy toolSyncAll --gen2 --runtime=nodejs22 --region=europe-west2 --source=functions --trigger-http \
  --memory=512Mi --quiet --entry-point=toolSyncAll --no-allow-unauthenticated --timeout=1800s --max-instances=1 \
  >/tmp/toolSyncAll.log 2>&1 && echo "toolSyncAll OK" || echo "toolSyncAll FAIL"
URL=$(gcloud functions describe toolSyncAll --region=europe-west2 --format='value(serviceConfig.uri)')
gcloud functions add-invoker-policy-binding toolSyncAll --region=europe-west2 --member="serviceAccount:$SA" >/dev/null && echo "toolSyncAll INVOKER-OK"
gcloud scheduler jobs create http tool-sync-nightly --location=europe-west2 --schedule="13 4 * * *" --time-zone=Europe/London \
  --uri="$URL" --http-method=POST --oidc-service-account-email=$SA --oidc-token-audience="$URL" \
  --attempt-deadline=1800s >/dev/null 2>&1 && echo "tool-sync-nightly SCHEDULED" || echo "tool-sync-nightly exists or failed"
echo TOOLS-DONE
