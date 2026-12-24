# Prunebit

Clears out the git worktrees your AI agents leave behind. Prunebit finds every worktree on your
Mac, lists them with what each one is, and removes the ones you pick.

Native macOS app. Scanning is read-only, and nothing is removed until you say so.

## What counts as safe

| Group | When | You can pick it |
|---|---|---|
| Safe to remove | merged (in the main branch, or its PR merged at this exact commit), no uncommitted files, not used in the last 24 hours | yes, or all at once |
| Your call | not merged yet, or holds files git ignores that exist nowhere else (`.env.local`…), or is a checkout of the main branch | yes, after reading why |
| Keep | uncommitted files, commits not pushed, locked, a program running inside, an unfinished rebase, or any check that failed | no |

Every worktree is checked again right before removal. Prunebit uses `git worktree remove` and never
`--force`, so git refuses as well if something changed. Branches and commits stay in the repo; the
folder itself is deleted for good, not moved to the Trash.

Prunebit never runs `git fetch`. If your local copy is out of date, it keeps more than it has to.
With [`gh`](https://cli.github.com) installed and signed in it also recognizes squash-merged PRs.

Sizes are what the folders hold. Packages shared through a pnpm or bun store may free less.

## Build

Needs macOS 14 and the Xcode Command Line Tools.

```sh
zsh scripts/test.sh            # tests, on throwaway repos
zsh scripts/bundle.sh --open   # build/Prunebit.app
```

`build/Prunebit.app/Contents/MacOS/Prunebit --dump` prints one scan and exits.
