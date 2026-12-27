# Input: workspace.json. Output: one line per problem; no output means valid.
def text: type == "string" and test("\\S");
def safe_path: text and (startswith("/") or startswith("-") or (split("/") | any(. == "..")) | not);

def unresolved($repos):
  # Repeatedly drop repos whose dependencies are all resolved. Leftovers form a cycle.
  {left: $repos, done: []}
  | until(
      (.done as $d | .left | any((.dependsOn // []) - $d == [])) | not;
      .done as $d
      | (.left | map(select((.dependsOn // []) - $d == []) | .name)) as $ready
      | {left: (.left | map(select(.name as $n | $ready | index($n) | not))), done: ($d + $ready)})
  | .left | map(.name);

def unknown_fields($allowed): keys - $allowed | .[];

def repo_problems($names):
  (.name // "(unnamed)" | tostring) as $n
  | (if (.name | type == "string" and test("^[a-z0-9][a-z0-9._-]*$")) then empty
     else "repo '\($n)': unsafe or invalid name; use lowercase letters, digits, '.', '_' and '-'" end),
    (unknown_fields(["name", "url", "path", "role", "stack", "dependsOn", "defaultBranch", "commands"])
     | "repo '\($n)': unknown field '\(.)'"),
    (("role", "stack") as $f | select(.[$f] | text | not) | "repo '\($n)': '\($f)' must be a non-empty string"),
    (select(.stack | text) | select(.stack | test("^[a-z0-9][a-z0-9._-]*$") | not)
     | "repo '\($n)': 'stack' must match a file name in rules/stacks, without .md"),
    (if ([.url, .path] | map(select(. != null)) | length) == 1 then empty
     else "repo '\($n)': set exactly one of 'url' or 'path'" end),
    (("url", "path") as $f | select(.[$f] != null)
     | if (.[$f] | text | not) then "repo '\($n)': '\($f)' must be a non-empty string"
       elif (.[$f] | startswith("-")) then "repo '\($n)': '\($f)' must not start with '-'"
       elif (.[$f] | test("example\\.com|your-org|/path/to/")) then
         "repo '\($n)': '\($f)' is still a placeholder; edit workspace.json"
       elif $f == "url" and (.url | test("://[^/@]*:[^/@]*@")) then
         "repo '\($n)': 'url' contains credentials; use SSH or a git credential helper"
       else empty end),
    (select(.defaultBranch != null) | select(.defaultBranch | text and (startswith("-") | not) | not)
     | "repo '\($n)': 'defaultBranch' must be a branch name"),
    (if (.dependsOn // []) | type != "array" then "repo '\($n)': 'dependsOn' must be a list" else
       ((.dependsOn // [])[] | . as $d | select($names | index([$d]) | not)
        | "repo '\($n)': 'dependsOn' names unknown repo '\($d)'") end),
    (if (.commands // {}) | type != "object" then "repo '\($n)': 'commands' must be an object" else
       ((.commands // {}) | to_entries[]
        | if .key | IN("install", "build", "lint", "test") | not then
            "repo '\($n)': unknown command '\(.key)'; use install, build, lint or test"
          elif (.value | text | not) then
            "repo '\($n)': command '\(.key)' must be a non-empty string; remove it if it does not apply"
          else empty end) end);

def contract_problems($names; $i):
  "contract \($i + 1)" as $c
  | if type != "object" then "\($c): must be an object" else
    (.provider as $p | select($names | index([$p]) | not) | "\($c): unknown provider '\($p)'"),
    (select(.file | safe_path | not) | "\($c): 'file' must be a relative path inside the repo"),
    (if (.consumers | type) != "array" or (.consumers | length) == 0 then "\($c): 'consumers' must be a non-empty list"
     else (.consumers[]
       | (.repo as $r | select($names | index([$r]) | not) | "\($c): unknown consumer '\($r)'"),
         (select(.file | safe_path | not) | "\($c): consumer 'file' must be a relative path inside the repo")) end)
    end;

if type != "object" then "the top level must be an object"
elif (.repos | type) != "array" or (.repos | length) == 0 then "'repos' must list at least one repo"
elif (.repos | all(type == "object") | not) then "every entry in 'repos' must be an object"
else
  (.repos | map(.name)) as $names
  | (unknown_fields(["$schema", "name", "repos", "contracts"]) | "unknown field '\(.)'"),
    ($names | group_by(.)[] | select(length > 1) | "duplicate repo name '\(.[0])'"),
    (.repos[] | repo_problems($names)),
    (select(.repos | all((.dependsOn // []) | type == "array"))
     | select([.repos[].dependsOn // [] | .[]] - $names == [])
     | unresolved(.repos) | select(length > 0) | "circular 'dependsOn' between: \(join(", "))"),
    (if (.contracts // []) | type != "array" then "'contracts' must be a list"
     else ((.contracts // []) | to_entries[] | .key as $i | .value | contract_problems($names; $i)) end)
end
