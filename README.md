<p align="center"><img src="Assets/Zas.png" width="116" alt="Mint shield with a lightning bolt shaped like a Z"></p>
<h1 align="center">¡Zas!</h1>
<p align="center">Local ad and tracker blocking for macOS, iPhone and iPad.</p>
<p align="center"><a href="LICENSE">MIT license</a> · <a href="SECURITY.md">Privacy and security</a> · <a href="docs/development.md">Development</a></p>

On iPhone and iPad, [¡Zas! filters Safari](#iphone-and-ipad). On macOS, ¡Zas! runs in the menu bar. You can enable Safari filtering on its own, add local extensions to Chrome and Firefox, or block exact hostnames across your Mac for apps such as Reeder. You keep your existing DNS provider. The app has no accounts, telemetry, remote rule updates or HTTPS interception.

**Experimental · macOS 26+ or iOS and iPadOS 18+.** The interface and documentation are in English. The source includes a reviewed EasyList snapshot and local rules. Build locally with Xcode. This repository does not distribute notarized binaries.

## Choose your coverage

| Layer | What it does | What it cannot do |
| --- | --- | --- |
| Safari (Mac, iPhone and iPad) | Blocks selected requests and hides ad slots with a native content blocker | Read your browsing history or modify individual page scripts |
| Chrome and Firefox (desktop) | Use Manifest V3 network rules and static CSS on HTTP and HTTPS pages | Manage protected browser pages or install without browser approval |
| Reeder Classic (Mac beta) | Blocks listed connections attributed to Reeder Classic by macOS | Hide empty slots or block connections with missing app or hostname information |
| System-wide (Mac) | Maps listed names to IPv4 and IPv6 sink addresses in the system hosts file | Remove ads embedded in feed text, hide empty frames or reliably cover apps with independent resolvers |

### Filter updates

Every Monday a GitHub workflow checks the [EasyList ad server file](https://github.com/easylist/easylist/blob/master/easylist/easylist_adservers.txt) for updates and prepares a review branch when the data changes. The browser extensions and iOS readers apply the community rules to third-party requests, including subdomains. The optional Reeder filter checks the same names for verified Reeder connections. Exact local rules and site-specific layouts remain separate. The system hosts file uses only the smaller local list and your changes.

A reviewed update ships in the next build. Installed apps do not fetch lists, submit URLs or contact GitHub. See [the update workflow](docs/development.md#community-filter-updates).

Browser rules ship with each build. The Mac allowlist and imported lists affect **only the system layer**. Disabling one layer leaves the others in place.

## iPhone and iPad

The mobile app includes a native Safari content blocker, a searchable list of bundled domains and a Safari status check. It shares the Mac Safari rules. It does not install a VPN, DNS profile or Reeder filter. If an ad remains inside X or Reeder, copy the HTTPS **article URL** (a link to the social post opens the post). Open ¡Zas! and tap **Paste** under **Open a filtered article**. The app loads the link immediately in a temporary filtered session.

Alternatively, share the **article URL** and select **Read with ¡Zas!** in the iOS share sheet. Check **More** if needed. This opens a separate, temporary web view with the same rules, even when Safari blocking is off. Choose **Done** to return. The original app controls its own web view. If it only shares the social post, open the article in Safari instead.

Use Xcode with the iOS 26.2 SDK or later, Python 3 and XcodeGen. From the repository root, run `Scripts/build-ios.sh` to build for Simulator. For a physical device use `DEVELOPMENT_TEAM=YOURTEAMID Scripts/build-ios.sh --device`. This allows Xcode to request development profiles. Open `ZasMobile.xcodeproj`, select the ZasMobile scheme and choose your device. Set the same signing team for the mobile app, reader and blocker if prompted, then run.

In ¡Zas! tap **Open Safari settings** on iOS or iPadOS 26.2 and later. Alternatively, go to **Settings → Apps → Safari → Extensions** and enable **¡Zas! for Safari**. Return to the app to verify the status. Use **Reload rules** and refresh open tabs after an update. Turn off the extension in Safari settings to disable blocking.

## Mac build

Install full Xcode 26 or later, select its command line tools, and install Python 3 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). With Homebrew, run `brew install xcodegen`.

```sh
git clone https://github.com/klebeer/zas.git
cd zas
Scripts/test.sh
Scripts/build.sh
(cd dist && shasum -a 256 -c SHA256SUMS)
```

The default build is ad hoc. It supports local inspection, list export and the manual system workflow. Safari may require a signed build. To sign the app, Safari extension and helper with an Apple Development identity, use your own ten-character Apple Team ID.

```sh
DEVELOPMENT_TEAM=YOURTEAMID Scripts/build.sh
open .build/xcode/Build/Products/Release
```

Copy **Zas.app** to Applications before registering the service. Keep one installed copy. If you plan to sign every local build, put just your Team ID in the ignored file `.signing.local`. Set `DEVELOPMENT_TEAM=""` to force an ad hoc build. Do not disable Gatekeeper.

## Use the Mac app

Open **¡Zas!** from Applications or the shield in the menu bar. The **Overview** tab reports the Mac and Safari states separately. Choose **Set up browsers** to enable Safari and then open Chrome setup. The app waits up to three minutes for Safari approval. Cancel stops the remaining steps. System-wide protection and the optional Reeder filter stay off until you enable them separately.

- **Safari** — Choose **Enable…** or **Settings…** next to Safari in the app, or open Safari Settings → Extensions. Enable **¡Zas! for Safari**, then reload any already open pages. Safari evaluates the rules itself. The message that the extension cannot read pages is expected.
- **Chrome** — Choose **Set up → Copy address and open Chrome**. Paste the address into a new Chrome tab and press Return. Enable Developer mode and drag **ZasChrome** from the setup window onto the Extensions page. You can also use **Show in Finder** and **Load unpacked**. Chrome stores its indexes outside the signed app. After an update, choose **Set up** again and click **Reload** in Chrome.
- **Firefox 140+** — Open `about:debugging#/runtime/this-firefox`, choose **Load Temporary Add-on** and select `dist/firefox/manifest.json`. This lasts until Firefox restarts. Permanent installation in standard Firefox requires Mozilla signing.
- **Reeder Classic** — In the [optional build](docs/development.md#reeder-classic-beta), choose **Enable…** beside **Reeder Classic · Beta** and review the macOS prompts. Choose **Disable** to remove the filter configuration before switching builds.
- **System-wide** — Click **Enable** next to **System-wide**. Authorize the background service when macOS requests it. If prompted, return and retry. This changes name resolution for **all users**. Reopen apps that reuse cached connections.

In **Rules**, enter one exact ASCII hostname per line. **Also block** adds domains and **Always allow** takes precedence. Drafts are saved locally. Choose **Apply changes** to update the Mac or **Export** to review the result. The displayed number measures installed rules, not visits.

## Verify and remove

Run `python3 Tests/safari_smoke.py` with Safari enabled. The test opens a temporary loopback page, checks that an ad disappears while the heading remains visible, and shuts down. It does not inspect your tabs. Other blockers may also hide the test element.

If Safari cannot find the extension after switching builds, run `Scripts/repair-safari.command` with the signed app installed. It checks the installed signature and removes only this project's Xcode build copies from the plug-in registry. Check Safari Settings → Websites → Content Blockers for site exceptions.

To stop system blocking, select **Disable**. To uninstall, choose **Privacy → Remove rules and service** before deleting Zas.app. Disable each browser extension separately. Quitting the menu bar app leaves applied rules in place. For manual removal and recovery, see [the system guide](docs/development.md#manual-system-mode).

## Project links

- [Build internals, rule formats and tests](docs/development.md)
- [Local data, permissions and recovery](SECURITY.md)
- [Contributing](CONTRIBUTING.md)
- [MIT license](LICENSE)

The project code is MIT licensed. The [community data](Rules/easylist.txt) and its converted ad-server rules are adapted from [The EasyList authors](https://easylist.to/) under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). The snapshot records the upstream revision, changes and attribution. The app icon was generated with OpenAI image generation.
