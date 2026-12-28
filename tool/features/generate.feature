Feature: Generating tests from feature files

  Background:
    Given the usual steps file
    And the file "features/a.feature" holds:
      """
      Feature: Counting

        @ID-ADD-01 @Smoke
        Scenario: Adding
          Given a count of 1
          When I add 2
          Then the count is 3
      """

  @ID-GEN-01 @smoke
  Scenario: A scenario becomes one test for each driver
    When I generate
    Then it succeeds
    And the generated file contains:
      | line                                                               |
      | @tag("id-add-01", "smoke", "in-process")                           |
      | test "ID-ADD-01 Adding [in-process]" {                             |
      | @tag("id-add-01", "smoke", "binary")                               |
      | test "ID-ADD-01 Adding [binary]" {                                 |
      | fn sc_id_add_01(mut bdd_at: str) fails { bdd.Failed } {            |

  @ID-GEN-02
  Scenario: The project chooses the namespace and the program entry
    When I generate
    Then the generated file contains:
      | line                                 |
      | namespace demo                       |
      | if false { let _ = app.entry() }     |

  @ID-GEN-03
  Scenario: A driver's lines are written around the scenario in order
    When I generate
    Then the generated file contains, in this order:
      | line                              |
      | test "ID-ADD-01 Adding [binary]"  |
      | provide { std.sys.Host } {        |
      | let port: u64 = free_port()       |
      | defer stop(port)                  |
      | provide { Real(port) } {          |
      | if false { let _ = app.entry() }  |
      | try { sc_id_add_01(mut bdd_at)? } |
      | std.test.assert_msg(bdd_failure.is_empty(), bdd_failure) |

  @ID-GEN-04
  Scenario: Every example row has its own tag
    Given the file "features/b.feature" holds:
      """
      Feature: Rows

        @ID-ADD-02
        Scenario Outline: Adding <n>
          Given a count of 0
          When I add <n>
          Then the count is <n>

          Examples:
            | n |
            | 4 |
            | 5 |
      """
    When I generate
    Then the generated file contains:
      | line                                                    |
      | @tag("id-add-02", "id-add-02-r1", "in-process")         |
      | @tag("id-add-02", "id-add-02-r2", "binary")             |
      | test "ID-ADD-02-r2 Adding 5 [binary]" {                 |

  @ID-GEN-05
  Scenario: A step that fails can clean up, because its failure is returned
    When I generate
    Then the generated file contains:
      | line                                                      |
      | bdd_failure = "$bdd_at: $msg"                             |
      | bdd_at = "features/a.feature:7: the count is 3"           |
      | is_count(3)?                                              |

  @ID-GEN-06
  Scenario: A table and a doc string are passed to the step
    Given the file "features/b.feature" holds:
      """
      Feature: Arguments

        @ID-ADD-03
        Scenario: A table
          Given the counts:
            | a | 1 |
      """
    When I generate
    Then the generated file contains:
      | line                                        |
      | counts([["a", "1"]])                        |

  @ID-GEN-07
  Scenario Outline: What cannot be generated is refused, and nothing is written
    Given the file "features/b.feature" holds the case "<case>"
    When I generate
    Then it is refused
    And it says "<message>"
    And there is no generated file

    Examples:
      | case            | message                                                  |
      | unknown step    | features/b.feature:4: no step matches: I fly             |
      | two steps       | features/b.feature:4: 2 steps match: I add 7             |
      | no row          | features/b.feature:3: an outline with no example row     |
      | no steps        | features/b.feature:3: a scenario with no steps           |
      | same id         | ID-ADD-01 is used twice                                  |
      | not gherkin     | features/b.feature:1: expected:                          |
      | missing table   | needs a table or a doc string                            |
      | extra table     | takes no table or doc string                             |

  @ID-GEN-08
  Scenario Outline: A steps file that cannot work is refused
    Given the file "steps_tests.blood" holds the case "<case>"
    When I generate
    Then it is refused
    And it says "<message>"

    Examples:
      | case           | message                                   |
      | one driver             | no steps file has a // @driver binary     |
      | assert in step         | assert ends the test without clean-up     |

  @ID-GEN-09
  Scenario: A generated file that is current passes the check
    Given I have generated
    When I check
    Then it succeeds

  @ID-GEN-10
  Scenario: A generated file that is stale fails the check and is left alone
    Given I have generated
    And the file "features/a.feature" holds:
      """
      Feature: Counting

        @ID-ADD-01
        Scenario: Adding
          Given a count of 1
          When I add 3
          Then the count is 4
      """
    When I check
    Then it is refused
    And it says "out_tests.blood is stale"
    And the generated file contains:
      | line     |
      | add(2)   |

  @ID-GEN-11
  Scenario: A check before anything was generated fails
    When I check
    Then it is refused
    And it says "is stale"
    And there is no generated file

  @ID-GEN-12
  Scenario: Flags that are missing are a usage error
    When I run the generator with no program
    Then the exit status is 80
    And it says "usage:"

  @ID-GEN-13
  Scenario Outline: A project that runs one driver gets one test for each scenario
    Given the file "steps_tests.blood" holds the case "<case>"
    When I generate running only "<driver>"
    Then it succeeds
    And the generated file contains:
      | line                                   |
      | test "ID-ADD-01 Adding [<driver>]" {   |
    And the generated file does not contain "[<other>]"

    Examples:
      | case              | driver     | other      |
      | both blocks       | in-process | binary     |
      | both blocks       | binary     | in-process |
      | one driver        | in-process | binary     |
      | binary block only | binary     | in-process |

  @ID-GEN-14
  Scenario: The check agrees with a project that runs one driver
    When I generate running only "in-process"
    And I check running only "in-process"
    Then it succeeds
    When I check
    Then it is refused
    And it says "is stale"

  @ID-GEN-15
  Scenario Outline: A tagged scenario gets one test and its neighbour two
    Given the file "features/b.feature" holds:
      """
      Feature: One way

        @ID-ONE-01 @only-<driver>
        Scenario: Alone
          Given a count of 1

        @ID-TWO-01
        Scenario: Both
          Given a count of 2
      """
    When I generate
    Then it succeeds
    And the generated file contains:
      | line                                  |
      | test "ID-ONE-01 Alone [<driver>]" {   |
      | test "ID-TWO-01 Both [in-process]" {  |
      | test "ID-TWO-01 Both [binary]" {      |
    And the generated file does not contain "ID-ONE-01 Alone [<other>]"

    Examples:
      | driver     | other      |
      | in-process | binary     |
      | binary     | in-process |

  @ID-GEN-16
  Scenario Outline: A scenario that would run under no driver is refused
    Given the file "features/b.feature" holds:
      """
      Feature: Nowhere

        <tags>
        Scenario: s
          Given a count of 1
      """
    When I generate <how>
    Then it is refused
    And it says "features/b.feature:4: no driver is left to run it"
    And there is no generated file

    Examples:
      | how                       | tags                          |
      | with both drivers         | @only-in-process @only-binary |
      | running only "in-process" | @only-binary                  |

  @ID-GEN-17
  Scenario Outline: A project that runs one driver needs no program entry
    When I generate running only "<driver>" with no program entry
    Then it succeeds
    And the generated file does not contain "if false"
    When I check running only "<driver>" with no program entry
    Then it succeeds

    Examples:
      | driver     |
      | in-process |
      | binary     |

  @ID-GEN-18
  Scenario: A project that runs both drivers still needs its program entry
    When I generate with no program entry
    Then the exit status is 80
    And it says "usage:"
    And there is no generated file

  @ID-GEN-19
  Scenario Outline: A steps file that still says // @only is told where the setting went
    Given the file "steps_tests.blood" holds the case "<case>"
    When <when>
    Then it is refused
    And it says "steps_tests.blood:26: // @only is gone: set only: .InProcess or .Binary in bdd.Project, or pass --only in-process or --only binary"
    And there is no generated file

    Examples:
      | case                 | when                             |
      | old only             | I generate                       |
      | old only, one driver | I generate                       |
      | old only, one driver | I generate with no program entry |
      | old only             | I check with no program entry    |

  @ID-GEN-20
  Scenario: A driver that does not exist is a usage error
    When I generate running only "e2e"
    Then the exit status is 80
    And it says "usage:"
    And there is no generated file

  @ID-GEN-22
  Scenario: A step in another namespace may write a short name in its needs row
    Given the file "steps_tests.blood" holds:
      """
      // @driver in-process
      // provide { drive.Fake }
      // @end
      // @driver binary
      // provide { drive.Real }
      // @end
      namespace drive

      /// @step a count of {int}
      pub fn count(n: u64) needs { Notes, std.sys.Fs } {}

      /// @step I add {int}
      pub fn add(n: u64) needs { drive.Notes, Tally<u64>, other.Log } {}

      namespace demo

      /// @step the count is {int}
      pub fn is_count(n: u64) needs { Clock } {}
      """
    When I generate
    Then it succeeds
    And the generated file contains:
      | line                                                                                        |
      | fn sc_id_add_01(mut bdd_at: str) needs { drive.Notes, std.sys.Fs, drive.Tally<u64>, other.Log, Clock } |

  @ID-GEN-23
  Scenario Outline: A step that only its inner double quotes stop from matching says to use single quotes
    Given the file "features/b.feature" holds the case "<case>"
    When I generate
    Then the exit status is <status>
    And it says '<says>'
    And it does not say "<never>"

    Examples:
      | case                  | status | says                                                                                  | never            |
      | quoted inner          | 1      | features/b.feature:4: no step matches: I greet "say "hi" now" (a value in double quotes cannot hold a double quote: put single quotes around it) | no such text |
      | quoted single         | 0      |                                                                                       | no step matches  |
      | quoted unknown        | 1      | features/b.feature:4: no step matches: I shout "say "hi" now"                         | single quotes    |
      | quoted both kinds     | 1      | features/b.feature:4: no step matches: I greet "the "best" of Jo                      | single quotes    |
      | quoted then literal   | 1      | features/b.feature:4: no step matches: I write "say "hi" in English" in "notes" (a value in double quotes cannot hold a double quote: put single quotes around it) | no such text |
      | quoted literal single | 0      |                                                                                       | no step matches  |

  @ID-GEN-24
  Scenario: Only a project that sets a record folder gets tests that record
    When I generate
    Then the generated file does not contain "bdd.Record"
    When I generate recording to "rec"
    Then it succeeds
    And the generated file contains, in this order:
      | line                                                                                 |
      | bdd.Record.begin()                                                                   |
      | bdd.Record.passed()                                                                  |
      | provide { bdd.recorder.Recorder("rec", "id_add_01.in-process") } {                            |
      | bdd.Record.failed(bdd_failure)                                                       |
      | let bdd_unrecorded: str = bdd.Record.finish()                                        |
      | provide { bdd.recorder.Recorder("rec", "id_add_01.binary") } {                                |

  @ID-GEN-29
  Scenario: An @after-step function is called after every step, and while a failed step unwinds
    When I generate
    Then the generated file does not contain "bdd_after"
    And the generated file does not contain "bdd_hook"
    Given the file "steps_tests.blood" holds:
      """
      // @driver in-process
      // provide { Fake }
      // @end
      // @driver binary
      // provide { Real }
      // @end
      namespace demo

      /// @step a count of {int}
      pub fn count_of(n: u64) {}

      /// @step I add {int}
      pub fn add(n: u64) {}

      /// @step the count is {int}
      pub fn is_count(n: u64) fails { bdd.Failed } {}

      /// @after-step
      pub fn shot() needs { Shots, bdd.Record } fails { bdd.Failed } {}
      """
    When I generate
    Then it succeeds
    And the generated file contains, in this order:
      | line                                                                                                  |
      | fn bdd_after_passed() needs { Shots, bdd.Record } fails { bdd.Failed } {                              |
      | bdd.Failed { msg } => { fail bdd.Failed { msg: "after-step hook: $msg" } }                            |
      | fn bdd_after_failed(mut bdd_hook: str) needs { Shots, bdd.Record } {                                  |
      | fn sc_id_add_01(mut bdd_at: str, mut bdd_hook: str) needs { Shots, bdd.Record } fails { bdd.Failed } { |
      | count_of(1)                                                                                           |
      | bdd_after_passed()?                                                                                   |
      | add(2)                                                                                                |
      | bdd_after_passed()?                                                                                   |
      | errdefer bdd_after_failed(mut bdd_hook)                                                               |
      | is_count(3)?                                                                                          |
      | bdd_after_passed()?                                                                                   |
      | provide { bdd.NoRecord } {                                                                            |
      | try { sc_id_add_01(mut bdd_at, mut bdd_hook)? } catch {                                               |
      | if !bdd_hook.is_empty() { bdd_failure = "$bdd_failure; $bdd_hook" }                                   |
    When I generate recording to "rec"
    Then the generated file contains, in this order:
      | line                 |
      | bdd.Record.begin()   |
      | count_of(1)          |
      | bdd_after_passed()?  |
      | bdd.Record.passed()  |

  @ID-GEN-30
  Scenario: A hook may live in another namespace and fail with something other than bdd.Failed
    Given the file "hook_tests.blood" holds:
      """
      namespace shots

      /// @after-step
      pub fn take() needs { Screen } fails { std.sys.IoError } {}
      """
    When I generate with the arguments "--steps hook_tests.blood" added
    Then it succeeds
    And the generated file contains:
      | line                                                                                 |
      | fn bdd_after_passed() needs { shots.Screen } fails { std.sys.IoError } {             |
      | shots.take()?                                                                        |
      | _ => { bdd_hook = "after-step hook: failed, and not with bdd.Failed" }               |

  @ID-GEN-31
  Scenario: A project has one @after-step function
    Given the file "hook_tests.blood" holds:
      """
      namespace demo

      /// @after-step
      pub fn one() {}

      /// @after-step
      pub fn two() {}
      """
    When I generate with the arguments "--steps hook_tests.blood" added
    Then it is refused
    And it says "hook_tests.blood:6: a second @after-step"
    And there is no generated file

  @ID-GEN-32
  Scenario: An @after-step with no function under it is refused
    Given the file "hook_tests.blood" holds:
      """
      namespace demo

      /// @after-step
      """
    When I generate with the arguments "--steps hook_tests.blood" added
    Then it is refused
    And it says "no pub fn under @after-step"

  @ID-GEN-25
  Scenario: A record tells a failed step from one that never ran, and holds what was attached
    Given the file "rec/parts/id_add_01.in-process" holds:
      """
      start 1000000000
      begin 0 1100000000
      passed 0 1200000000
      begin 1 1300000000
      attach 1 1350000000 c2hvdC5wbmc= aW1hZ2UvcG5n iVBORw0KGgo=
      failed 1 1400000000 Ym9vbQ==
      finish 1500000000
      """
    When I collect the record in "rec"
    Then it succeeds
    And there is no file "rec/parts/id_add_01.in-process"
    And the file "rec/record.ndjson" has:
      | line                                                                                                                   |
      | "uri":"in-process/features/a.feature","data":                                                                          |
      | "name":"@in-process"                                                                                                   |
      | "testStepId":"in-process:ID-ADD-01:0","testStepResult":{"status":"PASSED","duration":{"seconds":0,"nanos":100000000}}  |
      | "fileName":"shot.png","mediaType":"image/png","contentEncoding":"BASE64","body":"iVBORw0KGgo="                         |
      | "testStepId":"in-process:ID-ADD-01:1","testStepResult":{"status":"FAILED","message":"boom"                             |
      | "testStepId":"in-process:ID-ADD-01:2","testStepResult":{"status":"SKIPPED"                                             |
      | "success":false                                                                                                        |
    And the file "rec/record.ndjson" does not have "binary/features"
    And the file "rec/record.ndjson" does not have "hookId"

  @ID-GEN-26
  Scenario: A test that ended early with no failed step says so in the record
    Given the file "rec/parts/id_add_01.binary" holds:
      """
      start 1000000000
      """
    When I collect the record in "rec"
    Then it succeeds
    And the file "rec/record.ndjson" has:
      | line                                                                    |
      | "testStepId":"binary:ID-ADD-01:0","testStepResult":{"status":"SKIPPED"  |
      | "hookId":"driver"                                                       |
      | a driver's set-up or clean-up failed                                    |
      | "success":false                                                         |

  @ID-GEN-27
  Scenario: There is nothing to collect without a record folder or a recorded run
    When I collect with no record folder
    Then the exit status is 80
    And it says "--record is missing"
    When I collect the record in "rec"
    Then the exit status is 82
    And it says "nothing was recorded in rec"

  @ID-GEN-28
  Scenario: Collecting removes the parts it read and leaves every other file
    Given the file "parts/notes.txt" holds:
      """
      keep me
      """
    And the file "parts/id_add_01.in-process" holds:
      """
      start 1000000000
      finish 1500000000
      """
    When I collect the record in "."
    Then it succeeds
    And there is no file "parts/id_add_01.in-process"
    And the file "parts/notes.txt" has:
      | line    |
      | keep me |

  @ID-GEN-50
  Scenario: Projects that share record folders each get a record of their own
    Given the file "bdd-record.shared" holds:
      """
      shared
      """
    And the file "rec/newest-run" holds:
      """
      7-100
      """
    And the file "rec/parts/demo.id_add_01.in-process" holds:
      """
      start 1000000000 7-100
      finish 1500000000
      """
    And the file "rec/parts/other.id_add_01.binary" holds:
      """
      start 1100000000 7-100
      finish 1600000000
      """
    When I collect the record in "rec"
    Then it succeeds
    When I collect the record in "rec" for the namespace "other"
    Then it succeeds
    And the file "rec/demo/record.ndjson" has:
      | line                                  |
      | "uri":"in-process/features/a.feature" |
    And the file "rec/demo/record.ndjson" does not have "binary/features"
    And the file "rec/other/record.ndjson" has:
      | line                              |
      | "uri":"binary/features/a.feature" |
    And there is no file "rec/record.ndjson"


  @ID-GEN-51
  Scenario: A shared folder records only the newest run, collecting the project that ran first
    Given the file "bdd-record.shared" holds:
      """
      shared
      """
    And the file "rec/newest-run" holds:
      """
      8-200
      """
    And the file "rec/parts/demo.id_add_01.in-process" holds:
      """
      start 1000000000 7-100
      finish 1500000000
      """
    And the file "rec/parts/demo.id_add_01.binary" holds:
      """
      start 9000000000 8-200
      finish 9500000000
      """
    And the file "rec/parts/other.id_add_01.binary" holds:
      """
      start 1100000000 7-100
      finish 1600000000
      """
    And the file "rec/other/record.ndjson" holds:
      """
      an earlier run
      """
    And the file "rec/other/from-run" holds:
      """
      7-100
      """
    When I collect the record in "rec"
    Then it succeeds
    And the file "rec/demo/record.ndjson" has:
      | line                              |
      | "uri":"binary/features/a.feature" |
    And the file "rec/demo/record.ndjson" does not have "in-process/features"
    When I collect the record in "rec" for the namespace "other"
    Then the exit status is 82
    And there is no file "rec/other/record.ndjson"
    And there is no file "rec/parts/other.id_add_01.binary"
    When I collect the record in "rec"
    Then the exit status is 82
    And the file "rec/demo/record.ndjson" has:
      | line                              |
      | "uri":"binary/features/a.feature" |
    And there is no file "rec/record.ndjson"


  @ID-GEN-52
  Scenario: A shared folder records only the newest run, collecting the project that did not run first
    Given the file "bdd-record.shared" holds:
      """
      shared
      """
    And the file "rec/newest-run" holds:
      """
      8-200
      """
    And the file "rec/parts/demo.id_add_01.in-process" holds:
      """
      start 1000000000 7-100
      finish 1500000000
      """
    And the file "rec/parts/demo.id_add_01.binary" holds:
      """
      start 9000000000 8-200
      finish 9500000000
      """
    And the file "rec/parts/other.id_add_01.binary" holds:
      """
      start 1100000000 7-100
      finish 1600000000
      """
    And the file "rec/other/record.ndjson" holds:
      """
      an earlier run
      """
    And the file "rec/other/from-run" holds:
      """
      7-100
      """
    When I collect the record in "rec" for the namespace "other"
    Then the exit status is 82
    And there is no file "rec/other/record.ndjson"
    And there is no file "rec/parts/other.id_add_01.binary"
    When I collect the record in "rec"
    Then it succeeds
    And the file "rec/demo/record.ndjson" has:
      | line                              |
      | "uri":"binary/features/a.feature" |
    And the file "rec/demo/record.ndjson" does not have "in-process/features"
    When I collect the record in "rec"
    Then the exit status is 82
    And the file "rec/demo/record.ndjson" has:
      | line                              |
      | "uri":"binary/features/a.feature" |
    And there is no file "rec/record.ndjson"


  @ID-GEN-53
  Scenario: A project of its own records everything since the last collect
    Given the file "rec/parts/id_add_01.in-process" holds:
      """
      start 1000000000
      finish 1500000000
      """
    And the file "rec/parts/id_add_01.binary" holds:
      """
      start 9000000000
      finish 9500000000
      """
    When I collect the record in "rec"
    Then it succeeds
    And the file "rec/record.ndjson" has:
      | line                                  |
      | "uri":"in-process/features/a.feature" |
      | "uri":"binary/features/a.feature"     |
    And there is no file "rec/demo/record.ndjson"


  @ID-GEN-54
  Scenario: Sharing record folders names the parts by namespace
    Given the file "bdd-record.shared" holds:
      """
      shared
      """
    When I generate recording to "rec"
    Then it succeeds
    And the generated file contains:
      | line                                                                           |
      | provide { bdd.recorder.Recorder("rec", "demo.id_add_01.binary") } {                 |
