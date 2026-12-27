# Contributing to ¡Zas!

Start with the [development guide](docs/development.md). Run `Scripts/test.sh` and `Scripts/build.sh` on macOS before opening a pull request. Include the tests you ran and describe any checks that require a signed app or browser approval.

## Report a missed ad or broken site

Include the public hostname, browser, app version and what remained visible or disappeared. Prefer a reduced HTML example with synthetic text. Remove identifiers, session parameters and private content from URLs and screenshots. For security reports, follow [SECURITY.md](SECURITY.md).

## Make a change

- Route site-specific selectors through the scoped compiler. Include a control page that must remain unchanged.
- Test edits to hosts against temporary files only. Preserve user entries, fail safely on conflicts and test removal.
- Keep browser packages declarative. Explain any request for extra permissions or runtime network access before adding it.
- Do not commit signing files, personal filters, browser data, generated Xcode projects or development binaries.
- Confirm redistribution rights and attribution for any new assets or lists. Do not paste third-party blocklists into the repository.

Keep changes focused and document user-visible behavior in English. Use English for interface labels, diagnostics and tests.
