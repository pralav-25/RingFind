# RingFind for iPhone

**RingFind Direct** is designed for one hold of the Action button. Shortcuts captures the current screen and passes it to the dedicated RingFind Direct share extension. After approval on first use, the extension sends the full image to Google Lens and presents Google’s web page in a sheet. Swipe down from the handle or tap × to finish.

**Privacy** — Approval covers the current image and every future image explicitly shared with RingFind Direct, including manual shares, until revoked. This includes messages, account information and notifications visible in the screenshot. Avoid triggering Direct on sensitive screens. The separate **RingFind** action lets you crop locally before sending.

The project targets iOS 17 or later. Use the Action button on iPhone 15 Pro, 15 Pro Max and supported newer phones. An iPhone 14 Pro, 15 or 15 Plus can use Back Tap.

## Build 3

The home screen follows system appearance. The controls use [Liquid Glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views) on iOS 26 and later, with system materials on earlier releases. Tap the info button for sharing details. Direct prepares the image during presentation when available, decodes at the 1,600-pixel upload size and encodes the JPEG off the UI thread. The extension displays loading and results in a single view. Drag the top handle down or tap × to return. The existing shortcut and consent settings still apply.

## Quick iPhone test without Xcode

The optional [RingFind Lens shortcut](Standalone/RingFind%20Lens.shortcut) works independently of both RingFind extensions. It hands a full screenshot to the Google app. This checks the Action button, screenshot and Lens search. It opens Google and cannot test the in-place overlay, swipe dismissal or Direct’s consent gate.

