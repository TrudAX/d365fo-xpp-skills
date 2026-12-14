---
name: d365-xpp-mcp-test
description: Test an X++ change in a running Dynamics 365 Finance & Operations (D365 F&O) environment through the D365 ERP MCP server's form and data tools (form_open_menu_item, form_set_control_value(s), form_click_control, form_filter_grid, data_find_entities...) - run a RunBase dialog, answer a Yes/No box, filter and mark grid rows, read the infolog, and drive a warehouse mobile app flow in the WHSWorkExecute emulator. Use this after a deploying build when a change should be checked in the client, when the user says "test it", "run the job", "try the mobile flow", or whenever D365 MCP form tools are available and a change needs proof.
---

# Testing a change through the D365 ERP MCP server

The ERP MCP server of a D365 F&O environment exposes the client's forms as tools: open a menu item, set control values, click buttons, filter grids, and read back the form state with the infolog. That tests the real UI path without screenshots or screen coordinates. How the session reaches the server (a configured MCP server, a local proxy, the browser session on a development VM) is set up outside this skill. If no form tools are available, or they fail to connect, stop and ask the user to set them up. Don't fall back to clicking screen coordinates or to temporary test code.

## Rules for every test

- **Form tools are stateful**: they act on the session's active form. Call them one at a time, never in parallel.
- **Use names, not labels**, for menu items, controls, grid columns and tabs. `form_find_controls` and the returned form state list them.
- **Menu item types:** a class (RunBase, SysOperation, the mobile emulator) opens with type `Action`, a form with `Display`, a report with `Output`.
- **Read the infolog after every action.** The form state's `Messages` holds errors, warnings and infos. A click that "worked" can still have failed there.
- **The setter differs between platform versions.** Some servers have `form_set_control_value` (`controlName`, `controlValue`), others `form_set_control_values` (a list). On one server the list version answered "All values have been set" and set nothing. Read the value back from the form state the first time you set one in a session.
- **After an AOS restart** (every deploying build) the first page load takes about a minute and the first `data_*` call about 75 s more. Give these calls long timeouts, or run them in the background.
- **Test data:** create it with the data tools (`data_find_entity_type`, then `data_get_entity_metadata`, then create or update), which run through X++ and refresh the caches. Direct SQL changes to cached setup tables (`CacheLookup` EntireTable, for example) aren't seen until you run the action menu item `SysFlushData` (*Refresh data*). Filter data queries: a count over a large entity can hit the server's 60 s timeout.
- **Say what you tested and what you didn't:** the menu item, the input, the result and the messages as the form state showed them.

## Dialogs and message boxes

- RunBase dialog fields are named `Fld1_1`, `Fld2_1`, ... in the order `dialog()` adds them; the OK button is `OkButton`. A check box's state is in `IsChecked`.
- `Box::yesNo` and the other boxes come back as the form `SysBoxForm`, with buttons `Yes` and `No`.

## Grids

- Filter list pages with `form_filter_grid` on the grid's column (a comma-separated list of values works). `form_filter_form` fails on some forms with "Element not found", and an action clicked afterwards runs on the first, unfiltered row. Check the selected row in the form state before you click an action.
- `form_select_grid_row` counts rows from 0. Mark several rows with `marking: 'Marked'`; the grid's rows in the form state show which are marked.

## Warehouse mobile app

The action menu item `WHSWorkExecute` opens the mobile app emulator inside the client.

- The first page is the worker sign-in (controls `UserId` and `Password`, button `Login`). Sign in only as a test worker that the user or the project instructions (CLAUDE.md or AGENTS.md) provide for this on a development or test environment, never as a real person; when there is none, ask the user. The worker's mobile menu is set on the Worker form (`WHSWorker`).
- Menu buttons are named after the mobile device menu items. Every page has `OK` and `CancelExitProcess`. Process Guide flows use the action names as button names and your control names as input names (see `d365-xpp-process-guide`). Older flows use names like `WMSLocationId`, `LicensePlateId`, `ItemId`, `Qty`.
- Combo box options are in the form state as Label/Value pairs; set the option's Value.
- Errors and completion messages come back as labels in the page's form state.
- A user with an active mobile session can't be deleted.

## Development VM with a restored database

- A database copied from production lags the current date. Posting fails with "Fiscal period ... is not open" until the period is opened (*Ledger calendars*). The AOS caches period status, so run `SysFlushData` afterwards.
- A database copied partially (big tables trimmed) can reference dimension or on-hand records that aren't there. When a flow works on the source environment but not on the VM, check the data before the code.
