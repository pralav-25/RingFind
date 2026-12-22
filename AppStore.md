# Launching RingFind on the App Store

Build 3 is a personal test build. The release build still needs distribution signing, a privacy policy, and a review of how RingFind uses Google Lens.

## 1. Check the search integration before spending money

- RingFind currently posts a JPEG to Google Lens through a web form in an embedded browser. [Google’s iPhone instructions](https://support.google.com/websearch/answer/1325808?co=GENIE.Platform%3DiOS&hl=en) explain consumer use. I haven’t verified authorization for this specific third-party integration. Check [Google’s terms](https://policies.google.com/terms) and obtain confirmation covering the intended use, or switch to a service with documented permission for this workflow. Under [Apple’s guideline 5.2.2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property), reviewers may request evidence.
- Confirm that the form, redirects and Lens selection controls work across accounts and regions. Handle traffic limits and offline errors. The native photo picker, crop editor and extensions should work independently of any changes to Google’s interface. Describe the actual workflow accurately in the listing.
- Publish a support page and a privacy policy. Link the policy from both the app’s privacy screen and App Store Connect. Explain when full screenshots, photos and crops leave the phone, who receives the data, how to revoke consent, and retention and deletion practices. Verify the current practices before completing the [App Privacy answers](https://developer.apple.com/app-store/app-privacy-details/). Review [Apple’s privacy requirements](https://developer.apple.com/app-store/review/guidelines/#privacy) for both Direct and Manual, including first-use consent for sharing with a third party.

## 2. Enroll and configure the release

1. Use the [Apple Developer app](https://developer.apple.com/help/account/membership/enrolling-in-the-app/). Open **Account → Enroll Now**, verify your identity and review the local price. Apple lists [US$99 per year](https://developer.apple.com/help/account/membership/program-enrollment/). If enrolling in India, use the app. An individual enrollment uses your legal name as the seller.
2. In Xcode, select the enrolled team for RingFind, RingFindAction and RingFindDirect. Check that the production bundle identifiers are available. If the base identifier changes, update and re-sign the bundled Direct shortcut and verify its destination on a clean iPhone.
3. In [App Store Connect](https://appstoreconnect.apple.com/), open **Apps → + → New App**, choose iOS, and enter the name, primary language, matching bundle ID and an internal SKU. [Apple’s app record guide](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/) walks through these fields.
4. Increment the build number. In Xcode select **Product → Archive**, then use **Distribute App → App Store Connect** to validate and upload. Start from the Xcode project. The personal and unsigned test packages are unsuitable for submission. See [Upload builds](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/).

## 3. Test and submit

- Test the distribution build on a clean phone through [TestFlight](https://developer.apple.com/testflight/). Verify extension discovery, shortcut import, first-use consent and cancellation, repeated presses, revocation, the manual crop, offline behavior and swipe dismissal.
- Add accurate screenshots, description, keywords, support and privacy URLs, age rating, app privacy answers, pricing and availability. Complete export compliance and any region-specific declarations in App Store Connect. Choose the processed build.
- Provide reviewer instructions for both the in-app sample and the optional Action button feature. Include a video of the real on-device flow if helpful. Avoid private content in the recording.
- Choose a release option. Select **Add for Review**, then **Submit for Review**. [Apple’s submission steps](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/) distinguish the draft from the submitted version.

### Draft review notes

Open RingFind and tap Try Sample. Circle the camera lens and lift your finger to search the framed crop. Tap × to close. For screen search, use Set Up Action Button, save RingFind Direct to Files, open it in Shortcuts and assign it under Settings → Action Button → Shortcut. Open Calculator and hold the button. The first use offers a preview before enabling full-image uploads. Subsequent activations send the entire screenshot to Google Lens. To disable automatic uploads, open the gear in results. Swipe down from the top handle to dismiss. No RingFind account is required.
