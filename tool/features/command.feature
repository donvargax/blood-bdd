Feature: The blood-bdd command, over package folders

  @ID-CMD-01 @smoke
  Scenario: Several packages in one call, with every setting taken from each folder
    Given the package "a"
    And the package "b"
    When I run blood-bdd "generate --json a b"
    Then the exit status is 0
    And it prints only the line '{"schema":1,"ok":true,"out":["a/scenarios_tests.blood","b/scenarios_tests.blood"],"mode":"write"}'
    And the file "a/scenarios_tests.blood" has:
      | line                        |
      | namespace a                 |
      | a/features/a.feature:5      |
      | if false { let _ = main() } |
    And the file "b/scenarios_tests.blood" has:
      | line        |
      | namespace b |
    When I run blood-bdd "generate --check a b"
    Then it succeeds

  @ID-CMD-02
  Scenario: A refused package leaves every package unwritten
    Given the package "a"
    And the package "b"
    And the file "b/features/b.feature" holds:
      """
      Feature: f

        Scenario: s
          Given I fly
      """
    When I run blood-bdd "generate --json a b"
    Then the exit status is 1
    And it prints '"rule":"step.unmatched"'
    And there is no file "a/scenarios_tests.blood"
    And there is no file "b/scenarios_tests.blood"

  @ID-CMD-03
  Scenario: A steps file from outside the packages serves each of them
    Given the package "a"
    And the package "b"
    And the file "shared_tests.blood" holds:
      """
      namespace shared

      /// @step I share
      pub fn share() {}
      """
    And the file "a/features/shared.feature" holds:
      """
      Feature: f

        Scenario: s
          Given I share
      """
    And the file "b/features/shared.feature" holds:
      """
      Feature: f

        Scenario: s
          Given I share
      """
    When I run blood-bdd "generate --steps shared_tests.blood a b"
    Then it succeeds
    And the file "a/scenarios_tests.blood" has:
      | line           |
      | shared.share() |
    And the file "b/scenarios_tests.blood" has:
      | line           |
      | shared.share() |

  @ID-CMD-04
  Scenario: Collecting skips a package that did not run, and fails when none did
    Given the package "a"
    And the package "b"
    When I run blood-bdd "generate --record rec a b"
    Then it succeeds
    And the file "a/scenarios_tests.blood" has:
      | line                           |
      | bdd.recorder.Recorder("rec/a", |
    Given the file "rec/a/parts/id_add_01.in-process" holds:
      """
      start 1000000000
      finish 1500000000
      """
    When I run blood-bdd "collect --json --record rec a b"
    Then the exit status is 0
    And it prints only the line '{"schema":1,"ok":true,"out":["rec/a/record.ndjson"],"skipped":["b"],"mode":"collect"}'
    When I run blood-bdd "collect --json --record rec a b"
    Then the exit status is 82
    And it prints '"rule":"record.empty"'
    And it prints '"file":"rec/a"'
    And it prints '"file":"rec/b"'

  @ID-CMD-05
  Scenario Outline: A command line the command refuses
    Given the package "a"
    When I run blood-bdd "<line>"
    Then the exit status is <status>
    And it prints '"rule":"<rule>"'
    And there is no file "a/scenarios_tests.blood"

    Examples:
      | line                              | status | rule                |
      | --json genrate a                  | 81     | command.unknown     |
      | collect --json a                  | 80     | flags.missing       |
      | collect --json --check --record r | 80     | flags.unknown       |
      | test --json --check a             | 80     | flags.unknown       |
      | version --json a                  | 80     | args.unexpected     |
      | generate --json nowhere           | 80     | path.unusable       |
      | generate --json --only e2e a      | 80     | flags.value-invalid |

  @ID-CMD-06
  Scenario: Help and the version are on stdout with exit 0
    When I run blood-bdd "--version"
    Then the exit status is 0
    And it prints 'blood-bdd '
    When I run blood-bdd "help collect"
    Then the exit status is 0
    And it prints 'usage: blood-bdd collect --record DIR'
    When I run blood-bdd ""
    Then the exit status is 0
    And it prints 'usage: blood-bdd COMMAND'

  @ID-CMD-07 @only-in-process
  Scenario: test generates, then runs blood test with what follows --
    Given the package "a"
    When I run blood-bdd "test --only in-process a -- --tag id-add-01"
    Then it succeeds
    And blood was run with "test --tag id-add-01"
    And the file "a/scenarios_tests.blood" has:
      | line        |
      | namespace a |

  @ID-CMD-08 @only-in-process
  Scenario Outline: test fails when the tests do, and does not run them for a refused package
    Given the package "a"
    And blood exits <blood>
    When I run blood-bdd "test --json <more> a"
    Then the exit status is <status>
    And it prints '"rule":"<rule>"'

    Examples:
      | blood | more             | status | rule          |
      | 1     | --only=binary    | 1      | tests.failed  |
      | 127   | --only=binary    | 82     | blood.missing |
      | 0     | --steps=no.blood | 80     | path.unusable |
