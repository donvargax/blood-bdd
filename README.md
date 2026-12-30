# blood-bdd

[![CI](https://github.com/donvargax/blood-bdd/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/donvargax/blood-bdd/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/donvargax/blood-bdd)](https://github.com/donvargax/blood-bdd/releases/latest)

Write Gherkin feature files; run every scenario and example row as ordinary
[Blood](https://github.com/anomalyco/blood) tests, **twice**: in process with fakes, and against
your built program. There is no separate test runner. `blood-bdd` writes a test file from each
package's features and steps, and `blood test` does the rest. You write no generator program and no
configuration file.

You write a scenario, and the steps behind its sentences:

<!-- readme: sample-feature -->
```gherkin
Feature: Greeting

  @ID-GREET-01
  Scenario: The program greets
    Then the program prints "hello from greet"
```

`blood-bdd test` runs it in process and against the built program, so one scenario is two tests:

<!-- readme: sample-pass -->
```text
ok listed=0 picked=2 executed=2 passed=2 failed=0 skipped=0 refused=0
```

Expect `"goodbye"` instead and both fail, each naming the line of the feature file:

<!-- readme: sample-fail -->
```text
query-v2 test scope=workspace
greet.ID-GREET-01 The program greets [binary] (depth 0, Direct) native
  fail cases=1: scenarios_tests.blood:38: features/greet.feature:5: the program prints "goodbye": output: got hello from greet
, want goodbye

blood failure: assert failed in greet:greet.ID-GREET-01 The program greets [binary] (scenarios_tests.blood:44)
features/greet.feature:5: the program prints "goodbye": output: got hello from greet
, want goodbye


  rerun: blood test 'greet.ID-GREET-01 The program greets [binary]' --engine native
greet.ID-GREET-01 The program greets [in-process] (depth 0, Direct) native
  fail cases=1: scenarios_tests.blood:18: features/greet.feature:5: the program prints "goodbye": output: got hello from greet
, want goodbye

blood failure: assert failed in greet:greet.ID-GREET-01 The program greets [in-process] (scenarios_tests.blood:23)
features/greet.feature:5: the program prints "goodbye": output: got hello from greet
, want goodbye


  rerun: blood test 'greet.ID-GREET-01 The program greets [in-process]' --engine native
listed=0 picked=2 executed=2 passed=0 failed=2 skipped=0 refused=0
```

[Try it](#try-it) with three short files, or follow the
[whole walk-through](#from-nothing-to-a-passing-scenario) to the output above.

Both runs are the default, because each sees what the other cannot. The in-process run is quick
and can put a fake where the real thing is slow or hard to arrange. The run against the built
program catches what only shows there: argument handling, wiring, exit codes, what is left on
disk. If you have no program to build, or want only one side, you can
[run one driver](#running-one-driver-only) with `--only`, and a single scenario can with a tag.

Experimental. Built and tested with Blood 0.0.24 and 0.0.25 on Linux. The command comes from the
[releases](https://github.com/donvargax/blood-bdd/releases) from v0.6.0, for Linux (x86_64), macOS
(arm64) and Windows (x86_64); the `bdd` package your steps use is installed by the same version.

## Install

With [mise](https://mise.jdx.dev), pinned by version:

```toml
[tools]
"github:donvargax/blood-bdd" = "0.6.0"
```

Or take the program from a release and put it on your `PATH`:

<!-- readme: install -->
```sh
mkdir -p "$HOME/.local/bin"
curl -sSfL https://github.com/donvargax/blood-bdd/releases/download/v0.6.0/blood-bdd-linux-x86_64.tar.gz |
  tar -xzf - -C "$HOME/.local/bin"
```

The other files are `blood-bdd-macos-arm64.tar.gz` and `blood-bdd-windows-x86_64.zip`.

## Try it

The shortest start runs scenarios in process only: two files of yours, nothing to build, and the
program `blood new` writes stays as it is.

<!-- readme: quick-add -->
```sh
mkdir quick && cd quick && git init -q .
blood new greet && cd greet
blood pkg add github:donvargax/blood-bdd@v0.6.0 --path bdd --name bdd --caps Fs --caps Stdio --test
mkdir features
```

A scenario in `features/greet.feature`:

<!-- readme: quick-feature -->
```gherkin
Feature: Greeting

  Scenario: The program greets
    Then the greeting is "hello from greet"
```

Its step in `steps_tests.blood`. `greet()` is the function `blood new` wrote in `main.blood`:

<!-- readme: quick-steps -->
```blood
namespace greet

// @driver in-process
// @end

/// @step the greeting is {string}
pub fn greeting(want: str) fails { bdd.Failed } {
    bdd.expect_eq("greeting", greet(), "$want\n")?
}
```

Write the tests and run them:

<!-- readme: quick-test -->
```sh
blood-bdd test --only in-process
```

<!-- readme: quick-pass -->
```text
ok listed=0 picked=2 executed=2 passed=2 failed=0 skipped=0 refused=0
```

One of the two is your scenario, the other the test `blood new` wrote. The walk-through below adds
the second run, against the built program.

## From nothing to a passing scenario

Start a program (or use yours), and add `bdd`, which the tests use. It brings the Gherkin parser
with it.

<!-- readme: walk-add -->
```sh
mkdir try && cd try && git init -q .
blood new greet && cd greet
blood pkg add github:donvargax/blood-bdd@v0.6.0 --path bdd --name bdd --caps Fs --caps Stdio --test
```

Replace `main.blood`, so that the program's work is in a function the in-process driver can call
(Blood lets only a program root, or a test itself, call `main`):

<!-- readme: walk-main -->
```blood
namespace greet

pub fn run() -> u8 needs { std.sys.Stdio } {
    try { std.sys.Stdio.write_out("hello from greet\n")? } catch { _ => { return 1 } }
    0
}

pub fn main() -> u8 needs { std.sys.Stdio } { run() }
```

Write a scenario in `features/greet.feature`:

<!-- readme: walk-feature -->
```gherkin
Feature: Greeting

  @ID-GREET-01
  Scenario: The program greets
    Then the program prints "hello from greet"
```

Write its step and the two drivers in `steps_tests.blood`. A step reaches the program only
through a service of yours (`App` here), and each driver provides that service its own way:

<!-- readme: walk-steps -->
```blood
namespace greet

pub service App {
    fn output() -> str
}

/// In process: `run` called directly, its output captured.
pub layer InProcess: App needs { std.sys.Stdio, std.sys.Stdio.CaptureControl } {
    fn output() -> str {
        try {
            let _ = run()
            std.sys.Stdio.CaptureControl.stdout_text()?
        } catch { _ => "<failed>".clone() }
    }
}

/// The built program, run as a process.
pub layer Binary(move bin: str): App needs { std.sys.Process } {
    fn output() -> str {
        try { std.sys.Process.run_status(std.sys.command(bin))?.stdout } catch { _ => "<failed>".clone() }
    }
}

pub fn program_path() -> str needs { std.sys.Env } fails { bdd.Failed } {
    let .Some(path) = std.sys.Env.var("GREET_BIN") else {
        fail bdd.Failed { msg: "GREET_BIN is not set".clone() }
    }
    path
}

// @driver in-process
// provide { std.sys.Stdio.Capture, InProcess }
// @end

// @driver binary
// provide { std.sys.Host }
// let bin: str = program_path()?
// provide { Binary(move bin) }
// @end

/// @step the program prints {string}
pub fn prints(line: str) needs { App } fails { bdd.Failed } {
    bdd.expect_eq("output", App.output(), "$line\n")?
}
```

Build the program, then write the tests and run them:

<!-- readme: walk-test -->
```sh
blood build greet.main -o ../greet-bin
GREET_BIN="$PWD/../greet-bin" blood-bdd test
```

The scenario runs twice and passes twice. Commit `scenarios_tests.blood` if you like; either way,
check in CI that it is current:

<!-- readme: walk-check -->
```sh
blood-bdd generate --check   # exit 1 if the file is stale
```

**Build before you test.** A test cannot know whether the binary it is given was built from the
sources in front of it.

**Generate before you run other tools over a new project.** Until `scenarios_tests.blood` exists
nothing calls your steps, so a dead-code checker such as
[bandage](https://github.com/anveld-dev/bandage) reports every step function as dead.

A package that sets `caps` needs `.Fs` and `.Stdio` (what `bdd` declares) in its `caps` or
`test_caps`, and its `test_caps` must cover what your drivers use.

## The command

| Command | What it does |
|---|---|
| `blood-bdd generate [FOLDER...]` | Writes each folder's test file; `--check` compares it and writes nothing |
| `blood-bdd test [FOLDER...] [-- ARGS...]` | Writes them, then runs `blood test` here with `ARGS` |
| `blood-bdd collect --record DIR [FOLDER...]` | Joins a [recorded run](#a-record-of-a-run) |
| `blood-bdd version`, `blood-bdd help [COMMAND]` | The version, and help |

A `FOLDER` is a Blood package, `.` if you name none, and every setting comes from it:

| Setting | From the folder |
|---|---|
| Steps | every file in it whose name ends in `steps_tests.blood` |
| Features | every `.feature` file under `features/` |
| Test file | `scenarios_tests.blood` |
| Namespace | the `name` in its `package.blood` |
| Program | `main()` |

What a folder cannot say is a flag: `--steps FILE` adds a steps file from outside the folders to
each of them (repeat it for more), `--only in-process|binary` runs one driver, `--record DIR`
records, and `--program 'main()?'` is for a `main` that can fail. There is no configuration file.
Run it from the folder you run `blood test` in: the paths in the test file are as you named them.

**Several packages** go in one call. If any of them is refused, none is written. In a workspace,
from its folder:

<!-- readme: ws-new -->
```sh
mkdir try && cd try && git init -q .
blood new --workspace hello && cd hello
blood new greet
blood new shop
```

Name both in `workspace.blood`, inside `Workspace { … }`:

<!-- readme: ws-workspace -->
```blood
    members: ["greet", "shop"]
```

With `bdd` added to each as above, and a program, a feature and steps of its own in each:

<!-- readme: ws-test -->
```sh
blood build greet.main -o ../greet-bin
blood build shop.main -o ../shop-bin
GREET_BIN="$PWD/../greet-bin" SHOP_BIN="$PWD/../shop-bin" blood-bdd test greet shop
blood-bdd generate --check greet shop
```

**Exit status** says what kind of failure it was, and `--json` prints it as data:

| Status | Meaning |
|---|---|
| 0 | Success |
| 1 | The features or steps are refused, a file is stale, or tests failed |
| 80 | A bad command line, a path that cannot be used, or a file not UTF-8 |
| 81 | An unknown command |
| 82 | No permission for a file, no `blood` on `PATH`, or nothing to collect |
| 100 | An internal error |

A crash of the program itself exits 101. A run with several problems exits with the first of 80, 81,
100, 82 and 1 that one of them has. [docs/CLI.md](docs/CLI.md) has the problem rules.

## Features

The parser reads the whole Gherkin language: rules, backgrounds, outlines with several example
tables, tags, data tables, doc strings, comments, and every dialect (`# language: fr`). The
generator takes each scenario and each example row, with its background steps in front.

It refuses, and writes nothing, with a file and line, when:

- a step matches no `@step` sentence, or two of them;
- a file is not Gherkin;
- a scenario has no steps, or an outline has no example row (either would pass having run nothing);
- two scenarios have the same ID;
- a steps file uses `assert`, or lacks the block of a driver that runs (both, unless you pass
  [`--only`](#running-one-driver-only));
- a scenario is left with no driver to run it.

## Steps

Put `/// @step <sentence>` above a `pub fn`; several sentences may share one function. The
keyword (`Given`, `When`, …) is not part of the sentence.

| In the sentence | Matches | Parameter |
|---|---|---|
| `{int}` | `12`, `-3` | an integer type |
| `{float}` | `1.5`, `2` | `f64` or `f32` |
| `{word}` | text without spaces | `str` |
| `{string}` | `"text"` or `'text'` | `str` |

A `{string}` value ends at the next quote like the one that opened it, and nothing is escaped.
Put a value that holds double quotes in single quotes: `'say "hi"'`. When that is why a step
matches no sentence, the refusal says so.

A sentence that ends in `:` takes what is written below the step, as further parameters: a data
table as `Vec<Vec<str>>` (header row included), a doc string as `str` (no final newline), both in
the order written. The compiler checks every call, in the generated file.

A step may live in a namespace other than the generated file's (the package's name), in this
package or in one it depends on. The generator then calls it by its full name, and writes a short
name in its `needs` row in full too: `needs { Notes }` in `namespace drive` becomes `drive.Notes`.
Everything else is copied as you wrote it, so write full names (`drive.Missing`) in a step's
`fails` row and in the driver blocks below.

**Fail with `bdd`, never `assert`.** In Blood, a failed `assert` ends the test where it stands:
no `defer` runs and no layer cleans up. Use these, and give the step `fails { bdd.Failed }`:

```blood
bdd.check(ok, "what was expected")?
bdd.expect_eq("label", got, want)?
bdd.expect_contains("label", text, part)?
```

The test then cleans up and fails, naming the feature line, the step and the message.

## Drivers: setup, providers, teardown

Each driver is a block of comment lines in a steps file, written around every scenario:

```blood
// @driver binary
// …
// @end
```

- A line `provide { … }` opens a block that holds everything after it. Use any providers, with
  any parameters, as many lines as you need.
- Every other line is copied as it is: setup, and `defer` for teardown. A layer's own `defer`
  works too.
- A `defer` runs after a failed step wherever it stands in the block, before or after a
  `provide`. If a teardown fails too, the step's failure has already been printed.
- **Write the `defer` on the line after you acquire something**, before anything that can fail.

[`example/demo.sh`](example/demo.sh) makes a step fail on purpose and checks that both drivers
cleaned up and that a child process was stopped.

## After every step

Mark one `pub fn` with `/// @after-step` in a steps file, and it runs after every step of every
scenario, under both drivers. No step function calls it. It takes no parameters, may `needs` what a
step may (your driver, `bdd.Record`), and fails as a step does, with `bdd`:

```blood
/// @after-step
pub fn after_step() needs { Driver, bdd.Record } {
    if !bdd.Record.on() { return }
    let png: Vec<u8> = Driver.screenshot()
    bdd.Record.attach("screen.png", "image/png", png.view_of())
    bdd.Record.attach("screen.txt", "text/plain", std.bytes.of_str(Driver.screen_name()).view_of())
}
```

In a [recorded run](#a-record-of-a-run) what it attaches is under the step it followed. It runs
whether the run is recorded or not, so ask `bdd.Record.on()` before work that is only for the
record.

- **After a step that failed**, it runs too, before any clean-up of the driver's, whatever the step
  failed with.
- **If it fails after a step that passed**, that step fails, with `after-step hook: <message>`, and
  the steps after it do not run.
- **If it fails after a step that had failed**, the step stays the failure, and the hook's is added:
  `file:line: step: <step's message>; after-step hook: <message>`.
- **If it fails with something other than `bdd.Failed`**, after a step that passed, the test ends
  with that error, as it does for a step. After a failed step, the step's failure is kept, and
  `after-step hook: failed, and not with bdd.Failed` is added to it.
- **A trap or an `assert`** ends the test where it stands, so the hook does not run for that step.

A project has one; a second is refused. A project with none gets the same generated file as before. v0.4.0
and earlier do not have the hook: install a newer [release](https://github.com/donvargax/blood-bdd/releases).

## A program that keeps running

A server usually cannot start in the driver: a Given step says how to configure it. A layer of
yours cannot hold the linear `std.sys.IoChild` in a plain field, so there is one that owns it.

It is a second package, `bdd.child`, so that only a project with a server has to grant `.Process`.
Add it beside `bdd`, to the program's `test_deps`, from the package's folder:

<!-- readme: child-add -->
```sh
blood pkg add github:donvargax/blood-bdd@v0.6.0 --path child --name bdd.child --caps Fs --caps Process --caps Stdio --test
```

It asks for `.Fs` and `.Stdio` because it depends on `bdd`. A package that sets `caps` also needs
`.Fs` and `.Process` in its `test_caps`. The greeter's server needs the network, so its
`package.blood` has these, besides the two `test_deps`:

```blood
    caps: [.Env, .Net, .Stdio]
    test_caps: [.Fs, .Process]
```

Provide `bdd.child.Process` in the binary driver, and start the child from your own layer when the
step comes:

```blood
// @driver binary
// provide { std.sys.Host }
// let bin: str = program_path()?
// provide { bdd.child.Process, Binary(move bin) }
// @end
```

```blood
pub layer Binary(move bin: str): Driver needs { bdd.child.Child, std.sys.Net } {
    fn serve(greeting: str) fails { bdd.Failed } {
        let cmd: std.sys.Command = std.sys.command(bin)
        cmd.args.push("--greeting".clone())
        cmd.args.push(greeting.clone())
        let line: str = bdd.child.Child.start(cmd, "listening on ", 10000)?
        // … keep the port the line names
    }
    // …
}
```

| `bdd.child.Child` | What it does |
|---|---|
| `start(cmd, ready, within_ms)` | Runs `cmd` and returns the first stdout line that contains `ready`. If the program exits first, fails with its exit status and stderr; if no such line comes in time, fails too. Starting again stops the unnamed child before. |
| `exited(wait_ms)` | `.None` while the child runs. After it has ended, `.Some(e)`: `e.status` and the end of its stderr in `e.stderr`. Waits up to `wait_ms`. |
| `start_named(name, cmd, ready, within_ms)` | `start` for a child of its own under `name`. Starting a name again stops only the child of that name. |
| `exited_named(name, wait_ms)` | `exited` for the child started under `name`. Fails when none was. |
| `start_on(stream, name, cmd, ready, within_ms)` | `start_named` for a program that says it is ready on `stream`: `.Stdout` or `.Stderr`. The empty name is the unnamed child. |

**Ready on stderr.** `start` and `start_named` look for the line on stdout. A server that announces
itself on stderr needs no shell wrapper with `2>&1`:

```blood
let line: str = bdd.child.Child.start_on(.Stderr, "", cmd, "listening on ", 10000)?
```

What was read while waiting stays in that child's `e.stderr`.

**Stopping.** A child is stopped when another is started under its name, and where the `provide`
closes, after a pass and after a failed step. Its process group is sent `SIGTERM`, so that a program
can clean up after itself. If any process of the group is still there 5 seconds later, the group is
killed with `SIGKILL`. The 5 seconds are fixed. Children are stopped one at a time, so each one that
ignores `SIGTERM` adds 5 seconds. A child that had already exited gets no `SIGTERM`: what it left
running in its group is killed at once. So is every child on Windows. Sending the signal uses `sh`.

**Several at once.** `start` and `exited` are about one unnamed child. When a scenario needs more,
such as a virtual display and the program under test, give each a name; no shell script is needed:

```blood
let _ = bdd.child.Child.start_named("display", display_cmd, "ready", 10000)?
let _ = bdd.child.Child.start_named("app", app_cmd, "listening on ", 10000)?
// …
if bdd.child.Child.exited_named("display", 0)? is .Some(e) {
    fail bdd.Failed { msg: "the display exited with ${e.status}; stderr: ${e.stderr}" }
}
```

They all run together, each with its own status and stderr, and all are killed where the `provide`
closes. Start them in the order they depend on each other: each `start_named` returns once its
child is ready.

When a request to the server fails, ask why and put the answer in the failure:

```blood
if bdd.child.Child.exited(1000)? is .Some(e) {
    fail bdd.Failed { msg: "the server exited with ${e.status}; stderr: ${e.stderr}" }
}
```

- Let the server listen on port 0 and print the port it got, as [`greeter/`](greeter/) does; then
  two tests cannot want the same port.
- The line is looked for on one stream only, stdout unless `start_on` says otherwise.
- The line must end in a newline, so a program that buffers its output has to flush it.
- A child's output is read only while it is being started or asked with `exited` or `exited_named`. A program that writes much more than
  64 KiB between those calls stops until it is read: ask `bdd.child.Child.exited(100)?` (or
  `exited_named`) between requests.
- A request that the server never answers waits for as long as your client does.

[`greeter/steps_tests.blood`](greeter/steps_tests.blood) is the whole thing, with the in-process
driver beside it.

## Running one driver only

**Every scenario.** Pass `--only in-process` or `--only binary`, to `generate` (with `--check` too)
or to `test`. Each scenario then becomes one test, and only that driver's `// @driver` block is
needed (a block for the other one is ignored). A library running `--only in-process` needs no `main`
at all. With `--only binary` the program under test does not have to be written in Blood.

A `// @only` line in a steps file is refused: delete it and pass `--only`.

**One scenario.** When a scenario can only be run one way, tag it `@only-in-process` or
`@only-binary`. It is still written once, and gets one test; its neighbours keep two. An example
is a case where the server itself traps: in process that trap would end the test too.

```gherkin
  @only-binary
  Scenario: The server stops on a request it cannot handle
```

The tag works wherever Gherkin tags are inherited from: on a `Feature`, a `Rule`, a scenario or
an `Examples` table. A scenario that is left with no driver (both tags, or a tag for the driver
the project does not run) is refused.

## A record of a run

A project can keep a record of what its scenarios did, in the
[Cucumber Messages](https://github.com/cucumber/messages) format: each scenario and step, its
result and time, and files its steps attach. Anything that reads Cucumber's record can show it,
such as Cucumber's [HTML formatter](https://github.com/cucumber/html-formatter).

**1. Add the recorder.** The tests record through a package of its own, `bdd.recorder`, so that only
a project that records grants `.Clock`. The commands and files below go on from
[the first scenario](#from-nothing-to-a-passing-scenario), inside `greet/`:

<!-- readme: record-add -->
```sh
blood pkg add github:donvargax/blood-bdd@v0.6.0 --path recorder --name bdd.recorder --caps Fs --caps Clock --caps Stdio --test
```

Use the same version for `blood-bdd`, `bdd` and `bdd.recorder`. A package that sets `caps` also needs
`.Fs` in `caps` or `test_caps` and `.Clock` in `test_caps`.

**2. Name a folder** for the record with `--record`, when you generate or test, and collect from the
same place:

<!-- readme: record-run -->
```sh
blood build greet.main -o ../greet-bin
GREET_BIN="$PWD/../greet-bin" blood-bdd test --record record
blood-bdd collect --record record     # writes record/greet/record.ndjson
```

Each package records into a folder of its own, `record/NAME/`, so several in one call do not write
over each other. `generate --check` needs the same `--record`.

`blood test` has nothing that runs after the last test, so each test writes a part of its own in
`record/NAME/parts/`, and `collect` joins them and removes the parts it read, nothing else. The record
holds the scenarios that ran since the last collect, so a run of one scenario gives a record of one.
Collect whether the tests passed or not. With several packages, one that did not run is skipped, and
`collect` fails only when none was recorded (exit 82); its `--json` names what it wrote and what it
skipped.

With the file `bdd-record.shared` in the folder you run from (see [docs/CLI.md](docs/CLI.md)), the
parts of every package go into one `record/parts/`, a record holds the newest `blood test` run only,
and the records are written to the same `record/NAME/`.

**Blood's cache.** A test whose verdict Blood has cached (`cached=1` in its summary) does not run,
and a test that does not run writes no part: its scenario would be missing from the record, not
shown as a new pass. Recording tests write real files and read the clock, so Blood does not cache
them: with 0.0.24 and 0.0.25 they ran every time. `BLOOD_NO_VERDICT_CACHE=1` makes Blood run
everything.

Without `--record`, nothing is written or timed, and the generated file has nothing of this in it,
except an empty `bdd.NoRecord` provider around a scenario whose step asks for `bdd.Record`.

**Attaching a file.** A step asks for `bdd.Record` and gives the bytes, a name and a media type.
An `image/…` is shown as a picture.

```blood
/// @step a picture of the screen is attached
pub fn picture() needs { Driver, bdd.Record } {
    if !bdd.Record.on() { return }        // taking it may be slow
    let png: Vec<u8> = Driver.screenshot()
    bdd.Record.attach("screen.png", "image/png", png.view_of())
}
```

To attach after every step without asking in each one, write an
[`@after-step`](#after-every-step) function.

**Reading it.**

- Both drivers run every scenario, so the record has each feature file twice, as
  `in-process/features/…` and `binary/features/…`, and each scenario also has the tag
  `@in-process` or `@binary`.
- A step that failed is `FAILED`, with the message; the steps after it, which never ran, are
  `SKIPPED`. A step after which the `@after-step` hook failed is `FAILED` too. A step during which the test ended is `FAILED` too.
- A test that ended early with no failed step, because a driver's set-up or clean-up failed, has
  one more `FAILED` entry, a hook, that says so. What went wrong is in the output of `blood test`.
- A trap or an `assert` ends the test there: its step is `FAILED` without a message.

**What the record does not have**, because a test cannot produce it from inside `blood test`:

- One record written by the run itself: nothing runs after the last test, hence the collector.
- The output of a test (`dbg`, stderr) and the message of a trap: a test cannot read its own.
- Step definitions and the highlighting of arguments, which Cucumber's runners add. A sentence
  that matches nothing or twice is refused before there is a test, so nothing is ever
  `UNDEFINED`, `AMBIGUOUS` or `PENDING`, and there are no retries.
- The CPU, which is `unknown` (reading it needs an FFI grant), and the version of Blood.

## Picking scenarios

A scenario's ID is its `@ID-…` tag; without one it is `<file>-l<line>`. Every test is tagged
with the scenario's own tags, its ID, `<id>-r<n>` for example row `n`, and its driver. Blood tags
are lowercase, and other characters become `-`.

<!-- readme: tags -->
```sh
blood test --tag id-greet-01                  # one scenario, every driver it runs under
blood test --tag id-greet-01 --tag binary     # one driver
blood test --tag id-cart-03-r2                # one example row (in the example)
```

The program's entry (`main()`, or what `--program` names) is written into each
binary test where it never runs. It only tells Blood that those tests depend on the program, so
`blood test main.blood` selects them.

## The library entries are going

Before v0.6.0 a project wrote a small program that called `bdd.project_main` with a `bdd.Project`
(and `bdd.collect_main` to collect) and ran it with `blood run`. `tool.main` and
`tool.collect.main` take the same settings as flags. All of these still work, and a later release
removes `bdd.project_main` and `bdd.collect_main`. To move: delete the program, keep `bdd` as a
dependency (`test_deps` is enough now), and run `blood-bdd` over the package's folder. The command
writes the same file for a project that followed the layout above. The record of a project with a
`record` setting moves into `DIR/NAME/`.

## Exit codes for your own program

The codes, the precedence order and the problem format are a package of their own, `bdd.exitcode`,
in `exitcode/`. It depends on nothing else here and needs no capability, so any Blood program can
use it without the generator. It is there from v0.3.0:

<!-- readme: exitcode-add -->
```sh
blood pkg add github:donvargax/blood-bdd@v0.6.0 --path exitcode --name bdd.exitcode
```

Collect the problems of a run, print them, and return their status from `main`. Nothing in the
package prints, so it needs no grant; your program does the writing:

<!-- readme: exitcode-main -->
```blood
pub fn main() -> u8 needs { std.sys.Stdio } {
    let problems: Vec<bdd.exitcode.Problem> = Vec.new<bdd.exitcode.Problem>()
    problems.push(bdd.exitcode.about(
        move bdd.exitcode.problem("config.missing", "there is no app.toml", "Write one.", bdd.exitcode.USAGE),
        bdd.exitcode.text("file", "app.toml")))
    std.sys.Stdio.eprintln(bdd.exitcode.plain("app", problems.view_of()))
    bdd.exitcode.status(problems.view_of())
}
```

`json(keys, problems)` is the `--json` object, with your command's own keys (`text`, `number`, `texts`) and
`problems` when there are any; print it on stdout, on success too. `plain(program, problems)` is
each problem as `program: message` and `program: fix: …`. `status(problems)` is the code. The codes
are `SUCCESS` 0, `FAILED` 1, `TEMPORARY` 75, `USAGE` 80, `UNKNOWN_COMMAND` 81, `REQUIREMENT` 82,
`INTERNAL` 100 and `INTERRUPTED` 130. It does not read your command line or catch signals.

## What does not work yet

- A trap (an index out of bounds, an overflow) or an `assert` anywhere, including inside your
  driver layers or the program run in process, ends the test with **no teardown**. The check for
  `assert` only reads your steps files.
- So after a trap, a child of `bdd.child.Process` can keep running. Two things prevent that, both
  outside `bdd`. A program that exits when its stdin closes goes with the test, since the child's
  stdin is a pipe from it. Or, on Linux, start it through `setpriv`, which covers the program
  itself and not its own children:
  `std.sys.command("setpriv".clone())` with the arguments `--pdeathsig`, `KILL`, your program,
  then its arguments.
- Known failures are not reported apart. A scenario tagged `@known` still runs and still fails
  the run; `blood test --skip-tag known` leaves it out.
- No custom parameter types, `{}`, optional text or alternative words in sentences.
- No hooks before a step, or before or after a scenario or all of them: only
  [after each step](#after-every-step).
- Steps files are read line by line, not parsed as Blood. `pub fn` must start its line, and a
  multi-line string that holds `/// @step` or `// @driver` lines will be read as the real thing.
- Every scenario goes into one test file.
- No coverage for the in-process tests (Blood has none for tests), and scenario tests run every
  time: Blood does not cache them.
- Markdown feature files (`.feature.md`) are not read.
- Blood versions other than 0.0.24 and 0.0.25 are untried.

## This repository

| Folder | What it is |
|---|---|
| `gherkin/` | The parser and pickles: `gherkin.parse(text)?`, `gherkin.pickles(document)` |
| `bdd/` | The generator, the collector and what steps use to fail |
| `recorder/` | `bdd.recorder`: what tests that record write through |
| `exitcode/` | `bdd.exitcode`: exit codes and problems for a command line that scripts read |
| `child/` | `bdd.child`: a program that keeps running, for tests that start a server |
| `tool/` | `blood-bdd` (`tool.command`), the flags-only `tool.main`, and their scenarios, run both ways |
| `conformance/` | The parser against Cucumber's own parser testdata |
| `example/` | A cart kept in a file, with a deliberately broken second `main` |
| `greeter/` | A small HTTP server, started by a Given step and tested both ways |
| `greetergen/` | The greeter's generator, a package of its own |

The parser passes all 65 feature files of Cucumber's parser testdata (53 good and 12 bad; syntax
trees, pickles and error messages): `blood run conformance.main`. `gherkin` also writes those as
Cucumber Messages (`gherkin.document_json`, `gherkin.pickle_json`), which the record of a run uses.

<!-- readme: repository -->
```sh
blood pkg fetch   # once: the property tests use Blood's verify package
blood build tool.main -o /tmp/blood-bdd
blood build tool.collect.main -o /tmp/blood-bdd-collect
blood build tool.command.main -o /tmp/blood-bdd-command
blood build cart.main -o /tmp/cart
blood build greeter.main -o /tmp/greeter
BDD_BIN=/tmp/blood-bdd BDD_COLLECT_BIN=/tmp/blood-bdd-collect BDD_CMD_BIN=/tmp/blood-bdd-command CART_BIN=/tmp/cart GREETER_BIN=/tmp/greeter blood test
sh example/demo.sh
```

`sh tools/readme.sh` runs this README's commands against the released version it names, the
released program included, and compares the output shown above. `sh tools/readme.sh checkout`
builds `blood-bdd` from this checkout's `HEAD` and installs its packages instead, into a new project
outside the repository, and runs the walk-through's scenario there, without and then with a record.

## Releases

GitHub Actions runs three tiers, with Blood 0.0.24 and 0.0.25:

- **A pull request**, on Linux: the check, the lint, the generated files, a new project that
  installs the change and runs a scenario, and the tests that start no process (the fakes) which
  are tagged smoke or reach a changed file.
- **A push to `main`**, on Linux: the same checks and every one of those tests. Where a pull
  request passed on exactly the pushed files, what it ran is not run again.
- **The same push**, on Linux, macOS and Windows: the parser's conformance and every test, built
  programs included. A few tests that need Linux or SIGTERM are skipped elsewhere, and the demo and
  this README's commands run on Linux.

A push to `main` is released by the same run once all of it passes, if its commits call for it.
Nobody tags by hand.

Lint warnings from `blood lint` are shown in the run and don't fail it. The same checks have
[bandage](https://github.com/anveld-dev/bandage) 0.2.1 report what a change made worse, against the
pull request's base or `main` as it was before the push. It runs with bandage's default rules, so
only its errors fail the run. To see the same here:

<!-- readme: repository -->
```sh
blood lint
bandage audit --base origin/main
```

Each release carries `blood-bdd` built for Linux, macOS and Windows with Blood 0.0.24.

The commit subjects since the last tag choose the version, so write them as
[Conventional Commits](https://www.conventionalcommits.org/):

| Subject | Next version, before 1.0 |
|---|---|
| `feat: …` | minor |
| `fix: …`, `perf: …`, `refactor: …`, `revert: …` | patch |
| any type with `!`, such as `feat!: …`, or a `BREAKING CHANGE:` footer | minor |
| `docs: …`, `test: …`, `ci: …`, `chore: …`, `build: …`, `style: …` | no release |
| anything else | no release |

A change to the documentation alone is `docs:` and releases nothing: it is read on `main`. The
largest step among the commits wins. The rule is applied by
[git-cliff](https://git-cliff.org/) with [`cliff.toml`](cliff.toml), which also writes the notes.
The release also writes its version into each `package.blood` that carries one and into
`tool/version.blood`, so your
`package.lock` records the same version as the tag you installed (`v0.2.0` and earlier record
`0.1.0`). It does that in a `chore(release): …` commit, which it pushes to `main` with the tag:
pull after a release, and don't edit those versions by hand. CI fails if one differs from the
last tag.

## Licence

MIT, see [LICENSE](LICENSE). The parser's state table, its dialects and `testdata/` come from
[cucumber/gherkin](https://github.com/cucumber/gherkin), also MIT: see
[testdata/LICENSE](testdata/LICENSE).
