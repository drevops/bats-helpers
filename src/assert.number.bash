#!/usr/bin/env bash
##
# @file
# Assertions for the numeric value of integers and decimals.
#

##
# Asserts that a number is greater than a bound.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. bound: Number to compare against.
##
assert_number_greater_than() {
  _number_assert_compare "greater than" "1" "$@"
}

##
# Asserts that a number is greater than or equal to a bound.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. bound: Number to compare against.
##
assert_number_greater_than_or_equal() {
  _number_assert_compare "greater than or equal to" "0 1" "$@"
}

##
# Asserts that a number is less than a bound.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. bound: Number to compare against.
##
assert_number_less_than() {
  _number_assert_compare "less than" "-1" "$@"
}

##
# Asserts that a number is less than or equal to a bound.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. bound: Number to compare against.
##
assert_number_less_than_or_equal() {
  _number_assert_compare "less than or equal to" "-1 0" "$@"
}

##
# Asserts that a number is between 2 bounds, inclusive.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. minimum: Lowest accepted number.
#   3. maximum: Highest accepted number.
##
assert_number_between() {
  if [ "$#" -ne 3 ]; then
    flunk "A number, a minimum and a maximum are required."
    return 1
  fi

  local number
  local minimum
  local maximum
  number="$(_number_normalize "Value" "${1}")" || return 1
  minimum="$(_number_normalize "Minimum" "${2}")" || return 1
  maximum="$(_number_normalize "Maximum" "${3}")" || return 1

  if [ "$(_number_compare "${minimum}" "${maximum}")" = "1" ]; then
    flunk "Minimum '${2}' is greater than maximum '${3}'."
    return 1
  fi

  if [ "$(_number_compare "${number}" "${minimum}")" = "-1" ]; then
    format_error "Number is less than the minimum" "number" "${1}" "minimum" "${2}" "maximum" "${3}" | flunk
    return 1
  fi

  if [ "$(_number_compare "${number}" "${maximum}")" = "1" ]; then
    format_error "Number is greater than the maximum" "number" "${1}" "minimum" "${2}" "maximum" "${3}" | flunk
    return 1
  fi
}

##
# Asserts that a number is within a tolerance of an expected number.
#
# Arguments:
#   1. number: Number to check, as '_number_normalize' takes it.
#   2. expected: Expected number.
#   3. tolerance: Largest accepted difference, inclusive. Not negative.
#
# Examples:
#   assert_number_within "${ratio}" 0.33 0.01
##
assert_number_within() {
  if [ "$#" -ne 3 ]; then
    flunk "A number, an expected number and a tolerance are required."
    return 1
  fi

  local number
  local expected
  local tolerance
  number="$(_number_normalize "Value" "${1}")" || return 1
  expected="$(_number_normalize "Expected value" "${2}")" || return 1
  tolerance="$(_number_normalize "Tolerance" "${3}")" || return 1

  if [ "$(_number_compare "${tolerance}" "0.")" = "-1" ]; then
    flunk "Tolerance '${3}' is negative."
    return 1
  fi

  local high="${number}"
  local low="${expected}"

  if [ "$(_number_compare "${number}" "${expected}")" = "-1" ]; then
    high="${expected}"
    low="${number}"
  fi

  # The sum is the distance between the 2 numbers less the tolerance.
  if [ "$(_number_sum_sign "${high}" "$(_number_negate "${low}")" "$(_number_negate "${tolerance}")")" != "1" ]; then
    return 0
  fi

  format_error "Number is not within the tolerance of the expected number" "expected" "${2}" "actual" "${1}" "tolerance" "${3}" | flunk
}

##
## Number processing.
##

##
# Asserts how a number compares with a bound.
#
# Arguments:
#   1. relation: Name of the comparison, which the title of the report holds.
#   2. accepted: Results of '_number_compare' that pass, separated by spaces.
#   3. number: Number to check.
#   4. bound: Number to compare against.
##
_number_assert_compare() {
  local relation="${1}"
  local accepted="${2}"
  shift 2

  if [ "$#" -ne 2 ]; then
    flunk "A number and a bound are required."
    return 1
  fi

  local number
  local bound
  number="$(_number_normalize "Value" "${1}")" || return 1
  bound="$(_number_normalize "Bound" "${2}")" || return 1

  local result
  result="$(_number_compare "${number}" "${bound}")"

  case " ${accepted} " in
    *" ${result} "*) return 0 ;;
  esac

  format_error "Number is not ${relation} the bound" "number" "${1}" "bound" "${2}" | flunk
}

