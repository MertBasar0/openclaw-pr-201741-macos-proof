# macOS evidence for OpenClaw PR #201741

The [upstream PR](https://github.com/openclaw/openclaw/pull/201741) changes the launch alert shown when the bundled CLI refuses to migrate a database still used by an older Gateway. This repository runs manually dispatched evidence jobs on GitHub-hosted Apple Silicon.

On the revised PR head `4de47ab`, all [eight Swift tests](evidence/4de47ab/swift.txt) passed, including the paused and extended-stable app-owned service cases. The packaged application showed the [older npm service refusal](evidence/4de47ab/head.txt) and kept the [generic native-error recovery](evidence/4de47ab/native-control.txt). The original before/after comparison follows.

| Revision | Focused Swift result |
| --- | --- |
| Base `39607dbb88` | [6 tests, one expected failure](evidence/native/base.txt). The refusal had no recovery suggestion. [Actions job](https://github.com/MertBasar0/openclaw-pr-201741-macos-proof/actions/runs/46489430204/job/142097702195) |
| PR `211c313166` | [All 7 tests passed](evidence/native/head.txt), including the same regression. [Actions job](https://github.com/MertBasar0/openclaw-pr-201741-macos-proof/actions/runs/46489430204/job/142097701672) |

The base received the first test hunk from the PR. Both builds used the same unrelated, one-line ChatUI build fix from [upstream #209400](https://github.com/openclaw/openclaw/pull/209400). The Actions artifacts contain the applied patches. The text files above preserve the revision, toolchain, exit code and test result lines from those artifacts.

The separate [packaged application workflow](.github/workflows/app.yml) checks the underlying error and the alert presentation text in the running application's own credential logs. WindowServer confirms that the same process has an on-screen window. OpenClaw sets its modal alert's [window sharing type to none](https://github.com/openclaw/openclaw/blob/211c313166bd7c1427c244727d1a79314d9fad1f/apps/macos/Sources/OpenClaw/AppActivation.swift#L139-L151). The Swift results above cover the test suite only.

| Packaged app case | Recorded behavior |
| --- | --- |
| [Base with the older service](evidence/alerts/base.txt) | The bundled CLI refused the migration. The app presented Doctor and backup instructions. |
| [PR with the same service](evidence/alerts/head.txt) | The app presented the CLI refusal, both versions, the npm installation root and the update command. |
| [PR with an incompatible local credential schema](evidence/alerts/native-control.txt) | The app retained the generic Doctor and backup instructions. |

Each receipt links to its Actions job and includes the served commit, toolchain, error, alert presentation text and window metadata. No dialog image was captured.
