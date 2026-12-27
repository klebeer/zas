# Developing ¡Zas!

## Repository map

| Location | Responsibility |
| --- | --- |
| MobileReader | iOS share extension with a temporary filtered WebKit session |
| iOS | SwiftUI app for iPhone and iPad, using the shared Safari handler |
| App | SwiftUI dashboard, menu bar, browser setup, service registration and XPC client |
| Core | Hostname validation, rule precedence, Ed25519 verification, managed hosts section and XPC interface |
| Helper | Administrator checks, atomic file replacement and CLI entry point |
| Safari | Content blocker request handler |
| Rules | Bundled exact names, CSS selectors and optional public verification key |
| Assets | Source artwork used to generate native and browser icons |
| Scripts | Build, packaging, rule generation, recovery and signing tools |
| Tests | Swift and Python tests, offline WebKit fixture and live Safari smoke test |

XcodeGen reads `project.yml`. Run `Scripts/build.sh` before opening the generated project. It prepares the icon set and browser packages, generates the project, builds Release, verifies the bundle and writes archives and checksums to `dist/`. Edit the YAML instead of committing generated Xcode files.

Ad hoc builds use the org.addblocker.adhoc namespace and separate preferences. Signed builds retain org.addblocker.local for installed users. Avoid running an ad hoc package alongside a signed installation. Both command-line helpers target the same managed hosts section.

The Safari extension explicitly links AppKit. PlugInKit needs the sharing subsystem even though the handler returns only a JSON attachment. Removing this link can leave a checked extension that never delivers its rules. Check both the WebKit tests and a real Safari smoke test after changing the extension.

## Rules

Edit `Rules/domains.txt` to change the bundled domain list. Empty lines and lines starting with # are ignored. Hostnames are lowercased. Do not include IP addresses, paths, wildcards or hosts-file prefixes. A name and its subdomains are separate entries. Mac imports accept up to 2,000,000 UTF-8 bytes and 50,000 unique names.

Use `Rules/selectors.txt` for carefully reviewed global selectors. For a single site add a selector file and a hostname entry in `Scripts/extensions.py`. The compiler emits a domain-restricted Safari action and a matching browser stylesheet. Update the packaging allowlist in `Scripts/build.sh` and the extension tests. Include a synthetic example and an unrelated control domain in the rendering test. Avoid broad selectors that hide editorial material.

```sh
Scripts/test.sh
TEST_RENDERING=1 Scripts/test.sh
python3 Tests/safari_smoke.py
```

The first command exercises the parser, signatures, temporary hosts files, browser archives and WebKit compilation. The second needs a graphical Mac session and also checks rendered layouts for El Comercio and La Hora. The last command requires the installed extension. The default tests never change system DNS or hosts. CI builds ad hoc and checks archive hashes on macOS.

## Community filter updates

Run `python3 Scripts/easylist.py --update` to select the last commit changing the EasyList ad-server file, fetch it by commit and record the original SHA-256. Run `python3 Scripts/easylist.py` to validate the checked-in snapshot offline. The updater accepts plain `||domain^` lines only. It discards options, exceptions, patterns, scripts and cosmetic syntax. This subset cannot reproduce all EasyList exceptions. Review additions for false positives, particularly shared domains and public suffixes. The browser compiler restricts the community subset to third-party resources. Reeder cannot determine page context, so it checks the hostname and signed app identity.

The Monday workflow also supports manual dispatch. It runs tests before updating the dedicated `automation/easylist` branch. Leave this branch to the bot. If GitHub disables automated PR creation, open the comparison link from the job summary. Review and merge the diff before rebuilding. Revert an unwanted update in Git and release a corrected build. Neither the app nor the ordinary build downloads filter data.

The project’s MIT license covers code. Preserve the attribution and CC BY-SA 3.0 terms of the separate EasyList dataset in distributions. See [upstream licensing](https://easylist.to/pages/licence.html).

## Mobile verification

Run `Scripts/build-ios.sh` to generate `ZasMobile.xcodeproj`. Use the ZasMobile scheme in Xcode to run tests on an iOS simulator. Hosted tests compile the bundled Safari and share extension rules in WebKit. They check synthetic La Hora and El Comercio layouts and preserve unrelated content. It does not enable Safari or fetch live pages. For a manual check, install the app, enable the blocker, reload rules, then disable the blocker in Settings and verify the app updates on return.

## Reeder Classic beta

The standard build omits the network extension. The optional build adds a separate control for Reeder Classic. Both signed builds use the same app identifier. Install only one at a time.

```sh
Scripts/build-reeder.sh --check
DEVELOPMENT_TEAM=YOURTEAMID Scripts/build-reeder.sh --provision
```

The first command checks the unsigned bundle layout locally. Never install that bundle. The second allows Xcode to contact Apple for development profiles. Your team must support Network Extensions and System Extensions. With existing profiles, omit `--provision`. Copy the signed app from `.build/reeder/Build/Products/Release/` to Applications.

Run `Scripts/test.sh` for policy tests. With Reeder Classic installed, run `.build/reeder-tests --installed` to check its signature. To test live filtering, leave system-wide blocking off, open a page with a known third-party ad in Reeder, enable the beta, then restart Reeder and reopen the page. Compare with a browser that has blocking disabled. An enabled configuration alone cannot confirm which connections macOS attributes to Reeder.

## Manual system mode

Use only a locally reviewed and trusted build. Choose **Rules → Export** and inspect the exported file before granting administrator privileges. The following example assumes the app is installed in Applications and the export is in Downloads.

```sh
helper="/Applications/Zas.app/Contents/MacOS/AddBlockerHelper"
sudo "$helper" --apply < "$HOME/Downloads/domains.txt"
```

To remove only the managed section before uninstalling, run

```sh
sudo /Applications/Zas.app/Contents/MacOS/AddBlockerHelper --remove
```

The helper preserves unrelated entries and refuses conflicts. If the managed section has been edited, follow [the recovery notes](../SECURITY.md#recovery). The legacy identifiers and AddBlocker markers allow previous installations to be recognized.

## Signed local updates

The default public key file contains `UNCONFIGURED`. Imports stay disabled until a maintainer pins a public key before building. This is independent of Apple code signing. Keep private keys outside the repository in a private directory.

```sh
mkdir -p .build
swiftc Scripts/sign.swift -o .build/sign
.build/sign generate "$HOME/zas-private.key" > .build/public.new && cp .build/public.new Rules/public.txt
Scripts/build.sh
.build/sign sign "$HOME/zas-private.key" Rules/domains.txt .build/update.abl
```

Generate the key only once. Reuse it for subsequent signatures and choose a fresh output filename. An update contains a 64-byte Ed25519 signature followed by the signed UTF-8 list. **Manage list → Import signed list** replaces the base of the Mac selection after validation. Review the export, then apply it. Restore the bundled list with **Restore built-in list**. A signature does not establish freshness or quality. The app has no automatic update channel.

## Packaging

Apple Development signing is intended for local development. Public binary distribution requires a separate Developer ID signing and notarization process. Do not upload local development packages, keys or provisioning profiles. The browser archives in dist are unsigned development builds.
