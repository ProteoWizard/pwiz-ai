# LabKey Selenium Testing Guide

Patterns and commonly used methods for writing Selenium tests for LabKey Server modules.

## Running the tests

Run from the enlistment root. `:server:test` is the short alias for the `:server:testAutomation`
project, so `gradlew :server:test:uiTests` and `gradlew :server:testAutomation:uiTests` are equivalent
(the task name is `uiTests`).

```powershell
# A single test class (most common while developing)
gradlew :server:test:uiTests "-Ptest=MyModuleTest"

# A named suite
gradlew :server:test:uiTests "-Psuite=DRT"            # also: targetedms, panoramapublic

# All UI tests for one module
gradlew -PenableUiTests :server:modules:targetedms:moduleUiTests

# Launch the test-runner GUI (pick tests interactively)
gradlew :server:test:uiTests
```

**Prerequisites:**
- LabKey server running with the module deployed (`http://localhost:8080/`).
- Test credentials set once (interactive): `gradlew :server:test:setPassword` (use the admin
  username/password from the LabKey setup wizard).
- A browser + driver: Firefox ESR is the default (`selenium.browser=firefox`); for Chrome, set
  `selenium.browser=chrome` in `server/testAutomation/test.properties` (ChromeDriver is downloaded
  automatically by Gradle).

See `ai/docs/labkey-setup/phases/phase-8-test-setup.md` for full one-time test-environment setup.

These are distinct from module **unit tests** (`junit-run.view`, no browser) — see
`ai/docs/labkey/labkey-modules-coding-patterns.md` (Unit Tests).

### Warnings in the run summary

After the time report, `Runner` prints a **Test Warnings** block gathered from every page the run
loaded:

```
INFO Runner :   Action doesn't define a page title:
INFO Runner :     skyts-details
```

These do **not** fail the run, so they sit right next to `BUILD SUCCESSFUL` and are easy to scroll
past. Read the block and treat an entry naming your own module's action as work to do.

**Action doesn't define a page title** — the listed action rendered a page with an empty `<title>`.
Fix it in the action's `addNavTrail`, not in the test. See the Page title requirement section in
`ai/docs/labkey/labkey-modules-coding-patterns.md`.

Only pages a test actually visited are checked, so an untested action with the same defect stays
silent.

### Keeping test data after a run (manual verification)

By default a passing test **deletes its project** (and every folder, file, and row it
created) during post-test cleanup, so there is nothing left to inspect in the browser.
This is controlled by the `clean` property in `server/testAutomation/test.properties`:

```properties
clean=true     # default: delete the test project after a passing run
```

To keep the data for browser inspection at `http://localhost:8080/`, set `clean=false`
and re-run. The preamble still precleans (deletes any leftover project from a previous
run), so re-runs start fresh; only the **post-test** delete is skipped. The project the
test created (e.g. `PanoramaPublicValidationTest Project ...`) and all of its subfolders
remain after the run, so you can browse the experiment, the `@files/RawFiles` directory,
validation results, etc.

**Restore `clean=true` when done** — normal/CI runs rely on it to avoid leaving stale
projects behind.

Related properties in the same file:
- `cleanOnly=true` — run *only* the cleanup steps for the named tests/suites (delete
  their projects without running the tests).
- `haltOnError=true` — stop at the first failure (CLI only).

