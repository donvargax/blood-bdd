#!/bin/sh
# Everything this example shows, run from a copy of the repository in a new temporary folder:
# the generated file is current; every scenario passes both ways; one row can be picked; a fault
# in the wiring fails only the built program's tests; and a step that fails on purpose still runs
# each driver's clean-up, stopping a child process; a recorded run tells a failed step from one
# that never ran and holds a picture; an @after-step hook runs after every step, failed
# ones too, and its own failure is reported; and a server started by a Given step is gone
# after a pass, after a failed step and after it exits by itself. Exits 1 if any of that is not so.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/repo" "$work/bin" "$work/seen"
(cd "$repo" && cp -r workspace.blood package.lock gherkin exitcode bdd child recorder tool conformance example greeter greetergen testdata "$work/repo/")
git init -q "$work/repo" # Blood keeps its cache outside the checkout it works in.
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$work/cache}"
cd "$work/repo/example"
blood pkg fetch >/dev/null # the property test uses Blood's verify package

failures=0
expect() { # expect WHAT ACTUAL WANTED
    if [ "$2" = "$3" ]; then echo "ok   $1: $2"; else echo "FAIL $1: $2, wanted $3"; failures=$((failures + 1)); fi
}
last() { tail -n 1 "$work/$1.log"; }
counts() { last "$1" | grep -o "$2=[0-9]*"; }
test_with() { # test_with LOG BINARY ARGS...
    log=$1 bin=$2
    shift 2
    CART_BIN="$bin" blood test "$@" >"$work/$log.log" 2>&1 && return 0 || return $?
}

blood run cart.gen.main -- --check && rc=0 || rc=$?
expect "generated file is current" "$rc" 0
blood build cart.main -o "$work/bin/cart" >/dev/null
blood build cart.broken.main -o "$work/bin/cart-broken" >/dev/null

test_with all "$work/bin/cart" . || true
expect "every scenario, both ways, and the property" "$(counts all passed)" passed=23
test_with row "$work/bin/cart" --tag id-cart-03-r2 || true
expect "one example row, both drivers" "$(counts row passed)" passed=2

test_with broken "$work/bin/cart-broken" . || true
expect "broken wiring: failing in-process tests" "$(grep -c 'assert failed.*\[in-process\]' "$work/broken.log" || true)" 0
expect "broken wiring: failing binary tests" "$(grep -c 'assert failed.*\[binary\]' "$work/broken.log" || true)" 7

echo "== a record of a run"
mkdir "$work/keep"
cp gen.blood package.blood features/cart.feature "$work/keep/"
sed -i 's|^        program: "main()".clone(),$|&\n        record: "record".clone(),|' gen.blood
sed -i 's|test_caps: \[.Process\]|test_caps: [.Process, .Clock]|' package.blood
sed -i 's|^    test_deps: \[|&Dep { name: "bdd.recorder", caps: [.Fs, .Clock, .Stdio] }, |' package.blood
cat >>features/cart.feature <<'FEATURE'

  @ID-DEMO-00
  Scenario: The second step here is wrong
    When I run "add apple 1"
    Then the exit code is 9
    And stdout is "added 1 apple"
FEATURE
blood run cart.gen.main
test_with record "$work/bin/cart" --tag id-demo-00,id-cart-02 || true
blood run cart.collect.main
# How often TEXT is in the record.
recorded() { grep -o "$1" record/record.ndjson | wc -l | tr -d ' '; }
expect "scenarios run, both drivers" "$(recorded '"testCaseFinished"')" 4
expect "failed steps" "$(recorded '"status":"FAILED"')" 2
expect "steps that never ran" "$(recorded '"status":"SKIPPED"')" 2
expect "pictures attached" "$(recorded '"mediaType":"image/svg+xml"')" 2
expect "the feature once for each driver" "$(recorded '"uri":"[a-z-]*/features/cart.feature","data"')" 2
expect "parts left after collecting" "$(ls record/parts 2>/dev/null | wc -l | tr -d ' ')" 0
cp "$work/keep/gen.blood" "$work/keep/package.blood" .
cp "$work/keep/cart.feature" features/
blood run cart.gen.main

