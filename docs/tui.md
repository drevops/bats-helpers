# Interactive scripts

Follow this page to test a script that asks questions. Name the script in `SCRIPT_FILE`, then pass `tui_run` 1 answer for each prompt, in order:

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
| `SCRIPT_FILE`              | `tui_run`, `tui_run_pty`                        | Path to the script to run, relative to the current directory. The script must be executable |
| `BATS_HELPERS_TUI_TIMEOUT` | `tui_run`, `tui_run_pty`                        | Whole seconds the script is given to finish. Defaults to `60`  |
| `BATS_HELPERS_TUI_ANSWERS` | `tui_assert_prompts`, `tui_assert_prompts_case` | Number of answers in the last run, set by `tui_run` and `tui_run_pty` |

`tui_run` sends each answer with a newline after it. Pass `""` to send an empty line, which accepts the default of a prompt. Any other answer reaches the script exactly as written, including quotes, `%`, backslashes and spaces.

`tui_run` sets `output`, `status` and `lines` as `run` does, so you can use the command assertions after it. It doesn't fail when the script exits with an error, so check the status with `assert_success`.

## Deadline

Every run has a deadline. After the last answer of `tui_run`, the script reads end of input. A script that is still running at the deadline, such as one that keeps asking, is stopped and reported:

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

The report shows everything the script printed, so its last prompt shows which answer is missing.

`BATS_HELPERS_TUI_TIMEOUT` sets the deadline, and defaults to `60`:

```bash
export BATS_HELPERS_TUI_TIMEOUT=5
```

The value is in whole seconds, because `SECONDS` is the only clock available across the Bash versions the library supports. You can't turn the deadline off, so set a larger number for a slow script.

## Prompt order

Answers go to prompts by position, so an answer can reach the wrong prompt without an error. `tui_assert_prompts` checks what the script asked, and in which order:

```bash
tui_run "My site" "" "yes"

tui_assert_prompts "Site name" "Machine name" "Install profile"
```

Each prompt is searched for in the output after the previous match, so the same prompts in another order fail:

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

The remaining output starts directly after the last prompt that matched, so it can open mid-line.

Pass every prompt: the number of prompts you pass has to match the number of answers in the last run:

```text
-- Answer count does not match the prompt count --
answers : 3
prompts : 2
--
```

`BATS_HELPERS_TUI_ANSWERS` holds that count. The assertion fails when no script has run yet.

A prompt is matched as a substring, ignoring case. `tui_assert_prompts_case` matches case-sensitively. A failure reports the [match mode](match-modes.md#failures) as the other assertions do.

Bash prints a `read -p` prompt only when STDIN is a terminal. Run a script that uses `read -p` with [`tui_run_pty`](#pseudo-terminal).

The output can also hold the answers, and the assertion can match a prompt there. Pick prompt text that no answer contains.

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

The [deadline](#deadline) covers the whole run. When a prompt hasn't appeared by then, the script is stopped and the report shows the output so far:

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
