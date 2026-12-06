#!/bin/bash
# Deploys all Meghna Marketing server functions (run from Cloud Shell).
cd "$(dirname "$0")"
F="--gen2 --runtime=nodejs22 --region=europe-west2 --source=functions --trigger-http --memory=512Mi --quiet"
SA=802979394302-compute@developer.gserviceaccount.com
for f in localSeo healthCheck aiPlan aiWrite aiVisibility aiProfile joinList actionPlanNow reviewsWidget survey proposal searchConsoleNow googleConnectStart googleConnect searchWinsAi ga4Now syncGithubSchedule; do
  (gcloud functions deploy $f $F --entry-point=$f --allow-unauthenticated --timeout=300s >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL") &
done
(gcloud functions deploy weeklyLocalSeo $F --entry-point=weeklyLocalSeo --no-allow-unauthenticated --timeout=3600s --max-instances=1 >/tmp/weekly.log 2>&1 && echo "weeklyLocalSeo OK" || echo "weeklyLocalSeo FAIL") &
(gcloud functions deploy dailyDigest $F --entry-point=dailyDigest --no-allow-unauthenticated --timeout=1800s --max-instances=1 >/tmp/digest.log 2>&1 && echo "dailyDigest OK" || echo "dailyDigest FAIL") &
for f in weeklyActionPlan monthlyReport; do
  (gcloud functions deploy $f $F --entry-point=$f --no-allow-unauthenticated --timeout=1800s --max-instances=1 >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL") &
done
(gcloud functions deploy publishPosts $F --entry-point=publishPosts --no-allow-unauthenticated --timeout=900s --max-instances=1 >/tmp/publish.log 2>&1 && echo "publishPosts OK" || echo "publishPosts FAIL") &
wait
echo ALL-DEPLOYED
