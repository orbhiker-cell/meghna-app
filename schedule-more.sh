#!/bin/bash
# Schedules the weekly AI action plan (Mondays 07:37) and the monthly report (1st, 08:17), London time.
SA=802979394302-compute@developer.gserviceaccount.com
job() { # name function schedule
  URL=$(gcloud functions describe $2 --region=europe-west2 --format='value(serviceConfig.uri)')
  gcloud functions add-invoker-policy-binding $2 --region=europe-west2 --member="serviceAccount:$SA" >/dev/null && echo "$2 INVOKER-OK"
  gcloud scheduler jobs create http $1 --location=europe-west2 --schedule="$3" --time-zone=Europe/London \
    --uri="$URL" --http-method=POST --oidc-service-account-email=$SA --oidc-token-audience="$URL" \
    --attempt-deadline=1800s >/dev/null 2>&1 && echo "$1 SCHEDULED" || echo "$1 exists or failed"
}
job weekly-action-plan weeklyActionPlan "37 7 * * 1"
job monthly-report monthlyReport "17 8 1 * *"
