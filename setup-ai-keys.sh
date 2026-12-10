#!/bin/bash
# Saves your own OpenAI, Anthropic, Groq and/or Mistral API keys safely in
# Secret Manager, so the app can use them. Run in Cloud Shell: bash setup-ai-keys.sh
# Keys are typed hidden and never shown or stored in this file. Press Enter to skip one.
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

echo "OpenAI (ChatGPT) API key, starts sk- (Enter to skip). Nothing will show:"
read -rs K; K=$(printf '%s' "$K" | tr -d '[:space:]')
if [[ -n $K ]]; then
  if [[ $K =~ ^sk-[A-Za-z0-9_-]{20,}$ && ! $K =~ ^sk-ant- ]]; then save openai-key "$K"; else echo "That doesn't look like an OpenAI key. Skipped."; fi
fi
unset K

echo "Anthropic (Claude) API key, starts sk-ant- (Enter to skip). Nothing will show:"
read -rs A; A=$(printf '%s' "$A" | tr -d '[:space:]')
if [[ -n $A ]]; then
  if [[ $A =~ ^sk-ant-[A-Za-z0-9_-]{20,}$ ]]; then save anthropic-key "$A"; else echo "That doesn't look like an Anthropic key. Skipped."; fi
fi
unset A
echo "Groq API key (free tier), starts gsk_ (Enter to skip). Nothing will show:"
read -rs G; G=$(printf '%s' "$G" | tr -d '[:space:]')
if [[ -n $G ]]; then
  if [[ $G =~ ^gsk_[A-Za-z0-9]{20,}$ ]]; then save groq-key "$G"; else echo "That doesn't look like a Groq key. Skipped."; fi
fi
unset G

echo "Mistral API key (free tier) (Enter to skip). Nothing will show:"
read -rs M; M=$(printf '%s' "$M" | tr -d '[:space:]')
if [[ -n $M ]]; then
  if [[ $M =~ ^[A-Za-z0-9]{24,64}$ ]]; then save mistral-key "$M"; else echo "That doesn't look like a Mistral key. Skipped."; fi
fi
unset M
echo "AI-KEYS-DONE"
