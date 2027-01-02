# Shipping

Getting Nightcore onto your devices without a Mac. Everything here happens in a web browser, apart from installing TestFlight.

GitHub Actions builds, signs and uploads the app. Xcode Cloud isn't used, because [its first set-up needs Xcode](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow).

**Nothing can upload until Apple approves Family Controls distribution (step 2).** That can take days or weeks, so send the request first. You can do the other steps while you wait.

## 1. Register the identifiers

Open [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/), signed in to team `3SS657D8VD`, and choose **Identifiers**. If something here already exists, open it and check its capabilities instead.

First, the App Group:

1. Press **+**, choose **App Groups**, then **Continue**.
2. Description `Nightcore`, identifier `group.cool.huw.nightcore`. Press **Continue**, then **Register**.

Then the five App IDs. For each one, press **+**, choose **App IDs**, **Continue**, **App**, **Continue**. Enter the description, choose **Explicit**, enter the bundle ID, tick the capabilities, then press **Continue** and **Register**.

| Description | Bundle ID | Capabilities |
|---|---|---|
| Nightcore | `cool.huw.nightcore` | App Groups, Family Controls (Development), HealthKit |
| Nightcore Monitor | `cool.huw.nightcore.monitor` | App Groups, Family Controls (Development) |
| Nightcore Shield | `cool.huw.nightcore.shieldconfiguration` | App Groups, Family Controls (Development) |
| Nightcore Shield Actions | `cool.huw.nightcore.shieldaction` | App Groups, Family Controls (Development) |
| Nightcore Live Activity | `cool.huw.nightcore.liveactivity` | none |

Then open each of the first four again, press **Configure** (or **Edit**) beside App Groups, tick `group.cool.huw.nightcore`, and **Save**. On the app's HealthKit capability, turn on **Background Delivery** if it offers it.

## 2. Ask for the Family Controls distribution entitlement

TestFlight needs Apple's permission for [Family Controls](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement).

