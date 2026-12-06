#!/bin/bash
# Saves the Google login (OAuth) client ID and secret safely in Secret Manager
# and lets the server read them. Run in Cloud Shell: bash setup-google-secrets.sh
# The codes are typed by you and never stored in this file or your history.
SA=802979394302-compute@developer.gserviceaccount.com
read -r -p "Paste the Client ID, then press Enter: " CID
read -r -s -p "Paste the Client secret (it stays hidden), then press Enter: " CSEC; echo
if [ -z "$CID" ] || [ -z "$CSEC" ]; then echo "Both codes are needed. Nothing saved."; exit 1; fi
save() { # name value
  if gcloud secrets describe "$1" >/dev/null 2>&1; then
    printf %s "$2" | gcloud secrets versions add "$1" --data-file=- >/dev/null && echo "$1 updated"
  else
    printf %s "$2" | gcloud secrets create "$1" --replication-policy=automatic --data-file=- >/dev/null && echo "$1 saved"
  fi
  gcloud secrets add-iam-policy-binding "$1" --member="serviceAccount:$SA" \
    --role=roles/secretmanager.secretAccessor >/dev/null && echo "$1 readable by the server"
}
save google-oauth-client-id "$CID"
save google-oauth-client-secret "$CSEC"
unset CID CSEC
echo "DONE. Tell Claude: secrets done."
