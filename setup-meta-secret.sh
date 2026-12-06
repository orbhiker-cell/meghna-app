#!/bin/bash
# Saves the Meta (Facebook/Instagram) app secret safely in Secret Manager and
# lets the server read it. Run in Cloud Shell: bash setup-meta-secret.sh
# The secret is typed hidden and never shown or stored in this file.
cd "$(dirname "$0")"
SA=802979394302-compute@developer.gserviceaccount.com
echo "Paste the Meta App secret (32 letters and numbers), then press Enter. Nothing will show while you paste."
read -rs S
S=$(printf '%s' "$S" | tr -d '[:space:]')
if [[ ! $S =~ ^[0-9a-f]{32}$ ]]; then
  echo "That doesn't look right (got ${#S} characters). Copy only the App secret and run this again."
  unset S; exit 1
fi
if gcloud secrets describe meta-app-secret >/dev/null 2>&1; then
  printf '%s' "$S" | gcloud secrets versions add meta-app-secret --data-file=- >/dev/null && echo "Secret updated."
else
  printf '%s' "$S" | gcloud secrets create meta-app-secret --replication-policy=automatic --data-file=- >/dev/null && echo "Secret saved."
fi
unset S
gcloud secrets add-iam-policy-binding meta-app-secret --member="serviceAccount:$SA" \
  --role=roles/secretmanager.secretAccessor >/dev/null && echo "Readable by the server."
echo "META-SECRET-DONE"