echo "== an @after-step hook"
cp steps_tests.blood "$work/keep/"
sed -i 's|^        program: "main()".clone(),$|&\n        record: "record".clone(),|' gen.blood
sed -i 's|test_caps: \[.Process\]|test_caps: [.Process, .Clock]|' package.blood
sed -i 's|^    test_deps: \[|&Dep { name: "bdd.recorder", caps: [.Fs, .Clock, .Stdio] }, |' package.blood
# The hook attaches what the program printed after every step; no step function calls it. It fails
# once `boom.txt` is there. The last step traps, which ends the test where it stands.
cat >>steps_tests.blood <<'STEPS'

/// @after-step
pub fn screen_after_step() needs { Driver, bdd.Record } fails { bdd.Failed } {
    bdd.Record.attach("screen.txt", "text/x.screen", std.bytes.of_str(Driver.out()).view_of())
    bdd.check(!Driver.has_file("boom.txt"), "the hook cannot see the screen")?
}

/// @step the hook is about to break
pub fn hook_about_to_break() needs { Driver } {
    Driver.write_file("boom.txt", "boom")
}

/// @step the step and the hook break
pub fn both_break() needs { Driver } fails { bdd.Failed } {
    Driver.write_file("boom.txt", "boom")
    bdd.check(false, "the step is wrong")?
}

/// @step the test traps
pub fn traps() {
    let none: Vec<u64> = Vec.new<u64>()
    let _ = none[1]
}
STEPS
cat >>features/cart.feature <<'FEATURE'

  @ID-HOOK-01
  Scenario: A step that fails
    When I run "add apple 1"
    Then the exit code is 9

  @ID-HOOK-02
  Scenario: A hook that fails
    Given the hook is about to break
    Then there is no file "cart.txt"

  @ID-HOOK-03
  Scenario: A step and the hook both fail
    When the step and the hook break

  @ID-HOOK-04
  Scenario: A trap
    When the test traps
FEATURE
blood run cart.gen.main
mkdir "$work/tmp" # a trap leaves the binary driver's folder behind
TMPDIR="$work/tmp" test_with hook "$work/bin/cart" --tag id-hook-01,id-hook-02,id-hook-03,id-hook-04 || true
blood run cart.collect.main
expect "failed tests" "$(counts hook failed)" failed=8
expect "one attachment after each step that did not trap" "$(recorded '"mediaType":"text/x.screen"')" 16
expect "failed steps" "$(recorded '"status":"FAILED"')" 8
expect "steps that never ran" "$(recorded '"status":"SKIPPED"')" 2
# A message is in the record once for each driver.
expect "a failed hook fails a step that passed" "$(recorded 'the hook is about to break: after-step hook: the hook cannot see the screen')" 2
expect "a failed step keeps its own message first" "$(recorded 'the step is wrong; after-step hook: the hook cannot see the screen')" 2
expect "a trap runs no hook" "$(recorded '"the test ended during this step"')" 2
cp "$work/keep/gen.blood" "$work/keep/package.blood" "$work/keep/steps_tests.blood" .
cp "$work/keep/cart.feature" features/
blood run cart.gen.main

echo "== a step that fails on purpose"
cat >>features/cart.feature <<'FEATURE'

  @ID-DEMO-01
  Scenario: This one is wrong on purpose
    When I run "add apple 1"
    Then the exit code is 9
