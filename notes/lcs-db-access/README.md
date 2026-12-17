# LCS: just-in-time database access by an AI agent

Give the agent a link to an LCS environment page. It adds your IP address to the environment's SQL firewall, requests a just-in-time (JIT) database login, and returns the connection details and the date of the last database refresh. That is about a minute, instead of clicking through LCS for each environment every 8 hours.

This is an optional skill for projects that work with the databases of LCS-managed sandboxes. It isn't part of the plugin.

## Before you use it

- **It shows a database password in the conversation.** The login is temporary (8 hours), but it can write to the database, and the conversation is stored by your agent's provider. Check that your project allows this. If it doesn't, request the login in LCS yourself.
- **It gives no new rights.** It runs in your own LCS session, under your name, and LCS decides what you can do.
- **It uses LCS's own page functions, which Microsoft doesn't document.** They worked in October to December 2026 and can change at any time. The skill has the steps in the LCS pages as a fallback.
- **Sandboxes only.** Don't use it for production access.

## Install

1. Copy [SKILL.md](SKILL.md) to `.claude\skills\lcs-db-access\SKILL.md` in the project, or to the same path in your user profile.
2. Fill in the *Settings* at the top: the rule name, the public IP address your SQL client connects from, and the browser profile that is signed in to LCS.
3. Install [Claude in Chrome](https://chromewebstore.google.com/detail/claude/fcoeoabgfenejglbffodgkkbkcdhcgfn) and sign in to LCS in that Chrome profile.

Then paste an LCS environment link and ask for database access.
