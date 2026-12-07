#!/bin/bash
# Saves the WhatsApp Business (Cloud API) access token and phone number ID safely
# in Secret Manager, so alerts can also go to clients on WhatsApp.
# Run in Cloud Shell: bash setup-whatsapp.sh   (values are typed hidden, never shown)
# Before this: in Meta Business, add WhatsApp to the "Meghna Marketing" app, add your
# business phone number, and create a message template named meghna_alert
# (category Utility, language English) with the body: {{1}}
cd "$(dirname "$0")"
SA=802979394302-compute@developer.gserviceaccount.com

save() { # name value
  if gcloud secrets describe "$1" >/dev/null 2>&1; then
    printf '%s' "$2" | gcloud secrets versions add "$1" --data-file=- >/dev/null && echo "$1 updated."
  else
    printf '%s' "$2" | gcloud secrets create "$1" --replication-policy=automatic --data-file=- >/dev/null && echo "$1 saved."
  fi
  gcloud secrets add-iam-policy-binding "$1" --member="serviceAccount:$SA" \
    --role=roles/secretmanager.secretAccessor >/dev/null && echo "$1 readable by the server."
}

echo "Paste the WhatsApp permanent access token, then press Enter. Nothing will show:"
read -rs T; T=$(printf '%s' "$T" | tr -d '[:space:]')
if [[ ${#T} -lt 50 ]]; then echo "That token looks too short (${#T} characters). Run this again."; unset T; exit 1; fi
save whatsapp-token "$T"; unset T

echo "Type the WhatsApp phone number ID (numbers only, from WhatsApp > API setup), then press Enter:"
read -r P; P=$(printf '%s' "$P" | tr -cd '0-9')
if [[ ${#P} -lt 10 ]]; then echo "That doesn't look like a phone number ID. Run this again."; exit 1; fi
save whatsapp-phone-id "$P"
echo "WHATSAPP-DONE"
