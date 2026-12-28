Feature: What a script reads from the generator: the exit code and the problem

  Background:
    Given the usual steps file
    And the file "features/a.feature" holds:
      """
      Feature: Counting

        @ID-ADD-01
        Scenario: Adding
          Given a count of 1
      """

  @ID-CLI-01 @smoke
  Scenario: Success is one object with --json
    When I generate with the arguments "--json" added
    Then the exit status is 0
    And it prints only the line '{"schema":1,"ok":true,"out":"out_tests.blood","mode":"write"}'
    When I generate with the arguments "--check --json" added
    Then the exit status is 0
    And it prints only the line '{"schema":1,"ok":true,"out":"out_tests.blood","mode":"check"}'

  @ID-CLI-02
  Scenario Outline: A refused command line is exit 80 and names what was wrong
    When I generate with the arguments "--json <added>" added
    Then the exit status is 80
    And it prints '"rule":"<rule>"'
    And it prints '"exit":80,"<key>":"<value>"'
    And there is no generated file

    Examples:
      | added         | rule                | key      | value   |
      | --bogus       | flags.unknown       | flag     | --bogus |
      | -x            | flags.unknown       | flag     | -x      |
      | --out         | flags.value-missing | flag     | --out   |
      | --check=yes   | flags.switch-value  | flag     | --check |
      | --check --check | flags.repeated    | flag     | --check |
      | --out=b.blood | flags.repeated      | flag     | --out   |
      | --only e2e    | flags.value-invalid | flag     | --only  |

  @ID-CLI-03
  Scenario Outline: A line that lacks something is exit 80
    When I run the generator with "--json <line>"
    Then the exit status is 80
    And it prints '"rule":"<rule>"'
    And it prints '<subject>'

    Examples:
      | line                                                | rule          | subject            |
      | --out o --namespace n --program p features          | flags.missing | "flag":"--steps"   |
      | --steps s --namespace n --program p features        | flags.missing | "flag":"--out"     |
      | --steps s --out o --program p features              | flags.missing | "flag":"--namespace" |
      | --steps s --out o --namespace n features            | flags.missing | "flag":"--program" |
      | --steps s --out o --namespace n --program p         | args.missing  | "exit":80          |

  @ID-CLI-04
  Scenario: Without --json the problem is for a person, on stderr
    When I generate with the arguments "--bogus" added
    Then the exit status is 80
    And it says "blood-bdd: unknown flag --bogus"
    And it says "blood-bdd: fix: Run with --help for the flags."
    And it says "usage:"
    And it prints nothing

  @ID-CLI-05
  Scenario Outline: Help is on stdout and exit 0, wherever it is asked for
    When I generate with the arguments "<asked>" added
    Then the exit status is 0
    And it prints "Exit codes:"
    And it prints "80   A usage error"
    And it prints "--json"
    And there is no generated file

    Examples:
      | asked          |
      | --help         |
      | --bogus -h     |

  @ID-CLI-06
  Scenario: A flag takes its value after = too, and -- ends the flags
    When I run the generator with "--namespace=demo --program=app.entry() --out=out_tests.blood --steps=steps_tests.blood -- features"
    Then it succeeds

  @ID-CLI-07
  Scenario Outline: What the features or steps cannot make a test of is exit 1
    Given the file "features/b.feature" holds the case "<case>"
    When I generate with the arguments "--json" added
    Then the exit status is 1
    And it prints '"ok":false'
    And it prints '"rule":"<rule>"'
    And it prints '"exit":1,"file":"features/b.feature","line":<line>'

    Examples:
      | case         | rule                | line |
      | unknown step | step.unmatched      | 4    |
      | two steps    | step.ambiguous      | 4    |
      | not gherkin  | feature.not-gherkin | 1    |

  @ID-CLI-08
  Scenario: A stale generated file is exit 1 under --check
    When I generate with the arguments "--check --json" added
    Then the exit status is 1
    And it prints '"rule":"generated.stale"'
    And it prints '"exit":1,"file":"out_tests.blood"'

  @ID-CLI-09
  Scenario Outline: A path that is not there is exit 80
    When I run the generator with "--json --namespace demo --program p --out out_tests.blood --steps <steps> <features>"
    Then the exit status is 80
    And it prints '"rule":"path.unusable"'
    And it prints '"file":"<missing>"'

    Examples:
      | steps            | features      | missing       |
      | none.blood       | features      | none.blood    |
      | steps_tests.blood | none          | none          |
      | steps_tests.blood | none.feature  | none.feature  |

  @ID-CLI-10
  Scenario: A run with several problems exits with the first in the precedence order
    Given the file "features/b.feature" holds the case "unknown step"
    When I run the generator with "--json --namespace demo --program p --out out_tests.blood --steps steps_tests.blood features none.feature"
    Then the exit status is 80
    And it prints '"rule":"path.unusable"'
    And it prints '"rule":"step.unmatched"'

  @ID-CLI-11 @linux
  Scenario: A file the user may not read is a requirement not met, exit 82
    Given the file "denied.blood" may not be read
    When I run the generator with "--json --namespace demo --program p --out out_tests.blood --steps denied.blood features"
    Then the exit status is 82
    And it prints '"rule":"path.denied"'
    And it prints '"exit":82,"file":"denied.blood"'

  @ID-CLI-12 @linux
  Scenario: A failure the generator cannot classify is an internal fault, exit 100
    Given the file "broken.blood" fails as it is read
    When I run the generator with "--json --namespace demo --program p --out out_tests.blood --steps broken.blood features"
    Then the exit status is 100
    And it prints '"rule":"internal"'
    And it prints '"exit":100,"file":"broken.blood"'

  @ID-CLI-15
  Scenario Outline: With --json, help is one object too
    When I generate with the arguments "<asked>" added
    Then the exit status is 0
    And it prints one JSON object
    And it prints '{"schema":1,"ok":true,"help":"usage: '
    And it prints "Exit codes:"

    Examples:
      | asked                    |
      | --help --json            |
      | --json -h                |
      | --bogus --json=yes -h    |

  @ID-CLI-16
  Scenario: Collecting is one object with --json, and so is having nothing to collect
    Given the file "rec/parts/id_add_01.in-process" holds:
      """
      start 1000000000
      finish 1500000000
      """
    When I collect with the arguments "--json" added
    Then the exit status is 0
    And it prints only the line '{"schema":1,"ok":true,"out":"rec/record.ndjson","mode":"collect"}'
    When I collect with the arguments "--json" added
    Then the exit status is 82
    And it prints '"rule":"record.empty"'
    And it prints '"exit":82,"file":"rec"'

  @ID-CLI-17
  Scenario Outline: The generator and the collector refuse each other's flags
    When I <run> with the arguments "--json <added>" added
    Then the exit status is 80
    And it prints '"rule":"flags.unknown"'
    And it prints '"exit":80,"flag":"<added>"'

    Examples:
      | run      | added     |
      | generate | --collect |
      | collect  | --check   |

  @ID-CLI-18
  Scenario: A feature folder may be called collect
    Given the file "collect/a.feature" holds:
      """
      Feature: Named like the entry

        Scenario: s
          Given a count of 1
      """
    When I generate with the arguments "collect" added
    Then the exit status is 0
    And the generated file contains:
      | line                |
      | a-l3 s [binary]     |