FEATURE
# Both drivers get a clean-up that leaves a mark; the binary one also starts a child that would
# outlive the test by ten minutes, and stops it.
seen="$work/seen"
# A clean-up written first in a driver, outside every provider, must run too.
sed -i 's|^// @driver in-process$|&\n// defer { let _ = dbg("outermost-in-process") }|' steps_tests.blood
sed -i 's|^// @driver binary$|&\n// defer { let _ = dbg("outermost-binary") }|' steps_tests.blood
sed -i "s|^// provide { std.sys.MemFs, std.sys.Stdio.Capture, InProcess }|// provide { std.sys.Host }\n// defer std.sys.write_text(\"$seen/in-process\".clone(), \"cleaned\")?\n&|" steps_tests.blood
sed -i "s|^// provide { Binary(move dir.clone(), move bin) }|// let sleeper: std.sys.Command = std.sys.command(\"sleep\".clone())\n// sleeper.args.push(\"600\".clone())\n// let child: std.sys.IoChild = std.sys.spawn_io(sleeper, std.sys.SpawnOptions.piped())?\n// let pid: u32 = child.pid()\n// defer std.sys.IoChild.abort(move child)\n// std.sys.write_text(\"$seen/child\".clone(), \"\$pid\".clone())?\n&|" steps_tests.blood
blood run cart.gen.main
test_with fail "$work/bin/cart" --tag id-demo-01 --show-output && rc=0 || rc=$?
expect "the failing scenario fails the run" "$rc" 1
expect "both drivers report it" "$(counts fail failed)" failed=2
grep '^features/' "$work/fail.log" | head -n 1
expect "in-process clean-up ran" "$(cat "$seen/in-process" 2>/dev/null || echo missing)" cleaned
pid=$(cat "$seen/child")
for driver in in-process binary; do
    ran=$(grep -q ": outermost-$driver\$" "$work/fail.log" && echo ran || echo skipped)
    expect "$driver clean-up outside every provider" "$ran" ran
done
expect "child process $pid is gone" "$(kill -0 "$pid" 2>/dev/null && echo running || echo gone)" gone

echo "== a server started by a Given step"
cd "$work/repo"
blood run greetergen.main -- --check && rc=0 || rc=$?
expect "generated server tests are current" "$rc" 0
server="$work/bin/greeter"
blood build greeter.main -o "$server" >/dev/null
# The path is new in this run, so only servers started here can match it.
servers() { pgrep -f "$server --greeting" >/dev/null && echo running || echo gone; }
serve_with() { GREETER_BIN="$server" blood test greeter/scenarios_tests.blood "$@" >"$work/$log.log" 2>&1; }

log=served
serve_with || true
expect "the server's scenarios, both ways" "$(counts served passed)" passed=8
expect "server after a pass" "$(servers)" gone

cat >>greeter/features/greeter.feature <<'FEATURE'

  @ID-DEMO-02
  Scenario: A wrong expectation while the server runs
    Given a server that greets with "hello"
    When the client asks for "/"
    Then the answer is 200 "something else"

  @ID-DEMO-03
  Scenario: Asking a server that has exited
    Given a server that greets with "hello"
    When the client asks for "/quit"
    And the client asks for "/"
FEATURE
blood run greetergen.main
log=wrong
serve_with --tag id-demo-02 && rc=0 || rc=$?
expect "a failed step fails the run" "$rc" 1
expect "both drivers report it" "$(counts wrong failed)" failed=2
grep -m 1 '^greeter/features/' "$work/wrong.log"
expect "server after a failed step" "$(servers)" gone

log=quit
serve_with --tag id-demo-03 && rc=0 || rc=$?
expect "asking a server that has exited fails the run" "$rc" 1
expect "both drivers report it" "$(counts quit failed)" failed=2
grep '^greeter/features/.*exited' "$work/quit.log" | sort -u
status=$(grep -q 'exited with code(3); stderr: greeter: asked to quit' "$work/quit.log" && echo reported || echo missing)
expect "the built server's exit status and stderr are in the message" "$status" reported
expect "server after it exits by itself" "$(servers)" gone

[ "$failures" -eq 0 ] && echo "demo passed" || { echo "demo: $failures expectations failed"; exit 1; }
