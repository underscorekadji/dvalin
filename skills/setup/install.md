# Installing the prerequisites

Dvalin needs **git** and **Git LFS** (large files: models, exports, slicer projects). The **GitHub CLI** (`gh`) is optional: it is only needed to put the archive on GitHub.

The setup skill checks what is there with `health.sh --prereqs` (git, Git LFS, gh, on macOS Homebrew, the git identity, Fusion and Bambu Studio). Don't compose your own check commands: to find Homebrew, use its `brew` line.

Who runs what:

- **You (Claude) may run** only these, each after the user says yes: `brew install git-lfs gh` (or just the missing one), `winget install --id <id> -e --accept-package-agreements --accept-source-agreements`, `git lfs install`.
- **The user runs** everything that needs a password, a browser or a dialog, in their own **Terminal** (macOS) or **Git Bash** (Windows) window: the Homebrew installer, `xcode-select --install`, `gh auth login`, editing `~/.zprofile`. Print the exact command, ask them to say when it's done, then run `health.sh --prereqs` again.

After an install, run `health.sh --prereqs` again to verify. If a tool was just installed but isn't found, the user quits Claude Code, opens a **new** Terminal (or Git Bash) window, starts Claude Code there and types `/dvalin:setup` again; setup resumes where it stopped. Restarting Claude Code in the same window keeps the old `PATH`.

## macOS

Apple's own git (from the Xcode Command Line Tools) has no Git LFS, so something has to add it.

**The Command Line Tools dialog.** On a fresh Mac, git is only a placeholder until Apple's Command Line Tools are installed. The first git call (it can come as early as setup step 1) makes macOS show a dialog offering to install "the command line developer tools". That is expected: the user clicks **Install** and waits until it finishes (several minutes). If no dialog came, the user can run `xcode-select --install` in Terminal. The Homebrew installer also installs them.

**Recommended: Homebrew** (https://brew.sh). Follow the `brew` line of `health.sh --prereqs`, but only when `git-lfs`, or a `gh` the user wants, still has to be installed; otherwise the `brew` line needs no action:

1. `brew` says `not found`: the user installs Homebrew in Terminal with the command shown on https://brew.sh:

   ```
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   ```

   Installing Homebrew needs an **administrator account**: it asks for the Mac password and refuses on a Standard account. On a Standard account, the Mac's administrator either runs the installer or makes the account an administrator in System Settings → Users & Groups; or use the downloads under "Without Homebrew". When it finishes, run `health.sh --prereqs` again.
2. `brew` says `ok`, `<path> (installed, not on this session's PATH)`: Homebrew is installed, but this Claude Code session started before it, so neither `brew` nor the tools it installs are found yet.
   1. You run, after a yes, `brew` by its full path from the line: `/opt/homebrew/bin/brew install git-lfs gh` (Apple silicon) or `/usr/local/bin/brew install git-lfs gh` (Intel), only the missing tools.
   2. The user adds Homebrew to their shell in Terminal, with the same path, e.g.:

      ```
      echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
      ```

   3. The user quits Claude Code, opens a **new** Terminal window (the line is read only by a new window), starts Claude Code there and types `/dvalin:setup` again. Setup resumes at step 2.
3. `brew` says `ok` with just its path: you run, after a yes, `brew install git-lfs gh` (only the missing tools).
4. Then you run, after a yes: `git lfs install` (once per user; it sets up the LFS filters), and `health.sh --prereqs` again.

**Without Homebrew** (the user's choice is fine; never insist). Give the official downloads, wait until the user says what they installed, then only verify with `health.sh --prereqs`:

- git: https://git-scm.com/downloads/mac, or the Xcode Command Line Tools: the user runs `xcode-select --install` in Terminal and clicks through the dialog;
- Git LFS: https://git-lfs.com (then `git lfs install`);
- GitHub CLI: https://cli.github.com.

## Windows

Claude Code on Windows needs **Git for Windows**, which includes Git Bash and Git LFS, so the `git-lfs` check usually passes already.

- git: https://git-scm.com/downloads/win, or `winget install --id Git.Git -e --accept-package-agreements --accept-source-agreements`.
- Git LFS, only if the `git-lfs` check fails: https://git-lfs.com, or `winget install --id GitHub.GitLFS -e --accept-package-agreements --accept-source-agreements`.
- GitHub CLI: https://cli.github.com, or `winget install --id GitHub.cli -e --accept-package-agreements --accept-source-agreements`.

winget may show a Windows (UAC) prompt; the user approves it. A newly installed tool is usually on `PATH` only in a new terminal window: the user quits Claude Code, opens a new window, starts Claude Code there and types `/dvalin:setup` again.

## GitHub login (only for the remote)

1. The user runs, in their own Terminal or Git Bash window:

   ```
   gh auth login --web --git-protocol https --hostname github.com
   ```

   It prints a one-time code and opens https://github.com/login/device. They enter the code in the browser and approve. It blocks until then, which is why it isn't run from Claude Code.
2. You check `gh auth status`, then run `gh auth setup-git`, so git uses the same login for `https://github.com/...`.
3. **macOS keychain dialog.** When git first talks to GitHub, macOS may show "git-credential-osxkeychain wants to access the keychain". It asks for the **Mac login password**, not the GitHub password. Choose **Always Allow**, otherwise it asks on every push.

## Fusion and Bambu Studio

Never install these yourself; they are GUI apps. `health.sh --prereqs` looks for them (`fusion-app`, `bambu-app`). Ask the user only when its line says `warn`, and if they don't have the app, give the download page:

- Autodesk Fusion: https://www.autodesk.com/products/fusion-360. On macOS it usually appears as `Autodesk Fusion.app` in `/Applications` or `~/Applications` (it installs per user); on Windows under `%LOCALAPPDATA%\Autodesk`. These are hints, not proof: if the script doesn't find it, ask. A Fusion MCP server that answers counts as proof that Fusion is installed.
- Bambu Studio: https://bambulab.com/en/download/studio. On macOS `/Applications/BambuStudio.app`; on Windows usually under `C:\Program Files\Bambu Studio`.
