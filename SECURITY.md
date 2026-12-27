# Privacy and security

## Network and data flow

¡Zas! evaluates local rules without an account, analytics SDK, cloud lookup service or background downloads. It does not install a root certificate, VPN or HTTPS proxy. The macOS app runs in App Sandbox without a network client entitlement. The privileged helper is outside the app sandbox.

On Mac, iPhone and iPad, Safari evaluates a bundled JSON content blocker. The mobile app checks Safari’s enabled state and can request a rule reload. It includes no privileged helper or network extension. Chrome and Firefox evaluate declarative network rules and static CSS. The web archives contain no JavaScript. CSS can hide page elements, so incorrect rules can hide useful content. Browser updates, DNS resolution and ordinary traffic from other applications remain outside this project's control. Some clients bypass hosts or use cached addresses.

The in-app reader opens a link when you use the system **Paste** button. It does not poll the clipboard or save pasted links. **Read with ¡Zas!** receives one shared HTTPS URL. Each reader compiles bundled rules before requesting the page and uses a nonpersistent WebKit data store. The page and allowed third-party resources load over the network. Those servers can see your connection and the shared URL may include tracking parameters. The extension does not sync Safari cookies, record shared links, or send them to an intermediary. It cannot change another app’s built-in browser.

Manual domains are stored in app preferences. An imported signed list is saved in the app's Application Support container. Exports are plaintext at the location you choose. Avoid cloud-synced folders if you want to keep them local. Hosts and its recovery copy can reveal blocked domains to other users of the Mac. The app does not maintain a log of visited pages, and its counts refer to configured rules.

## Filter supply chain

Only the update tool contacts GitHub. Its output is a versioned text file of domain names. Regular builds consume that file offline. The scheduled job proposes changes for review and has no Apple signing keys or release steps. An upstream list can still contain incorrect domains. The app does not execute upstream filters or give the updater access to browsing data.

## Optional Reeder Classic filter

The beta uses a macOS system extension. macOS can present connection metadata from any app on ports 80 and 443. If the socket hostname is unavailable, the provider checks the source signature before looking up the host component of the WebKit URL. The provider drops an outbound connection only when its source passes the Reeder Classic signing check and the hostname matches an exact local rule or an EasyList domain or subdomain. Missing attribution or hostname information permits the connection. The filter neither requests payload bytes nor logs connections. It does not edit hosts or change DNS. Disabling the filter removes its configuration. The extension may remain installed.

## Privilege boundary

- The signed app registers a launch daemon through Service Management. The XPC peers check their counterpart's bundle identifier and signing team. The helper checks that the caller belongs to the local administrator group.
- The helper accepts domain text or an empty removal request. It cannot be directed to a caller-selected path or address. Manual operation requires administrator privileges.
- Exact names are mapped to `0.0.0.0` and `::` in `/private/etc/hosts`. This is a filtering convenience, not a firewall. It does not protect against applications connecting directly to an address.
- The writer checks ownership, file type, permissions, markers and a section digest. It uses a cooperative lock, rechecks the content and replaces the file by rename. Avoid concurrent edits. A writer that ignores locks can still race the final operation.
- Code signing and optional Ed25519 list signatures have separate trust roots. Signed lists can still be stale or contain unwanted entries. Review your effective selection before applying it.

## Recovery

If the helper detects changed markers or an unexpected digest, it refuses the edit. Compare `/private/etc/hosts` with `/private/etc/.addblocker.previous` using a trusted local editor. The backup contains the previous state and may already include older blocking rules. Preserve unrelated changes and ask a system administrator to reconcile conflicts. Avoid replacing the entire file blindly.

Use the in-app removal action or the [manual command](docs/development.md#manual-system-mode) before deleting the app. The backup stays available for recovery. Clear the manual editors, restore the bundled list and remove local exports and backups after reviewing them if you need to erase your selections.

## Reporting a vulnerability

Use the repository's **Security → Report a vulnerability** option if available. Otherwise open an issue asking for a private contact channel. Keep sensitive details out of public reports. Include the app version, macOS version, affected component and expected behavior. Never send signing keys, full browsing histories, hosts files or unredacted network captures.
