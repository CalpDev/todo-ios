# todo-ios: widget feasibility prototype
Goal: prove that a WidgetKit extension works when the IPA is built unsigned in CI and re-signed by Sideloadly with a FREE Apple ID.
- XcodeGen `project.yml` (no .xcodeproj committed). Two targets: app `Plan` (SwiftUI, bundle id `com.planapp.plan`) and widget extension `PlanWidget` (`com.planapp.plan.widget`), embedded in the app. Deployment target iOS 17.0. Swift 5 language mode.
- NO App Groups, NO push, NO iCloud, NO associated domains, NO other entitlements at all. No entitlements files.
- App: one screen, says the app runs, shows build version, button that calls WidgetCenter.shared.reloadAllTimelines().
- Widget 1 `NextTaskWidget`: systemSmall, systemMedium, accessoryRectangular. AppIntentConfiguration with two optional text parameters: server URL and access token. If both are set, GET {url}/api/widget/next with `Authorization: Bearer <token>`, 10 s timeout, JSON {"id":int,"title":string,"reason":string,"due":string|null,"minutes":int|null}. If unset show sample data; on failure show a short Turkish error. Refresh policy: after 30 minutes. Only https URLs are accepted.
- Interactive "Bitti" button through an AppIntent (iOS 17). In the prototype it stores a tap count in the widget extension's own UserDefaults and shows it, so that we can see that interactivity works.
- Turkish UI text. containerBackground used correctly for every family.
- `.github/workflows/build.yml`: workflow_dispatch only, `permissions: contents: read`, macOS runner, newest installed Xcode, install xcodegen with brew, build Release for generic/platform=iOS with CODE_SIGNING_ALLOWED=NO, assert that Plan.app/PlugIns/PlanWidget.appex exists, package Payload/ into Plan-unsigned.ipa, upload as artifact. Only official actions/* actions.
- README.md in Turkish, short: how to build, how to sign with Sideloadly (keep app extensions), what to test.
- .gitignore. Never put any server address, token or personal data in the repo.
