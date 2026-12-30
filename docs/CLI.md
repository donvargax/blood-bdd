# CLI design

blood-bdd's command line is the released program `blood-bdd` (`tool.command`), with the commands
`generate`, `test`, `collect`, `version` and `help` over package folders. The library still has the
older entries: the generator run as a project's own program (`bdd.project_main`) or as `tool.main`
with flags, and collecting as an entry of its own (`bdd.collect_main`, or `tool.collect.main`).
`bdd.project_main` and `bdd.collect_main` are to be removed in a later release. It follows the CLI rules of
[itos's docs/CLI.md](https://github.com/donvargax/itos/blob/main/docs/CLI.md), rules 1 to 43, with
the exit codes and problems of
[itos-cc's docs/CLI.md](https://github.com/donvargax/itos-cc/blob/main/docs/CLI.md). Change this page
in the same commit as the command line.

## The contract with scripts

A script can rely on the exit code, on the `--json` object less every `message` and `fix`, on the
generated file, and on the names of the release's files. Plain output is for people and can change in any release. A change to the
contract is breaking; before 1.0 it comes in a minor release.

### Exit codes

The codes are [square/exit](https://github.com/square/exit)'s ranges, with 0, 1, 75 and 130 kept.
They, the problem format and the precedence order are the package [`bdd.exitcode`](../exitcode/).

| Code | Meaning | From blood-bdd |
|---|---|---|
| 0 | Success. | Written, current under `--check`, tested, collected, help or version. |
| 1 | A check said no. | The features or steps are refused, `--check` found a stale file, or `blood test` failed under `test`. |
| 75 | A failure that may pass when run again unchanged. | Never. |
| 80 | A usage or config error. | A bad flag or argument, collecting with no record folder, a path that cannot be used, a file that is not UTF-8. |
| 81 | An unknown command. | `blood-bdd` was given a command it does not have. The older entries have no commands. |
| 82 | A requirement not met. | No permission to read or write a file, no `blood` on `PATH`, or nothing to collect. |
| 100 | An internal error. | A system failure the generator cannot classify. |
| 130 | Interrupted. | See below. |

A run with several problems exits with the first code in this order that one of them has, not the
highest: 130, 80 and 81, 100, 82, 75, 1. A code outside the order is 100.

Two cases are outside the generator's hands, because a Blood program cannot catch them:

- **A crash** (a trap, such as an index out of bounds) exits 101 with `blood trap:` and no problem
  object. It is a bug: report it.
- **An interrupt** ends the process by the signal, which a shell reports as 130 for SIGINT and
  143 for SIGTERM. The generator installs no handler and prints no problem.

### `--json`

One object on stdout, on success, for help, and on every failure the generator reports, a refused
command line included:

```json
{"schema":1,"ok":true,"out":"scenarios_tests.blood","mode":"check"}
{"schema":1,"ok":true,"help":"usage: [--check] [--json]\n…"}
{"schema":1,"ok":false,"problems":[{"rule":"step.unmatched","message":"…","fix":"…","exit":1,"file":"features/a.feature","line":4,"step":"I fly"}]}
```

`mode` is `write` or `check`, and `collect` from the collector, whose `out` is the record file.

`blood-bdd` takes several folders, so its `out` is a list:

```json
{"schema":1,"ok":true,"out":["a/scenarios_tests.blood","b/scenarios_tests.blood"],"mode":"write"}
{"schema":1,"ok":true,"out":["rec/a/record.ndjson"],"skipped":["b"],"mode":"collect"}
{"schema":1,"ok":true,"version":"0.6.0"}
```

`mode` is `write`, `check`, `test` or `collect`; `skipped` names the folders that recorded nothing.
Under `test --json`, what `blood test` printed goes to stderr when it ends; without `--json` it is
shown as it comes, on the stream `blood test` wrote it to. `help` is the text that `--help` prints without `--json`, for people
like any plain output. A later release only adds keys. A problem has a stable `rule`, a
`message`, a `fix`, its own `exit` code and its subject keys beside them, as in
[RFC 9457](https://www.rfc-editor.org/rfc/rfc9457); `rule`, `message`, `fix` and `exit` are never
subject keys.

### Problem rules

| Rule | Exit | Subject keys |
|---|---|---|
| `flags.unknown`, `flags.value-missing`, `flags.switch-value`, `flags.repeated`, `flags.missing` | 80 | `flag` |
| `flags.value-invalid` | 80 | `flag`, `value` |
| `args.unexpected` | 80 | `argument` |
| `command.unknown` | 81 | `command` |
| `package.unnamed` (a `package.blood` with no `name`) | 80 | `file` |
| `steps.none` (no steps file in a folder, and no `--steps`) | 80 | `file` |
| `tests.failed` | 1 | `status`, unless a signal ended `blood test` |
| `blood.missing` | 82 | none |
| `args.missing` | 80 | none |
| `record.unset` (collecting in a project that sets no `record`) | 80 | none |
| `record.empty` (no part to collect) | 82 | `file` |
| `path.unusable` (not there, or of the wrong kind) | 80 | `file` |
| `input.not-utf8` | 80 | `file` |
| `path.denied` | 82 | `file` |
| `internal` | 100 | `file` |
| `step.unmatched`, `step.ambiguous` | 1 | `file`, `line`, `step` |
| `step.argument-missing`, `step.argument-unexpected` | 1 | `file`, `line` |
| `feature.not-gherkin` | 1 | `file`, `line` |
| `outline.no-rows`, `scenario.no-steps`, `scenario.no-driver` | 1 | `file`, `line` |
| `scenario.id-repeated` | 1 | `file`, `line`, `id` |
| `features.no-scenario` | 1 | none |
| `steps.placeholder-unknown`, `steps.driver-unknown`, `steps.driver-repeated`, `steps.driver-unclosed`, `steps.assert`, `steps.only-line` | 1 | `file`, `line` |
| `steps.function-missing` | 1 | `file` |
| `steps.driver-missing` | 1 | `driver` |
| `generated.stale` | 1 | `file` |

A steps file that cannot be read stops the run before anything is judged, so that nothing it holds
is reported missing. A feature path that cannot be read is reported with what the others hold.

## The command

`blood-bdd COMMAND [FLAGS] [FOLDER...]`. A folder is a Blood package, `.` when none is named. Its
steps are the files in it that end in `steps_tests.blood`, its features `features/`, its test file
`scenarios_tests.blood`, its namespace the `name` in its `package.blood` and its program `main()`.
Paths are written into the test file as the folder was named, without a leading `./` or a trailing
`/`, so `generate` run where a project ran `bdd.project_main` writes the same file.

| Command | Flags |
|---|---|
| `generate` | `--check`, `--json`, `--steps FILE` (repeatable), `--only`, `--record`, `--program` |
| `test` | those of `generate` less `--check`; what follows `--` goes to `blood test` |
| `collect` | `--record DIR` (required), `--json`, `--steps FILE` (repeatable), `--only` |
| `version`, `--version` | `--json` |
| `help [COMMAND]`, `--help`, `-h` | `--json` |

With several folders, a problem said twice (a bad `--steps` file) is printed once. `generate` and
`test` write no file when any folder is refused. `collect` skips a folder that recorded nothing and
fails with `record.empty` for each only when none did. `--record DIR` gives each folder
`DIR/NAME`; with `bdd-record.shared` where it runs, the folders share `DIR` as below.

The release carries `blood-bdd-linux-x86_64.tar.gz`, `blood-bdd-macos-arm64.tar.gz` and
`blood-bdd-windows-x86_64.zip`, each holding the one program.

## Changes for a project that already runs `--check`

This is a breaking change from v0.2.1. A CI step that only asks for a zero status needs nothing. A
script that tells the statuses apart needs these:

| What happened | v0.2.1 | Now |
|---|---|---|
| Stale file, or refused features or steps | 1 | 1 |
| A path that cannot be used, or a file not UTF-8 | 1 | 80 |
| No permission for a file | 1 | 82 |
| Another system failure | 1 | 100 |
| A refused command line | 2 | 80 |

Also:

- Each problem prints a second line, `blood-bdd: fix: …`, on stderr.
- `tool.main` refuses a flag given twice (`--steps` may repeat), and takes a word that starts with
  one `-` as a flag, not as a feature.
- For Blood code: `bdd.Refused.problems` is now `Vec<bdd.exitcode.Problem>`, and `bdd.generate`
  fails with `bdd.Refused` alone. `bdd.run` and `bdd.project_main` keep their signatures.

## Recording

The generator's `--record DIR` (the `record` of `bdd.Project`) makes tests that record. The
collector joins the parts their run left into `record.ndjson` and removes the parts it read (with
the file `bdd-record.shared` where it runs, into the namespace's own folder, which the `out` of
`--json` names). Of the
older entries it is one of its own because they have no commands, and a flag must not select another
action (rule 18); `blood-bdd` has it as the command `collect`. The project's collector takes `--json` and `--help`; `tool.collect.main` takes
those and `--record`, `--namespace`, `--steps`, `--only` and the features, each meaning what it
does to the generator. The record file is for a viewer and no part of the contract above: its format
is [Cucumber Messages](https://github.com/cucumber/messages).

## The rules

The table is for `blood-bdd`. The older entries have no commands, so where a rule is about commands
they have nothing to follow, and they have no `--version`.

| Rule | Topic | blood-bdd |
|---|---|---|
| 1 | Short lowercase program name | Follows. A project that runs the generator itself names its own program. |
| 2 | Lowercase subcommands with dashes | Follows. |
| 3 | Groups are nouns, actions are verbs | No groups; `generate`, `test` and `collect` are verbs. |
| 4 | Singular group names | No groups. |
| 5 | No two commands with similar names | Follows. |
| 6 | No everyday verb that points at another command | Follows. |
| 7 | No new implicit default subcommand | Follows: with no command it prints help and does nothing. |
| 8 | No abbreviated subcommands | Follows: a flag cannot be abbreviated either. |
| 9 | Help everywhere, on stdout, exit 0 | Follows. |
| 10 | Help gives the `--json` shape and exit codes | Follows. |
| 11 | `--version` and `version` | Follows: `blood-bdd X.Y.Z`. |
| 12 | Unknown command exits 2 and names a guess | Partly: 81 (`command.unknown`), and the fix lists the commands rather than guessing one. Unknown flags get no suggestion. |
| 13 | A group with no subcommand names them | No groups. |
| 14 | Help ends with an example and the issues address | Follows. |
| 15 | Long flags, few one-letter ones | Follows: `-h` is the only one. |
| 16 | Standard flag names | Follows: `--json`, `--help`, `--version`. |
| 17 | A flag means the same everywhere | Follows in every entry point. |
| 18 | A flag changes an action, never selects another | Follows: `--check` compares what would be written. |
| 19 | `--flag=value` and `--flag value` | Follows. |
| 20 | Unknown flag or missing value exits 2 | Follows, with 80. A switch given a value and a flag given twice too. |
| 21 | A value is never read as a flag | Follows: a value that starts with `-` needs `--flag=value`. |
| 22 | No optional values | Follows. |
| 23 | `--` ends the options; `-` is stdin or stdout | Partly: `--` does, and under `test` what follows goes to `blood test`; `-` is taken as a path, and nothing reads stdin. |
| 24 | Flags in any position | Follows. |
| 25 | Each argument checked; a bad one exits 2 | Partly, with 80: `--program` and a package's name are copied into the test file unchecked (`tool.main`'s `--namespace` too), and the compiler judges them. |
| 26 | Main output on stdout, the rest on stderr | Follows. |
| 27 | JSON only with `--json`, `"schema": 1` | Follows. |
| 28 | A hint when plain output looks like data | No plain output looks like data. |
| 29 | `--json` prints the object for every failure | Partly: not for a crash or an interrupt. |
| 30 | No colour; `NO_COLOR` passed on | Follows: no colour, and `blood test` gets the environment as it is. |
| 31 | The exit code comes from the kind of the error | Follows, with 100 for the unclassified. A crash is 101. Any failure of `blood test` is 1, its own code in `status`. |
| 32 | Error lines start with the name and say what to do | Follows; the `usage:` line after a refused line of an older entry has no prefix. |
| 33 | Help and code agree on exit codes | Follows. |
| 34 | Variables start with the program's name | It reads no variables. (`BDD_BIN` and its like are read by this repository's own test driver.) |
| 35 | Flag, then variable, then project config | Nothing is set twice: a setting is the folder's or a flag's. |
| 36 | No network check in CI | Follows: it never uses the network. |
| 37 | Ask only on a terminal, with a flag for each | It asks nothing. |
| 38 | Project settings in a file under version control | No settings file: the folder's layout is the setting, and flags are in the project's scripts. |
| 39, 40, 41 | Entry points for other programs | None. |
| 42 | Breaking changes together | Follows, in a minor release before 1.0. |
| 43 | No compatibility code | Follows: the older library entries stay until their callers have moved. |

## Where it does not follow the rules yet

| Rule | What it does now | Why |
|---|---|---|
| 12 | No suggestion for a mistyped command or flag. | Not built: there are few, and help lists them. |
| 23 | `-` is not stdin or stdout. | The result is a test file that has to lie in the package, and problems name their input by path and line, so nothing is piped. |
| 25 | `--program` and a package's name are not checked. | They are Blood code. The generator reads Blood as text and does not parse it; the compiler refuses the file if they are wrong. |
| 29, 31 | A crash exits 101, not 100, and prints no object. | A Blood program cannot catch a trap. |
| 29 | An interrupt prints no object. | No signal handler is installed: each test file is replaced whole. |
| Shell completion | No `completion <shell>` command. | Not built. |
