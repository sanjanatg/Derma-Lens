# DermaLens Flutter prototype

DermaLens is an academic skin-lesion image research and education prototype. It is not a medical device or diagnostic service. Its on-device eight-class model is experimental; the app shows only uncalibrated relative model scores, never patient-level risk or diagnosis. The held-out DDI evaluation found no reliable malignancy-ranking signal for FST V–VI (AUC 0.484; 95% CI 0.382–0.585; n=207); capture modality also affected outputs. Do not use this app to diagnose, rule out a concern, or delay professional care.

## Run locally

Install Flutter stable and an Android or iOS development toolchain, then run:

```sh
flutter pub get
flutter run
```

The camera permission is requested only when opening Scan. Clinician search opens a map search only when requested. No account is required. Welcome is persisted as a one-time acknowledgement; interrupted first use returns to Welcome.

## Data and model

Images are processed on-device. A capture initially resides in app-managed temporary storage; retake/discard deletes that capture. Choosing Save copies the image and capture date to the app's private `saved_scans` directory. The user can delete one image, delete all saved images, or clear app data. Android app backup is disabled and the iOS saved-images directory is excluded from backup. Scan images are not uploaded by the scan flow. Map searches use an external service after user action.

The model asset is pinned by SHA-256 in `lib/services/inference_service.dart` and `assets/model_manifest.json`, and tensor shapes are checked at load. This guards against a changed or mismatched asset; it is not, by itself, evidence of numerical parity with the training/export runtime. Never change the asset checksum without a reviewed export and a parity baseline. Technical image checks look for unreadable, small, unusually exposed, or likely blurred photos. They do not establish medical image quality, detect every out-of-distribution input, or provide a validated abstention mechanism. The camera flow is for ordinary camera photos; dermoscopic and other modalities are unsupported. The camera guide is placed manually by the user. An optional occlusion sensitivity overlay is not Grad-CAM and does not localize a lesion.

The result screen can share a PDF containing the image, optional manually marked area, up to five experimental model scores, educational source links, and optional occlusion sensitivity overlay. The PDF is created on-device and leaves the device only if the user chooses a destination in the system share sheet.

## Educational material

The lesion guide links to the American Academy of Dermatology's ABCDE guidance and the NHS melanoma symptom page. It uses no third-party lesion imagery and does not provide urgency classification. Translation or medical-content changes should be reviewed by fluent speakers and qualified clinical/ethics reviewers before any public release.

## Checks and release criteria

Automated checks live in `test/` and can be run with `flutter test`; `flutter analyze` checks static issues. Before considering any public release, require:

- router and first-run persistence tests on Android and iOS, including interrupted onboarding;
- on-device model load, checksum, tensor shape, and numerical parity against the approved export baseline;
- camera permission granted/denied, capture/retake, poor image recovery, save/reopen/delete, and backup exclusion checks on both platforms;
- accessibility review with TalkBack and VoiceOver, large text, contrast, and Hindi/Kannada copy reviewed by fluent speakers;
- a documented ethics/IRB determination and consent plan appropriate to the intended audience;
- a usability study with a pre-registered participant count and task success threshold, plus crash-free session and inference-latency targets defined before recruitment.

This repository does not yet establish production crash-free rate, validated inference latency, study usability, ethics approval, or cross-device model parity. Until those gates are satisfied, treat this as a development/research prototype, not a public clinical app.
