# How we work on this repository (beginner guide)

This guide assumes you have never used GitHub. Read it once, then keep the
"Daily loop" section open while you work.

## 1. The mental model

- **Repository (repo)** — the shared project folder, stored on GitHub.
- **Clone** — your personal copy of that folder on your computer.
- **Branch** — a parallel version of the project. You make changes on your own
  branch, so nobody else is affected until the work is reviewed.
- **Commit** — a saved checkpoint with a short message.
- **Push** — upload your commits to GitHub.
- **Pull request (PR)** — "please review my branch and merge it into `dev`".
- **Merge** — the approved branch becomes part of `dev`.

We use two permanent branches:

```
main  ← stable version, only updated at milestones
 └─ dev  ← everyone's work comes together here
     ├─ feature/...   (new code)
     ├─ analysis/...  (models, experiments)
     └─ fix/...       (corrections)
```

**Never edit `main` or `dev` directly.** Always work on a topic branch and open
a PR into `dev`.

## 2. One-time setup

1. Install Git: https://git-scm.com/downloads
   (Optional but easier: install **GitHub Desktop**, a point-and-click version
   of everything below: https://desktop.github.com)
2. Accept the invitation to this repository (check your email/GitHub
   notifications).
3. Log in so pushes work. With GitHub Desktop, just sign in. With the command
   line, install the GitHub CLI (https://cli.github.com) and run:

   ```bash
   gh auth login      # GitHub.com → HTTPS → login with a browser
   ```

4. Clone the repo:

   ```bash
   git clone https://github.com/ShockCitrus/Amazon_Stat_Learn.git
   cd Amazon_Stat_Learn
   ```

5. Put `survey.csv` and `amazon-purchases.csv` in that folder. They are not in
   git (too large); ask the team lead for the files.

## 3. Daily loop (command line)

```bash
# 1. Start from an up-to-date dev
git switch dev
git pull

# 2. Create your branch (use a short name)
git switch -c feature/2021-aggregation

# 3. Work: edit scripts, run them, check results
Rscript merge_datasets.R

# 4. Save your work
git add .
git commit -m "Add 2021 customer-level aggregation"

# 5. Upload the branch
git push -u origin feature/2021-aggregation

# 6. GitHub prints a link — open it, check the base is "dev", fill the PR
#    template and create the pull request.
```

With GitHub Desktop: create branch → make changes → write a summary → **Commit**
→ **Push** → **Create pull request** (base `dev`).

## 4. Review and merge

- A teammate reads the PR: does it do what it says, does the script run, is any
  CSV accidentally added?
- They leave comments or approve.
- The author (or reviewer) presses **Squash and merge**, then deletes the
  branch. We squash so each PR becomes one clean commit.
- The author updates their local `dev`:

  ```bash
  git switch dev
  git pull
  ```

## 5. Rules of the house

- One PR = one task. Small PRs get reviewed quickly.
- Never work directly on `main` or `dev`; never force-push.
- **Do not commit CSV files or any generated data.** `.gitignore` already
  covers them and CI rejects them.
- Use `read.csv()` or `readr::read_csv()` in R, **not `data.table::fread`** —
  `fread` corrupts product titles with quotes in this environment.
- Set a seed for anything random (`set.seed(42)`).
- Mention the issue your PR closes (e.g. `Closes #4`).
- If you are unsure, open a draft PR early and ask.

## 6. Typical problems

| Symptom | Fix |
|---|---|
| `git push` asks for a password | Log in with `gh auth login` (or GitHub Desktop) |
| "Updates were rejected" | Run `git pull` first; never force-push |
| Merge conflict | Ask the other author; resolve together, then `git add` and commit |
| "Your branch is behind `dev`" | `git switch dev && git pull`, then merge `dev` into your branch |
| Accidentally edited `dev` or `main` | Stop, create a branch from your current state, and move the work there |

## 7. What lives where

- **Issues** — the task list. Each stage of the analysis has one issue with
  acceptance criteria. Comment there to claim work or ask questions.
- **Pull requests** — proposed changes under review.
- **Actions** — automatic checks that run on every PR (no generated data files,
  required R packages load, R scripts parse). A red check means something must
  be fixed before merging.
- **Tags** — named milestones (`v0.1-merge`, `v0.2-setup`).

## 8. First week suggestion

1. Clone, run `Rscript merge_datasets.R`, confirm you get `amazon_merged.csv`.
2. Pick one issue, comment "I'll take this", create a branch, open a small PR.
3. Ask a teammate to review it. After one round you will have seen the whole
   workflow.
