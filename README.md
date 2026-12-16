# EditSift

[Deutsch](README.de.md)

EditSift is a native macOS app that finds and removes metadata left by selected AI edits in Adobe Lightroom and Camera Raw. It checks embedded C2PA Content Credentials locally on your Mac. It always saves a new JPEG or PNG and copies the encoded image data without recompressing it.

## Quick start

1. Drop one or more images onto the window or click **Choose Images…** (⌘O).
2. Review each image. **AI in XMP** means EditSift found a supported field in the image metadata. **AI in C2PA** means it found an AI marker in the signed edit history.
3. Choose an export mode, click **Save Copies…**, and select a folder. EditSift numbers the copies if a filename is already taken.
4. Click the folder icon to reveal a copy in Finder. Right-click a row to locate the original or remove it from the list.

EditSift follows your macOS language preferences. It supports English and German and falls back to English.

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

The first build downloads the macOS arm64 wheel for c2pa-python 0.39.1, verifies the SHA-256 checksums of the archive and native library, and bundles the library with the app. You do not need Python to build or run EditSift. The library’s [MIT license](Resources/C2PA-LICENSE.txt) is included in the app. The local build is ad hoc signed and has not been notarized by Apple.

The tests generate temporary images and check metadata cleanup, unchanged image data, malformed inputs, and filename collisions. For the optional integration test, pass a Lightroom JPEG with a signed Generative Expand edit and protected XMP to `./build.sh test /path/to/photo.jpg`. Keep private photos out of the repository.

## Translations

English strings live in the Swift source. To add a language, copy [Resources/de.lproj](Resources/de.lproj) to a new `Resources/<language>.lproj` directory. Translate the values in both `.strings` files, keeping the English keys and format placeholders intact. The build includes these directories automatically.
