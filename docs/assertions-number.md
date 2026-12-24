# Number assertions

Assertions for the numeric value of integers and decimals.

Source: [`src/assert.number.bash`](../src/assert.number.bash)

| Function Name                         | Description                                                           | Arguments                         |
|---------------------------------------|-----------------------------------------------------------------------|-----------------------------------|
| `assert_number_greater_than`          | Asserts that a number is greater than a bound                         | `number`, `bound`                 |
| `assert_number_greater_than_or_equal` | Asserts that a number is greater than or equal to a bound             | `number`, `bound`                 |
| `assert_number_less_than`             | Asserts that a number is less than a bound                            | `number`, `bound`                 |
| `assert_number_less_than_or_equal`    | Asserts that a number is less than or equal to a bound                | `number`, `bound`                 |
| `assert_number_between`               | Asserts that a number is between 2 bounds, inclusive                  | `number`, `minimum`, `maximum`    |
| `assert_number_within`                | Asserts that a number is within a tolerance of an expected number, inclusive | `number`, `expected`, `tolerance` |

Pass the number to check first:

```bash
assert_number_greater_than "${count}" 5
assert_number_between "${percentage}" 0 100
assert_number_within "${ratio}" 0.33 0.01
```

A failure shows the number and the bound it missed:

```text
-- Number is not greater than the bound --
number : 3
bound  : 5
--
```

`assert_number_within` reports the `expected` and `actual` numbers and the `tolerance`. To check that 2 numbers are equal, use a tolerance of `0`.

## Accepted numbers

A number is made of decimal digits, with an optional sign and an optional fraction after a dot:

| Value       | Read as                                                       |
|-------------|---------------------------------------------------------------|
| `1.50`      | The same number as `1.5`                                      |
| `08`        | 8, because a leading zero doesn't make a number octal         |
| `-2.5`      | A negative number                                             |
| `+5`, `.5`  | 5 and 0.5                                                     |
| `"     3"`  | 3, because spaces around a number are ignored                 |

The decimal separator is a dot in every locale. Numbers of any length compare exactly, without rounding.

## Errors

Any other value is an error, including an empty string, `5.`, `1,5`, `1e3` and `0x10`. The message names the value instead of reporting a failed comparison:

```text
Value '1,5' is not a decimal number.
```

A minimum greater than the maximum and a negative tolerance are errors too.
