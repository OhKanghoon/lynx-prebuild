# Lynx XCFramework Builder

Minimal CI/CD wrapper that releases, as static XCFramework zips, every Lynx framework an app links: the few pods it cannot take from lynx-family's own release, rebuilt, and the rest of lynx-family's frameworks without their debug info. Everything is generated on demand so the repo only stores build logic.

lynx-family publishes prebuilt static XCFrameworks with every release, and [lynx-spm](https://github.com/lynx-family/lynx-spm) points SwiftPM at them. Most of them only need their debug info stripped (see [Debug Info](#debug-info)): the core (`Lynx`, `LynxBase`, `LynxServiceAPI`, `PrimJS`) and the devtool stack (`LynxDevtool`, `BaseDevtool`, `DebugRouter`). Two cannot, because each official binary is one archive holding every subspec of its pod:

- **`XElement`** carries all of its subspecs, so linking it pulls in `AnimaX`, `LynxTextra`, `ServalMarkdown`, `ServalSVG`, `skity`, `MJRefresh` and `SSZipArchive`. It is also built with the iOS 18.5 SDK, which drops the glass effects (see [GitHub Actions workflow](#github-actions-workflow)).
- **`LynxService`** carries `Http`, `Image` and `Log` next to `Devtool`. Each one registers itself through `@LynxServiceRegister` once its object file is loaded, competing with services the app registers, and `Image` needs `SDWebImage`, `SDWebImageWebPCoder` and `libwebp`.

This repo rebuilds just those two with the subspecs an app needs.

## Official Stand-ins

The pods built here must compile against the exact headers of the core binaries the app links. The podspecs under `official/` stand in for `Lynx`, `LynxServiceAPI` and `LynxDevtool`: they vend the official XCFrameworks instead of compiling sources, so CocoaPods resolves `XElement` and `LynxService` against them and compiles only those two. `rake official:fetch` downloads every framework those podspecs vend into `official/frameworks/`, verifying each zip against the checksum lynx-spm publishes for the version in `LYNX_VERSION`.

`LynxDevtool`'s stand-in vends nothing: `LynxService/Devtool` depends on the pod but compiles against `Lynx` headers only. It preserves its own podspec file because CocoaPods rejects an empty spec.

The stand-ins also explain why the whole build takes about a minute: no core source is compiled.

## Static Linkage

Everything is built with `use_frameworks! linkage: :static`, because the official core binaries are static archives. A dynamic `XElement` would carry a load command for `Lynx.framework`, which an app linking the official core never embeds, and would crash at launch.

## Release Contents

The release set is derived from the build, not hand-maintained: every pod CocoaPods compiles from source becomes an XCFramework and ships in the release. The stand-ins compile nothing, so adding or removing a source pod in the `Podfile` is the only change needed to change what a release contains.

To keep that from silently under-delivering, `build_xcframeworks.sh` diffs what it built against the pods that have a `<Pod>-dummy.m` under `Pods/Target Support Files` — CocoaPods writes one only for pods it compiles — and fails the build on any mismatch. It also fails if any built slice is not a static archive.

The official frameworks are the other part of the release, listed in `OfficialFrameworks::REDISTRIBUTED` in the `Rakefile`. That list is hand-maintained, because nothing in the build links them: keep it equal to the official frameworks the app links next to the ones built here.

## Debug Info

Released binaries carry no debug info, and packaging fails if any object file with symbols still has some.

lynx-family's archives keep the DWARF of every object file, which is almost all of their size: the `Lynx` simulator slice is 3.9 GB with it and 83 MB without. Tools that read a whole file to hash it fail on archives past 2 GB; Tuist's selective testing and binary caching stop at `Lynx` with `Couldn't find file to calculate hash`. Firebase ships its binaries the same way, building them with `GCC_GENERATE_DEBUGGING_SYMBOLS=NO`.

- The pods built here are compiled with `GCC_GENERATE_DEBUGGING_SYMBOLS=NO`.
- The official frameworks go through `strip -S`, which removes debug info and keeps the symbol table. They are not signed, so changing their binaries invalidates nothing. `strip` skips object files without a symbol table, so a few empty translation units in `Lynx` keep theirs; they hold no code, and the packaging check only requires object files with symbols to be clean.

Symbol names live in the symbol table, so crash reports still resolve Lynx frames to functions. Only file and line information is lost.

## Subspec Selection

The cross-check above guards the set of frameworks, not what is inside each one. A pod that gains a subspec between releases changes a framework's contents while the framework count stays identical, so nothing fails — that is how the `4.0.1` release shipped `XElement` with four of its ten subspecs. When bumping versions, diff each pod's subspec list, not just its version.

Both pods built here need their subspecs named explicitly in the `Podfile`:

- **`XElement`** defaults to eleven subspecs. `Markdown`, `SVG` and `Refresh` each add a third-party framework (`ServalMarkdown` with `LynxTextra`, `ServalSVG`, `MJRefresh`), and `AnimaX` (outside the default set) adds `AnimaX` and `skity`. `Behavior` — the `LynxUI*AutoRegistry` glue — depends on `Markdown`, so it is out too, which is why the host app has to register components itself. Everything else, `Video` included, is in.
- **`LynxService`** declares no `default_subspecs`, which in CocoaPods means *all* of them. Naming `Devtool` is what keeps `Http`, `Image` and `Log` out.

## Spec Sources

lynx-family stopped publishing to CocoaPods trunk after 4.0.2 — their [Specs repo](https://github.com/lynx-family/Specs) states that "cocoapods trunk is no longer maintained". The `XElement`, `LynxService` and `LynxServiceAPI` podspecs exist only in that self-hosted repo, which the `Podfile` lists as a `source` alongside the CDN. `Podfile.lock`'s `SPEC REPOS` section records which repo each pod came from.

## Local workflow

```bash
bundle install
bundle exec rake release:prepare   # downloads the official frameworks, installs pods, builds and zips
```

Results are placed under `output/release/artifacts/`.

All pod targets build for iOS 15.0, the oldest deployment target Xcode 27 accepts. Xcode 26 accepts older ones, but a single value keeps local and CI builds identical.

## GitHub Actions workflow

- Triggers on **any tag push** or manual `workflow_dispatch`.
- Steps: set up Ruby → run `bundle exec rake release:prepare` → compute SHA-256 checksums → publish a GitHub Release with every `.xcframework.zip` under `output/release/artifacts/`, tabulated with its checksum in the release body.

If you prefer manual releases, run the workflow via `workflow_dispatch`, download the artifacts, and create the release yourself.

The job runs on the `macos-26` image and pins Xcode 26.2 — the oldest release that meets Apple's App Store submission requirement (Xcode 26 with the iOS 26 SDK), which is also the floor Firebase builds its binaries with. The SDK the frameworks are compiled against matters: code gated on the build SDK — such as `XElement`'s glass effects, which are compiled only when `__IPHONE_26_0` is available — is silently absent from a binary built with an older Xcode, with no build failure to point at it. As of 4.3.0 that gate exists only in `XElement`'s `LynxUIBlurView.m`, so the official core binaries, built with the iOS 18.5 SDK, lose nothing. The frameworks are Objective-C/C++ and carry no Swift module interfaces, so a newer Xcode would not hurt consumers on older ones; the pin is for reproducibility and for moving in step with the submission requirement rather than with every Xcode release.

## Using the binaries

Each release contains an `<Name>.xcframework.zip` for every framework below. The release notes are authoritative for a given tag — they list exactly what shipped, with each zip's SHA-256 checksum.

They are static frameworks; link them together:

| Group | Frameworks | Source |
| --- | --- | --- |
| Core | `Lynx`, `LynxBase`, `LynxServiceAPI`, `PrimJS` | lynx-family release, stripped |
| Devtool | `LynxDevtool`, `BaseDevtool`, `DebugRouter` | lynx-family release, stripped |
| Devtool | `LynxService` | built here |
| Extensions | `XElement` | built here |

`LynxDevtool` references `SocketRocket` without bundling it, so the app provides it. Reference the frameworks from your `Package.swift`, copying the checksum out of the release notes table:

```swift
.binaryTarget(
    name: "XElement",
    url: "https://github.com/<owner>/<repo>/releases/download/<tag>/XElement.xcframework.zip",
    checksum: "<checksum from release notes>"
)
```

Need to verify locally? `swift package compute-checksum output/release/artifacts/XElement.xcframework.zip` and `shasum -a 256 output/release/artifacts/XElement.xcframework.zip` both produce the value the release notes publish.
