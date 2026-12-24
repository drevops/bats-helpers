#!/usr/bin/env bats
#
# Tests for number assertions.
#

load _test_helper

@test "assert_number_greater_than" {
  assert_number_greater_than 6 5
  assert_number_greater_than 10 9
  assert_number_greater_than 1.5 1.45
  assert_number_greater_than -1 -2
  assert_number_greater_than 0.1 -0.1
  assert_number_greater_than 09 08

  assert_assertion_fails_with_title "Number is not greater than the bound" assert_number_greater_than 5 5
  assert_assertion_fails_with_title "Number is not greater than the bound" assert_number_greater_than 1.50 1.5

  run assert_number_greater_than -2.5 -1.25
  assert_failure
  assert_output_contains_case "-- Number is not greater than the bound --"
  assert_output_contains_case "number : -2.5"
  assert_output_contains_case "bound  : -1.25"
}

@test "assert_number_greater_than_or_equal" {
  assert_number_greater_than_or_equal 6 5
  assert_number_greater_than_or_equal 1.5 1.50
  assert_number_greater_than_or_equal 0 -0
  assert_number_greater_than_or_equal 8 08

  run assert_number_greater_than_or_equal 4.99 5
  assert_failure
  assert_output_contains_case "-- Number is not greater than or equal to the bound --"
  assert_output_contains_case "number : 4.99"
  assert_output_contains_case "bound  : 5"
}

@test "assert_number_less_than" {
  assert_number_less_than 9 10
  assert_number_less_than 1.45 1.5
  assert_number_less_than -2 -1
  assert_number_less_than -0.1 0
  assert_number_less_than 08 9

  assert_assertion_fails_with_title "Number is not less than the bound" assert_number_less_than 1.5 1.50

  run assert_number_less_than 6 5
  assert_failure
  assert_output_contains_case "-- Number is not less than the bound --"
  assert_output_contains_case "number : 6"
  assert_output_contains_case "bound  : 5"
}

@test "assert_number_less_than_or_equal" {
  assert_number_less_than_or_equal 5 6
  assert_number_less_than_or_equal 1.50 1.5
  assert_number_less_than_or_equal -0 0

  run assert_number_less_than_or_equal 5.01 5
  assert_failure
  assert_output_contains_case "-- Number is not less than or equal to the bound --"
  assert_output_contains_case "number : 5.01"
  assert_output_contains_case "bound  : 5"
}

@test "assert_number_between" {
  assert_number_between 5 1 10
  assert_number_between 1 1 10
  assert_number_between 10.0 1 10
  assert_number_between -1.5 -2 -1
  assert_number_between 3 3 3.0

  run assert_number_between 0.9 1 10
  assert_failure
  assert_output_contains_case "-- Number is less than the minimum --"
  assert_output_contains_case "number  : 0.9"
  assert_output_contains_case "minimum : 1"
  assert_output_contains_case "maximum : 10"

  run assert_number_between 10.1 1 10
  assert_failure
  assert_output_contains_case "-- Number is greater than the maximum --"
  assert_output_contains_case "number  : 10.1"
  assert_output_contains_case "maximum : 10"

  run assert_number_between 5 10 1
  assert_failure
  assert_output_contains_case "Minimum '10' is greater than maximum '1'."
}

@test "assert_number_within" {
  assert_number_within 0.334 0.33 0.01
  assert_number_within 0.3 0.1 0.2
  assert_number_within 0.1 0.3 0.2
  assert_number_within -1 1 2
  assert_number_within 1 -1 2
  assert_number_within 1.50 1.5 0

  assert_assertion_fails_with_title "Number is not within the tolerance of the expected number" assert_number_within 1 -1 1.99
  assert_assertion_fails_with_title "Number is not within the tolerance of the expected number" assert_number_within 1.4 1.5 0

  run assert_number_within 0.35 0.33 0.01
  assert_failure
  assert_output_contains_case "-- Number is not within the tolerance of the expected number --"
  assert_output_contains_case "expected  : 0.33"
  assert_output_contains_case "actual    : 0.35"
  assert_output_contains_case "tolerance : 0.01"

  run assert_number_within 1 1 -0.1
  assert_failure
  assert_output_contains_case "Tolerance '-0.1' is negative."
}

