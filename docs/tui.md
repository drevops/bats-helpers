# Interactive scripts

A script that asks questions is driven by naming it in `SCRIPT_FILE` and handing `tui_run` one answer per prompt, in the order the script asks for them:

```bash
@test "Installer" {
  export SCRIPT_FILE="./install.sh"

  tui_run "My site" "" "yes"

  assert_output_contains "Installation complete"
}
```

Source: [`src/tui.bash`](../src/tui.bash)

`tui_run` sends the answers on STDIN. For a script that needs a terminal, use [`tui_run_pty`](#pseudo-terminal).

| Function                  | Description                                                          | Arguments      | Returns |
|---------------------------|----------------------------------------------------------------------|----------------|---------|
| `tui_run`                 | Runs the script named by `SCRIPT_FILE`, feeding it answers on STDIN  | `[answers...]` | None    |
| `tui_run_pty`             | Runs the script in a pseudo-terminal, answering each prompt as it appears | `[prompt answer]...` | None |
| `tui_keys`                | Prints an answer for `tui_run_pty` that presses keys                 | `keys...`      | The answer |
| `tui_assert_prompts`      | Asserts the prompts appeared in order, ignoring case                 | `[prompts...]` | None    |
| `tui_assert_prompts_case` | Asserts the prompts appeared in order, case-sensitively              | `[prompts...]` | None    |

| Variable                   | Read by                                         | Description                                                   |
|----------------------------|-------------------------------------------------|---------------------------------------------------------------|
| `SCRIPT_FILE`              | `tui_run`, `tui_run_pty`                        | Path to the script to run, relative to the current directory  |
| `BATS_HELPERS_TUI_TIMEOUT` | `tui_run`, `tui_run_pty`                        | Whole seconds the script is given to finish. Defaults to `60`  |
| `BATS_HELPERS_TUI_ANSWERS` | `tui_assert_prompts`, `tui_assert_prompts_case` | Set by both runners to the number of answers                  |

Each answer is submitted followed by a newline, and an empty answer submits a blank line, so a prompt is left at its default by passing `""`. Every other answer reaches the script byte for byte: an apostrophe, a `%` directive, a backslash escape or a space is not decoded on the way in.

`tui_run` fills `output`, `status` and `lines` the way `run` does, so the script is asserted on with the usual command assertions.

## Deadline

Every run is bounded. A script that keeps asking after its answers are spent is terminated and reported, rather than blocking until the whole suite is killed:

```text
-- Script did not finish within the deadline --
script (1 line):
./install.sh
deadline (1 line):
60 second(s)
elapsed (1 line):
60 second(s)
output (2 lines):
Welcome to the installer
Site name: 
--
```

The report carries everything the script printed before it was terminated, so the last prompt it reached names the answer that is missing.

`BATS_HELPERS_TUI_TIMEOUT` sets the deadline, and defaults to `60`:

```bash
export BATS_HELPERS_TUI_TIMEOUT=5
```

It is in whole seconds, because `SECONDS` is the only clock available across the Bash versions the library supports. It cannot be turned off: a script that legitimately takes longer is given a larger number, which keeps every run bounded by something.

## Prompt order

Answers are matched to prompts by position alone, so a test that answered every question one field early looks exactly like one that answered correctly. `tui_assert_prompts` asserts what the script asked, and in which order:

```bash
tui_run "My site" "" "yes"

tui_assert_prompts "Site name" "Machine name" "Install profile"
```

Each prompt is searched for in what is left of the output after the prompt before it matched, so the same prompts in another order are reported rather than passed:

```text
-- Prompt does not appear in the remaining output --
prompt (1 line):
Install profile
matched (1 line):
2 of 3
match mode (1 line):
literal
case (1 line):
insensitive
remaining output (2 lines):
 [my_site]: 
Installation complete
--
```

The remainder starts immediately after the prompt that matched, which is why it opens mid-line.

The number of prompts must also match the number of answers the last run submitted, in either direction, which is what catches an answer sequence that has drifted:

```text
-- Answer count does not match the prompt count --
answers : 3
prompts : 2
--
```

`BATS_HELPERS_TUI_ANSWERS` holds that count. Calling the assertion before any script has run is an error rather than a pass.

A prompt is matched as a substring, ignoring case; `tui_assert_prompts_case` matches case-sensitively. A prompt that is not found is reported with the match mode and the case setting that were in force, and with a note when the opposite setting would have found it, exactly as the [match mode](match-modes.md) assertions report. Only what the script prints itself can be asserted on: Bash writes a `read -p` prompt only when STDIN is a terminal, so run a script that asks that way with [`tui_run_pty`](#pseudo-terminal).

Nothing in the output marks a prompt as one, either. A script that echoes its answers back can therefore satisfy a prompt with an answer holding the same text, so pick prompt text an answer cannot stand in for.

## Pseudo-terminal

Some scripts behave differently in a terminal: `read -p` prints its prompt, `[ -t 0 ]` is true and a menu reads arrow keys. `tui_run_pty` runs the script in a pseudo-terminal, a terminal that a program controls. Give it each prompt followed by its answer:

```bash
@test "Installer in a terminal" {
  export SCRIPT_FILE="./install.sh"

  tui_run_pty "Site name" "My site" "Install profile" "$(tui_keys down enter)"

  assert_success
  assert_output_contains "Installation complete"
}
```

`tui_run_pty` needs `python3` on `PATH`, on Linux or macOS. When the [mock sandbox](mocking.md#sandbox-mode) is enabled, allow it with `mock_sandbox_allow "python3"`.

Each answer is sent after its prompt appears. A prompt is matched as a substring, ignoring case, in the output after the previous prompt. A text answer is followed by <kbd>Enter</kbd>, so `""` accepts the default.

The terminal is the same on every machine:

- The window has 80 columns and 24 rows.
- `TERM` is `xterm`, and `COLUMNS` and `LINES` are unset.

The output holds everything the terminal shows: STDOUT, STDERR, the answers as they are typed and any color codes. Its line endings are converted to LF.

[Prompt order](#prompt-order) assertions work after `tui_run_pty` too. Use `tui_assert_prompts_case` to check the case of the prompts.

### Keys

`tui_keys` builds an answer from key presses, without a final <kbd>Enter</kbd>. Pass it any of these keys, 1 per argument:

- `up`, `down`, `left`, `right`, `home`, `end`, `page-up` and `page-down`
- `enter`, `tab`, `escape`, `space`, `backspace` and `delete`
- `ctrl-a` to `ctrl-z`
- Any single printable character, such as `y`

`tui_run_pty` pauses for 0.1 seconds before each key. When a menu redraws after a key, wait for the new text before you press the next one:

```bash
tui_run_pty "> First" "$(tui_keys down)" "> Second" "$(tui_keys ctrl-c)"

assert_output_contains "Interrupted"
```

### Prompts that don't appear

The [deadline](#deadline) covers the whole run. When a prompt hasn't appeared by then, the script is terminated and the report shows the output so far:

```text
-- Prompt did not appear within the deadline --
script (1 line):
./install.sh
prompt (1 line):
Install profile
matched (1 line):
1 of 2
deadline (1 line):
60 second(s)
elapsed (1 line):
60 second(s)
output (2 lines):
Site name: My site
Machine name: 
--
```

A script that exits before every answer is sent fails right away, and the report shows its exit status.
