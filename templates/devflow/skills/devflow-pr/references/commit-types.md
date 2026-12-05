# Commit Types (`devflow.pr` Step 1)

Commit type = branch type prefix set by `devflow.task` (`task.md` `**Branch:**`), so branch, commit, and PR title agree. Only mapping: branch `doc/…` → commit type `docs`.

| Branch prefix | Commit type | Meaning |
| --- | --- | --- |
| `feat` | `feat` | New feature or capability |
| `fix` | `fix` | Bug fix |
| `chore` | `chore` | Tooling, dependencies, configuration |
| `doc` | `docs` | Documentation only |
| `perf` | `perf` | Performance improvement |

Rules: lowercase, imperative mood, max 72 chars, no trailing period.
