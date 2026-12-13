@CONTRIBUTING.md

# Notes for Claude

- This repo is public and published in the Claude directory. Treat every commit to `main` as a release: people who installed the plugin receive it after the directory scan.
- Follow the checklist in CONTRIBUTING.md for every skill change, including the README disclosures and the `version` bump in `plugins/trud-d365fo-xpp/.claude-plugin/plugin.json`.
- No scripts or other code files in `plugins/trud-d365fo-xpp/`: only Markdown, text, JSON, YAML and images. Repeated work is a recipe or a helper spec (CONTRIBUTING.md, *No scripts in the plugin*). Raise a spec's `Spec revision` with every change to it.
- Write for Claude Opus 5.5: keep only what it doesn't know or gets wrong.
- Never copy client names, project paths, ticket numbers, or other client code or data into this repo, even when the skill was developed on a client project. Rewrite examples with neutral names first.
- Before committing, check that the repo-local `git config user.email` is the owner's GitHub no-reply address, not a work email.
- Run both `claude plugin validate` commands before every push.
- `notes/` is general, public material outside the plugin. Edit it freely, but never reference it from the plugin, and never put client data there (see notes/README.md). A commit that touches only `notes/` needs no version bump.
