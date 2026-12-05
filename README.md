# Meghna Marketing app

One app for iPhone, iPad, Mac, Android, Windows and web, built with Flutter.

**Version 0.3** adds sign-up and login (Google/Gmail or email with confirmation) and a profile page. It also connects to your meghna-marketing GitHub setup. Approvals, Automations and Reports are live. The other screens still show demo numbers.

## Login and profile
1. **Sign in**: "Continue with Google (Gmail)", or create an account with email and password
2. **Confirm email**: email accounts get a confirmation link (Google accounts are already confirmed)
3. **Profile**: full name, email (filled in automatically) and contact number, saved securely
4. Edit it any time under **My Profile**, where you can also sign out

## Login setup (one time, about 15 minutes)
The login uses **Firebase**, Google's free login service.

1. Go to https://console.firebase.google.com → **Add project** → name it `meghna-marketing` (you can pick your existing Google Cloud project `meghna-map-tracker`)
2. **Build → Authentication → Get started**, then under **Sign-in method** turn on:
   - **Google** (choose your support email)
   - **Email/Password**
3. **Build → Firestore Database → Create database** → location **europe-west2 (London)** → production mode. Then open the **Rules** tab, paste in everything from the `firestore.rules` file in this folder, and **Publish**. This lets each person see only their own profile.
4. In VS Code's Terminal, in this folder, run these one by one:
   ```
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
   In `flutterfire configure`, choose your project and tick android, ios, macos and web. It writes `lib/firebase_options.dart` for you.
   (If `flutterfire` is "not found", run `export PATH="$PATH:$HOME/.pub-cache/bin"` first.)
5. Run `flutter run -d chrome` and create a test account.

**Extra steps for Google sign-in on phones and the Mac:**
- **iPhone/iPad:** open `ios/Runner.xcworkspace` in Xcode → Runner → **Info** → **URL Types** → **+** → in URL Schemes paste the **Encoded App ID** from Firebase → Project settings → your iOS app.
- **Android:** run `cd android && ./gradlew signingReport`, copy the **SHA1** line, and add it in Firebase → Project settings → your Android app → **Add fingerprint**.
- **Mac:** open `macos/Runner.xcworkspace` in Xcode → Runner → **Signing & Capabilities** → **+ Capability** → **Keychain Sharing**. If Google sign-in still won't open on the Mac, use email sign-in there. Chrome, iPhone and Android support Google sign-in fully.

## How the GitHub connection works
The app holds only **one key**: a GitHub key for the meghna-marketing repo. Your Google, Meta, TikTok and delivery-app keys stay as secrets inside GitHub, where your automations already use them. So the app can:
- **Approvals**: show every draft waiting (review replies, posts) and send `/approve`, `/reply <text>` or `/skip` for you
- **Automations**: list all your GitHub automations with the result of their last run, and start any of them with ▶
- **Reports**: open any file in the repo's `reports` folder (you can change the folder in Settings)

### Make the GitHub key (5 minutes)
1. github.com → your photo → **Settings** → **Developer settings** → **Personal access tokens** → **Fine-grained tokens** → **Generate new token**
2. Name: `Meghna app`. Expiration: 90 days
3. Repository access: **Only select repositories** → `meghna-marketing`
4. Permissions: **Contents**: Read-only, **Issues**: Read and write, **Actions**: Read and write
5. Generate, copy it, and paste it into the app's **Settings** screen → **Save and test connection**

Never paste the key into a chat or email. If it leaks, delete it on GitHub and make a new one.

Note: ▶ only works for automations that have `workflow_dispatch:` in their file. The others run on their schedule.

## Screens
1. **Dashboard**: connection status and a tile for each module
- **Approvals, Automations, Reports, Settings**: live (see above)
- **My Profile**: name, email, phone; sign out
2. **Health Check**: tap the answers to get a live score out of 100 and the top fixes, then "Create report text"
3. **Google Profile**: checklist and a weekly post box
4. **Reviews**: reviews with a drafted reply to approve
5. **Maps Tracker**: weekly position chart and nearby competitors
6. **Social Autopilot**: dish name, caption, channels, logo and Story switches
7. **Delivery Booster**: offers and ads on each delivery app, plus Toast
8. **WhatsApp Orders**: preview of the ordering chat (you can type in it)
9. **Weekly Report**: the Monday message for the owner

On iPhone and Android phones the menu is under the ☰ button. On iPad and Mac it's down the left side.

## One-time setup on your Mac (about 30–60 minutes, mostly downloads)

1. **Install Flutter**: go to https://docs.flutter.dev/get-started/install/macos and follow the steps. The simplest way, if you have Homebrew, is to run in Terminal:
   `brew install --cask flutter`
2. **Install Xcode** from the Mac App Store (needed for iPhone, iPad and Mac). Then run in Terminal:
   `sudo xcodebuild -license accept`
   `xcodebuild -runFirstLaunch`
   `sudo gem install cocoapods` (or `brew install cocoapods`)
3. **Install Android Studio** from https://developer.android.com/studio (needed for Android). Open it once and let it install the Android SDK. Then run `flutter doctor --android-licenses` and say yes to each.
4. **Check everything**: run `flutter doctor`. Green ticks mean ready. A red cross tells you what's missing.
5. **VS Code**: install the **Flutter** extension (it adds Dart too).

## First run

In VS Code: **File → Open Folder → meghna-marketing/meghna-app**. Then open the Terminal (View → Terminal) and run:

```
bash setup.sh
```

This adds the iPhone, Android, Mac and web project folders, downloads the two packages the app uses, and gives the Mac app permission to use the internet. It keeps the app code as it is.

Then pick where to run it:

| To test on | Run |
| --- | --- |
| Your Mac | `flutter run -d macos` |
| Chrome (quickest) | `flutter run -d chrome` |
| iPhone / iPad simulator | `open -a Simulator`, then `flutter run` |
| Your real iPhone | plug it in, trust the Mac, then `flutter run` (first time: open `ios/Runner.xcworkspace` in Xcode, Signing & Capabilities → choose your Apple ID team) |
| Android phone / emulator | start an emulator from Android Studio, or plug in a phone with USB debugging on, then `flutter run` |

You can also press **F5** in VS Code and choose the device in the bottom-right corner.

## Version 0.4: Sales Coach
A new **Sales Coach** screen: the restaurant pitch script (Chris Voss method), tap-an-objection replies, copyable WhatsApp follow-ups, a one-problem campaign planner (Good Strategy Bad Strategy) and book lessons. Same content as `docs/sales` in the meghna-marketing repo.

## Next versions
- 0.3: photo picker that sends dish photos to the posting queue; live Maps rank chart from the tracker's data
- 0.4: delivery app stats, WhatsApp orders into Toast
- Publishing: Apple Developer account ($99 a year) for the App Store, Google Play account ($25 once)
