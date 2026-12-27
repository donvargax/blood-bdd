# blood-bdd

Write Gherkin feature files; run every scenario and example row as ordinary
[Blood](https://github.com/anomalyco/blood) tests, **twice**: in process with fakes, and against
your built program. There is no separate test runner. A generator writes a test file, and
`blood test` does the rest.

Experimental. Built and tested with Blood 0.0.24 on Linux. No release is tagged yet, so pin a commit.

## From nothing to a passing scenario

Start a program (or use yours), and add the generator. It brings the Gherkin parser with it.

```sh
mkdir try && cd try && git init -q .
blood new greet && cd greet
blood pkg add github:donvargax/blood-bdd@73c24ebeaf588db7d4244498307780e5fef122a2 --path bdd --name bdd --caps Fs --caps Stdio
```

Add the compiler version to `package.blood`, inside `Package { … }`:

```blood
    toolchain: "0.0.24"
```

Replace `main.blood`, so that the program's work is in a function the in-process driver can call
(Blood lets only a program root, or a test itself, call `main`):

```blood
namespace greet

pub fn run() -> u8 needs { std.sys.Stdio } {
    try { std.sys.Stdio.write_out("hello from greet\n")? } catch { _ => { return 1 } }
    0
}

pub fn main() -> u8 needs { std.sys.Stdio } { run() }
```

Write a scenario in `features/greet.feature`:

```gherkin
Feature: Greeting

  @ID-GREET-01
  Scenario: The program greets
    Then the program prints "hello from greet"
```

Write its step and the two drivers in `steps_tests.blood`. A step reaches the program only
through a service of yours (`App` here), and each driver provides that service its own way:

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

Tell the generator what to read and write, in `gen.blood`:

```blood
namespace greet.gen

pub fn main() -> u8 needs { std.sys.Env, std.sys.Fs, std.sys.Stdio } {
    bdd.project_main(std.os.args(), bdd.Project {
        steps: ["steps_tests.blood".clone()],
        features: ["features".clone()],
        out: "scenarios_tests.blood".clone(),
        ns: "greet".clone(),
        program: "main()".clone(),
    })
}
```

Generate, build the program, and test:

```sh
blood run greet.gen.main
blood build greet.main -o ../greet-bin
GREET_BIN="$PWD/../greet-bin" blood test
```

The scenario runs twice and passes twice. Commit
`scenarios_tests.blood` if you like; either way, check in CI that it is current:

```sh
blood run greet.gen.main -- --check   # exit 1 if a feature or steps file changed since
```

**Build before you test.** A test cannot know whether the binary it is given was built from the
sources in front of it.

## Features

The parser reads the whole Gherkin language: rules, backgrounds, outlines with several example
tables, tags, data tables, doc strings, comments, and every dialect (`# language: fr`). The
generator takes each scenario and each example row, with its background steps in front.

It refuses, and writes nothing, with a file and line, when:

- a step matches no `@step` sentence, or two of them;
- a file is not Gherkin;
- a scenario has no steps, or an outline has no example row (either would pass having run nothing);
- two scenarios have the same ID;
- a steps file uses `assert`, or one of the two drivers is missing.

## Steps

Put `/// @step <sentence>` above a `pub fn`; several sentences may share one function. The
keyword (`Given`, `When`, …) is not part of the sentence.

| In the sentence | Matches | Parameter |
|---|---|---|
| `{int}` | `12`, `-3` | an integer type |
| `{float}` | `1.5`, `2` | `f64` or `f32` |
| `{word}` | text without spaces | `str` |
| `{string}` | `"text"` or `'text'` | `str` |

A sentence that ends in `:` takes what is written below the step, as further parameters: a data
table as `Vec<Vec<str>>` (header row included), a doc string as `str` (no final newline), both in
the order written. The compiler checks every call, in the generated file.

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

For example, a server tested over HTTP, which starts as a child on a port picked at run time (a
sketch: `free_port`, `start_server`, `stop_server` and the `Http` layer are yours to write):

```blood
// @driver binary
// provide { std.sys.Host }
// let port: u16 = free_port()?
// let server: std.sys.IoChild = start_server(program_path()?, port)?
// defer stop_server(move server)
// provide { Http(port) }
// @end
```

[`example/demo.sh`](example/demo.sh) makes a step fail on purpose and checks that both drivers
cleaned up and that a child process was stopped.

## Picking scenarios

A scenario's ID is its `@ID-…` tag; without one it is `<file>-l<line>`. Every test is tagged
with the scenario's own tags, its ID, `<id>-r<n>` for example row `n`, and its driver. Blood tags
are lowercase, and other characters become `-`.

```sh
blood test --tag id-greet-01                  # one scenario, both drivers
blood test --tag id-greet-01 --tag binary     # one driver
blood test --tag id-cart-03-r2                # one example row (in the example)
```

The project's `program` entry (`main()`, or `main()?` if it can fail) is written into each
binary test where it never runs. It only tells Blood that those tests depend on the program, so
`blood test main.blood` selects them.

## What does not work yet

- A trap (an index out of bounds, an overflow) or an `assert` anywhere, including inside your
  driver layers or the program run in process, ends the test with **no teardown**. The check for
  `assert` only reads your steps files.
- No custom parameter types, `{}`, optional text or alternative words in sentences.
- No hooks before or after all scenarios, and no scenario that runs under one driver only.
- Steps files are read line by line, not parsed as Blood. `pub fn` must start its line, and a
  multi-line string that holds `/// @step` or `// @driver` lines will be read as the real thing.
- Every scenario goes into one test file.
- No coverage for the in-process tests (Blood has none for tests), and scenario tests run every
  time: Blood does not cache them.
- Markdown feature files (`.feature.md`) are not read.
- Blood versions other than 0.0.24 are untried.

## This repository

| Folder | What it is |
|---|---|
| `gherkin/` | The parser and pickles: `gherkin.parse(text)?`, `gherkin.pickles(document)` |
| `bdd/` | The generator and what steps use to fail |
| `tool/` | The generator as a program taking flags, and its own scenarios, run both ways |
| `conformance/` | The parser against Cucumber's own parser testdata |
| `example/` | A cart kept in a file, with a deliberately broken second `main` |

The parser passes all 65 feature files of Cucumber's parser testdata (53 good and 12 bad; syntax
trees, pickles and error messages): `blood run conformance.main`.

```sh
blood pkg fetch   # once: the property tests use Blood's verify package
blood build tool.main -o /tmp/blood-bdd
blood build cart.main -o /tmp/cart
BDD_BIN=/tmp/blood-bdd CART_BIN=/tmp/cart blood test
sh example/demo.sh
```

## Licence

MIT, see [LICENSE](LICENSE). The parser's state table, its dialects and `testdata/` come from
[cucumber/gherkin](https://github.com/cucumber/gherkin), also MIT: see
[testdata/LICENSE](testdata/LICENSE).
