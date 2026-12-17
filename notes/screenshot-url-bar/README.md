# Page URL on every shared screenshot

A browser screenshot that an AI agent takes shows only the page, not the address bar. On a project with several D365FO environments and companies, a screenshot in a ticket or a chat then doesn't say where it came from. Many projects require it.

[Add-UrlBar.ps1](Add-UrlBar.ps1) adds a bar with the URL above the image. It needs only Windows PowerShell 5.1 or PowerShell 7 on Windows:

```powershell
.\Add-UrlBar.ps1 -Image C:\Temp\order.jpg -Url "https://contoso-uat.sandbox.operations.dynamics.com/?cmp=USMF&mi=SalesTableDetails" -Out C:\Temp\order-url.png
```

## Make the agent do it every time

Copy the script to a fixed folder and add a rule to the project instructions (`CLAUDE.md` or `AGENTS.md`):

```markdown
- **Every browser screenshot you share must show the page URL** (tickets, chats, documents, files sent to me).
  Screenshots that only you look at don't need it.
  1. Take the page with the Claude in Chrome `screenshot` action and `save_to_disk: true`. The result has the
     image path and the tab's URL.
  2. Run `<folder>\Add-UrlBar.ps1 -Image <image> -Url <that URL> -Out <png>` and share the png.
```

## Good to know

- **Use the URL the browser tool reports at the time of the screenshot,** never one typed from memory: the bar is only as true as that value.
- **Check the URL before you share it outside the team.** It names the environment, the company and the menu item, and a D365 link can hold a record filter (`q=`).
- The URL is cut with "..." when it is wider than the image. The environment and the company come first, so they stay visible.
- A desktop screenshot of the real browser window shows the address bar by itself, but only of the tab in front.
