#!/bin/bash
# Lets Cloud Scheduler call dailyDigest every morning at 08:07 London time.
SA=802979394302-compute@developer.gserviceaccount.com
URL=$(gcloud functions describe dailyDigest --region=europe-west2 --format='value(serviceConfig.uri)')
gcloud functions add-invoker-policy-binding dailyDigest --region=europe-west2 --member="serviceAccount:$SA" >/dev/null && echo INVOKER-OK
gcloud scheduler jobs create http daily-digest --location=europe-west2 --schedule="7 8 * * *" \
  --time-zone=Europe/London --uri="$URL" --http-method=POST \
  --oidc-service-account-email=$SA --oidc-token-audience="$URL" --attempt-deadline=1800s >/dev/null 2>&1 \
  && echo SCHEDULE-OK || echo "SCHEDULE exists or failed"