1. Signed in as the Account Holder, open [the request form](https://developer.apple.com/contact/request/family-controls-distribution).
2. Fill it in and submit it once for each of these four bundle IDs:
   - `cool.huw.nightcore`
   - `cool.huw.nightcore.monitor`
   - `cool.huw.nightcore.shieldconfiguration`
   - `cool.huw.nightcore.shieldaction`
3. Wait. To check, go to **Identifiers**, open one, and look for Family Controls under **Capability Requests**. You're waiting for **Assigned**, with App Store distribution listed under its provisioning support.
4. Once it's assigned, open each of the four identifiers, make sure the distribution capability is ticked, and **Save**.

The Live Activity extension (`cool.huw.nightcore.liveactivity`) doesn't need it. It only draws the break countdown.

## 3. Devices

Nothing to do. Builds are only signed for the App Store, which needs no registered devices.

## 4. Create the app in App Store Connect

1. Open [App Store Connect](https://appstoreconnect.apple.com/) and go to **Apps**.
2. Press **+**, then **New App**.
3. Fill in:
   - **Platforms:** iOS
   - **Name:** `Nightcore`, or something like "Nightcore Shield" if that's taken. It doesn't change the name on your home screen.
   - **Primary Language:** your choice
   - **Bundle ID:** `cool.huw.nightcore`
   - **SKU:** `nightcore`
   - **User Access:** Full Access
4. Press **Create**.

## 5. Make an API key

This lets GitHub sign and upload builds. It needs the **Admin** role, because Apple creates the signing certificates for it. Keys with lower roles usually fail with "Cloud signing permission error".

1. In App Store Connect, open **Users and Access**, then the **Integrations** tab.
2. Choose **App Store Connect API** on the left, then **Team Keys**. (If you see **Request Access**, press it first.) Individual keys won't work.
3. Press **Generate API Key** (or **+**).
4. Name it `GitHub Actions`, set Access to **Admin**, and press **Generate**.
5. Copy the **Issuer ID** (above the list) and the new key's **Key ID**.
6. Press **Download** beside the key. You can only download it once. It's a small text file ending in `.p8`.

An Admin key can do a lot, so only put it in GitHub's secrets. If it leaks, revoke it on the same page.

## 6. Add the secrets to GitHub

1. On GitHub, open the repository, then **Settings**.
2. Choose **Secrets and variables**, then **Actions**.
3. Press **New repository secret** three times, once for each:

| Name | Value |
|---|---|
| `ASC_KEY_ID` | the Key ID |
| `ASC_ISSUER_ID` | the Issuer ID |
| `ASC_KEY_P8` | everything in the `.p8` file, including the `BEGIN` and `END` lines |

To get the text of the `.p8` file, open it with any text editor. On an iPad or iPhone, rename it to end in `.txt` in the Files app first.

## 7. Make a TestFlight group

1. In App Store Connect, open the app and choose the **TestFlight** tab.
2. Press **+** beside **Internal Testing**, name the group (say, `Me`), and tick **Enable automatic distribution**.
3. Open the group, press **+** beside **Testers**, and add yourself.
4. Install [TestFlight](https://apps.apple.com/app/testflight/id899247664) on your iPhone and iPad, and accept the email invitation.

## Shipping a build

Every push to `main` or a `preview/` branch uploads a build. To do it by hand, open the repository's **Actions** tab, choose **TestFlight**, then **Run workflow**, and pick the branch. The build appears in TestFlight a little while after the run goes green.

TestFlight builds expire after 90 days, so `main` is also built and uploaded on the 3rd of every month. Keep `main` up to date: otherwise the monthly build is newer than your latest `preview/` build, but with older code. GitHub turns schedules off in public repositories after 60 days without activity, so each monthly run turns its own schedule on again. If the monthly builds stop, turn **TestFlight** back on in the **Actions** tab.

- The first run after Apple approves you is the first real test of signing. If it fails, share the run's link.
- Until the three secrets are there, the upload is skipped with a notice.
- Put `[skip testflight]` in a commit message to check that it compiles without uploading, or `[skip ci]` to run nothing.
- Preview builds have the same bundle ID as `main`, so installing one replaces the app on your device. Install the latest `main` build from TestFlight to go back.
- The build number comes from the run number. To change the version, edit `MARKETING_VERSION` in `Nightcore.xcodeproj/project.pbxproj` (it appears twice, for Debug and Release).
- Builds before January 2027 each left an "Apple Development" certificate named after the API in **Certificates**. They are no longer used.

## Live Activities from the shield

Optional. iOS won't let a shield start a Live Activity, so a small Cloudflare Worker asks Apple to. Until this is set up, **Start break** opens the app instead. Use your personal Cloudflare account throughout.

1. **Apple, the App ID.** In [Identifiers](https://developer.apple.com/account/resources/identifiers/list), open `cool.huw.nightcore`, tick **Push Notifications**, and **Save**. You don't need to press Configure or make a certificate.
2. **Apple, a key.** In [Keys](https://developer.apple.com/account/resources/authkeys/list), press **+**, name it `Nightcore push`, tick **Apple Push Notifications service (APNs)**, and choose Production (or Sandbox & Production) if it asks. Register it, copy the **Key ID**, and download the `.p8` file. You can only download it once. This isn't the App Store Connect key from step 5.
3. **Cloudflare, an account ID.** In the [dashboard](https://dash.cloudflare.com/), open **Workers & Pages**. If it asks you to choose a `workers.dev` name, do. Copy the **Account ID**.
4. **Cloudflare, a token.** In [API Tokens](https://dash.cloudflare.com/profile/api-tokens), press **Create Token** and use the **Edit Cloudflare Workers** template. Limit it to your personal account.
5. **GitHub.** Add these secrets, as in step 6 above:

| Name | Value |
|---|---|
| `CLOUDFLARE_API_TOKEN` | the token |
| `CLOUDFLARE_ACCOUNT_ID` | the account ID |
| `APNS_KEY_ID` | the push key's Key ID |
| `APNS_KEY_P8` | everything in its `.p8` file |

6. **Publish it.** In **Actions**, open the newest **Push service** run and press **Re-run all jobs**. Then `nightcore-push` appears in Cloudflare under **Workers & Pages**.
7. **Connect the app.** Copy the Worker's address from Cloudflare (`https://nightcore-push.….workers.dev`) into one more GitHub secret, `PUSH_SERVICE_URL`. The next TestFlight build uses it. Open that build once, so that it can save its push token.

Then work through [DEVICE-TESTS.md](DEVICE-TESTS.md).
