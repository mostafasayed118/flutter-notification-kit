# macOS CI report

Date: 2026-12-08

Branch: `ci/macos-2026-12-08`

Base: `ef6097c24b61efb2659f01aeaa467e4de8f6450a` (current master, PR #8 merged)

Workflow commit: `4706819488aa4c6ac753b86a252d6d82878bb02f`

Pull request: https://github.com/mostafasayed118/flutter-notification-kit/pull/9 (draft)

## Job added

One job was added to `.github/workflows/ci.yml`. The three existing jobs (`package`, `example`, `android`) are unchanged.

- Job id: `macos`
- Display name: `Example iOS build`, matching the existing `Example Android build`
- Runner: `macos-latest`
- Timeout: 40 minutes
- Flutter: `3.47.5`, channel `stable`, `cache: true`, using `subosito/flutter-action@v2`, the same setup as the existing jobs
- Steps:
  1. `actions/checkout@v4`
  2. `subosito/flutter-action@v2` with Flutter `3.47.5`, `stable`, `cache: true`
  3. Install dependencies: `flutter pub get` in the package root
  4. Analyze: `flutter analyze` in the package root
  5. Test: `flutter test` in the package root
  6. Install example dependencies: `flutter pub get` in `example/`
  7. Build iOS without code signing: `flutter build ios --no-codesign` in `example/`

No code signing, no `flutter build ipa`, no secrets, and no Apple Developer account were added.

## YAML validation

The workflow was parsed with PyYAML (`yaml.safe_load`) before pushing. A validation script asserted:

- The root has `name: CI` and the same `on`, `permissions`, and `concurrency` as master.
- The jobs are exactly `package`, `example`, `android`, `macos`.
- The three existing jobs are deep-equal to their master versions.
- The `macos` job has `runs-on: macos-latest`, `timeout-minutes: 40`, and exactly the seven steps listed above, including `working-directory: example` on the two example steps.
- The file contains no `build ipa`, no `secrets.`, no Apple Developer reference, and no em dash.

Result: `VALIDATION PASSED`.

The diff is 24 added lines and 0 removed lines in `.github/workflows/ci.yml`.

Validation script: `C:\Users\ASUS\AppData\Local\Temp\opencode\macos-ci\validate_workflow.py`

## CI result

Run: https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48151114377

Head: `4706819488aa4c6ac753b86a252d6d82878bb02f`

Overall conclusion: success.

| Job | Runner | Duration | Result | Link |
|---|---|---|---|---|
| Package gates | ubuntu-latest | 52s | pass | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48151114377/job/147778186411 |
| Example gates | ubuntu-latest | 53s | pass | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48151114377/job/147778185802 |
| Example Android build | ubuntu-latest | 4m5s | pass | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48151114377/job/147778186433 |
| Example iOS build | macos-latest | 5m15s | pass | https://github.com/mostafasayed118/flutter-notification-kit/actions/runs/48151114377/job/147778186349 |

The new macOS job ran on the GitHub macOS runner and passed every step, including `flutter test` on macOS and `flutter build ios --no-codesign` for the example app. This is the verification that the example iOS app compiles on macOS without any signing identity.

## Deviations and notes

1. The comparison document `workspace/b-developer-pharmacy-platform/flutter-notification-kit-ci-comparison-github-vs-codemagic.md` was not present in the repository or the searched workspace roots on this machine. The work followed the explicit requirements in the task prompt instead. Codemagic was not touched.
2. GitHub reports a Node.js 20 deprecation annotation for `actions/checkout@v4` on all four jobs. It is a warning, not a failure. Existing jobs were left untouched per the task instruction, and the new job matches their setup.
3. A docs-only commit adds this report. It does not change the workflow, so run `48151114377` remains the verification of the workflow change.
