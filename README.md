# macOS evidence for OpenClaw PR #201741

The [upstream PR](https://github.com/openclaw/openclaw/pull/201741) changes the launch alert shown when the bundled CLI refuses to migrate a database still used by an older Gateway. This repository runs manually dispatched evidence jobs on GitHub-hosted Apple Silicon.

| Revision | Focused Swift result |
| --- | --- |
| Base `39607dbb88` | [6 tests, one expected failure](evidence/native/base.txt). The refusal had no recovery suggestion. [Actions job](https://github.com/MertBasar0/openclaw-pr-201741-macos-proof/actions/runs/46489430204/job/142097702195) |
| PR `211c313166` | [All 7 tests passed](evidence/native/head.txt), including the same regression. [Actions job](https://github.com/MertBasar0/openclaw-pr-201741-macos-proof/actions/runs/46489430204/job/142097701672) |

The base received the first test hunk from the PR. Both builds used the same unrelated, one-line ChatUI build fix from [upstream #209400](https://github.com/openclaw/openclaw/pull/209400). The Actions artifacts contain the applied patches. The text files above preserve the revision, toolchain, exit code and test result lines from those artifacts.

The separate [packaged application workflow](.github/workflows/app.yml) checks alert text in the running application and the matching failure in its logs. The Swift results above cover the test suite only.
