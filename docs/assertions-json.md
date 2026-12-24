# JSON assertions

Assertions for JSON documents and the values at their paths.

Source: [`src/assert.json.bash`](../src/assert.json.bash)

These assertions run [`jq`](https://jqlang.org/), so install it before you call one. The rest of the library works without it. When the [mock sandbox](mocking.md#sandbox-mode) is enabled, allow `jq` with `mock_sandbox_allow "jq"`.

| Function Name                 | Description                                         | Arguments                  |
|-------------------------------|-----------------------------------------------------|----------------------------|
| `assert_json_valid`           | Asserts that a value is a valid JSON document       | `[json]`                   |
| `assert_json_equal`           | Asserts that a JSON document equals another one     | `expected`, `[json]`       |
| `assert_json_path_equal`      | Asserts that a path of a JSON document holds a value | `path`, `expected`, `[json]` |
| `assert_json_path_exists`     | Asserts that a path exists in a JSON document       | `path`, `[json]`           |
| `assert_json_path_not_exists` | Asserts that a path does not exist in a JSON document | `path`, `[json]`         |

Leave out `json` to check the output of the last `run`:

```bash
run ./list-users.sh --format=json

assert_json_equal '{"total": 1, "users": [{"name": "Alice", "email": null}]}'
assert_json_path_equal '.users[0].name' '"Alice"'
assert_json_path_exists '.users[0].email'
assert_json_path_not_exists '.error'
```

## Comparing documents

The order of object keys and the whitespace between tokens don't affect equality. The order of array items does. Numbers compare by value, so `1` equals `1.0`. `jq` does the comparison, and older versions round integers beyond 2^53, so compare longer identifiers as strings.

The expected value of `assert_json_path_equal` is JSON too, so a string needs its double quotes: `'"1"'` is a string and `'1'` is a number.

A mismatch shows a unified diff of the 2 documents, printed with sorted keys and the same indentation:

```text
-- JSON does not equal document --
--- expected
+++ actual
@@ -1,4 +1,4 @@
 {
   "a": 1,
-  "b": 2
+  "b": 3
 }
--
```

When both values fit on 1 line, the report shows them as `expected` and `actual` rows.

## Paths

A path names 1 location in the document. Write `.` for the whole document, or join these steps:

| Step                 | Selects                                                     |
|----------------------|-------------------------------------------------------------|
| `.name`              | The key `name`, made of letters, digits and underscores     |
| `."quoted name"`     | Any key                                                     |
| `["quoted name"]`    | Any key. Opens with a dot at the start of a path: `.["quoted name"]` |
| `[0]`                | The first array item. Opens with a dot at the start of a path: `.[0]` |
| `[-1]`               | The last array item                                         |

Other `jq` filters, such as `.items[]` and `.a // .b`, are rejected as invalid paths.

A path that holds `null` or `false` exists.

## Errors

A missing `jq`, an invalid document and an invalid path fail every assertion that meets them, including `assert_json_path_not_exists`:

```text
-- JSON is not valid --
json   : Error: connection refused
reason : jq: parse error: Invalid numeric literal at line 1, column 6
--
```

A document is valid when `jq` can parse it. An empty value, 2 documents in a row and `NaN` are invalid as well, although `jq` accepts them. Some versions of `jq` also accept `Infinity`, which these assertions don't detect.
