# EditSift

[Deutsch](README.de.md)

EditSift is a native macOS app that finds and removes metadata left by selected AI edits in Adobe Lightroom and Camera Raw. It checks embedded C2PA Content Credentials locally on your Mac. It always saves a new JPEG or PNG and copies the encoded image data without recompressing it.

## Install

On an Apple silicon Mac running macOS 14 or later, download the `EditSift-…-macOS-arm64.zip` asset from [Releases](https://github.com/CaskLabs/EditSift/releases), unzip it, and move `EditSift.app` to Applications.

Or install with [Homebrew](https://github.com/CaskLabs/tap) on Apple silicon.

```sh
brew tap CaskLabs/tap https://github.com/CaskLabs/tap
brew install --cask casklabs/tap/editsift
```

> [!NOTE]
> EditSift is ad hoc signed and has not been notarized by Apple. This applies to both the ZIP and Homebrew installs.
> If macOS blocks the first launch because it cannot verify the developer, check the download source. If you trust this copy, go to **System Settings → Privacy & Security**, choose **Open Anyway** for EditSift, and confirm. See [Apple’s instructions](https://support.apple.com/en-us/102445).
>
> Alternatively, for a verified copy in Applications, you can remove the quarantine attribute from EditSift in Terminal.
>
> ```sh
> xattr -dr com.apple.quarantine /Applications/EditSift.app
> ```

## Quick start

1. Drop one or more images onto the window or click **Choose Images…** (⌘O).
2. Review each image. **AI in XMP** means EditSift found a supported field in the image metadata. **AI in C2PA** means it found an AI marker in the signed edit history.
3. Choose an export mode, click **Save Copies…**, and select a folder. EditSift numbers the copies if a filename is already taken.
4. Click the folder icon to reveal a copy in Finder. Right-click a row to locate the original or remove it from the list.

EditSift switches between light and dark mode with macOS. It also follows your language preferences, with support for English and German and English as the fallback.

## Export modes

### Protect C2PA (default)

EditSift removes detected AI fields from XMP only when it can preserve the embedded Content Credentials. It uses the C2PA SDK to verify the original and a proposed copy in memory. The active manifest ID, signature verification, and binding to the image must remain intact.

EditSift skips the image if the signed history includes AI edits, the signature covers the XMP, or the credentials cannot be verified. Images without credentials can be cleaned directly if they contain supported XMP fields. EditSift never creates new credentials.

**C2PA · intact** means the cryptographic checks passed. The issuer’s identity can still be unverified. Hover over the badge to check the trust status. Remote manifest retrieval and online certificate revocation checks are disabled.

### Export Without C2PA

**The copy loses all embedded Content Credentials**, including proof of origin and earlier signed edits. This mode removes the credentials and supported XMP fields from images with detected AI markers. EditSift does not sign the copy.

This mode stays active until you switch modes, clear the list, or quit the app.

## Supported files and limits

- JPEG with standard XMP and PNG with uncompressed XMP (`iTXt` or `tEXt`), up to 180 MB per file. HEIC, RAW, extended JPEG XMP, and compressed or localized PNG XMP are unsupported.
- EditSift recognizes Camera Raw filters such as Generative Expand, Generative Fill, and Firefly, along with selected GenAIInfo and IPTC fields. It cannot detect every AI tool or watermark. Camera details, GPS coordinates, thumbnails, color profiles, and other metadata may remain.
- EditSift edits embedded metadata only. It cannot recall published credentials, external copies, or records held by online platforms.

For more on signed edit history and validation, see the [C2PA specification](https://spec.c2pa.org/specifications/specifications/2.5/specs/C2PA_Specification.html) and the [C2PA SDK validation guide](https://opensource.contentauthenticity.org/docs/manifest/reading/manifest-validation/).

## Build and test

You need an Apple silicon Mac running macOS 14 or later and Xcode with the Swift toolchain. Run these commands from the repository root.

```sh
./build.sh test
open build/EditSift.app
```

The first build downloads the macOS arm64 wheel for c2pa-python 0.39.1, verifies the SHA-256 checksums of the archive and native library, and bundles the library with the app. You do not need Python to build or run EditSift. The library’s [MIT license](Resources/C2PA-LICENSE.txt) is included in the app.

The tests generate temporary images and check metadata cleanup, unchanged image data, malformed inputs, and filename collisions. For the optional integration test, pass a Lightroom JPEG with a signed Generative Expand edit and protected XMP to `./build.sh test /path/to/photo.jpg`. Keep private photos out of the repository.

## Releases

The [GitHub Actions workflow](.github/workflows/macos.yml) builds, tests, and packages the app on pull requests, pushes to `main`, and manual runs. Download the `EditSift-macOS-arm64` artifact from the workflow run to try a build without publishing it.

To publish, push a new `vMAJOR.MINOR.PATCH` tag on the commit you want to ship. For example, to release version 1.2.3, run

```sh
git tag v1.2.3
git push origin v1.2.3
```

The workflow sets the app version from the tag, runs the tests, verifies the signature of the extracted app, and creates a GitHub Release with generated notes, a ZIP, and its SHA-256 checksum. Only the publish job needs write access to repository contents. It uses the built-in GitHub token.

Alternatively, publish a release with a new version tag in the GitHub UI. The workflow attaches the files after publication. For repositories with [immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases), use the tag push above so the files are attached before publication.

To test packaging locally, run `./package.sh v1.2.3`. The output goes to `build/release/`. To verify a download, save both assets in the same folder and run `shasum -a 256 -c EditSift-1.2.3-macOS-arm64.zip.sha256` there, substituting your version.

## Translations

English strings live in the Swift source. To add a language, copy [Resources/de.lproj](Resources/de.lproj) to a new `Resources/<language>.lproj` directory. Translate the values in both `.strings` files, keeping the English keys and format placeholders intact. The build includes these directories automatically.
