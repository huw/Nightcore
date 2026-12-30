# Shipping

The things only the account owner can do, roughly in order. Start with step 1 because Apple's approval is the slow part.

## 1. Ask for the Family Controls distribution entitlement

Development builds work straight away, but TestFlight and the App Store need Apple's permission for [Family Controls](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement). It can take days or weeks.

1. Sign in as the Account Holder and open [the request form](https://developer.apple.com/contact/request/family-controls-distribution).
2. Submit it once for each of these four bundle IDs:
   - `cool.huw.nightcore`
   - `cool.huw.nightcore.monitor`
   - `cool.huw.nightcore.shieldconfiguration`
   - `cool.huw.nightcore.shieldaction`
3. To check on a request, open [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/), pick the identifier, and look for Family Controls under its capability requests. You're waiting for "Assigned", with App Store distribution listed under Provisioning Support.

The widgets (`cool.huw.nightcore.widgets`) don't need it.

## 2. Register the bundle IDs and App Group

1. Open `Nightcore.xcodeproj` in Xcode 26.5 or later, signed in to the team (`3SS657D8VD`).
2. For each of the five targets, open **Signing & Capabilities**. Automatic signing registers the bundle ID and the App Group `group.cool.huw.nightcore`.
3. If Xcode shows a signing error, press **Try Again**, or **Register Device** if it offers it.

## 3. Run it from Xcode while you wait

1. Plug in your iPhone or iPad, and turn on Developer Mode if asked (Settings, Privacy & Security).
2. Choose the **Nightcore** scheme and your device, then press Run.
3. Work through [DEVICE-TESTS.md](DEVICE-TESTS.md).

Screen Time features don't work properly in the simulator, so use a real device.

## 4. Create the app in App Store Connect

1. In [App Store Connect](https://appstoreconnect.apple.com/), go to **Apps**, press **+**, then **New App**.
2. Choose iOS and the bundle ID `cool.huw.nightcore`. The name has to be unique on the App Store, so use something like "Nightcore Shield" if "Nightcore" is taken. It doesn't change the name on your home screen.
3. Open the app's **TestFlight** tab, create an **Internal Testing** group, and add yourself.
4. Install the TestFlight app on your devices.

## 5. Set up Xcode Cloud

In Xcode, choose **Integrate**, then **Create Workflow**, and give Xcode Cloud access to the GitHub repository when asked. Make two workflows.

**Main**

- Start condition: **Branch Changes**, branch `main`.
- Action: **Archive**, iOS, with distribution preparation set to **TestFlight (Internal Testing Only)**.
- Post-action: **TestFlight Internal Testing**, with your group.

**Preview**

- Start condition: **Branch Changes**, custom branches, **Branches beginning with** `preview/`.
- The same action and post-action as Main.

Good to know:

- Preview builds have the same bundle ID as `main`, so installing one replaces the app on your device. Install the latest `main` build from TestFlight to go back.
- Put `[ci skip]` in a commit message to skip a build. Xcode Cloud only looks at the latest commit you push.
- Xcode Cloud sets the build number itself. To change the version, edit `MARKETING_VERSION` in the project's build settings (not a single target's).

The GitHub Actions workflow in `.github/workflows/build.yml` is separate. It only tests the package and checks that the app compiles.