Note: `test.properties` is generated from `test.properties.template` by
`gradlew :server:test:initProperties` and is **not** checked in, so changing `clean` is
a local-only edit (it won't show up in `git status`).

## Test Structure

### Class hierarchy

- **`BaseWebDriverTest`** (BWDT) — handles browser launch, login, screenshots on failure. Parent classes `LabKeySiteWrapper` and `WebDriverWrapper` provide LabKey-specific and general browser functionality.
- **Helper classes** — high-level tasks spanning many steps (e.g. `APIContainerHelper`, `APIUserHelper`).
- **Page classes** — encapsulate a single page/action. Methods return the same page for chaining.
- **Component classes** — encapsulate smaller UI components (data region, combo box, window).

Prefer helper, page, and component classes over directly interacting with WebDriver.

### Module test directory structure

Tests live in `test/src/` inside the module directory. No `test/build.gradle` is needed — the `org.labkey.build.module` plugin automatically discovers `test/src/`. After creating a new `test/src/` directory, click **"Sync All Gradle Projects"** in IntelliJ.

```
mymodule/
  test/
    sampledata/mymodule/    ← sample data files (XML, zip, etc.)
    src/org/labkey/test/tests/mymodule/
      MyModuleTest.java
```

### Base class pattern

```java
@Category({External.class, MacCossLabModules.class})
@BaseWebDriverTest.ClassTimeout(minutes = 10)
public class MyTest extends BaseWebDriverTest
{
    private static final String PROJECT_NAME = "MyTest" + TRICKY_CHARACTERS_FOR_PROJECT_NAMES;

    @BeforeClass
    public static void setupProject() { MyTest init = getCurrentTest(); init.doSetup(); }

    @Before
    public void navigateToProject() { goToProjectHome(PROJECT_NAME); }

    @Test
    public void testFeature() { ... }

    @Override protected String getProjectName() { return PROJECT_NAME; }
    @Override protected void doCleanup(boolean afterTest) { new APIContainerHelper(this).deleteProject(PROJECT_NAME, afterTest); }
    @Override public List<String> getAssociatedModules() { return List.of("mymodule"); }
    @Override protected BrowserType bestBrowser() { return BrowserType.CHROME; }
}
```

**Setup state must be `static`.** `@BeforeClass` (via `getCurrentTest().doSetup()`) runs on a *different* instance than the `@Test` methods, so anything captured in setup — URLs, ids, original settings — must be a `static` field, or it reads back `null` in the test.

### Test lifecycle

| Annotation | Runs | Use for |
|---|---|---|
| `@BeforeClass` | Once before all tests | Project creation, module enable, post test data |
| `@Before` | Before each `@Test` method | Navigate to a known starting point (e.g. project home) |
| `doCleanup()` | Before first test (always) and after last test (if passed and `clean=true`) | Idempotent cleanup (delete project). See [Keeping test data after a run](#keeping-test-data-after-a-run-manual-verification) to skip the post-test delete. |
| `@After` | After each `@Test` method | Restore state modified during the test |

**Do not use `@AfterClass`** — it interferes with LabKey test harness cleanup.

**Restoring site-wide (server-global) settings — use `@After`, not `doCleanup`.** A test that
changes a setting outside its own project (root-container `PropertyManager` property, site-admin
console setting, registered service) must restore it, because a leftover global value leaks into
every other test and into local dev. Put the restore in `@After`, not `doCleanup`: `doCleanup` only
runs its post-test pass when `clean=true`, so a local `clean=false` run skips it and leaves the
setting mangled, whereas `@After` always runs. Capture the original in setup and restore defensively
— guard on whether it was captured, and call `ensureSignedInAsPrimaryTestUser()` first if the test
can end signed out. Keep project-scoped cleanup (deleting the project, users) in `doCleanup`.
Examples: `PublicationSearchTest` (panoramapublic) and `TargetedMSGuestAccessTest` (targetedms).

## Navigation

```java
goToProjectHome(PROJECT_NAME);                          // Navigate to project home
goToProjectFolder(PROJECT_NAME, "subfolder");            // Navigate to a subfolder
goToModule("ModuleName");                                // Navigate to module's begin action
goBack();                                                // Browser back button
clickAndWait(Locator.linkWithText("Tab Name"));          // Click a tab or link
clickAndWait(Locator.linkContainingText("Partial"));     // Partial text match
clickAndWait(Locator.linkWithText("link").index(2));     // Click the 3rd matching link (0-based)
```

**Direct URL navigation** — use only when UI navigation is impractical:

```java
beginAt(WebTestHelper.buildRelativeUrl("module", PROJECT_NAME, "action", Map.of("param1", value1)));
```

## Locators

```java
Locator.id("elementId")                                  // By ID
Locator.name("fieldName")                                // By name attribute
Locator.css("input[type='submit'][value='Submit']")      // CSS selector
Locator.linkWithText("exact text")                       // Link by exact text
Locator.linkContainingText("partial")                    // Link by partial text
Locator.tagWithClass("div", "css-class")                 // Tag with CSS class
Locator.xpath("//table[@id='myTable']//tr[2]/td[1]")    // XPath expression
Locator.linkWithText("text").index(N)                    // Nth match (0-based)
```

## Form Interaction

```java
setFormElement(Locator.name("fieldName"), "value");      // Set input value
selectOptionByValue(Locator.id("select"), "optionValue");// Select dropdown option
getSelectedOptionText(Locator.id("select"));             // Read current selection
clickAndWait(Locator.css("input[type='submit']"));       // Submit form

// Select that triggers page navigation (e.g. onChange handler)
doAndWaitForPageToLoad(() -> selectOptionByValue(select, "optionValue"));
```

## Assertions

```java
assertTextPresent("text1", "text2", "text3");            // All present on page
assertTextNotPresent("should not appear");               // Not on page
assertTextPresentInThisOrder("first", "second", "third");// Present in order
assertElementPresent(Locator.id("myElement"));
assertElementPresent(Locator.css(".my-class"), 3);       // Exactly 3 matches
assertElementNotPresent(Locator.id("removed"));
```

**Scoped text assertions** — assert text order within a specific element, not the whole page:

```java
String tableText = getText(Locator.xpath("//table[contains(@class,'myclass')]"));
assertTextPresentInThisOrder(new TextSearcher(tableText), "first", "second", "third");
```

## Waiting

```java
waitForElement(Locator.id("dynamicElement"));
waitForText("Expected text after AJAX");
waitForText(10000, "text with custom timeout");          // Custom timeout in ms
waitFor(() -> someCondition(), "Failure message", 10000);// Custom condition
```

**AJAX + page reload pattern** — when a click triggers an AJAX POST followed by `location.reload()`:

```java
click(locator);
waitForText(expectedText);                               // Wait for visible change

click(locator);
acceptAlert();                                           // If there's a confirm dialog
waitForElement(Locator.xpath("//img[@id='flag'][@title='" + expectedTitle + "']"));
```

## Alerts, Element Properties

```java
String alertText = acceptAlert();                        // Accept (OK) and return text
String alertText = cancelAlert();                        // Dismiss (Cancel) and return text
String text = getText(locator);                          // Visible text
String value = getAttribute(locator, "attributeName");   // HTML attribute
String value = getFormElement(Locator.name("input"));    // Input value
```

## Test Utilities

- **`TestFileUtils.getSampleData("mymodule/myfile.xml")`** — resolves a file from the module's `test/sampledata/` directory.
- **`WebTestHelper.buildURL("module", containerPath, "action")`** — builds a server URL for an action.
- **`WebTestHelper.getHttpClient()`** — returns an authenticated `CloseableHttpClient` (use with try-with-resources).
- **`APITestHelper.injectCookies(request)`** — injects session cookies (including CSRF token) into an `HttpPost` or `HttpGet` request.
- **`WebTestHelper.getRemoteApiConnection()`** — returns a `Connection` for the LabKey remote API.
- **`SelectRowsCommand`** / **`SelectRowsResponse`** — query a schema/table, get rows as `List<Map<String, Object>>`.

## Test Design Guidelines

- Each `@Test` method should be independent — don't rely on test execution order.
- Use `@BeforeClass` for expensive one-time setup; `@Before` for lightweight per-test navigation.
- **Test what users do** — interact with UI elements rather than constructing URLs.
- **Verify what users see** — assert visible text and element state, not implementation details.
- **Toggle tests** — verify initial state → toggle → verify changed state → toggle back → verify original state restored.
- Extract **navigation and assertion helpers** when the same pattern is used more than once.
- Use **`static final` constants** for locators and strings referenced in multiple places.