@test "Number assertions accept every form of a decimal number" {
  assert_number_within .5 0.5 0
  assert_number_within -.5 -0.5 0
  assert_number_within +5 5 0
  assert_number_within 0010.0100 10.01 0
  assert_number_within "       3" "3 " 0
}

@test "Number assertions compare numbers of any length without rounding" {
  assert_number_greater_than 9223372036854775808 9223372036854775807
  assert_number_less_than -9223372036854775809 -9223372036854775808
  assert_number_greater_than 0.1000000000000000000000000000000000001 0.1
  assert_number_less_than 0.9999999999999999999999999999999999999 1
  assert_number_greater_than 1 0.9999999999999999999999999999999999999
  assert_number_less_than 999999999999999 1000000000000000
  assert_number_greater_than 1000000000000000.000000000000001 1000000000000000

  # Adding every chunk of this number overflows a 64-bit integer.
  assert_number_greater_than 9223372036854775808000000000000000 1

  assert_number_within 100000000000000000000000000000.1 100000000000000000000000000000.3 0.2

  run assert_number_within 100000000000000000000000000000.1 100000000000000000000000000000.3 0.1999999999999999999
  assert_failure
}

@test "A value that is not a number is an error" {
  local value
  for value in '' ' ' '-' '+' '.' '5.' '--5' '5-' '1 2' '1.2.3' '1,5' '1e3' '0x10' 'NaN' 'abc' $'1\n2' '٣'; do
    run assert_number_greater_than "${value}" 0
    assert_failure
    assert_output_contains_case "Value '${value}' is not a decimal number."
    assert_output_not_contains_case "-- Number is"
  done

  assert_assertion_fails_contains_case "Bound 'abc' is not a decimal number." assert_number_less_than 1 abc
  assert_assertion_fails_contains_case "Value 'abc' is not a decimal number." assert_number_between abc 1 2
  assert_assertion_fails_contains_case "Minimum 'abc' is not a decimal number." assert_number_between 1 abc 2
  assert_assertion_fails_contains_case "Maximum 'abc' is not a decimal number." assert_number_between 1 1 abc
  assert_assertion_fails_contains_case "Value 'abc' is not a decimal number." assert_number_within abc 1 2
  assert_assertion_fails_contains_case "Expected value 'abc' is not a decimal number." assert_number_within 1 abc 2
  assert_assertion_fails_contains_case "Tolerance 'abc' is not a decimal number." assert_number_within 1 1 abc
}

@test "A value is never evaluated as an arithmetic expression" {
  # shellcheck disable=SC2016 # The expression must reach the assertion as text.
  run assert_number_greater_than 'a[$(touch "${BATS_TEST_TMPDIR}/evaluated")]' 0
  assert_failure
  assert_output_contains_case "is not a decimal number."
  assert_file_not_exists "${BATS_TEST_TMPDIR}/evaluated"
}

@test "Number assertions require their arguments" {
  local assertion
  for assertion in greater_than greater_than_or_equal less_than less_than_or_equal; do
    run "assert_number_${assertion}" 1
    assert_failure
    assert_output_contains_case "A number and a bound are required."

    run "assert_number_${assertion}" 1 2 3
    assert_failure
    assert_output_contains_case "A number and a bound are required."
  done

  run assert_number_between 1 2
  assert_failure
  assert_output_contains_case "A number, a minimum and a maximum are required."

  run assert_number_within 1 2
  assert_failure
  assert_output_contains_case "A number, an expected number and a tolerance are required."
}

@test "Number assertions do not depend on the decimal separator of the locale" {
  # A machine without the locale keeps the current one, and Bash warns.
  { export LC_ALL=de_DE.UTF-8; } 2>/dev/null

  assert_number_greater_than 1.5 1.45
  assert_number_within 0.3 0.1 0.2

  assert_assertion_fails_contains_case "Value '1,5' is not a decimal number." assert_number_greater_than 1,5 1
}

@test "Number assertions run inside the mock sandbox" {
  mock_sandbox_enable

  assert_number_between 1.5 1 2
  assert_number_within 0.3 0.1 0.2
}

@test "Number assertions trace each conditional on one line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  trace_run "${trace}" assert_number_greater_than $'1\n2' 0

  assert_trace_single_line "${trace}" "_number_normalize"
}
