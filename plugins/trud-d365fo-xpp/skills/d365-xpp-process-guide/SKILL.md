---
name: d365-xpp-process-guide
description: Build or change a Warehouse Management mobile app (RF) flow on the Dynamics 365 Finance & Operations (D365 F&O) Process Guide framework - controller, steps with and without a page, page builders, the navigation route and conditional navigation agents, the pass (WhsrfPassthrough), Yes/No prompts, and the WHSWorkActivity / WHSWorkExecuteMode registration. Use this when the user asks for a new mobile device menu item or warehouse app flow, a new step or prompt in a ProcessGuide flow, steps that run only under a condition, or debugs a mobile flow that doesn't start, skips a step, loops on a page or ignores input.
---

# WHS mobile flows on the Process Guide framework

The framework behaviour below was read from its source (package `ProcessGuide`, `PackagesLocalDirectory\ProcessGuide\ProcessGuide\AxClass\`), and the templates compiled as written on application version 10.0.39 (with the enum values, the opt-in wrapper and a validate step added). It covers what Microsoft Learn's process guide article leaves out. The WHS mobile plumbing (`WhsrfControlData`, `WhsControl`, `WHSWorkExecuteModeMapper`, `WHSRFMenuItemTable`) is in `ApplicationSuite\Foundation\AxClass\`; read the source when you need more.

Samples use the prefix `ABC`, a flow `ABCOrderRelease` and literal strings. Use your own prefix and the labels policy from `d365-xpp-conventions`.

## The pieces

| Piece | Base class | Found by |
|---|---|---|
| Controller | `ProcessGuideController` | `[WHSWorkExecuteMode(WHSWorkExecuteMode::ABCOrderRelease)]` |
| Step with a page | `ProcessGuideStep` | `[ProcessGuideStepName(classStr(...))]` |
| Step without a page | `ProcessGuideStepWithoutPrompt` | `[ProcessGuideStepName(classStr(...))]` |
| Page builder | `ProcessGuidePageBuilder` | `[ProcessGuidePageBuilderName(classStr(...))]` |
| Navigation agent and its factory (only for conditional steps) | `ProcessGuideNavigationAgent`, `ProcessGuideNavigationAgentAbstractFactory` | the controller's `navigationAgentFactory()` |
| Control names (convention) | a plain `final` class of `public const str` members (`::Barcode` in the templates needs `const`, not static methods) | - |

Classes are found by attribute through `SysExtensionAppClassFactory`; there is no registration. A brand-new attribute value needs the extension cache refreshed. A build does that; if the device reports no controller for the mode, suspect that cache first.

## Checklist for a new flow

1. Add the value to `WHSWorkActivity` (enum extension) and a value with **exactly the same name** to `WHSWorkExecuteMode`. `WHSWorkExecuteModeMapper` matches them by symbol (`enum2Symbol`), not by integer. A mismatch fails silently: the menu item shows, the flow never starts.
2. Return `true` for the activity from `WHSRFMenuItemTable.workActivityMustUseProcessGuideFramework()` (a `protected` method; wrap it in the model's `[ExtensionOf(tableStr(WHSRFMenuItemTable))]` class: `boolean ret = next workActivityMustUseProcessGuideFramework(); ret = ret || this.WorkActivity == WHSWorkActivity::ABCOrderRelease; return ret;`). Without it the menu item runs the old `WHSWorkExecuteDisplay` path, with no error.
3. Write the classes: controller, control names class, one step class per step, one page builder per step with a page, the agent and factory only for conditional steps, and a static helper when steps share logic (validation usually does).
4. Build with `d365-xpp-compile`. Class-only flows need no sync.
5. The mobile menu item is data, not metadata, and is set up per environment: *Warehouse management > Setup > Mobile device > Mobile device menu items*, mode *Indirect*, activity code = the new activity; then add it to a mobile device menu. Say so to the user, or create it on the dev VM if asked.
6. Test through the mobile app emulator (`d365-xpp-mcp-test`, *Warehouse mobile app*).

## What the framework does at run time

- A **step with a page**: status `Initialized` → build the page, status `WaitingForInput`, page goes to the device. `WaitingForInput` → run the action the user tapped.
- A **step without a page** runs `doExecute()` whatever its status is.
- The base `doExecute()` of a step with a page (what OK does): process the controls; on a processing error rebuild the page and stay; otherwise merge the values into the pass, then `isComplete()` ? `markAsCompleted()` : rebuild the page and wait.
- **`isComplete()` returns `true` in the base class.** Override it to return `false` only when an empty input must block progress (a required scan). When an empty input is a valid answer (a "type Y to confirm" box), leave it alone, or the user can never decline.
- `Completed`: the controller resolves the next step and **runs it in the same server call**. A chain of steps without a page runs to the end with no round trip to the device, and a `throw error(...)` anywhere in it aborts the chain and shows on the device. Only a page (`WaitingForInput`) or a cancellation ends the call.
- The framework opens no transaction. Changes that must be atomic go into one `ttsbegin`/`ttscommit` inside one step.

Status setters (on the step, callable from your step class): `markAsCompleted()`, `markAsWaiting()`, `buildPageAndMarkAsWaiting()`, `markAsCanceled(ProcessGuideStepCancellationReason::ExitProcess)` (back to the mobile main menu), `markAsCanceled(...::ResetProcess)` (back to step 1 of this flow), `addProcessCompletionMessage()` (the standard success message on the next page).

### Ending a flow

| Intent | Call | State reset by |
|---|---|---|
| Next order, same flow | `markAsCompleted()`, route the last step back to the first, `controller.parmSessionState().resetProcessInformation()` | you |
| Done, leave | `markAsCanceled(...::ExitProcess)` | the controller |
| Start over | `markAsCanceled(...::ResetProcess)` | the controller |

## Buttons

Declare `#ProcessGuideActionNames`, then `_page.addButton(step.createAction(#ActionOK), true)`.

| Action | Effect |
|---|---|
| `#ActionOK`, `#ActionYes` | Both run `doExecute()`; only the label differs. |
| `#ActionCancelExitProcess`, `#ActionBackProcess`, `#ActionBackStepProcess` | Leave the flow (main menu). |
| `#ActionCancelResetProcess` | Back to step 1. |

There is no "No" action. A Yes/No prompt is `#ActionYes` (default) plus `#ActionCancelResetProcess`, and its step needs no code beyond `pageBuilderName()`: Yes advances, No restarts the flow and leaves the order untouched.

## Pages

- `buildPage()` is `final`; override `addDataControls(ProcessGuidePage _page)` and `addActionControls(ProcessGuidePage _page)`. The builder has `controller`, `step` and `navigationParameters`.
- `addLabel(name, text, extendedTypeId)`, `addTextBox(name, label, extendedTypeId, _enabled = true, _textValue = '')`, `addTextBoxWithLength(..., length)`, `addPasswordBox`, `addComboBox(name, label, extendedTypeId, options, _enabled = true, _defaultOption = '')`, `addListBox`, `addButton(action, _isDefaultAction = false, _label = '')`.
- **The fourth argument of `addTextBox` is `enabled`, not mandatory.** Enforce "required" in `isComplete()`. Pass the current pass value as `_textValue` so the input survives a re-prompt.
- Use `extendedTypeNum(WHSRFUndefinedDataType)` for a label with no data meaning.
- `addTextBoxWithLength`'s length check is skipped when the input parses as a GS1 barcode.

## Data: from the page to the pass

- **The control name is the pass key.** A non-empty value goes through `WhsrfControlData.processControl`, an empty one through `populateData`; the result is merged into the pass. Read it later with `controller.parmSessionState().parmPass().lookupStr(<name>)` (`''` when absent); write your own flags with `pass.insert(<name>, <value>)`.
- A handler class is looked up by `WhsControlFactoryAttribute(<name>)`. An unknown name falls back to the base `WhsControl`, which keeps the value as typed, so your own control names need no class. Write a `WhsControl` subclass only for custom parsing or validation.
- Two controls with the same name in different steps overwrite each other in the pass. Keep all names of a flow in its control names class, prefixed.
- Framework keys are in `ProcessGuideDataTypeNames` (`MenuItem`, `UserId`, `WorkId`, `LineNum`, `ItemId`, `LicensePlateId`, `InventLocationId`, ...). The warehouse the worker is signed into: `pass.lookupStr(ProcessGuideDataTypeNames::InventLocationId)`, falling back to `WHSWorkUserSession::find(pass.parmUserId()).InventLocationId`.

## Navigation

- The route is a map from step name to next step name (`nextStep()` returns `''` for an unknown step). **`addFollowingStep(A, C)` splices** when `A` already has a target `B`: the result is `A -> C -> B`, not `A -> C`. Register steps in linear order. The plain insert, `overrideFollowingStep`, is `internal`.
- Steps that run only under a condition: a step without a page validates and writes flags into the pass; the controller's `navigationAgentFactory()` returns a factory; the factory returns your agent for the branching steps and `ProcessGuideNavigationAgentDefault::newFromCreationParameters(...)` for the others; the agent's `calculateNextStepName()` reads the flags.
- Keep the complete linear route in the controller anyway. It documents the happy path and serves the steps the agent doesn't handle.
- **Validate twice.** The prompts change nothing themselves; the last step runs the shared validation again and applies every override and the real action in one transaction, so a failure there rolls back the overrides too.

## Templates

X++ only. Put each class in an `AxClass` file (attributes, class header and member variables in `<Declaration>`, one `<Method>` per method), copying the XML layout from a class of the model.

Control names:

```xpp
public final class ABCOrderReleaseControlNames
{
    public const str Barcode      = 'ABCOrderReleaseBarcode';
    public const str NeedsConfirm = 'ABCOrderReleaseNeedsConfirm';
}
```

Controller:

```xpp
[WHSWorkExecuteMode(WHSWorkExecuteMode::ABCOrderRelease)]
public class ABCOrderReleaseController extends ProcessGuideController
{
    protected ProcessGuideStepName initialStepName()
    {
        return classStr(ABCOrderReleaseScanStep);
    }

    protected ProcessGuideNavigationRoute initializeNavigationRoute()
    {
        ProcessGuideNavigationRoute route = new ProcessGuideNavigationRoute();

        route.addFollowingStep(classStr(ABCOrderReleaseScanStep), classStr(ABCOrderReleaseValidateStep));
        route.addFollowingStep(classStr(ABCOrderReleaseValidateStep), classStr(ABCOrderReleaseConfirmStep));
        route.addFollowingStep(classStr(ABCOrderReleaseConfirmStep), classStr(ABCOrderReleaseExecuteStep));
        route.addFollowingStep(classStr(ABCOrderReleaseExecuteStep), classStr(ABCOrderReleaseScanStep));
        return route;
    }

    protected ProcessGuideNavigationAgentAbstractFactory navigationAgentFactory()   // only for conditional steps
    {
        return new ABCOrderReleaseNavigationAgentFactory();
    }
}
```

Step with a page, and its page builder:

```xpp
[ProcessGuideStepName(classStr(ABCOrderReleaseScanStep))]
public class ABCOrderReleaseScanStep extends ProcessGuideStep
{
    protected ProcessGuidePageBuilderName pageBuilderName()
    {
        return classStr(ABCOrderReleaseScanPageBuilder);
    }

    protected boolean isComplete()      // a required scan; omit for optional input
    {
        return controller.parmSessionState().parmPass().lookupStr(ABCOrderReleaseControlNames::Barcode) != '';
    }
}

[ProcessGuidePageBuilderName(classStr(ABCOrderReleaseScanPageBuilder))]
public class ABCOrderReleaseScanPageBuilder extends ProcessGuidePageBuilder
{
    protected void addDataControls(ProcessGuidePage _page)
    {
        WhsrfPassthrough pass = controller.parmSessionState().parmPass();

        _page.addTextBox(ABCOrderReleaseControlNames::Barcode, "Scan order", extendedTypeNum(SalesId), true,
            pass.lookupStr(ABCOrderReleaseControlNames::Barcode));
    }

    protected void addActionControls(ProcessGuidePage _page)
    {
        #ProcessGuideActionNames
        _page.addButton(step.createAction(#ActionOK), true);
        _page.addButton(step.createAction(#ActionCancelExitProcess));
    }
}
```

A Yes/No prompt builder shows the question with `addLabel(<name from the control names class>, "...", extendedTypeNum(WHSRFUndefinedDataType))` and adds `#ActionYes` (default) and `#ActionCancelResetProcess`.

Step without a page:

```xpp
[ProcessGuideStepName(classStr(ABCOrderReleaseExecuteStep))]
public class ABCOrderReleaseExecuteStep extends ProcessGuideStepWithoutPrompt
{
    protected void doExecute()
    {
        WhsrfPassthrough pass = controller.parmSessionState().parmPass();

        ttsbegin;
        ABCOrderReleaseHelper::validate(pass);          // throw error(...) shows on the device
        ABCOrderReleaseHelper::applyOverridesAndRelease(pass);
        ttscommit;

        this.addProcessCompletionMessage();
        this.markAsCompleted();
        controller.parmSessionState().resetProcessInformation();
    }
}
```

Navigation agent and factory:

```xpp
public class ABCOrderReleaseNavigationAgent extends ProcessGuideNavigationAgent
{
    private ProcessGuideStepName currentStepName;
    private boolean              needsConfirm;

    public void new(ProcessGuideStepName _currentStepName, boolean _needsConfirm)
    {
        currentStepName = _currentStepName;
        needsConfirm    = _needsConfirm;
    }

    protected ProcessGuideStepName calculateNextStepName()
    {
        ProcessGuideStepName ret = classStr(ABCOrderReleaseExecuteStep);

        if (currentStepName == classStr(ABCOrderReleaseValidateStep) && needsConfirm)
        {
            ret = classStr(ABCOrderReleaseConfirmStep);
        }
        return ret;
    }
}

public class ABCOrderReleaseNavigationAgentFactory extends ProcessGuideNavigationAgentAbstractFactory
{
    public final ProcessGuideNavigationAgent createNavigationAgent(ProcessGuideINavigationAgentCreationParameters _parameters)
    {
        ProcessGuideNavigationAgentCreationParameters creationParameters = _parameters as ProcessGuideNavigationAgentCreationParameters;
        ProcessGuideNavigationAgent                   ret;

        if (!creationParameters)
        {
            throw error(Error::wrongUseOfFunction(funcName()));
        }

        switch (creationParameters.stepName)
        {
            case classStr(ABCOrderReleaseValidateStep):
            case classStr(ABCOrderReleaseConfirmStep):
                WhsrfPassthrough pass = creationParameters.controller.parmSessionState().parmPass();
                ret = new ABCOrderReleaseNavigationAgent(creationParameters.stepName,
                    pass.lookupStr(ABCOrderReleaseControlNames::NeedsConfirm) == '1');
                break;

            default:
                ret = ProcessGuideNavigationAgentDefault::newFromCreationParameters(creationParameters);
        }
        return ret;
    }
}
```

The validate step sets the flag with `pass.insert(ABCOrderReleaseControlNames::NeedsConfirm, mismatch ? '1' : '')`.