##
# Validates a number and prints it in the form the calculations take.
#
# A number is an optional sign and decimal digits, with an optional fraction
# after a dot. The digits before the dot can be left out. Spaces around the
# number are ignored, because some versions of 'wc' pad their counts.
#
# Arguments:
#   1. subject: Name of the value, which opens the error message.
#   2. value: Value to validate.
#
# Outputs:
#   STDOUT: An optional minus, the integer digits, a dot and the fraction
#           digits. Either group of digits can be empty.
##
_number_normalize() {
  local subject="${1}"
  local value="${2}"

  value="${value#"${value%%[! ]*}"}"
  value="${value%"${value##*[! ]}"}"

  local digits="${value#[-+]}"

  # The digits are listed, because a range such as '0-9' can match other
  # characters in some locales.
  case "${digits}" in
    '' | *. | *.*.* | *[!0123456789.]*)
      flunk "${subject} '${2}' is not a decimal number."
      return 1
      ;;
    *.*) ;;
    *) digits="${digits}." ;;
  esac

  case "${value}" in
    -*) digits="-${digits}" ;;
  esac

  printf '%s\n' "${digits}"
}

##
# Changes the sign of a normalized number.
#
# Arguments:
#   1. number: Normalized number.
#
# Outputs:
#   STDOUT: The number with the opposite sign.
##
_number_negate() {
  case "${1}" in
    -*) printf '%s\n' "${1#-}" ;;
    *) printf '%s\n' "-${1}" ;;
  esac
}

##
# Compares 2 normalized numbers.
#
# Arguments:
#   1. first: Normalized number.
#   2. second: Normalized number.
#
# Outputs:
#   STDOUT: '-1' when the first number is less than the second one, '0' when
#           they are equal, '1' when it is greater.
##
_number_compare() {
  _number_sum_sign "${1}" "$(_number_negate "${2}")"
}

##
# Prints the sign of the sum of normalized numbers.
#
# The digits are added in chunks that fit Bash integers, so numbers of any
# length are compared without rounding.
#
# Arguments:
#   1+. numbers: Normalized numbers.
#
# Outputs:
#   STDOUT: '-1', '0' or '1'.
##
_number_sum_sign() {
  local -a numbers=("$@")
  local chunk=15
  local integer_width=0
  local fraction_width=0
  local integer
  local fraction
  local i

  for ((i = 0; i < $#; i++)); do
    integer="${numbers[i]%.*}"
    integer="${integer#-}"
    fraction="${numbers[i]#*.}"

    if [ "${#integer}" -gt "${integer_width}" ]; then
      integer_width="${#integer}"
    fi

    if [ "${#fraction}" -gt "${fraction_width}" ]; then
      fraction_width="${#fraction}"
    fi
  done

  ##
  ## Alignment.
  ##

  local width=$(((integer_width + fraction_width + chunk - 1) / chunk * chunk))
  fraction_width=$((width - integer_width))

  local -a signs=()
  local -a digits=()
  local padded

  for ((i = 0; i < $#; i++)); do
    integer="${numbers[i]%.*}"
    fraction="${numbers[i]#*.}"

    printf -v padded '%*s%-*s' "${integer_width}" "${integer#-}" "${fraction_width}" "${fraction}"
    digits+=("${padded// /0}")

    case "${integer}" in
      -*) signs+=("-1") ;;
      *) signs+=("1") ;;
    esac
  done

  ##
  ## Addition.
  ##

  local sum=0
  local offset

  for ((offset = 0; offset < width; offset += chunk)); do
    sum=$((sum * 10 ** chunk))

    for ((i = 0; i < $#; i++)); do
      sum=$((sum + signs[i] * 10#${digits[i]:offset:chunk}))
    done

    # The remaining chunks of each number add less than 1 to the sum, so they
    # cannot change its sign from here. Stopping also prevents an overflow.
    if [ "${sum#-}" -ge "$#" ]; then
      break
    fi
  done

  printf '%s\n' "$(((sum > 0) - (sum < 0)))"
}