1. Install the [Google app](https://apps.apple.com/app/id284815942). Transfer the downloaded shortcut to your iPhone with AirDrop or Files, open it and tap **Add Shortcut**.
2. Verify the shortcut contains only **Take Screenshot** followed by **Search Image with Lens**, with Screenshot as its input. If your version of the Google app does not offer this action, check for an update.
3. In **Settings → Action Button**, choose **Shortcut → RingFind Lens**. This changes any previous assignment. Test with a harmless screen and review any iOS permissions. The entire screen can be sent to Google, including notifications. The shortcut contains no save-to-Photos step.
4. To stop using it, change the button assignment or remove the shortcut in Shortcuts.

## Test files

- [iPhone release package](TestBuilds/RingFind-1.0-unsigned.ipa) · arm64, iOS 17+, build 3. This IPA needs Apple signing. The recommended install path is to build from the included Xcode project using the instructions below. If using a local signing tool, keep both extensions and reselect RingFind in Shortcuts if it changes the app ID. Verify the download with `cd TestBuilds && shasum -a 256 -c SHA256SUMS`.
- [Direct shortcut](RingFind%20Direct.shortcut) and [manual shortcut](RingFind.shortcut). Both require the installed RingFind app. Open the files in Shortcuts on the phone after installation.
- [Build 3 screen gallery](Previews/RingFind%20Build%203.html) includes the latest light and dark home screens and the search overlay. Open the downloaded file in a browser to switch views. Screens use simulator data with no live uploads.
- Download the earlier [Direct preview](Previews/RingFind%20Direct%20Preview.html) or [manual preview](Previews/RingFind%20iPhone%20Preview.html) and open it in a browser to test gestures offline. No images leave these previews.

## What to expect from Google

[Google’s iPhone instructions](https://support.google.com/websearch/answer/1325808?co=GENIE.Platform%3DiOS&hl=en) describe a resizable selection box after upload. Google controls the page and may offer different tools, whole-image results, a consent screen or a traffic check. Freehand Circle to Search is unverified in this web view. The extension does not launch the Google app.

## Install the app once

Install the app before importing the shortcuts. The two signed shortcut files require the extensions in this Xcode project.

1. On a Mac, open Xcode and complete the first-run steps, including iOS support. Open **RingFind.xcodeproj**. It uses Apple frameworks and has no package dependencies.
2. In **Xcode → Settings → Accounts** or **Apple Accounts**, sign in with your Apple Account. In the project navigator, select the blue project icon. Under **Signing & Capabilities** choose your team with automatic signing for **RingFind**, **RingFindDirect** and **RingFindAction**. Use the same team for **RingFindTests** if prompted.
3. If Xcode reports an unavailable identifier, change **RINGFIND_BASE_ID** under the project's **Build Settings** for both build configurations to a unique value, such as `com.yourname.ringfind42`. The extension and test identifiers follow automatically. If you change this value, reselect RingFind in the Direct shortcut on the phone.
4. Connect and unlock your iPhone, trust the Mac if prompted, and select your phone as the run destination. If Xcode asks for [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/), follow the on-device prompts. Choose the **RingFind** scheme and click **Run**.
5. Try the sample camera in the app. Builds signed with a [free Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account) expire after seven days. This is a local testing method.

## Set up RingFind Direct

1. In RingFind, select **Set Up Action Button → Direct → Save RingFind Direct**. Save the file to Files, then open it and choose **Add Shortcut**. You can also transfer the included **RingFind Direct.shortcut**.
2. Inspect the shortcut in Shortcuts. It should have **Take Screenshot** followed by **Share with Apps** with Screenshot as input and RingFind selected. The supplied template targets the project’s default app identifier. Reselect the installed RingFind if requested. Do not run it with a different destination.
3. In [Settings → Action Button](https://support.apple.com/guide/shortcuts/run-shortcuts-with-the-action-button-apdfea15680b/ios), choose **Shortcut → RingFind Direct**. Alternatively, assign it in **Settings → Accessibility → Touch → Back Tap**.
4. With a non-sensitive screen visible, hold the Action button. If iOS requests permission, review its prompts. [Always Allow](https://support.apple.com/guide/shortcuts/apd961a4fc65/ios) remembers a Shortcuts permission where offered. RingFind Direct separately previews the first image and asks for approval. **Allow and send full image** enables future uploads and starts this search. **Cancel** leaves uploads off.
5. On a second hold, check that the sheet appears without picking an app or confirming a send. Verify the selection controls, then swipe down or tap × to finish. Test on a physical iPhone before relying on this flow.

**Turning it off** — Use the gear on the Direct results sheet and choose **Turn off automatic uploads**. This closes the sheet and requires approval again next time. An upload already made cannot be recalled. To stop the shortcut without sending another image, change the Action button or Back Tap assignment or delete the shortcut. This leaves the Direct extension’s permission intact for manual shares. You can review iOS permissions in Shortcuts → shortcut details → Privacy.

**If Direct is missing** — Try enabling RingFind Direct in Photos → Share → More → Edit, then reselect RingFind in **Share with Apps**. This [Shortcuts action](https://matthewcassinelli.com/actions/share-with-apps/) can target an installed extension, but [availability varies on development builds](https://stackoverflow.com/questions/77499404/how-to-implement-share-with-apps-functionality-in-ios-17/78908420). If the target is missing or the manual editor appears, use the manual path below. An iPhone must verify which extension iOS resolves.

## Set up manual selection instead

1. In RingFind, tap **Set Up Action Button → Manual → Save RingFind → Save to Files**. Alternatively, AirDrop the included **RingFind.shortcut** to the iPhone.
2. Open the file on the iPhone and tap **Add Shortcut**. Its only two actions are **Take Screenshot** and **Share** with the screenshot as input. You can also create those two actions manually and name the shortcut **RingFind**.
3. Go to **Settings → Action Button**, swipe to **Shortcut**, tap **Choose a Shortcut**, and select **RingFind**. This replaces the current button assignment. To change it back, choose the previous action in the same menu. [Apple’s instructions](https://support.apple.com/guide/shortcuts/run-shortcuts-with-the-action-button-apdfea15680b/ios)
4. With a non-sensitive screen open, press and hold the Action button. Choose **RingFind** in the list of actions below the apps. The **RingFind Direct** destination in the apps row can send the entire screenshot immediately. Scroll to **Edit Actions** to make it a favorite. The share sheet also offers other destinations, so select RingFind to keep the screenshot local.
5. For Google’s controls, tap **Send full image** before drawing. To keep the rest of the image local, circle one item or drag a diagonal. **Lifting your finger sends the entire dashed rectangle to Google Lens immediately**, including the corners. Use a non-sensitive image. Move the controls with the arrow before you draw if they cover the item. You can tap × before drawing to cancel.
6. Results are designed to open in the same sheet. Swipe down from the results handle or tap **×** to finish. The crop icon lets you circle something else on the same screenshot. VoiceOver users can adjust the selection with accessibility actions and activate **Search**.

On a phone without an Action button, use **Settings → Accessibility → Touch → Back Tap → Double Tap → RingFind**. [Apple’s Back Tap guide](https://support.apple.com/guide/shortcuts/apd897693606/ios)

## If something behaves differently

- **The Action button opens RingFind but no picture appears** — From a harmless screen like Calculator, try again. S1 means no attachment arrived, S2 means the format isn’t supported and S3 means the shortcut shared multiple pictures. Check that **Share with Apps** receives the output of **Take Screenshot**. For S4, S5 or S6, try **Retry** once. If that fails, insert **Convert Image** set to PNG between those actions and pass **Converted Image** to **Share with Apps**. The error screen shows the build, attachment count and formats so you can report the problem without sharing a screenshot.

- **No RingFind action** — Open the installed app once. Try **Photos → one picture → Share → Edit Actions**. Check that the **RingFindAction** extension is embedded in the installed app. If an app blocks capture, the screenshot may be empty or obscured.
- **Web search fails** — Google can display a consent page, change its form or limit traffic. RingFind uses the [Lens web upload form](https://chromium.googlesource.com/chromium/src/+/HEAD/chrome/browser/resources/new_tab_page/lens_form.ts). Google can change this interface without notice. Retry sends the same image or crop again. Drawing a new selection starts a new search when the gesture ends.
- **Dismissal** — RingFind asks iOS to finish the extension when you dismiss results. The host controls the final transition. On some iOS versions you may also have to dismiss a remaining share sheet. The source app may pause media or refresh while it is covered.

## Privacy and verification

Neither shortcut saves to Photos. Each extension reads one image and makes a fresh JPEG capped at 1,600 pixels on the longer edge. Direct stores a consent flag in its own preferences. In Manual, only the full-image button submits the entire image. A completed drawing sends the framed pixels on release. Tapping the drawing surface, making a very small mark, drawing around the whole screen or cancelling a stroke sends nothing. A retry keeps the original upload scope. Google processes the upload and receives ordinary web request information. Results use a nonpersistent WebKit data store. RingFind has no account system, backend, analytics, clipboard step or ongoing screen recording.

The included **RingFindTests** suite covers tracing, cropping, invalid input, moving, resizing, multipart JPEG construction and receiving images from share extensions. To run it, choose an iPhone Simulator and press **⌘U**. Test the Action button and the return to the original app on a physical phone. Use a harmless screen for the first run. Check cancellation before drawing, the result-sheet swipe, another search following dismissal, and the error message while offline.

## What was tested

The iPhone app and both embedded extensions compiled in Debug and Release without device signing. Isolated tests of Direct’s Swift consent logic passed for first use, duplicate starts, repeat use and revocation. The offline Direct preview passed Chromium touch and WebKit pointer tests at iPhone sizes. It stops before a real upload. All 19 tests passed on an iPhone 15 Pro simulator with iOS 27.3. Tests include background request preparation, cancellation, portrait and landscape screenshot downsampling, captions, PNG data, temporary files, empty input, multiple pictures and corrupt bytes. These tests use synthetic images. A hardware button press and the Shortcuts handoff require a separate test on a physical phone. A WebKit browser at iPhone dimensions submitted a synthetic image of three shapes to the Lens form. It reached Google Search, then encountered a traffic check (HTTP 429). Verify selection controls and swipe dismissal on an iPhone with a harmless test image before relying on them. The separate RingFind iPhone Preview file simulates the manual crop workflow only.

## Making this available to others

Review the [RingFind App Store checklist](AppStore.md) before enrolling or submitting a build.

For ongoing installation by other people, use a developer account with [App Store distribution](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/overview-of-submitting-for-review/). [TestFlight](https://developer.apple.com/testflight/) is suitable for a limited beta. This source build is not a public listing.

Before a public release, test extension activation and dismissal on physical iPhones, verify the Lens web integration is suitable for the intended distribution, and prepare privacy disclosures and a support URL. The interface tells users when Google receives an image. The current code contains no analytics, account creation or third-party advertising. iOS still requires the user to add the shortcut and choose the Action button assignment. The app cannot complete that step for them.
