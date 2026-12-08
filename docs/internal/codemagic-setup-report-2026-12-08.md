# Codemagic setup report

Date: 2026-12-08

Branch: `ci/codemagic-2026-12-08`

Base: `84f2bc236c2ff3ac69aa9c9afd0883e37a105d99` (current master, PR #9 merged)

Workflow commit: `0de418c1c8f38929e454090cabd57919016dc329`

Pull request: https://github.com/mostafasayed118/flutter-notification-kit/pull/10 (draft)

## Workflow added

`codemagic.yaml` was added to the repository root, following the official Codemagic Flutter documentation and the `codemagic.yaml` schema.

- Workflow id: `ios`
- Display name: `Notification kit iOS`
- Machine: `mac_mini_m2` (Apple silicon M2 Mac mini, the free tier machine)
- Maximum build duration: 60 minutes
- Flutter: `3.47.5` on the stable channel, with Xcode `latest` and CocoaPods `default`
- Triggers: `push` and `pull_request` for the `master` branch. For pull requests the pattern matches the target branch, which is the default branch.
- Steps:
  1. Get Flutter packages: `flutter pub get` in the package root
  2. Analyze: `flutter analyze` in the package root
  3. Test: `flutter test` in the package root
  4. Get example packages: `flutter pub get` in `example/`
  5. Build example iOS without code signing: `flutter build ios --no-codesign` in `example/`

No code signing, no `flutter build ipa`, no secrets, no environment variable groups, and no Apple Developer account were added. `.github/workflows/ci.yml` was not touched.

## YAML validation

`codemagic.yaml` was parsed with PyYAML before pushing. A validation script asserted:

- The root has only the `workflows` key and the workflow id is `ios`.
- The workflow name is `Notification kit iOS`.
- `instance_type` is `mac_mini_m2` and `max_build_duration` is 60.
- `environment.flutter` is the string `3.47.5`, with `xcode: latest` and `cocoapods: default`.
- `triggering.events` is exactly `push` and `pull_request`, with the `master` branch pattern included as the target branch.
- The five scripts match the expected names, working directories, and commands exactly.
- The file contains no `build ipa`, no signing configuration, no App Store Connect references, no certificates, no provisioning profiles, no secrets, and no em dash.

Result: `VALIDATION PASSED`.

The file was also validated against the official Codemagic JSON schema at `https://codemagic.io/codemagic-schema.json` using `jsonschema` 4.26.0 (`Draft7Validator`). Result: `SCHEMA VALIDATION PASSED`.

Validation scripts:

- `C:\Users\ASUS\AppData\Local\Temp\opencode\codemagic-ci\validate_codemagic.py`
- `C:\Users\ASUS\AppData\Local\Temp\opencode\codemagic-ci\validate_schema.py`

## Codemagic build

No Codemagic build was observed. The repository is not connected as an app in Codemagic yet, so there is no build link to report.

Evidence, checked after the push and pull request creation on commit `0de418c`:

- For about 8 minutes after the push, the commit had no check run and no commit status whose name, context, or target URL referenced Codemagic. The check runs were only the four GitHub Actions jobs plus CodeSnif.
- `gh api repos/mostafasayed118/flutter-notification-kit/hooks` returned zero webhooks.
- The Codemagic documentation states that repositories connected through the Codemagic GitHub App report build summaries to GitHub Checks. No such check appeared.
- No Codemagic API token or CLI credentials are available in this environment, and connecting the app requires the owner's Codemagic login.

Next step for the owner: in the Codemagic dashboard, use Add application, connect the GitHub repository `mostafasayed118/flutter-notification-kit`, and let Codemagic detect `codemagic.yaml`. After that, a push or a manual Start new build will run the `ios` workflow on `mac_mini_m2`. The YAML is in place and validated.

The GitHub Actions workflow is unchanged and its run on PR #10 passed all four jobs: Package gates 51s, Example gates 1m15s, Example Android build 4m36s, Example iOS build 5m43s.

## Deviations and notes

1. The Codemagic app connection is owner-gated and was not performed. No Codemagic build ran and no build link exists.
2. Build status detection relied on GitHub Checks, commit statuses, and repository webhooks because no Codemagic API token or CLI credentials exist in this environment.
3. The report commit after `0de418c` adds only this report; the workflow commit remains `0de418c`.
