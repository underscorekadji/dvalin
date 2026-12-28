# Dvalin

[![CI](https://github.com/underscorekadji/dvalin/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/underscorekadji/dvalin/actions/workflows/test.yml) [![Release](https://img.shields.io/github/v/release/underscorekadji/dvalin)](https://github.com/underscorekadji/dvalin/releases/latest) [![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE) [![Claude Code plugin](https://img.shields.io/badge/Claude_Code-plugin-D97757?logo=claude&logoColor=white)](https://docs.claude.com/en/docs/claude-code/plugins)

Dvalin is a Claude Code plugin that turns Claude into an engineering partner for hobby 3D printing on Bambu Lab printers, with modeling in Autodesk Fusion.

![Dvalin assembly: you talk to Claude Code; the Dvalin plugin inside it brings the /dvalin:setup command you type, the new and record skills Claude starts when you describe a part or a print result, three background skills, checked scripts and templates, and an entry for Fusion's MCP server at 127.0.0.1. It works with Autodesk Fusion and with your print archive (git and Git LFS on your computer); you slice and print in Bambu Studio; a GitHub backup is optional.](assets/dvalin-assembly.svg)

Every project, setting and print result lives in one git-backed print archive on your computer. Claude helps you write the brief, builds the model in Fusion with FDM design rules (clearances, holes, walls, overhangs), exports each version and keeps a short journal of every print. You don't need to know git or CAD to start: `/dvalin:setup` checks what is missing and walks you through it.

Named after Dvalin, the dwarf smith of Norse myth who taught the runes to the dwarves.

## How it works

![Dvalin project lifecycle: 1 brief: you describe the part; 2 model, built by Claude in Fusion; 3 export of version N as .f3d, .step and .stl; 4 you slice in Bambu Studio and print; 5 record: you say how the print went. If the part is not right yet, version N+1 starts at the model step and old versions stay.](assets/dvalin-lifecycle.svg)

1. **Brief.** Describe what you want to make. Claude starts a project folder and writes the brief and requirements with you, one question at a time. If you bring a downloaded model, Claude first asks whether to change it a little or to use it as an idea for a part of your own.
2. **Model.** Claude builds the part in Fusion through Fusion's MCP server, driven by named parameters and FDM defaults scaled to your nozzle and material. It asks you to measure the parts yours has to fit, and suggests a small test piece before a large print.
3. **Export.** Each meaningful change is exported as version N: `cad/<slug>-vN.f3d`, `exports/<slug>-vN.step` and `.stl`. Nothing is overwritten.
4. **Slice and print.** You slice in Bambu Studio and save `slicer/<slug>-vN.3mf`.
5. **Record.** Tell Claude how the print came out: a plain "ok" is enough, and if something went wrong, say it in your own words. Claude writes it into the project's log straight away (what changed, the print settings, the result, what's next) and shows it, so you can correct it. A commit needs your yes. If a print taught something that helps other parts too, Claude offers to keep it as a print lesson and uses it in your next projects.

The archive is one folder per project:

```
print-archive/
├── dvalin.json          # archive settings (your experience level, modules)
├── CLAUDE.md            # instructions Claude reads when you work here
├── README.md            # index of all projects
├── docs/printer.md      # your printer, materials, calibrated tolerances and print lessons
└── projects/
    └── desk-clip/       # one folder per project (this one is "desk-clip")
        ├── README.md    # brief, requirements, parts, status
        ├── LOG.md       # one entry per version: changed / print / result / next
        ├── cad/         # desk-clip-v1.f3d, desk-clip-v2.f3d …
        ├── exports/     # .step and .stl per version
        ├── slicer/      # Bambu Studio .3mf per version
        └── images/      # photos and renders
```

An example, shortened:

```
> I need a clip that holds a USB cable on the edge of my desk.
  I'll start a project: desk-clip, "Desk clip". OK?
> Yes.
  Created projects/desk-clip. How thick are the cable and the desk top?
> The cable is 6 mm, the desk top 25 mm.
  Did you measure the desk with a caliper? I'll use the real number, not a guess.
> Yes, 24.6 mm.
  Brief and requirements are written. Next: I'll model it in Fusion with a
  parameter desk_thickness = 24.6 mm and a 0.2 mm sliding-fit clearance
  from the FDM defaults.
```

## Requirements

| What | Needed? | What for |
|---|---|---|
| **Mac** | required | Dvalin is made and tested on macOS. Windows: the scripts pass CI there, but a full setup is not verified yet. |
| **Claude Code** | required | Dvalin runs inside it: in the terminal (`claude`) or in a local session in the desktop app's **Code** tab. Basic familiarity is enough. |
| **git** | required | Claude Code downloads the plugin with it, and your archive keeps its history in it. A fresh Mac needs step 1 of Install. |
| **Git LFS** | required; setup helps install it | Keeps large files (models, exports, slicer projects) in the archive. |
| **Autodesk Fusion** with its MCP server | recommended | Claude builds and exports your models in it. Without Fusion everything else works. |
| **Bambu Studio** | optional | You slice and print there. |
| **gh** (GitHub CLI) | optional; setup helps install it | Only for a backup of your archive on GitHub. |

## Install

1. **Fresh Mac only: install git.** In Terminal, run `xcode-select --install` and click **Install** in the dialog (Apple's Command Line Tools; it takes a few minutes). Skip this step if `git --version` already prints a version.
2. **Open Claude Code:** type `claude` in Terminal, or start a local session in the desktop app's **Code** tab. Everything below is typed into its chat; you don't need a separate terminal.
3. **Add the marketplace:**

   ```
   /plugin marketplace add underscorekadji/dvalin
   ```

4. **Install the plugin:**

   ```
   /plugin install dvalin@dvalin
   ```

5. **Load it:** type `/reload-plugins`.

If the desktop app doesn't accept steps 3 to 5, run this once in Terminal, then start a new session:

```
claude plugin marketplace add underscorekadji/dvalin && claude plugin install dvalin@dvalin
```

## First run

Start Claude Code in your home folder: a new Terminal window starts there, and in the desktop app you choose the folder for the session. Any folder other than the future archive works. Then type:

```
/dvalin:setup
```

Setup is guided and resumable, in six steps: it chooses the archive folder (default `~/print-archive`), checks git and Git LFS, asks about your printer, creates the archive, offers a GitHub backup, and connects Fusion last. Then it explains the process. You can re-run it any time as a health check.

For project work afterwards, start Claude Code inside the archive (`cd ~/print-archive && claude`, or choose that folder in the desktop app): the archive's own instructions load and file edits there need no extra permission.

## Commands

- `/dvalin:setup`: guided setup of the archive, Fusion connection and printer profile; re-run as a health check. This is the one command you type.
- **Starting a project** and **recording a print** need no command. Say what you want to make, or how a print came out, and Claude starts the right skill. Typing them works too: `/dvalin:new <slug> "<Title>"` and `/dvalin:record [slug]`.

Three background skills load on their own when relevant: the project workflow and naming rules, Fusion modeling rules, and FDM design defaults. You don't call them.

## Testing and feedback

Dvalin is new, and early feedback shapes it. If you try it, these steps cover the main paths; please report anything that confuses you, not only errors.

**A. Without Fusion or a printer**

1. Install (above) and run `/dvalin:setup` to the end. Decline the GitHub backup unless you want to test it.
2. In a new Claude Code session inside the archive, say: `Start a project for a test clip`. Claude should propose a name (for example `test-clip`) and ask before creating anything; then answer the brief questions.
3. Run `/dvalin:setup` again: it should report the archive as healthy (a Fusion warning is expected without Fusion).

**B. With Fusion** (MCP server enabled)

4. Ask Claude to model a simple part for the project (a 20 mm cube is enough) and to export it. Check that `cad/` and `exports/` got `test-clip-v1.*` files.

**C. With a printer**

5. Slice the export in Bambu Studio, save the project as `slicer/test-clip-v1.3mf`, print it, and tell Claude how it came out (for example `test-clip v1 printed fine and fits`). It should offer to log it. A made-up result is fine if you only want to test the log step.

**Report** with a form, not a blank issue:

- a bug: https://github.com/underscorekadji/dvalin/issues/new?template=bug_report.yml
- an idea: https://github.com/underscorekadji/dvalin/issues/new?template=idea.yml

Please include what we need to reproduce it: the command or setup step, what happened and what you expected, your Dvalin version (`claude plugin list`), your Claude Code version (`claude --version`), macOS version, permission mode (auto or manual), whether Fusion was running, and, for setup problems, the report that `/dvalin:setup` prints when you run it again.

**Updates** don't arrive on their own. To hear about new releases, choose **Watch → Custom → Releases** on the GitHub page. Then run in a terminal:

```
claude plugin marketplace update dvalin && claude plugin update dvalin@dvalin
```

Then quit Claude Code and open it again: in a new terminal window, or restart the desktop app. `claude plugin list` shows the version you have.

**Start over.** To test setup from scratch: `claude plugin uninstall dvalin@dvalin`, delete the folder `~/.config/dvalin`, and move your test archive aside (don't delete it if it holds designs you want to keep). Then install again.

## Troubleshooting

**Adding the marketplace fails.** Clone the repository (`git clone https://github.com/underscorekadji/dvalin.git`) and add that folder instead: `/plugin marketplace add <path-to-folder>`.

**Fusion MCP shows as failed.** Expected whenever Fusion isn't running: Claude Code connects when the session starts. Start Fusion, then type `/mcp`, pick `plugin:dvalin:fusion` and choose **Reconnect**. Dvalin works without Fusion.

**`127.0.0.1`, not `localhost`.** Fusion refuses `http://localhost:27182/mcp` with HTTP 403. Dvalin's entry uses `127.0.0.1`; a hand-made entry with `localhost` won't work.

**Port 27182 is busy.** Find what holds it: `lsof -i :27182` on macOS, `netstat -ano | findstr 27182` on Windows. Close that program and restart Fusion.

**The Bash sandbox blocks setup.** With the sandbox on, writes to `~/.config/dvalin` and to an archive outside the session folder fail with `cannot write <path> (blocked by the Claude Code sandbox?)`. Either add both paths to `sandbox.filesystem.allowWrite` in your user settings, or run `/dvalin:setup` with `/sandbox` off. Restore your settings afterwards.

**A tool is not found (git, git-lfs, gh) after installing it.** Quit Claude Code, open a **new** Terminal window (restarting Claude Code in the same window keeps the old search path), start Claude Code there and run `/dvalin:setup` again (in the desktop app: quit the app completely and reopen it). It resumes where it stopped.

More detail: [installing git, Git LFS and gh](skills/setup/install.md) and [the Fusion connection](skills/setup/fusion-mcp.md).

## Permissions and privacy

**Auto mode is recommended.** It is the starting mode of interactive sessions since Claude Code 2.1.283. Dvalin's commands call the plugin's own scripts, and in auto mode they run without questions.

In manual mode (for example, if an administrator turned auto mode off), the first turn of a command runs its scripts without asking; after that, Claude asks before each script call. Answer Yes, or switch to auto mode with Shift+Tab or `claude --permission-mode auto`. Never add a blanket `Bash(*)` rule to make the questions go away.

**Fusion:** only Fusion's read tool (documents, screenshots) is pre-approved. Running any script in Fusion, including read-only inspection of the model, goes through the normal permission check.

**Privacy.** Dvalin has no server and no telemetry of its own, and your archive lives on your computer. As in any Claude Code session, the conversation and whatever Claude reads or sees (files, Fusion output, screenshots) go to Anthropic. Dvalin talks to Fusion only at `127.0.0.1`. It uses GitHub to install and update the plugin and, only if you opt in during setup, to back up your archive.

Claude Code may add a `Co-Authored-By: Claude …` line to the commits it makes in your archive. That comes from Claude Code's attribution setting, not from Dvalin; set `attribution` in Claude Code's settings to turn it off.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for how to propose changes and the rules for scripts and skills.

## License

MIT. See [LICENSE](LICENSE).
