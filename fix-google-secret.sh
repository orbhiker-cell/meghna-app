#!/bin/bash
# Replaces the saved Google OAuth client secret. The secret is typed hidden and never shown.
cd "$(dirname "$0")"
echo "Paste the client secret (starts with GOCSPX-), then press Enter. Nothing will show while you paste."
read -rs S
S=$(printf '%s' "$S" | tr -d '[:space:]')
if [[ $S != GOCSPX-* || ${#S} -lt 30 || ${#S} -gt 45 ]]; then
  echo "That doesn't look right (got ${#S} characters). Copy only the secret itself and run this again."
  unset S; exit 1
fi
printf '%s' "$S" | gcloud secrets versions add google-oauth-client-secret --data-file=- >/dev/null && echo "Secret saved."
unset S
F="--gen2 --runtime=nodejs22 --region=europe-west2 --source=functions --trigger-http --memory=512Mi --quiet --entry-point"
for f in googleConnect searchConsoleNow; do
  (gcloud functions deploy $f $F=$f --allow-unauthenticated --timeout=300s >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL") &
done
(gcloud functions deploy weeklyActionPlan $F=weeklyActionPlan --no-allow-unauthenticated --timeout=1800s --max-instances=1 >/tmp/wap.log 2>&1 && echo "weeklyActionPlan OK" || echo "weeklyActionPlan FAIL") &
wait
echo "FIX-DONE"
